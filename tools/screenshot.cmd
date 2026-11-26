@echo off
rem Captures a preset state to a PNG (scenes\dev\capture.gd PRESETS). The window opens off every
rem screen (the PNG is read from the viewport), so it never covers the desktop.
rem Usage: tools\screenshot.cmd <preset> <out.png> [WxH] [--wait=<s>]
rem Extra --key=value arguments go through %* (raw), because cmd splits %1..%9 at '='.
call "%~dp0_find_godot.cmd"
if errorlevel 1 exit /b 1
cd /d "%~dp0.."
set "RES=%~3"
if "%RES%"=="" set "RES=960x540"
"%GODOT_EXE%" --path . --resolution %RES% --position -20000,-20000 res://scenes/dev/capture.tscn -- --preset=%~1 --out=%~2 %*
