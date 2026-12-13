@echo off
setlocal
if defined GODOT4_EXE (
  start "" "%GODOT4_EXE%" --path "%~dp0."
  exit /b
)
where godot.exe >nul 2>nul
if errorlevel 1 (
  echo Set GODOT4_EXE to your Godot 4.6 executable, or open project.godot in Godot.
  pause
  exit /b 1
)
start "" godot.exe --path "%~dp0."
