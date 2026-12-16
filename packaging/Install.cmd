@echo off
rem Installs Open MX Haptics for the current user and opens its window.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" -Open
if errorlevel 1 pause
