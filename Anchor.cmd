@echo off
setlocal
cd /d "%~dp0"
set "engine=D:\godotengine\4\8\godot_v4.8-stable_win64\Godot_v4.8-stable_win64.exe"
if exist "%engine%" (
 start "" "%engine%" --path "%CD%"
) else (
 godot --path "%CD%" || pause
)
