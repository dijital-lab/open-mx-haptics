# Puts a built Open MX Haptics into one zip that installs without Rust:
#   dist\open-mx-haptics-<version>-windows-x64.zip
# Run from the repository root after: cargo build --release --locked
# Release zips are made by .github/workflows/release.yml, not on a developer's
# machine: a local build carries that machine's folder names inside the program.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$version = (Select-String -Path (Join-Path $root 'Cargo.toml') -Pattern '^version = "(.+)"').Matches[0].Groups[1].Value
$name = "open-mx-haptics-$version-windows-x64"
$stage = Join-Path $root "dist\$name"
Remove-Item (Join-Path $root 'dist') -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $stage | Out-Null

$files = 'target\release\mx-haptic.exe', 'ui\open-mx-haptics.ps1', 'ui\notify-watch.ps1',
  'assets\open-mx-haptics.ico', 'install.ps1', 'packaging\Install.cmd', 'packaging\Uninstall.cmd',
  'README.md', 'LICENSE-MIT', 'LICENSE-APACHE'
foreach ($file in $files) { Copy-Item (Join-Path $root $file) $stage }

$zip = Join-Path $root "dist\$name.zip"
Compress-Archive -Path $stage -DestinationPath $zip
$hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
"$hash  $name.zip" | Set-Content "$zip.sha256" -Encoding ASCII
"Packaged $zip"
"SHA256   $hash"
