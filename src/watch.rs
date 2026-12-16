//! mx-haptic-watch: plays an app's pattern when that app shows a Windows
//! notification. For apps that have no hooks of their own.
//!
//! Only the identity of the sending app is looked at. The title and text of a
//! notification are never read, kept or written anywhere.
//!
//! It runs without a window while at least one app is switched on in the
//! settings window, and ends by itself once the list is empty, the list file
//! is gone, or an installer asks it to stop so that it can be replaced.
//!
//!   mx-haptic-watch            watch until there is nothing to watch for
//!   mx-haptic-watch enable     start at sign-in from now on, and start now
//!   mx-haptic-watch disable    no longer start at sign-in
//!   mx-haptic-watch stop       end the watcher that is running
#![cfg_attr(windows, windows_subsystem = "windows")]

#[cfg(not(windows))]
fn main() {}

#[cfg(windows)]
fn main() {
    let _ = match std::env::args().nth(1).as_deref() {
        None => watch::run(),
        Some("enable") => watch::enable(),
        Some("disable") => watch::disable(),
        Some("stop") => watch::stop(),
        Some(_) => Ok(()),
    };
}

#[cfg(windows)]
mod watch {
    use std::collections::{HashMap, HashSet};
    use std::os::windows::process::CommandExt;
    use std::path::Path;
    use std::process::Command;
    use std::time::Duration;

    use windows::UI::Notifications::Management::{
        UserNotificationListener, UserNotificationListenerAccessStatus,
    };
    use windows::UI::Notifications::NotificationKinds;
    use windows::Win32::Foundation::{
        CloseHandle, ERROR_ALREADY_EXISTS, ERROR_SUCCESS, GetLastError, WAIT_OBJECT_0,
    };
    use windows::Win32::System::Registry::{
        HKEY_CURRENT_USER, REG_SZ, RRF_RT_REG_SZ, RegDeleteKeyValueW, RegGetValueW, RegSetKeyValueW,
    };
    use windows::Win32::System::Threading::{
        CreateEventW, CreateMutexW, EVENT_MODIFY_STATE, OpenEventW, OpenMutexW,
        SYNCHRONIZATION_SYNCHRONIZE, SetEvent, WaitForSingleObject,
    };
    use windows::core::{PCWSTR, w};

    const ONLY_ONE: PCWSTR = w!("OpenMXHapticsNotifyWatch");
    const STOP: PCWSTR = w!("OpenMXHapticsNotifyWatchStop");
    /// Where Windows keeps the programs it starts for this user at sign-in.
    const RUN_KEY: PCWSTR = w!("Software\\Microsoft\\Windows\\CurrentVersion\\Run");
    const RUN_NAME: PCWSTR = w!("Open MX Haptics notifications");

    /// Keeps the helper from flashing a console window each time it plays.
    const CREATE_NO_WINDOW: u32 = 0x0800_0000;

    /// The apps to listen to, as app id to pattern. `None` while the file
    /// cannot be read, which happens if it is caught half written.
    fn read_apps(path: &Path) -> Option<HashMap<String, String>> {
        let text = std::fs::read_to_string(path).ok()?;
        let root: serde_json::Value =
            serde_json::from_str(text.trim_start_matches('\u{feff}')).ok()?;
        let mut apps = HashMap::new();
        for app in root.get("apps")?.as_array()? {
            let Some(id) = app.get("id").and_then(|id| id.as_str()) else {
                continue;
            };
            if app.get("on").and_then(|on| on.as_bool()) == Some(false) {
                continue;
            }
            let pattern = app.get("pattern").and_then(|pattern| pattern.as_str());
            apps.insert(id.to_owned(), pattern_or_default(pattern).to_owned());
        }
        Some(apps)
    }

    /// The pattern is handed to the helper as an argument, so anything but a
    /// short list of waveform names falls back to the built-in one.
    fn pattern_or_default(pattern: Option<&str>) -> &str {
        match pattern {
            Some(pattern)
                if !pattern.is_empty()
                    && pattern.len() <= 160
                    && pattern
                        .split(',')
                        .all(|name| !name.is_empty() && name.bytes().all(is_name_byte)) =>
            {
                pattern
            }
            _ => "notify",
        }
    }

    fn is_name_byte(byte: u8) -> bool {
        byte.is_ascii_lowercase() || byte.is_ascii_digit() || byte == b'_'
    }

    /// This program as the sign-in entry spells it, NUL-terminated UTF-16.
    fn sign_in_command() -> Option<Vec<u16>> {
        let exe = std::env::current_exe().ok()?;
        Some(
            format!("\"{}\"", exe.display())
                .encode_utf16()
                .chain([0])
                .collect(),
        )
    }

    /// What the sign-in entry holds now, NUL included, if there is one.
    fn sign_in_entry() -> Option<Vec<u16>> {
        let mut buffer = vec![0u16; 2048];
        let mut bytes = (buffer.len() * 2) as u32;
        let status = unsafe {
            RegGetValueW(
                HKEY_CURRENT_USER,
                RUN_KEY,
                RUN_NAME,
                RRF_RT_REG_SZ,
                None,
                Some(buffer.as_mut_ptr().cast()),
                Some(&mut bytes),
            )
        };
        (status == ERROR_SUCCESS).then(|| {
            buffer.truncate(bytes as usize / 2);
            buffer
        })
    }

