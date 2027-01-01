@echo off
setlocal
title Outlaw Menu Doctor
set "OM_DIR=%~dp0"
if not exist "%OM_DIR%install-outlaw-menu.ps1" (
  echo.
  echo ERROR: install-outlaw-menu.ps1 was not found next to this file.
  echo Extract the whole ZIP first, then run DIAGNOSE-OUTLAW-MENU.bat again.
  echo.
  pause
  exit /b 1
)
echo Running Outlaw Menu doctor (read-only checks)...
echo It also builds Desktop\OutlawMenu-Issue-Report-*.zip with logs/config for sharing.
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%OM_DIR%install-outlaw-menu.ps1" -SourceDir "%OM_DIR%." -Diagnose %*
set "RC=%ERRORLEVEL%"
exit /b %RC%
