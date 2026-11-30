@echo off
rem Alexandria: sets up the SquareCoil connector for Claude on this PC.
rem Claude opens this by itself the first time. Double-click it to run it again, or to sign in to SquareCoil.
cd /d "%USERPROFILE%"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup.ps1" -AskLogin %*