    fn running() -> bool {
        match unsafe { OpenMutexW(SYNCHRONIZATION_SYNCHRONIZE, false, ONLY_ONE) } {
            Ok(handle) => {
                let _ = unsafe { CloseHandle(handle) };
                true
            }
            Err(_) => false,
        }
    }

    /// Start at sign-in from now on, and start now unless one is running.
    pub fn enable() -> windows::core::Result<()> {
        if let Some(command) = sign_in_command() {
            unsafe {
                RegSetKeyValueW(
                    HKEY_CURRENT_USER,
                    RUN_KEY,
                    RUN_NAME,
                    REG_SZ.0,
                    Some(command.as_ptr().cast()),
                    (command.len() * 2) as u32,
                )
                .ok()?;
            }
        }
        if !running()
            && let Ok(exe) = std::env::current_exe()
        {
            let _ = Command::new(exe).spawn();
        }
        Ok(())
    }

    /// No longer start at sign-in. An entry that names another copy of the
    /// program is that copy's to keep.
    pub fn disable() -> windows::core::Result<()> {
        if sign_in_entry().is_some() && sign_in_entry() == sign_in_command() {
            unsafe { RegDeleteKeyValueW(HKEY_CURRENT_USER, RUN_KEY, RUN_NAME).ok()? };
        }
        Ok(())
    }

    /// End the watcher that is running, so that its file can be replaced.
    pub fn stop() -> windows::core::Result<()> {
        if let Ok(event) = unsafe { OpenEventW(EVENT_MODIFY_STATE, false, STOP) } {
            unsafe {
                SetEvent(event)?;
                let _ = CloseHandle(event);
            }
        }
        Ok(())
    }

    pub fn run() -> windows::core::Result<()> {
        let Ok(exe) = std::env::current_exe() else {
            return Ok(());
        };
        let Some(folder) = exe.parent() else {
            return Ok(());
        };
        let helper = folder.join("mx-haptic.exe");
        let list = folder.join("mx-haptic.notify.json");

        // One watcher at a time. The settings window looks for this name to
        // see whether one is running; an installer sets the event to end it.
        let stop = unsafe {
            let _only = CreateMutexW(None, true, ONLY_ONE)?;
            if GetLastError() == ERROR_ALREADY_EXISTS {
                return Ok(());
            }
            CreateEventW(None, true, false, STOP)?
        };

        let listener = UserNotificationListener::Current()?;
        if listener.GetAccessStatus()? != UserNotificationListenerAccessStatus::Allowed {
            return Ok(());
        }

        let mut apps: Option<HashMap<String, String>> = None;
        let mut stamp = None;
        // Whatever was already waiting when the watch began is not news.
        let mut seen: Option<HashSet<u32>> = None;
        while let Ok(meta) = std::fs::metadata(&list) {
            let modified = meta.modified().ok();
            if (apps.is_none() || modified != stamp)
                && let Some(read) = read_apps(&list)
            {
                apps = Some(read);
                stamp = modified;
            }
            if apps.as_ref().is_some_and(HashMap::is_empty) {
                break;
            }

            let toasts = listener
                .GetNotificationsAsync(NotificationKinds::Toast)
                .and_then(|pending| pending.get());
            if let Ok(toasts) = toasts {
                let mut current = HashSet::new();
                let mut play: Vec<String> = Vec::new();
                for toast in toasts {
                    let Ok(id) = toast.Id() else { continue };
                    current.insert(id);
                    if seen.as_ref().is_none_or(|seen| seen.contains(&id)) {
                        continue;
                    }
                    let app = toast
                        .AppInfo()
                        .and_then(|info| info.AppUserModelId())
                        .map(|id| id.to_string())
                        .unwrap_or_default();
                    if let Some(pattern) = apps.as_ref().and_then(|apps| apps.get(&app))
                        && !play.contains(pattern)
                    {
                        play.push(pattern.clone());
                    }
                }
                seen = Some(current);
                for pattern in play {
                    let _ = Command::new(&helper)
                        .args(["--hook", &pattern])
                        .creation_flags(CREATE_NO_WINDOW)
                        .status();
                    std::thread::sleep(Duration::from_millis(250));
                }
            }

            if unsafe { WaitForSingleObject(stop, 1000) } == WAIT_OBJECT_0 {
                break;
            }
        }
        Ok(())
    }

    #[cfg(test)]
    mod tests {
        use super::pattern_or_default;

        #[test]
        fn only_waveform_names_reach_the_helper() {
            assert_eq!(pattern_or_default(Some("knock,knock")), "knock,knock");
            assert_eq!(pattern_or_default(Some("happy_alert")), "happy_alert");
            assert_eq!(pattern_or_default(Some("--off")), "notify");
            assert_eq!(pattern_or_default(Some("knock, knock")), "notify");
            assert_eq!(pattern_or_default(Some("knock,")), "notify");
            assert_eq!(pattern_or_default(Some("")), "notify");
            assert_eq!(pattern_or_default(None), "notify");
        }
    }
}
