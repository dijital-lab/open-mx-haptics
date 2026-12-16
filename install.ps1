# Installs Open MX Haptics for the current user, or removes it with -Uninstall.
# Build first: cargo build --release
param([switch]$Uninstall)

$ErrorActionPreference = 'Stop'
$target = Join-Path $env:LOCALAPPDATA 'Programs\OpenMXHaptics'
$shortcut = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Open MX Haptics.lnk'
$installed = Join-Path $target 'mx-haptic.exe'
$watchShortcut = Join-Path ([Environment]::GetFolderPath('Startup')) 'Open MX Haptics notifications.lnk'

if ($Uninstall) {
  if (Test-Path $installed) {
    # Take the hooks out of every agent before the program they call is gone.
    foreach ($agent in 'claude', 'codex', 'antigravity') { & $installed agents disable $agent *> $null }
  }
  Remove-Item $shortcut, $watchShortcut -ErrorAction SilentlyContinue
  # The notification watcher ends by itself once its list is gone.
  Remove-Item (Join-Path $target 'mx-haptic.notify.json') -ErrorAction SilentlyContinue
  Start-Sleep -Milliseconds 1500
  Remove-Item $target -Recurse -ErrorAction SilentlyContinue
  'Open MX Haptics was removed.'
  return
}

$built = Join-Path $PSScriptRoot 'target\release\mx-haptic.exe'
if (-not (Test-Path $built)) { throw 'Build first: cargo build --release' }

New-Item -ItemType Directory -Force $target | Out-Null
Copy-Item $built $installed -Force
Copy-Item (Join-Path $PSScriptRoot 'ui\open-mx-haptics.ps1'), (Join-Path $PSScriptRoot 'ui\notify-watch.ps1'),
  (Join-Path $PSScriptRoot 'assets\open-mx-haptics.ico') $target -Force

$link = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcut)
$link.TargetPath = 'powershell.exe'
$link.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$target\open-mx-haptics.ps1`""
$link.WindowStyle = 7
$link.IconLocation = "$target\open-mx-haptics.ico"
$link.Description = 'Open MX Haptics'
$link.Save()

"Installed to $target"
'Open "Open MX Haptics" from the Start menu and switch on the agents you use.'
