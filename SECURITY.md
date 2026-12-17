# Security

## What the program does on your computer

- **No network.** Neither of the two programs nor the scripts open a network
  connection. There is no telemetry, no update check and no account.
- **No administrator rights.** Everything runs as you.
- **The mouse.** `mx-haptic.exe` talks to Logitech HID++ devices to find the
  haptic feature, read and set its strength, and play a waveform.
- **Files it writes**, all of them only when you ask in the window:
  - its own settings, next to the program: `mx-haptic.route.json`,
    `mx-haptic.presets.json`, `mx-haptic.notify.json`,
    `mx-haptic.window.json`
  - the hook entries in an agent's settings file, with a one-time backup
    beside it: `~/.claude/settings.json`, `~/.codex/hooks.json`,
    `~/.gemini/config/hooks.json`
  - a Start menu shortcut when you install
  - one value under `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`,
    named "Open MX Haptics notifications", while the notification watcher is
    in use, so that it starts when you sign in
- **Notifications.** The watcher asks Windows which app sent each
  notification. It never reads a notification's title or text, and it keeps
  nothing.

The scripts are plain text: `open-mx-haptics.ps1` and `install.ps1` can be
read before they are run. The two programs, `mx-haptic.exe` and
`mx-haptic-watch.exe`, are built from `src/` by the release workflow.

## Checking a download

Release zips are built by the [release workflow](.github/workflows/release.yml)
on a GitHub-hosted machine, from the tagged source. Each release lists the
commit it was built from, the SHA-256 of the zip and the result of a Microsoft
Defender scan on the build machine.

```powershell
# The zip is the file the release lists:
Get-FileHash .\open-mx-haptics-<version>-windows-x64.zip -Algorithm SHA256

# The zip was produced by this repository's workflow (needs the GitHub CLI):
gh attestation verify .\open-mx-haptics-<version>-windows-x64.zip --repo dijital-lab/open-mx-haptics
```

The program is not code-signed, so Windows cannot show a publisher name and
may ask whether you trust the file.

## Reporting a problem

Please report a security problem privately, through
[Report a vulnerability](https://github.com/dijital-lab/open-mx-haptics/security/advisories/new),
rather than in a public issue.
