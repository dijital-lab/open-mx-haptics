//! Installs the notification hooks into the coding agents that support them.
//!
//! Claude Code and Codex CLI keep hooks in the same shape: under `hooks`, an
//! event name maps to groups, and a group holds command handlers. A hook of
//! ours is recognised there by the executable's name in its command.
//! Antigravity CLI names each hook instead and lists its handlers under the
//! event, so ours is the entry with our name. Either way, enabling twice
//! leaves one hook and disabling removes only what this program added.

use std::path::{Path, PathBuf};

use serde_json::{Map, Value, json};

/// Part of every command this program installs.
const MARKER: &str = "mx-haptic";
/// The `name` a hook carries where the agent shows one.
const HOOK_NAME: &str = "open-mx-haptics";

/// How an agent's settings file arranges its hooks.
#[derive(Clone, Copy, PartialEq)]
enum Layout {
    /// `hooks.<event>[].hooks[]`
    Grouped,
    /// `<hook name>.<event>[]`
    Named,
}

struct Agent {
    id: &'static str,
    name: &'static str,
    /// The agent's event and the preset it plays.
    events: &'static [(&'static str, &'static str)],
    /// Seconds.
    timeout: u64,
    layout: Layout,
    /// Appended to the command: what the agent needs besides the preset.
    extra: &'static str,
}

const AGENTS: [Agent; 3] = [
    Agent {
        id: "claude",
        name: "Claude Code",
        events: &[("Stop", "done"), ("Notification", "attention")],
        timeout: 5,
        layout: Layout::Grouped,
        extra: "",
    },
    Agent {
        id: "codex",
        name: "Codex CLI",
        events: &[("Stop", "done"), ("PermissionRequest", "attention")],
        timeout: 5,
        layout: Layout::Grouped,
        extra: "",
    },
    // It has no event for "waiting for you", and it reads a JSON reply from
    // a Stop hook.
    Agent {
        id: "antigravity",
        name: "Antigravity CLI",
        events: &[("Stop", "done")],
        timeout: 5,
        layout: Layout::Named,
        extra: " --json-reply",
    },
];

fn home() -> Option<PathBuf> {
    std::env::var_os("USERPROFILE")
        .or_else(|| std::env::var_os("HOME"))
        .map(PathBuf::from)
}

fn config_path(agent: &Agent) -> Option<PathBuf> {
    let from_env = |key: &str| std::env::var_os(key).map(PathBuf::from);
    Some(match agent.id {
        "claude" => from_env("CLAUDE_CONFIG_DIR")
            .unwrap_or(home()?.join(".claude"))
            .join("settings.json"),
        "codex" => from_env("CODEX_HOME")
            .unwrap_or(home()?.join(".codex"))
            .join("hooks.json"),
        _ => home()?.join(".gemini").join("config").join("hooks.json"),
    })
}

/// Whether the agent looks installed: its settings directory is there, or for
/// Antigravity CLI, which shares `~/.gemini` with its predecessor, its binary.
fn installed(agent: &Agent) -> bool {
    if agent.id == "antigravity" {
        let binary = std::env::var_os("LOCALAPPDATA")
            .map(|local| PathBuf::from(local).join("agy").join("bin").join("agy.exe"));
        return binary.is_some_and(|binary| binary.is_file())
            || home().is_some_and(|home| home.join(".gemini").join("antigravity-cli").is_dir());
    }
    config_path(agent)
        .as_deref()
        .and_then(Path::parent)
        .is_some_and(Path::is_dir)
}

fn is_ours(handler: &Value) -> bool {
    handler
        .get("command")
        .and_then(Value::as_str)
        .is_some_and(|command| command.contains(MARKER))
}

/// The commands of our hooks in one list of handlers.
fn our_commands(handlers: &Value) -> Vec<&str> {
    handlers
        .as_array()
        .into_iter()
        .flatten()
        .filter(|handler| is_ours(handler))
        .filter_map(|handler| handler.get("command").and_then(Value::as_str))
        .collect()
}

/// The commands of our hooks for one event.
fn ours<'a>(root: &'a Value, agent: &Agent, event: &str) -> Vec<&'a str> {
    if agent.layout == Layout::Named {
        return root
            .get(HOOK_NAME)
            .and_then(|hook| hook.get(event))
            .map(our_commands)
            .unwrap_or_default();
    }
    root.get("hooks")
        .and_then(|hooks| hooks.get(event))
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(|group| group.get("hooks"))
        .flat_map(our_commands)
        .collect()
}

fn has_ours(root: &Value, agent: &Agent, event: &str) -> bool {
    !ours(root, agent, event).is_empty()
}

/// This executable as hooks spell it.
fn exe_in_command() -> Result<String, String> {
    let exe = std::env::current_exe().map_err(|error| error.to_string())?;
    Ok(exe.to_string_lossy().replace('\\', "/"))
}

/// Whether a hook of ours calls a copy of the program other than this one,
/// as happens after a portable folder is moved.
fn calls_another_copy(root: &Value, agent: &Agent, here: &str) -> bool {
    let here = here.to_lowercase();
    agent.events.iter().any(|(event, _)| {
        ours(root, agent, event)
            .iter()
            .any(|command| !command.to_lowercase().contains(&here))
    })
}

