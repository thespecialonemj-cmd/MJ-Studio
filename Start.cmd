@echo off
cd /d "%~dp0"
if not exist "%~dp0GameManager.exe" powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Build.ps1"
if exist "%~dp0GameManager.exe" start "" "%~dp0GameManager.exe"
if errorlevel 1 pause
