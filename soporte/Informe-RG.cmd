@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Informe-RG.ps1"
if errorlevel 1 echo No se pudo crear el informe.
echo.
pause
