@echo off
echo stop > "%~dp0live\stop.txt"
echo Live view is turning OFF. The picture is removed from the internet within a minute.
timeout /t 4 >nul

