# Installs Open MX Haptics for the current user, or removes it with -Uninstall.
# Works from an unpacked release (the files lie next to this script) and from
# a source checkout after: cargo build --release
# -Open shows the window once the install is done.
param([switch]$Uninstall, [switch]$Open)

$ErrorActionPreference = 'Stop'
$target = Join-Path $env:LOCALAPPDATA 'Programs\OpenMXHaptics'
$shortcut = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Open MX Haptics.lnk'
$installed = Join-Path $target 'mx-haptic.exe'
$watcher = Join-Path $target 'mx-haptic-watch.exe'
# Versions before 0.2.0 ran the notification watcher as a script from this shortcut.
$oldShortcut = Join-Path ([Environment]::GetFolderPath('Startup')) 'Open MX Haptics notifications.lnk'

# A running watcher holds its own file; ask it to end before the file is
# replaced or removed.
function Stop-Watcher {
  if (Test-Path $watcher) { & $watcher stop; Start-Sleep -Milliseconds 1500 }
}

if ($Uninstall) {
  # Take the hooks out of every agent before the program they call is gone.
  # With nothing installed, the copy beside this script does it: that covers a
  # folder that was only ever run in place.
  $helper = $installed, (Join-Path $PSScriptRoot 'mx-haptic.exe') | Where-Object { Test-Path $_ } | Select-Object -First 1
  if ($helper) {
    foreach ($agent in 'claude', 'codex', 'antigravity') { & $helper agents disable $agent *> $null }
  }
  if (Test-Path $watcher) { & $watcher disable }
  Stop-Watcher
  Remove-Item $shortcut, $oldShortcut -ErrorAction SilentlyContinue
  Remove-Item $target -Recurse -ErrorAction SilentlyContinue
  'Open MX Haptics was removed.'
  return
}

# Each file is taken from beside this script (a release) or from where the
# source tree keeps it.
function Find-Source([string]$name, [string]$folder) {
  foreach ($path in (Join-Path $PSScriptRoot $name), (Join-Path $PSScriptRoot "$folder\$name")) {
    if (Test-Path $path) { return $path }
  }
  if ($name -eq 'mx-haptic.exe') { throw 'mx-haptic.exe was not found. In a source checkout, build first: cargo build --release' }
  throw "$name was not found next to install.ps1."
}
$sources = (Find-Source 'mx-haptic.exe' 'target\release'), (Find-Source 'mx-haptic-watch.exe' 'target\release'),
  (Find-Source 'open-mx-haptics.ps1' 'ui'), (Find-Source 'open-mx-haptics.ico' 'assets')

New-Item -ItemType Directory -Force $target | Out-Null
Stop-Watcher
# The script watcher of earlier versions ends once its file is gone.
Remove-Item (Join-Path $target 'notify-watch.ps1'), $oldShortcut -ErrorAction SilentlyContinue
# A window that was closed a moment ago, or one still open, can hold a file or
# bring the watcher back; give it a few tries before giving up.
for ($try = 1; ; $try++) {
  try { Copy-Item $sources $target -Force; break }
  catch {
    if ($try -ge 4) {
      throw "Could not copy the files. Close the Open MX Haptics window and try again. ($($_.Exception.Message))"
    }
    Stop-Watcher
  }
}
# A downloaded release carries the "came from the internet" mark; installing
# it is the decision to trust it, so the installed copies drop the mark.
Get-ChildItem $target -File | Unblock-File

$link = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcut)
$link.TargetPath = 'powershell.exe'
$link.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$target\open-mx-haptics.ps1`""
$link.WindowStyle = 7
$link.IconLocation = "$target\open-mx-haptics.ico"
$link.Description = 'Open MX Haptics'
$link.Save()

"Installed to $target"
'Open "Open MX Haptics" from the Start menu and switch on the agents you use.'
if ($Open) { Start-Process powershell.exe -ArgumentList $link.Arguments -WindowStyle Hidden }
