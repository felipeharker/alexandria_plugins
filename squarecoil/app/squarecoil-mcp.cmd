@echo off
rem Starts the SquareCoil MCP server (stdio) with the Python the setup gave this folder.
rem Alexandria's squarecoil plugin starts it through its start.cmd.
if not exist "%~dp0.venv\Scripts\python.exe" (
  echo squarecoil: not set up on this PC. Double-click Set Up SquareCoil Connector in %USERPROFILE%\.alexandria\claude_connectors\source\squarecoil. 1>&2
  exit /b 1
)
"%~dp0.venv\Scripts\python.exe" -I "%~dp0server.py" %*
