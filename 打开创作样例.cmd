@echo off
chcp 65001 >nul
start "" "D:\GODOT\Godot_v4.7.2-stable_win64.exe" --path "%~dp0." --rendering-method gl_compatibility --audio-driver WASAPI -- --isolated-session --creation-example
