@echo off
start "" /min pwsh.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0tools\live\live.ps1"
echo Live view is ON. Pictures of this screen are uploaded about once a minute, encrypted with your code.
timeout /t 4 >nul

