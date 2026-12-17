@echo off
setlocal
cd /d "%~dp0.."
set "engine=%CD%\runtime\Godot.exe"
if not exist "%engine%" set "engine=%GODOT%"
if not defined engine set "engine=D:\godotengine\4\8\godot_v4.8-stable_win64\Godot_v4.8-stable_win64.exe"
if not exist "%engine%" set "engine=godot.exe"
set "Steps=%CD%\samples\Steps.anchor.json"
if not exist "%Steps%" set "Steps=%CD%\.local\workflow\Steps.anchor.json"
if not exist "%Steps%" (
 echo Generate the sample with scripts/verify.ps1 or use the portable distribution.
 pause
 exit /b 1
)
start "" "%engine%" --path "%CD%" -- --template "%Steps%"
if errorlevel 1 pause
