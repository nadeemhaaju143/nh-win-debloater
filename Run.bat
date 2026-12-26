@echo off
setlocal
title NH Win Debloater - NH Digital

if not exist "%~dp0Get-NHWinDebloater.ps1" (
    echo [ERROR] Get-NHWinDebloater.ps1 was not found in "%~dp0".
    echo Extract the whole ZIP file first, then start Run.bat again.
    pause
    exit /b 2
)

:: The launcher asks once for administrator rights, except for -DryRun and -Silent
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0Get-NHWinDebloater.ps1" %*
set "NH_RESULT=%errorlevel%"

:: Keep messages readable after a double-click, but never stop an unattended run
echo %* | findstr /i /c:"-Silent" >nul
if errorlevel 1 if not "%NH_RESULT%"=="0" pause
exit /b %NH_RESULT%
