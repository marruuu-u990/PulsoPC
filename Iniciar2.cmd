@echo off
setlocal
title PulsoPC - Optimizacion Fortnite (100%)
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PS%" (
    echo No se encuentra Windows PowerShell 5.1.
    pause
    exit /b 1
)
if not exist "%~dp0Fortnite.ps1" (
    echo Falta Fortnite.ps1 junto a este archivo.
    echo Extrae TODO el ZIP en una carpeta antes de iniciar.
    pause
    exit /b 1
)
net session >nul 2>&1
if errorlevel 1 (
    echo Pidiendo permisos de administrador...
    "%PS%" -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)
"%PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0Fortnite.ps1"
set "CODE=%errorlevel%"
if not "%CODE%"=="0" (
    echo.
    echo El script termino con codigo %CODE%.
    pause
)
exit /b %CODE%
