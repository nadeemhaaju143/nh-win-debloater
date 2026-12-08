@echo off
setlocal EnableDelayedExpansion
title NH Win Debloater - NH Digital

cd /d "%~dp0"

:: Check if running in DryRun preview mode (bypasses elevation requirement)
for %%A in (%*) do (
    if /i "%%~A"=="-DryRun" goto :Launch
)

:: Check Administrator Privileges
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo [INFO] Administrative permissions required. Requesting elevation...
    set "__NH_BAT=%~f0"
    set "__NH_ARGS=%*"
    powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$bat = $env:__NH_BAT; $argStr = $env:__NH_ARGS; $allowed = @('-CLI', '-DryRun', '-Silent'); $safeArgs = @(); if ($argStr) { foreach ($tok in ($argStr -split '\s+')) { if ($allowed -contains $tok) { $safeArgs += $tok } } }; $inner = '\"' + $bat + '\"'; if ($safeArgs.Count -gt 0) { $inner += ' ' + ($safeArgs -join ' ') }; Start-Process -FilePath 'cmd.exe' -ArgumentList @('/c', $inner) -Verb RunAs"
    set "__NH_BAT="
    set "__NH_ARGS="
    exit /b
)

:Launch
if exist "%~dp0src\Core\Entrypoint.ps1" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0src\Core\Entrypoint.ps1" %*
) else (
    echo [ERROR] src\Core\Entrypoint.ps1 not found in "%~dp0".
    echo Visit https://nhdigital.shop for releases and documentation.
    pause
)

exit /b
