@echo off
setlocal
title Outlaw Menu Installer
set "OM_DIR=%~dp0"
if not exist "%OM_DIR%install-outlaw-menu.ps1" (
  echo.
  echo ERROR: install-outlaw-menu.ps1 was not found next to this file.
  echo.
  echo This usually means the ZIP was opened without extracting it first.
  echo Right-click the downloaded ZIP, choose "Extract All...", open the
  echo extracted folder, then double-click INSTALL-OUTLAW-MENU.bat again.
  echo.
  pause
  exit /b 1
)
echo Starting Outlaw Menu one-click installer...
echo If Windows asks for administrator permission, click Yes.
echo Follow the installer window - it tells you when the mod is installed.
echo.
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%OM_DIR%install-outlaw-menu.ps1" -SourceDir "%OM_DIR%." %*
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (
  echo.
  echo Installation did not finish successfully. See the installer window or the log:
  echo   %TEMP%\OutlawMenu-Install.log
)
exit /b %RC%
