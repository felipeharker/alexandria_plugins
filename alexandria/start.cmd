@echo off
rem Alexandria: starts one connector's server for Claude. The plugin's .mcp.json runs
rem   cmd /c "<the plugin's folder>\start.cmd" rhino     (or coreldraw, or squarecoil)
rem The servers are in %USERPROFILE%\.alexandria\claude_connectors, where install.ps1 puts them. When that
rem folder was set up by another version of this plugin, or never, this opens the setup window (one, for
rem all three connectors) and stops; Claude starts the connector the next time it opens.
rem Nothing here may write to standard output: that is the server's line to Claude.
setlocal
set "ROOT=%~dp0"
set "INSTALLED=%USERPROFILE%\.alexandria\claude_connectors"
set "WANT="
set "HAVE="
set /p WANT=<"%ROOT%VERSION"
if exist "%INSTALLED%\VERSION" set /p HAVE=<"%INSTALLED%\VERSION"
if not "%WANT%"=="%HAVE%" goto setup
if /i "%~1"=="rhino" goto rhino
if /i "%~1"=="coreldraw" goto coreldraw
if /i "%~1"=="squarecoil" goto squarecoil
echo start.cmd: no connector called "%~1" (rhino, coreldraw, squarecoil). 1>&2
exit /b 2

:rhino
if not exist "%INSTALLED%\rhino-mcp.cmd" goto missing
call "%INSTALLED%\rhino-mcp.cmd" --default-version 8 --startup-timeout 120
exit /b %ERRORLEVEL%

:coreldraw
if not exist "%INSTALLED%\coreldraw\.venv\Scripts\python.exe" goto missing
"%INSTALLED%\coreldraw\.venv\Scripts\python.exe" "%INSTALLED%\coreldraw\server\server.py" --transport stdio
exit /b %ERRORLEVEL%

:squarecoil
if not exist "%INSTALLED%\squarecoil\squarecoil-mcp.cmd" goto missing
call "%INSTALLED%\squarecoil\squarecoil-mcp.cmd"
exit /b %ERRORLEVEL%

:missing
echo The %~1 connector isn't set up on this PC: its program may not be installed, or setup was skipped. Double-click Set Up Connectors in %INSTALLED%\source to see why, or to set it up. 1>&2
exit /b 1

:setup
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%install.ps1" -Launch >nul 2>&1 <nul
echo Alexandria is setting up its connectors on this PC, in a window of its own. When that window says Done, quit Claude from its tray icon and open it again. 1>&2
exit /b 1
