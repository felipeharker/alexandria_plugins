@echo off
rem Alexandria: sets up the CorelDRAW connector for Claude on this PC.
rem Claude opens this by itself the first time. Double-click it to run it again.
cd /d "%USERPROFILE%"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup.ps1" %*
