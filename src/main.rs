//! Play a named haptic pattern on whichever connected device has the
//! `HapticFeedback` feature (`0x19b0`), such as an MX Master 4.
//!
//! Made for notification hooks: nothing about the device is hardcoded. The
//! route that worked last is remembered next to the executable and the
//! feature index is resolved on every run, so a re-pairing, another receiver,
//! a switch to Bluetooth or a firmware update needs no change here. Every
//! step has its own deadline and the whole run has one, so a sleeping or
//! absent mouse costs a hook about a second, and a full rescan happens at
//! most once a minute.
//!
//! ```sh
//! mx-haptic done                 # a preset
//! mx-haptic knock,knock --gap 250
//! mx-haptic 0x0a                 # a raw waveform id
//! mx-haptic --list
//! mx-haptic --status             # the device's haptic settings, as JSON
//! mx-haptic --intensity 80 square
//! mx-haptic --off
//! mx-haptic --hook done          # for a hook: silent, always succeeds
//! mx-haptic --loop wave --every 300 --for 120   # again and again
//! mx-haptic agents               # which coding agents carry the hooks
//! mx-haptic agents enable codex  # claude, codex or antigravity
//! ```
//!
//! `mx-haptic.presets.json` beside the executable, a map of preset name to
//! pattern, overrides the built-in presets.

mod agents;

use std::collections::HashMap;
use std::path::PathBuf;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use hidpp::nibble::U4;
use hidpp::protocol::v20::{Message, MessageHeader};
use openlogi_hid::{ChannelPool, DeviceRoute, host};
use serde::{Deserialize, Serialize};

/// `HapticFeedback`.
const HAPTIC_FEATURE: u16 = 0x19b0;
/// `getCapabilities`: flags, accepted levels, default intensity, waveform mask.
const CAPABILITIES_FUNCTION: u8 = 0;
/// `getHapticConfig`: flags and intensity.
const GET_CONFIG_FUNCTION: u8 = 1;
/// `setHapticConfig`: answers with the configuration the device holds after it.
const SET_CONFIG_FUNCTION: u8 = 2;
/// `getHapticInfo`: zero while the device can play.
const STATUS_FUNCTION: u8 = 3;
/// `playWaveform`.
const PLAY_FUNCTION: u8 = 4;
/// Bit 0 of the configuration flags: the engine is on.
const FLAG_ENABLED: u8 = 1 << 0;
/// Bit 1 of the configuration flags: battery saving.
const FLAG_POWER_SAVE: u8 = 1 << 1;
/// Kept apart from the ids OpenLogi's agent and Logi Options+ use, so a reply
/// meant for them is never taken for ours.
const SOFTWARE_ID: u8 = 0x0a;

/// One request and its reply.
const STEP_TIMEOUT: Duration = Duration::from_millis(700);
/// Wait before the second attempt on the remembered route.
const RETRY_PAUSE: Duration = Duration::from_millis(150);
/// The whole run, kept under a hook's own timeout.
const RUN_TIMEOUT: Duration = Duration::from_millis(4000);
/// How long a failed scan keeps the next runs from scanning again.
const RESCAN_HOLD: Duration = Duration::from_secs(60);
/// Pause between the waveforms of a pattern when `--gap` is not given.
const DEFAULT_GAP: Duration = Duration::from_millis(220);
/// Longest pattern accepted.
const MAX_STEPS: usize = 8;
/// A loop starts its pattern again this often when `--every` is not given.
const DEFAULT_EVERY: Duration = Duration::from_millis(400);
/// A loop ends by itself after this long when `--for` is not given.
const DEFAULT_LOOP_LIMIT: Duration = Duration::from_secs(60);
/// The longest a loop may be asked to run.
const MAX_LOOP_LIMIT: Duration = Duration::from_secs(3600);
/// Plays in a row a loop may lose before it gives up.
const LOOP_MISSES: u8 = 5;

/// Waveform ids by their Logi Options+ names.
const WAVEFORMS: &[(&str, u8)] = &[
    ("sharp_state_change", 0x00),
    ("damp_state_change", 0x01),
    ("sharp_collision", 0x02),
    ("damp_collision", 0x03),
    ("subtle_collision", 0x04),
    ("happy_alert", 0x05),
    ("angry_alert", 0x06),
    ("completed", 0x07),
    ("square", 0x08),
    ("wave", 0x09),
    ("firework", 0x0a),
    ("mad", 0x0b),
    ("knock", 0x0c),
    ("jingle", 0x0d),
    ("ringing", 0x0e),
    ("whisper_collision", 0x1b),
];

