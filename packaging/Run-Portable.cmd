@echo off
rem Opens Open MX Haptics from this folder, without installing it.
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0open-mx-haptics.ps1"
