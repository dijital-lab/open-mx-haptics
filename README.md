# Open MX Haptics

[![CI](https://github.com/dijital-lab/open-mx-haptics/actions/workflows/ci.yml/badge.svg)](https://github.com/dijital-lab/open-mx-haptics/actions/workflows/ci.yml)

Feel your coding agent through the mouse. When Claude Code, Codex CLI or
Antigravity CLI finishes a turn, or stops to wait for you, an MX Master 4
gives a short haptic pulse, so you can look away while it works. Apps that
have no hooks, such as desktop chat apps, can pulse through their Windows
notifications instead, each with a pattern of its own.

![The Open MX Haptics window](docs/screenshot.png)

It is three small pieces:

- `mx-haptic`, a command-line program that finds the mouse and plays a
  waveform on it. Agents call it from their hooks.
- A settings window for the parts you set once: how strong the motor is, which
  waveform each notification plays, and which agents and apps send them.
- `mx-haptic-watch`, an optional background program that turns Windows
  notifications from the apps you pick into pulses. It only runs while at
  least one app is switched on.

Logi Options+ does not have to be installed or running: the program talks to
the mouse itself. It works next to
[OpenLogi](https://github.com/AprilNEA/OpenLogi), whose HID++ library it is
built on.

## What you need

- Windows 10 or 11
- A Logitech mouse with the HID++ haptic feature (`0x19b0`). Tested on an MX
  Master 4 over a Logi Bolt receiver.

## Install

1. Download the zip from the
   [latest release](https://github.com/dijital-lab/open-mx-haptics/releases/latest)
   and unzip it.
2. Double-click `Install.cmd`.
3. In the window that opens, switch on the agents and apps you use.

This copies the program to `%LOCALAPPDATA%\Programs\OpenMXHaptics` and adds
"Open MX Haptics" to the Start menu. Nothing needs administrator rights, and
nothing is installed outside that folder, the Start menu shortcut and, if you
use it, the sign-in entry of the notification watcher.

To remove it, hooks included, double-click `Uninstall.cmd`.

### Run it without installing

The unzipped folder is complete on its own. Double-click `Run-Portable.cmd`
and the window opens from where it lies: nothing is copied, and the program
keeps its settings in files next to itself. Keep the folder somewhere
permanent, because the hooks you switch on call the program in that folder.
If you do move it, open the window: an agent whose hooks still call the old
place says so, and switching it off and on points them at the new one.

A portable copy still writes outside its folder in two cases, both of which
you switch on yourself: the hooks in an agent's settings file, and the
sign-in entry of the notification watcher. To leave no trace, switch every
agent and app off in the window, then delete the folder.

The program is not code-signed, so Windows may ask whether you trust the
file. Release zips are built by this repository's
[release workflow](.github/workflows/release.yml) from the tagged source, and
each release lists its SHA-256, a signed record of where it was built and the
result of a Microsoft Defender scan. The program opens no network connection
and needs no administrator rights; [SECURITY.md](SECURITY.md) lists what it
touches and how to check a download.

The window is a PowerShell script. Its shortcut starts it with
`-ExecutionPolicy Bypass` for that one process, so it runs on a machine that
blocks unsigned scripts. The policy of the machine itself is not changed.

### Build it yourself

With [Rust](https://rustup.rs) 1.99 or newer:

```powershell
git clone https://github.com/dijital-lab/open-mx-haptics
cd open-mx-haptics
cargo build --release
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

To remove that install:
`powershell -ExecutionPolicy Bypass -File .\install.ps1 -Uninstall`

## The window

- **Haptic feedback** turns the motor in the mouse on or off. This is the
  mouse's own setting, so off also silences OpenLogi's Actions Ring.
- **Intensity** sets how strong every pulse is. The bars show the last pattern
  at that strength.
- **Feel a waveform** plays each of the waveforms the mouse offers.
- **Play and Repeat**, under the bars, send the pattern shown there to the
  mouse. With Repeat on it plays again and again at the **Loop speed** you
  set, until you press pause or close the window; pick another waveform and
  the loop moves to it. A loop left alone ends after 30 minutes. It keeps the
  motor busy, so expect the battery to run down faster.
- **Theme**, beside Refresh, follows Windows or stays light or dark.
- **Notify me** picks what a finished turn and a waiting agent feel like.
- **Send from** adds the notification hooks to an agent, or takes them out
  again.
- **Listen to apps** makes the mouse pulse when a chosen app shows a Windows
  notification, with a pattern of its own for each app.

The shapes drawn for the waveforms are illustrations, made from the names and
from how each one feels. They are not measurements of the motor.

## Agents

| Agent | Settings file | Turn finished | Waiting for you |
|---|---|---|---|
| Claude Code | `~/.claude/settings.json` | `Stop` | `Notification` |
| Codex CLI | `~/.codex/hooks.json` | `Stop` | `PermissionRequest` |
| Antigravity CLI | `~/.gemini/config/hooks.json` | `Stop` | no such event |

Switching an agent on adds its command hooks to its settings file. The file is
backed up once, as `<name>.open-mx-haptics.bak`, before the first change, and
its other content and key order are kept. Switching it off removes only the
hooks this program added. A settings file that cannot be parsed as JSON is
left untouched.

Codex runs a new or changed hook only after you have trusted it: open Codex,
type `/hooks` and trust the two entries. Changing a pattern in the window does
not change the hook, so this is needed once.

Antigravity CLI has no hook for "waiting for you", so it only reports a
finished turn. Gemini CLI, which it replaced for personal accounts in June
2026, is not supported.

## Apps without hooks

Desktop chat apps offer no hook to call. For those, **Listen to apps** watches
the Windows notification centre instead: when an app you switched on shows a
notification, the mouse plays the pattern picked for that app, so you can tell
a chat reply from a message without looking.

- The list offers the apps that have a notification waiting right now. If the
  app you want is missing, let it notify you once and press Refresh.
- Only the identity of the sending app is read. The title and text of a
  notification are never read, stored or logged.
- While at least one app is switched on, a small program without a window
  (`mx-haptic-watch.exe`) runs in the background and starts at sign-in. It
  registers itself for that under your own account, in the `Run` key of the
  registry, where Task Manager lists it under Startup apps. Switch every app
  off and both the program and the entry go away.
- It checks once a second, so a pulse can trail the notification by a moment.
- An app that only notifies while its window is in the background will only
  pulse then. That is the app's choice and cannot be changed from here.
- Windows gives a desktop program this access without asking. The list of
  chosen apps is in `mx-haptic.notify.json` next to the program.

## Command line

```text
mx-haptic done                  play a preset: done, attention, notify, error, tick
mx-haptic knock,knock --gap 250 play waveforms in a row
mx-haptic --list                presets and waveform names
mx-haptic --version             the version of the program
mx-haptic --status              the mouse's haptic settings, as JSON
mx-haptic --intensity 80        set the strength, 0 to 100
mx-haptic --on | --off          turn the motor on or off
mx-haptic --hook done           for hooks: prints nothing, always exits 0
mx-haptic --loop wave --every 300 --for 120
                                play again every 300 ms, for 120 seconds
                                (default 400 ms and 60 s, at most an hour;
                                --until-eof also ends it when its input closes)
mx-haptic agents                which agents carry the hooks, as JSON
mx-haptic agents enable codex   add them to one (or: disable)
                                agents: claude, codex, antigravity
```

Nothing about the mouse is configured. The program remembers the route that
worked last and resolves the feature on every run, so pairing the mouse again,
moving it to another receiver or to Bluetooth needs no change. A mouse that is
asleep or switched off costs a hook about a second.

## How it works

The mouse exposes haptics as HID++ feature `0x19b0`: function 0 reports which
waveforms it can play, functions 1 and 2 read and write the on/off flag and
the intensity, and function 4 plays a waveform. The waveform names are the
ones Logi Options+ uses, as documented by the OpenLogi contributors.

An MX Master 4 that has been idle for a few seconds may not answer the first
request, so the program asks twice.

## Limits

- Windows only for now. The command-line program is plain Rust on OpenLogi's
  cross-platform HID layer and may build elsewhere; the window is WPF.
- One haptic device at a time: the first one found.

## Credits

Built on the HID++ implementation of
[OpenLogi](https://github.com/AprilNEA/OpenLogi) (MIT OR Apache-2.0). The
window follows OpenLogi's dark theme. The icon is an original drawing, made by
`assets/make-icon.ps1`.

Made by [dijital lab](https://dijitallab.com).

This project is not affiliated with or endorsed by Logitech. Logitech, Logi,
MX Master and Logi Options+ are trademarks of their owner.

## License

Licensed under either of [Apache License 2.0](LICENSE-APACHE) or
[MIT license](LICENSE-MIT), at your option.
