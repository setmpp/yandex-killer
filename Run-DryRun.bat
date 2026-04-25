@echo off
setlocal
set "SCRIPT=%~dp0YandexKiller.ps1"

echo.
echo  DRY-RUN: nothing will be deleted, only listed.
echo  A UAC prompt will appear. Allow it.
echo.

powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process powershell -Verb RunAs -ArgumentList '-NoExit','-NoProfile','-ExecutionPolicy','Bypass','-File','\"%SCRIPT%\"','-DryRun','-NoConfirm'"

if errorlevel 1 (
    echo.
    echo  Failed to start elevated PowerShell.
)
echo.
pause
endlocal