/// What a hook asks for, by meaning.
const PRESETS: &[(&str, &[u8])] = &[
    ("done", &[0x07]),
    ("attention", &[0x0c, 0x0c]),
    ("notify", &[0x05]),
    ("error", &[0x06]),
    ("tick", &[0x04]),
];

const USAGE: &str = "usage: mx-haptic [--status] [--on|--off] [--intensity <0-100>] [--gap <ms>] \
     [--rescan] [--hook] [-v] [<pattern>[,<pattern>...]]\n       \
     mx-haptic --loop [--every <ms>] [--for <seconds>] [--until-eof] [<pattern>]\n       \
     mx-haptic --list | --version\n       \
     mx-haptic agents [enable|disable <claude|codex|antigravity>]";

#[derive(Default, Serialize, Deserialize)]
struct Memory {
    /// The route that last reached a haptic device.
    route: Option<DeviceRoute>,
    /// Unix seconds of the last scan that found none.
    #[serde(default)]
    last_miss: u64,
}

enum PlayError {
    /// The route did not lead to a haptic device: worth looking elsewhere.
    Route(String),
    /// The device was reached and refused: looking elsewhere will not help.
    Device(String),
}

/// A change to the device-wide haptic configuration.
#[derive(Default)]
struct Configure {
    enabled: Option<bool>,
    intensity: Option<u8>,
}

/// Play the pattern again and again.
struct Repeat {
    /// From one start of the pattern to the next.
    every: Duration,
    /// The loop ends by itself after this long.
    limit: Duration,
}

struct Options {
    steps: Vec<u8>,
    gap: Duration,
    repeat: Option<Repeat>,
    rescan: bool,
    verbose: bool,
    /// Print the device's settings after everything else.
    status: bool,
    configure: Option<Configure>,
}

fn memory_path() -> Option<PathBuf> {
    Some(std::env::current_exe().ok()?.with_extension("route.json"))
}

fn load_memory() -> Memory {
    memory_path()
        .and_then(|path| std::fs::read(path).ok())
        .and_then(|bytes| serde_json::from_slice(&bytes).ok())
        .unwrap_or_default()
}

fn store_memory(memory: &Memory) {
    let Some(path) = memory_path() else { return };
    if let Ok(bytes) = serde_json::to_vec_pretty(memory) {
        // Best effort: without the file the next run scans again.
        let _ = std::fs::write(path, bytes);
    }
}

fn now_secs() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |elapsed| elapsed.as_secs())
}

/// Presets the user chose, overriding the built-in ones of the same name.
fn user_presets() -> HashMap<String, String> {
    std::env::current_exe()
        .ok()
        .map(|exe| exe.with_extension("presets.json"))
        .and_then(|path| std::fs::read(path).ok())
        .and_then(|bytes| serde_json::from_slice(&bytes).ok())
        .unwrap_or_default()
}

fn resolve_token(token: &str, user: &HashMap<String, String>) -> Result<Vec<u8>, String> {
    if let Some(pattern) = user.get(token) {
        // A user preset names waveforms only, so it cannot refer to itself.
        let none = HashMap::new();
        let mut steps = Vec::new();
        for part in pattern
            .split(',')
            .map(str::trim)
            .filter(|part| !part.is_empty())
        {
            steps.extend(resolve_token(part, &none)?);
        }
        return Ok(steps);
    }
    if let Some((_, steps)) = PRESETS.iter().find(|(name, _)| *name == token) {
        return Ok(steps.to_vec());
    }
    if let Some((_, id)) = WAVEFORMS.iter().find(|(name, _)| *name == token) {
        return Ok(vec![*id]);
    }
    if let Some(hex) = token.strip_prefix("0x")
        && let Ok(id) = u8::from_str_radix(hex, 16)
    {
        return Ok(vec![id]);
    }
    Err(format!("unknown pattern `{token}` (see --list)"))
}

fn print_list() {
    println!("presets:");
    for (name, steps) in PRESETS {
        let names: Vec<&str> = steps
            .iter()
            .map(|id| {
                WAVEFORMS
                    .iter()
                    .find(|(_, known)| known == id)
                    .map_or("?", |(name, _)| *name)
            })
            .collect();
        println!("  {name:<20} {}", names.join(", "));
    }
    println!("waveforms:");
    for (name, id) in WAVEFORMS {
        println!("  {name:<20} {id:#04x}");
    }
}

