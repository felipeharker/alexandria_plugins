@echo off
rem Alexandria: sets up the connectors' servers for Claude on this PC (Rhino, CorelDRAW, SquareCoil).
rem Claude opens this by itself the first time. Double-click it to run it again, or to sign in to SquareCoil.
cd /d "%USERPROFILE%"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" -AskLogin %*
