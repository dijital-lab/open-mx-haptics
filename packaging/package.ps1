# Puts a built Open MX Haptics into one zip that installs, or runs in place, without Rust:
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

$files = 'target\release\mx-haptic.exe', 'target\release\mx-haptic-watch.exe', 'ui\open-mx-haptics.ps1',
  'assets\open-mx-haptics.ico', 'install.ps1', 'packaging\Install.cmd', 'packaging\Uninstall.cmd',
  'packaging\Run-Portable.cmd',
  'README.md', 'SECURITY.md', 'LICENSE-MIT', 'LICENSE-APACHE'
foreach ($file in $files) { Copy-Item (Join-Path $root $file) $stage }

# The notices of the crates compiled into the program travel with it.
Push-Location $root
try {
  python (Join-Path $PSScriptRoot 'third_party_licenses.py') (Join-Path $stage 'THIRD-PARTY-LICENSES.txt')
  if ($LASTEXITCODE -ne 0) { throw 'Could not collect the third-party licence notices.' }
} finally { Pop-Location }

$zip = Join-Path $root "dist\$name.zip"
# Written entry by entry with forward slashes: Compress-Archive in Windows
# PowerShell 5.1 stores backslashes, which other unzip tools take as part of
# the file name.
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::Open($zip, 'Create')
foreach ($file in Get-ChildItem $stage -File | Sort-Object Name) {
  [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $file.FullName, "$name/$($file.Name)", 'Optimal')
}
$archive.Dispose()
$hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
"$hash  $name.zip" | Set-Content "$zip.sha256" -Encoding ASCII
"Packaged $zip"
"SHA256   $hash"