fn parse_args() -> Result<Option<Options>, String> {
    let mut options = Options {
        steps: Vec::new(),
        gap: DEFAULT_GAP,
        repeat: None,
        rescan: false,
        verbose: false,
        status: false,
        configure: None,
    };
    let user = user_presets();
    let mut looped = false;
    let mut every = DEFAULT_EVERY;
    let mut limit = DEFAULT_LOOP_LIMIT;
    let mut args = std::env::args().skip(1);
    while let Some(arg) = args.next() {
        match arg.as_str() {
            "--list" => {
                print_list();
                return Ok(None);
            }
            "--version" => {
                println!("{}", env!("CARGO_PKG_VERSION"));
                return Ok(None);
            }
            "--rescan" => options.rescan = true,
            "-v" | "--verbose" => options.verbose = true,
            // Both read in `main`, before anything can fail.
            "--hook" | "--json-reply" | "--until-eof" => {}
            "--loop" => looped = true,
            "--every" => {
                let ms: u64 = args
                    .next()
                    .and_then(|value| value.parse().ok())
                    .ok_or("--every takes milliseconds")?;
                every = Duration::from_millis(ms.clamp(50, 10_000));
            }
            "--for" => {
                let seconds: u64 = args
                    .next()
                    .and_then(|value| value.parse().ok())
                    .filter(|seconds| *seconds > 0)
                    .ok_or("--for takes a number of seconds")?;
                limit = Duration::from_secs(seconds).min(MAX_LOOP_LIMIT);
            }
            "--status" => options.status = true,
            "--on" => options.configure.get_or_insert_default().enabled = Some(true),
            "--off" => options.configure.get_or_insert_default().enabled = Some(false),
            "--intensity" => {
                let percent: u8 = args
                    .next()
                    .and_then(|value| value.parse().ok())
                    .filter(|percent| *percent <= 100)
                    .ok_or("--intensity takes a percentage from 0 to 100")?;
                options.configure.get_or_insert_default().intensity = Some(percent);
            }
            "--gap" => {
                let ms: u64 = args
                    .next()
                    .and_then(|value| value.parse().ok())
                    .ok_or(USAGE)?;
                options.gap = Duration::from_millis(ms.min(2000));
            }
            pattern => {
                for token in pattern.split(',').filter(|token| !token.is_empty()) {
                    options.steps.extend(resolve_token(token, &user)?);
                }
            }
        }
    }
    if options.steps.is_empty() && !options.status && options.configure.is_none() {
        options.steps.extend(resolve_token("done", &user)?);
    }
    if options.steps.len() > MAX_STEPS {
        return Err(format!("a pattern holds at most {MAX_STEPS} waveforms"));
    }
    if looped {
        options.repeat = Some(Repeat { every, limit });
    }
    Ok(Some(options))
}

fn request(route: &DeviceRoute, feature_index: u8, function: u8, params: &[u8]) -> Message {
    let mut payload = [0u8; 16];
    payload[..params.len()].copy_from_slice(params);
    Message::Long(
        MessageHeader {
            device_index: route.device_index(),
            feature_index,
            function_id: U4::from_lo(function),
            software_id: U4::from_lo(SOFTWARE_ID),
        },
        payload,
    )
}

fn waveform_names(mask: u32) -> Vec<String> {
    (0..32u8)
        .filter(|bit| mask & (1 << bit) != 0)
        .map(|bit| {
            WAVEFORMS
                .iter()
                .find(|(_, id)| *id == bit)
                .map_or_else(|| format!("{bit:#04x}"), |(name, _)| (*name).to_string())
        })
        .collect()
}

