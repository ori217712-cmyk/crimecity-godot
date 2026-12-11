@echo off
rem Starts Harbor City without opening the Godot editor.
rem It looks for the Godot program in this order:
rem   1. a Godot*.exe file in this folder (copy or move your Godot .exe here)
rem   2. the GODOT environment variable (full path to the .exe)
rem   3. your Downloads and Desktop folders
setlocal
cd /d "%~dp0"
set "GODOT_EXE="

for %%F in ("%~dp0Godot*.exe") do if not defined GODOT_EXE set "GODOT_EXE=%%~fF"
if not defined GODOT_EXE if defined GODOT if exist "%GODOT%" set "GODOT_EXE=%GODOT%"
if not defined GODOT_EXE for /r "%USERPROFILE%\Downloads" %%F in (Godot*_win64.exe) do if not defined GODOT_EXE set "GODOT_EXE=%%~fF"
if not defined GODOT_EXE for /r "%USERPROFILE%\Desktop" %%F in (Godot*_win64.exe) do if not defined GODOT_EXE set "GODOT_EXE=%%~fF"

if not defined GODOT_EXE (
  echo Could not find Godot.
  echo Copy your Godot .exe file, for example Godot_v4.5.1-stable_win64.exe, into this folder:
  echo   %~dp0
  echo then run this file again.
  pause
  exit /b 1
)

echo Using %GODOT_EXE%
rem First run only: import the game's assets. This takes a few minutes.
if not exist "%~dp0.godot\imported" (
  echo First start: preparing game files. This takes a few minutes, please wait...
  "%GODOT_EXE%" --headless --path "%~dp0." --import
)
start "" "%GODOT_EXE%" --path "%~dp0."
endlocal
