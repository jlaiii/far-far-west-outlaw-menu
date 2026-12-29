@echo off
setlocal
title Outlaw Menu Installer
set "OM_DIR=%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%OM_DIR%install-outlaw-menu.ps1" -SourceDir "%OM_DIR%"
echo.
pause