/// Do what `options` asks on the device `route` reaches, if it has the haptic
/// feature: change its configuration, play the pattern, print its settings.
async fn serve(
    pool: &ChannelPool,
    route: &DeviceRoute,
    options: &Options,
) -> Result<(), PlayError> {
    let channel = match tokio::time::timeout(STEP_TIMEOUT, pool.open(route)).await {
        Ok(Ok(Some(channel))) => channel,
        Ok(Ok(None)) => return Err(PlayError::Route("nothing on that route".into())),
        Ok(Err(error)) => return Err(PlayError::Route(format!("open failed: {error:?}"))),
        Err(_) => return Err(PlayError::Route("open timed out".into())),
    };
    let call = |feature_index: u8, function: u8, params: &[u8]| {
        let message = request(route, feature_index, function, params);
        let channel = &channel;
        async move {
            match tokio::time::timeout(STEP_TIMEOUT, channel.send_v20(message)).await {
                Ok(Ok(reply)) => Ok(reply.extend_payload().to_vec()),
                Ok(Err(error)) => Err(format!("{error:?}")),
                Err(_) => Err("no answer in time".to_string()),
            }
        }
    };

    // Root `getFeature`: where the haptic feature sits on this device today.
    let feature_index = call(0x00, 0, &HAPTIC_FEATURE.to_be_bytes())
        .await
        .map_err(|reason| PlayError::Route(format!("feature lookup: {reason}")))?[0];
    if feature_index == 0 {
        return Err(PlayError::Route("device has no haptic feature".into()));
    }
    let device = |what: &str, reason: String| PlayError::Device(format!("{what}: {reason}"));

    if let Some(change) = &options.configure {
        let capabilities = call(feature_index, CAPABILITIES_FUNCTION, &[])
            .await
            .map_err(|reason| device("capabilities", reason))?;
        let current = call(feature_index, GET_CONFIG_FUNCTION, &[])
            .await
            .map_err(|reason| device("configuration", reason))?;
        // Edit the flags the device reported, so the bits nobody has named
        // go back to it unchanged.
        let mut flags = current[0];
        match change.enabled {
            Some(true) => flags |= FLAG_ENABLED,
            Some(false) => flags &= !FLAG_ENABLED,
            None => {}
        }
        let intensity = change.intensity.unwrap_or(current[1]);
        if change.intensity.is_some() {
            // Byte 2: zero accepts any percentage, one only the quarters, and
            // anything else is a set nobody has listed.
            let accepted = match capabilities[2] {
                0 => true,
                1 => [25, 50, 75, 100].contains(&intensity),
                _ => false,
            };
            if !accepted {
                return Err(PlayError::Device(format!(
                    "this device does not accept an intensity of {intensity} %"
                )));
            }
        }
        let applied = call(feature_index, SET_CONFIG_FUNCTION, &[flags, intensity])
            .await
            .map_err(|reason| device("write", reason))?;
        if applied[0] & FLAG_ENABLED != flags & FLAG_ENABLED || applied[1] != intensity {
            return Err(PlayError::Device(format!(
                "the device kept flags {:#04x}, intensity {} %",
                applied[0], applied[1]
            )));
        }
    }

    let started = tokio::time::Instant::now();
    let mut next = started;
    let mut misses = 0u8;
    loop {
        let mut played = Ok(());
        for (position, waveform) in options.steps.iter().enumerate() {
            if position > 0 {
                tokio::time::sleep(options.gap).await;
            }
            if let Err(reason) = call(feature_index, PLAY_FUNCTION, &[*waveform]).await {
                played = Err(device(&format!("waveform {waveform:#04x} refused"), reason));
                break;
            }
        }
        let Some(repeat) = &options.repeat else {
            played?;
            break;
        };
        match played {
            Ok(()) => misses = 0,
            // Another program talking to the same receiver can cost a loop a
            // reply now and then. The first play has no such excuse.
            Err(error) => {
                misses += 1;
                if next == started || misses >= LOOP_MISSES {
                    return Err(error);
                }
            }
        }
        next = (next + repeat.every).max(tokio::time::Instant::now());
        if next.duration_since(started) >= repeat.limit {
            break;
        }
        tokio::time::sleep_until(next).await;
    }

    if options.status || options.configure.is_some() {
        let capabilities = call(feature_index, CAPABILITIES_FUNCTION, &[])
            .await
            .map_err(|reason| device("capabilities", reason))?;
        let config = call(feature_index, GET_CONFIG_FUNCTION, &[])
            .await
            .map_err(|reason| device("configuration", reason))?;
        // Advisory, as in OpenLogi: not every device answers it.
        let status = call(feature_index, STATUS_FUNCTION, &[]).await.ok();
        let mask = u32::from_be_bytes([
            capabilities[4],
            capabilities[5],
            capabilities[6],
            capabilities[7],
        ]);
        // `DeviceTypeAndName` (0x0005): the name the device gives itself.
        let mut name: Option<String> = None;
        if let Ok(lookup) = call(0x00, 0, &0x0005u16.to_be_bytes()).await
            && lookup[0] != 0
            && let Ok(count) = call(lookup[0], 0, &[]).await
        {
            let length = usize::from(count[0]);
            let mut bytes = Vec::with_capacity(length);
            while bytes.len() < length {
                let offset = u8::try_from(bytes.len()).unwrap_or(u8::MAX);
                let Ok(chunk) = call(lookup[0], 1, &[offset]).await else {
                    break;
                };
                let take = (length - bytes.len()).min(chunk.len());
                bytes.extend_from_slice(&chunk[..take]);
            }
            name = String::from_utf8(bytes)
                .ok()
                .filter(|name| !name.is_empty());
        }
        let report = serde_json::json!({
            "route": route,
            "name": name,
            "feature_index": feature_index,
            "enabled": config[0] & FLAG_ENABLED != 0,
            "power_save": config[0] & FLAG_POWER_SAVE != 0,
            "intensity": config[1],
            "default_intensity": capabilities[3],
            "levels": match capabilities[2] { 0 => "any", 1 => "quarters", _ => "unknown" },
            "status": status.map(|bytes| bytes[0]),
            "waveforms": waveform_names(mask),
        });
        println!("{report}");
    }
    Ok(())
}