/// Remove every hook of ours, and whatever that leaves empty.
fn strip(root: &mut Value, agent: &Agent) {
    if agent.layout == Layout::Named {
        if let Some(root) = root.as_object_mut() {
            root.remove(HOOK_NAME);
        }
        return;
    }
    let Some(hooks) = root.get_mut("hooks").and_then(Value::as_object_mut) else {
        return;
    };
    for groups in hooks.values_mut().filter_map(Value::as_array_mut) {
        groups.retain_mut(|group| {
            let Some(handlers) = group.get_mut("hooks").and_then(Value::as_array_mut) else {
                return true;
            };
            let before = handlers.len();
            handlers.retain(|handler| !is_ours(handler));
            // A group somebody else emptied is theirs to keep.
            handlers.len() == before || !handlers.is_empty()
        });
    }
    hooks.retain(|_, groups| groups.as_array().is_none_or(|groups| !groups.is_empty()));
    if hooks.is_empty()
        && let Some(root) = root.as_object_mut()
    {
        root.remove("hooks");
    }
}

/// The command a hook runs: this executable, quiet, with one preset. Forward
/// slashes and no quotes where the path allows it, so `cmd`, PowerShell and a
/// POSIX shell all read it the same way.
fn command(preset: &str, extra: &str) -> Result<String, String> {
    let exe = exe_in_command()?;
    Ok(if exe.contains(' ') {
        format!("\"{exe}\" --hook {preset}{extra}")
    } else {
        format!("{exe} --hook {preset}{extra}")
    })
}

fn add(root: &mut Value, agent: &Agent) -> Result<(), String> {
    let root = root
        .as_object_mut()
        .ok_or("the settings file is not a JSON object")?;
    let handler = |preset: &str| -> Result<Value, String> {
        Ok(json!({
            "type": "command",
            "command": command(preset, agent.extra)?,
            "timeout": agent.timeout,
        }))
    };
    if agent.layout == Layout::Named {
        let mut hook = Map::new();
        for (event, preset) in agent.events {
            hook.insert((*event).into(), json!([handler(preset)?]));
        }
        root.insert(HOOK_NAME.into(), Value::Object(hook));
        return Ok(());
    }
    let hooks = root
        .entry("hooks")
        .or_insert_with(|| Value::Object(Map::new()))
        .as_object_mut()
        .ok_or("`hooks` is not an object")?;
    for (event, preset) in agent.events {
        hooks
            .entry(*event)
            .or_insert_with(|| json!([]))
            .as_array_mut()
            .ok_or_else(|| format!("`hooks.{event}` is not a list"))?
            .push(json!({ "hooks": [handler(preset)?] }));
    }
    Ok(())
}

fn read(path: &Path) -> Result<Value, String> {
    match std::fs::read(path) {
        Ok(bytes) => {
            let text = String::from_utf8_lossy(&bytes);
            let text = text.trim_start_matches('\u{feff}');
            if text.trim().is_empty() {
                return Ok(json!({}));
            }
            // A file this cannot parse (comments, a syntax error) is left
            // exactly as it is.
            serde_json::from_str(text)
                .map_err(|error| format!("{} was not changed: {error}", path.display()))
        }
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => Ok(json!({})),
        Err(error) => Err(format!("{}: {error}", path.display())),
    }
}

fn write(path: &Path, root: &Value, crlf: bool) -> Result<(), String> {
    let failed = |error: std::io::Error| format!("{}: {error}", path.display());
    if let Some(parent) = path.parent() {
        std::fs::create_dir_all(parent).map_err(failed)?;
    }
    if path.exists() {
        // The file as it was before this program first touched it.
        let backup = path.with_extension("json.open-mx-haptics.bak");
        if !backup.exists() {
            std::fs::copy(path, &backup).map_err(failed)?;
        }
    }
    let mut text = serde_json::to_string_pretty(root).map_err(|error| error.to_string())?;
    text.push('\n');
    if crlf {
        text = text.replace('\n', "\r\n");
    }
    let staged = path.with_extension("json.open-mx-haptics.tmp");
    std::fs::write(&staged, text).map_err(failed)?;
    std::fs::rename(&staged, path).map_err(failed)
}

fn report() -> Value {
    let here = exe_in_command().ok();
    AGENTS
        .iter()
        .map(|agent| {
            let path = config_path(agent);
            let installed = installed(agent);
            let state = path.as_deref().filter(|_| installed).map(read);
            let enabled = matches!(&state, Some(Ok(root))
                if agent.events.iter().all(|(event, _)| has_ours(root, agent, event)));
            json!({
                "id": agent.id,
                "name": agent.name,
                "installed": installed,
                "enabled": enabled,
                "elsewhere": matches!((&state, &here), (Some(Ok(root)), Some(here))
                    if enabled && calls_another_copy(root, agent, here)),
                "config": path.map(|path| path.to_string_lossy().into_owned()),
                "events": agent.events.iter()
                    .map(|(event, preset)| json!({ "event": event, "preset": preset }))
                    .collect::<Vec<_>>(),
                "problem": state.and_then(Result::err),
            })
        })
        .collect()
}

