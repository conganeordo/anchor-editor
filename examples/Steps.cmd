@echo off
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\scripts\launch.ps1" -Sample Steps
if errorlevel 1 pause
