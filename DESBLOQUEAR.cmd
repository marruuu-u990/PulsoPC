@echo off
chcp 65001 >nul
setlocal
title PulsoPC - Quitar bloqueo de Windows
echo.
echo Quitando la marca de "archivo descargado de Internet" (Mark of the Web)...
echo.
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Get-ChildItem -LiteralPath '%~dp0' -Recurse -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue; Write-Host 'Hecho: los archivos de esta carpeta ya no estan bloqueados.' -ForegroundColor Green"
echo.
echo Esto evita el aviso de SmartScreen y las alertas de "archivo descargado".
echo Si tu antivirus ya metio el archivo en cuarentena, restauralo en:
echo   Seguridad de Windows - Historial de proteccion - Acciones - Permitir
echo.
echo Solo anade una exclusion si has revisado el codigo fuente del repositorio.
echo.
pause