async fn run(options: &Options) -> Result<(), String> {
    let pool = ChannelPool::with_backend(host::backend());
    let mut memory = load_memory();

    let remembered = if options.rescan {
        None
    } else {
        memory.route.clone()
    };
    if let Some(route) = &remembered {
        // Twice: another program talking to the same receiver can cost one
        // attempt its reply.
        for attempt in 0..2 {
            if attempt > 0 {
                tokio::time::sleep(RETRY_PAUSE).await;
            }
            match serve(&pool, route, options).await {
                Ok(()) => return Ok(()),
                Err(PlayError::Device(reason)) => return Err(reason),
                Err(PlayError::Route(reason)) => {
                    if options.verbose {
                        eprintln!("remembered route failed ({reason})");
                    }
                }
            }
        }
    }

    if !options.rescan && now_secs().saturating_sub(memory.last_miss) < RESCAN_HOLD.as_secs() {
        return Err("no haptic device (scanned less than a minute ago)".into());
    }

    let inventories = host::enumerate()
        .await
        .map_err(|error| format!("scan failed: {error:?}"))?;
    let candidates = inventories.iter().flat_map(|inventory| {
        inventory
            .paired
            .iter()
            .filter(|paired| paired.online)
            .filter_map(|paired| DeviceRoute::for_slot(inventory, paired.slot))
    });
    for route in candidates {
        match serve(&pool, &route, options).await {
            Ok(()) => {
                if options.verbose {
                    eprintln!("found {route:?}");
                }
                memory.route = Some(route);
                memory.last_miss = 0;
                store_memory(&memory);
                return Ok(());
            }
            Err(PlayError::Device(reason)) => {
                memory.route = Some(route);
                store_memory(&memory);
                return Err(reason);
            }
            Err(PlayError::Route(reason)) => {
                if options.verbose {
                    eprintln!("{route:?}: {reason}");
                }
            }
        }
    }

    // The remembered route stays: a mouse that is asleep comes back on it.
    memory.last_miss = now_secs();
    store_memory(&memory);
    Err("no connected device has the haptic feature".into())
}

#[tokio::main(flavor = "current_thread")]
async fn main() -> std::process::ExitCode {
    use std::process::ExitCode;

    // A hook must never fail the agent that runs it, nor write into its
    // output: an absent mouse is not that agent's problem.
    let hook = std::env::args().any(|arg| arg == "--hook");
    // An agent that parses a hook's output gets an empty decision, up front,
    // so nothing that happens later can leave it without one.
    if std::env::args().any(|arg| arg == "--json-reply") {
        println!("{{}}");
    }
    let fail = |code: u8, message: String| {
        if hook {
            return ExitCode::SUCCESS;
        }
        eprintln!("mx-haptic: {message}");
        ExitCode::from(code)
    };

    let mut args = std::env::args().skip(1);
    if args.next().as_deref() == Some("agents") {
        return match agents::run(args) {
            Ok(()) => ExitCode::SUCCESS,
            Err(message) => fail(1, message),
        };
    }
    let options = match parse_args() {
        Ok(Some(options)) => options,
        Ok(None) => return ExitCode::SUCCESS,
        Err(message) => return fail(2, format!("{message}\n{USAGE}")),
    };
    if std::env::args().any(|arg| arg == "--until-eof") {
        // Whoever started the loop holds the other end of standard input, so
        // the loop cannot outlive them: closing it, or dying, ends it.
        std::thread::spawn(|| {
            let _ = std::io::copy(&mut std::io::stdin(), &mut std::io::sink());
            std::process::exit(0);
        });
    }
    // A loop runs for as long as it was asked to; everything else stays under
    // a hook's own timeout.
    let allowed = options
        .repeat
        .as_ref()
        .map_or(RUN_TIMEOUT, |repeat| repeat.limit + RUN_TIMEOUT);
    match tokio::time::timeout(allowed, run(&options)).await {
        Ok(Ok(())) => ExitCode::SUCCESS,
        Ok(Err(reason)) => fail(1, reason),
        Err(_) => fail(1, "gave up: the run took too long".into()),
    }
}
