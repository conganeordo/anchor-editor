@echo off
setlocal
set "input=%~f1"
cd /d "%~dp0"
set "engine=%CD%\runtime\Godot.exe"
if not exist "%engine%" set "engine=%GODOT%"
if not defined engine set "engine=D:\godotengine\4\8\godot_v4.8-stable_win64\Godot_v4.8-stable_win64.exe"
if not exist "%engine%" set "engine=godot.exe"
if defined input (
 start "" "%engine%" --path "%CD%" -- --open "%input%"
) else (
 start "" "%engine%" --path "%CD%"
)
if errorlevel 1 pause
