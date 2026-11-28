@echo off
setlocal
title PulsoPC - Terminal de optimizacion
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PS%" (
    echo No se encuentra Windows PowerShell 5.1.
    pause
    exit /b 1
)
if not exist "%~dp0PulsoPC.ps1" (
    echo Extrae TODO el ZIP en una carpeta antes de iniciar.
    pause
    exit /b 1
)
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0PulsoPC.ps1"
exit /b %errorlevel%
