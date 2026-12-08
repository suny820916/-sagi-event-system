@echo off
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0FALLBACK_TEST.ps1" -Mode companion
pause
