@echo off
rem Windows desktop release export for playtest sharing: one .exe with the pack embedded.
rem Needs the Godot 4.6.3 export templates (windows_release_x86_64.exe in
rem %APPDATA%\Godot\export_templates\4.6.3.stable). The .exe is unsigned: Windows SmartScreen
rem asks the player to confirm (More info > Run anyway).
rem Output: build\windows\Necrodicer.exe and build\necrodicer_windows.zip
setlocal
call "%~dp0_find_godot.cmd"
if errorlevel 1 exit /b 1
cd /d "%~dp0.."
if not exist "%APPDATA%\Godot\export_templates\4.6.3.stable\windows_release_x86_64.exe" (
  echo Missing Windows export templates for 4.6.3: install them first. 1>&2
  exit /b 1
)
if exist build\windows rmdir /s /q build\windows
mkdir build\windows
"%GODOT_EXE%" --headless --path . --export-release "Windows" build/windows/Necrodicer.exe
if errorlevel 1 exit /b 1
powershell -NoProfile -Command "Compress-Archive -Path build/windows/* -DestinationPath build/necrodicer_windows.zip -Force"
echo Exported build\windows and build\necrodicer_windows.zip