/// `agents` prints every agent's state as JSON; `agents enable|disable <id>`
/// changes one first.
pub fn run(mut args: impl Iterator<Item = String>) -> Result<(), String> {
    if let Some(action) = args.next() {
        let enable = match action.as_str() {
            "enable" => true,
            "disable" => false,
            other => return Err(format!("unknown action `{other}`: enable or disable")),
        };
        let id = args.next().ok_or("which agent?")?;
        let agent = AGENTS
            .iter()
            .find(|agent| agent.id == id)
            .ok_or_else(|| format!("unknown agent `{id}`"))?;
        let path = config_path(agent).ok_or("no home directory")?;
        if !installed(agent) {
            return Err(format!("{} does not seem to be installed", agent.name));
        }
        let mut root = read(&path)?;
        let before = root.clone();
        strip(&mut root, agent);
        if enable {
            add(&mut root, agent)?;
        }
        if root != before {
            // Keep the line endings the file had.
            let crlf = std::fs::read(&path)
                .is_ok_and(|bytes| bytes.windows(2).any(|pair| pair == b"\r\n"));
            write(&path, &root, crlf)?;
        }
    }
    println!("{}", report());
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn agent(id: &str) -> &'static Agent {
        AGENTS.iter().find(|agent| agent.id == id).unwrap()
    }

    #[test]
    fn enabling_twice_leaves_one_hook_per_event() {
        let claude = agent("claude");
        let mut root = json!({ "theme": "dark" });
        for _ in 0..2 {
            strip(&mut root, claude);
            add(&mut root, claude).unwrap();
        }
        assert_eq!(root["hooks"]["Stop"].as_array().unwrap().len(), 1);
        assert_eq!(root["hooks"]["Notification"].as_array().unwrap().len(), 1);
        assert!(has_ours(&root, claude, "Stop"));
    }

    #[test]
    fn disabling_keeps_what_was_there_and_drops_what_it_emptied() {
        let theirs = json!({ "type": "command", "command": "say done" });
        let mut root = json!({
            "model": "x",
            "hooks": { "Stop": [{ "hooks": [theirs] }], "PreToolUse": [{ "hooks": [] }] }
        });
        let before = root.clone();
        add(&mut root, agent("claude")).unwrap();
        strip(&mut root, agent("claude"));
        assert_eq!(root, before);

        let mut only_ours = json!({ "model": "x" });
        add(&mut only_ours, agent("codex")).unwrap();
        strip(&mut only_ours, agent("codex"));
        assert_eq!(only_ours, json!({ "model": "x" }));
    }

    #[test]
    fn an_older_hook_of_ours_is_replaced() {
        let claude = agent("claude");
        let mut root = json!({ "hooks": { "Stop": [{ "hooks": [{
            "type": "command",
            "command": "\"C:/tools/mx-haptic.exe\" done >/dev/null 2>&1 || true"
        }] }] } });
        strip(&mut root, claude);
        add(&mut root, claude).unwrap();
        let groups = root["hooks"]["Stop"].as_array().unwrap();
        assert_eq!(groups.len(), 1);
        let command = groups[0]["hooks"][0]["command"].as_str().unwrap();
        assert!(command.ends_with("--hook done"));
    }

    #[test]
    fn antigravity_gets_one_named_hook_with_a_json_reply() {
        let antigravity = agent("antigravity");
        let theirs = json!({ "PostToolUse": [{ "matcher": "run_command", "hooks": [] }] });
        let mut root = json!({ "my-linter-hook": theirs });
        let before = root.clone();
        for _ in 0..2 {
            strip(&mut root, antigravity);
            add(&mut root, antigravity).unwrap();
        }
        let handlers = root[HOOK_NAME]["Stop"].as_array().unwrap();
        assert_eq!(handlers.len(), 1);
        let command = handlers[0]["command"].as_str().unwrap();
        assert!(command.ends_with("--hook done --json-reply"));
        assert!(has_ours(&root, antigravity, "Stop"));
        strip(&mut root, antigravity);
        assert_eq!(root, before);
    }

    #[test]
    fn a_hook_that_calls_another_copy_is_noticed() {
        let claude = agent("claude");
        let mut root = json!({});
        add(&mut root, claude).unwrap();
        let here = exe_in_command().unwrap();
        assert!(!calls_another_copy(&root, claude, &here));
        assert!(!calls_another_copy(&root, claude, &here.to_uppercase()));
        assert!(calls_another_copy(&root, claude, "D:/moved/mx-haptic.exe"));
    }

    #[test]
    fn key_order_survives() {
        let mut root: Value = serde_json::from_str(r#"{"zeta":1,"alpha":2}"#).unwrap();
        add(&mut root, agent("claude")).unwrap();
        let keys: Vec<&String> = root.as_object().unwrap().keys().collect();
        assert_eq!(keys, ["zeta", "alpha", "hooks"]);
    }
}
