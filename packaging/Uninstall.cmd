@echo off
rem Removes Open MX Haptics, the hooks it added and its shortcuts.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" -Uninstall
pause
