Haptic notifications on an MX Master 4 from Claude Code, Codex CLI and Antigravity CLI, and from the Windows notifications of apps you pick.

## Install

1. Download `open-mx-haptics-…-windows-x64.zip` below and unzip it.
2. Double-click `Install.cmd`.
3. In the window that opens, switch on the agents and apps you use.

No administrator rights and no Rust are needed. To remove it again, double-click `Uninstall.cmd`.

## Or run it without installing

Unzip it where you want to keep it and double-click `Run-Portable.cmd`. Nothing is copied anywhere: the program and its settings stay in that folder. If you move the folder later, open the window and switch your agents off and on once.

## Before you run it

- The program is not code-signed, so Windows may ask whether you trust the file. The zip is built by this repository's release workflow from the tagged source; its SHA-256 is in the `.sha256` file next to it. Check it with `Get-FileHash <zip> -Algorithm SHA256`.
- Windows 10 or 11, and a Logitech mouse with the haptic feature. Tested on an MX Master 4 over a Logi Bolt receiver.
- Codex runs new hooks only after you trust them: type `/hooks` in Codex once.

## New in 0.3

- **Loop a waveform.** Under the bars there is a play button and a repeat switch. With repeat on, the waveform plays again and again at the speed you set, until you press pause or close the window. From the command line: `mx-haptic --loop wave --every 300 --for 120`.
- **Light, dark or system theme**, from the Theme picker beside Refresh.
- **A window that fits smaller screens.** It comes in four heights and opens at the tallest one your screen has room for; the two arrows at the bottom step it down and up.
- **Opens faster**, and the small "i" marks explain what a section does.
- Installing over 0.2 keeps your settings.
