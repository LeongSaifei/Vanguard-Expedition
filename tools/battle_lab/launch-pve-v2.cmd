@echo off
setlocal
pushd "%~dp0..\.." || exit /b 1
set "ENGINE=.tools\Godot-4.7.2\Godot_v4.7.2-stable_win64.exe"
set "PRIMARY=%CD%"
for /f "delims=" %%G in ('git rev-parse --path-format^=absolute --git-common-dir 2^>nul') do for %%P in ("%%G\..") do set "PRIMARY=%%~fP"
if not exist "%ENGINE%" set "ENGINE=%GODOT_PATH%"
if not defined ENGINE set "ENGINE=%PRIMARY%\.tools\Godot-4.7.2\Godot_v4.7.2-stable_win64.exe"
if not exist "%ENGINE%" (
  echo Set GODOT_PATH to your Godot 4.7.2 executable.
  pause
  exit /b 1
)
set "APPDATA=%CD%\.local\artifacts\pve-v2-local"
if not exist "%APPDATA%" mkdir "%APPDATA%"
if not exist ".godot\global_script_class_cache.cfg" (
  "%ENGINE%" --headless --path . --import
  if errorlevel 1 exit /b 1
)
"%ENGINE%" --path . %* res://tools/battle_lab/pve_v2/main.tscn
set "RC=%ERRORLEVEL%"
popd
if not "%RC%"=="0" pause
exit /b %RC%
