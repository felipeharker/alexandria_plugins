@echo off
rem Alexandria: starts the Rhino connector's server for Claude. The plugin's .mcp.json runs
rem   cmd /c "<the plugin's folder>\start.cmd"
rem The server is in %USERPROFILE%\.alexandria\claude_connectors, where setup.ps1 puts it. When this
rem connector was set up there by another version of this plugin, or never, this opens the setup window
rem and stops; Claude starts the connector the next time it opens.
rem Nothing here may write to standard output: that is the server's line to Claude.
setlocal
set "ROOT=%~dp0"
set "INSTALLED=%USERPROFILE%\.alexandria\claude_connectors"
set "WANT="
set "HAVE="
set /p WANT=<"%ROOT%VERSION"
if exist "%INSTALLED%\rhino-mcp-platform.version" set /p HAVE=<"%INSTALLED%\rhino-mcp-platform.version"
if not "%WANT%"=="%HAVE%" goto setup
if not exist "%INSTALLED%\rhino-mcp.cmd" goto missing
call "%INSTALLED%\rhino-mcp.cmd" --default-version 8 --startup-timeout 120
exit /b %ERRORLEVEL%

:missing
echo The Rhino connector isn't set up on this PC: its program may not be installed, or setup was skipped. Double-click Set Up Rhino Connector in %INSTALLED%\source\rhino-mcp-platform to see why, or to set it up. 1>&2
exit /b 1

:setup
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%setup.ps1" -Launch >nul 2>&1 <nul
echo Alexandria is setting up its Rhino connector on this PC, in a window of its own. When that window says Done, quit Claude from its tray icon and open it again. 1>&2
exit /b 1
