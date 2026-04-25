@echo off
setlocal
set "SCRIPT=%~dp0YandexKiller.ps1"

echo.
echo  Launching YandexKiller (Administrator rights required)...
echo  A UAC prompt will appear. Allow it.
echo.

powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process powershell -Verb RunAs -ArgumentList '-NoExit','-NoProfile','-ExecutionPolicy','Bypass','-File','\"%SCRIPT%\"'"

if errorlevel 1 (
    echo.
    echo  Failed to start elevated PowerShell.
)
echo.
pause
endlocal
