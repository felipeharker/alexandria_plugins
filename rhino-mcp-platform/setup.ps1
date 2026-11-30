<#
Alexandria: the Rhino connector (MCP server) for Claude, on this Windows PC.

    powershell -NoProfile -ExecutionPolicy Bypass -File setup.ps1 [-Check] [-Uninstall] [-NoPause]

This is part of Alexandria's rhino-mcp-platform plugin, which the team's Claude organization has. The plugin only
starts a server: this puts that server, and what it needs, on the PC. Nobody downloads it. The plugin's
start.cmd runs it with -Launch the first time Claude starts the connector on a PC, and again whenever
the plugin is newer than what the PC has; that copies the plugin's files to source\rhino-mcp-platform in the
folder below and opens "Set Up Rhino Connector.cmd" there in a window of its own. Double-click that file to run it
again at any time: it only does what is still missing, and updates what it installed.

Rhino      McNeel's own Rhino-MCP-Platform package, installed into Rhino 8 with Rhino's package manager (Yak)
           from McNeel's server. A small launcher, rhino-mcp.cmd, starts whichever version of it is
           installed, so the connector survives the package's updates. Needs Rhino 8.19 or later.

Everything goes in %USERPROFILE%\.alexandria\claude_connectors, a folder Alexandria's three connector
plugins share (not AppData: the Claude Desktop app from the Microsoft Store sees its own private copy of
AppData). rhino-mcp-platform.version there is the plugin version that set this connector up.

-Check      Changes nothing. Prints one line, state<TAB>what: ok, todo, absent (its program isn't on this
            PC), skipped or failed. Exit code 1 for todo and failed.
-Uninstall  Takes this connector off the PC. The plugin stays in Claude and sets it
            up again the next time Claude starts, unless it is turned off there.
-NoPause    Doesn't wait for a key at the end.
-Launch     What start.cmd runs: opens the setup window unless one is open already, and returns.
-InstallHome is for testing: another folder than the one above.

Keep this file ASCII: Windows PowerShell 5.1 reads a script without a BOM as ANSI.
#>
[CmdletBinding()]
param(
    [switch]$Check,
    [switch]$Uninstall,
    [switch]$NoPause,
    [switch]$Launch,
    [string]$InstallHome
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2

$PLUGIN = 'rhino-mcp-platform'
$TITLE = 'Rhino'
$SETUP = 'Set Up Rhino Connector'                      # the launcher beside this script, as messages name it
if (-not $InstallHome) { $InstallHome = $env:ALEXANDRIA_CONNECTORS_HOME }
if (-not $InstallHome) { $InstallHome = Join-Path $env:USERPROFILE '.alexandria\claude_connectors' }
$InstallHome = [IO.Path]::GetFullPath($InstallHome)
$Source = Join-Path $PSScriptRoot 'app'              # the server's files, where this plugin carries any
$SourceCopy = Join-Path $InstallHome "source\$PLUGIN"  # the plugin's files, kept where a person can run them again
$Stamp = Join-Path $InstallHome "$PLUGIN.version"     # the plugin version that set this connector up
$LogFile = Join-Path $InstallHome 'install.log'

$script:Pending = New-Object System.Collections.ArrayList   # what -Check found to do
$script:Failed = New-Object System.Collections.ArrayList
$script:Changed = $false
$script:Note = $null       # why the connector was left out, with NoteKind absent, skipped or failed
$script:NoteKind = $null
$RHINO_PACKAGE = 'Rhino-MCP-Platform'


# ------------------------------------------------------------------ output
function Log([string]$text) {
    if ($Check -or $Uninstall) { return }
    try {
        if (-not (Test-Path $InstallHome)) { New-Item -ItemType Directory -Force $InstallHome | Out-Null }
        Add-Content -LiteralPath $LogFile -Value ("{0}  {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $text) -Encoding UTF8
    } catch { }
}

function Say([string]$text) {
    if (-not $Check) { Write-Host $text }
    Log $text
}

function Need([string]$what) {
    # In -Check, notes that something is still to do. Returns $true when the caller should do it now.
    if ($Check) { if (-not $script:Pending.Contains($what)) { [void]$script:Pending.Add($what) }; return $false }
    return $true
}

function Fail([string]$what) {
    [void]$script:Failed.Add($what)
    Say ("  ! " + $what)
}

function Quote-Arg([string]$arg) {
    if ($arg -match '[\s"]') { return '"' + $arg + '"' }
    return $arg
}

function Run-Tool([string]$exe, [string[]]$arguments, [hashtable]$environment) {
    # Runs a program without a window of its own, its output going to the log. Returns its exit code.
    $out = [IO.Path]::GetTempFileName()
    $err = [IO.Path]::GetTempFileName()
    $saved = @{}
    try {
        if ($environment) {
            foreach ($key in $environment.Keys) {
                $saved[$key] = [Environment]::GetEnvironmentVariable($key, 'Process')
                [Environment]::SetEnvironmentVariable($key, $environment[$key], 'Process')
            }
        }
        Log ("run: " + $exe + " " + ($arguments -join ' '))
        $line = ($arguments | ForEach-Object { Quote-Arg $_ }) -join ' '
        $process = Start-Process -FilePath $exe -ArgumentList $line -NoNewWindow -Wait -PassThru `
            -RedirectStandardOutput $out -RedirectStandardError $err
        foreach ($file in $out, $err) {
            $text = [IO.File]::ReadAllText($file).Trim()
            if ($text) { Log $text }
        }
        return $process.ExitCode
    } finally {
        foreach ($key in $saved.Keys) { [Environment]::SetEnvironmentVariable($key, $saved[$key], 'Process') }
        Remove-Item -LiteralPath $out, $err -ErrorAction SilentlyContinue
    }
}


# ------------------------------------------------------------------ the plugin's files, and one window
function Copy-Source {
    # The plugin's folder is among Claude's own files, which its Microsoft Store build keeps where a program
    # outside Claude can't see them. The setup window runs from a copy in our folder, and so can a person later.
    if ([IO.Path]::GetFullPath($PSScriptRoot).TrimEnd('\') -ieq $SourceCopy.TrimEnd('\')) { return }
    New-Item -ItemType Directory -Force $SourceCopy | Out-Null
    & robocopy.exe $PSScriptRoot $SourceCopy /MIR /XD .venv __pycache__ logs /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "The plugin's files could not be copied to $SourceCopy (robocopy $LASTEXITCODE)." }
}

if ($Launch) {
    # Claude may start the connector more than once while the window is open: only one window opens.
    $created = $false
    $gate = New-Object Threading.Mutex($true, "AlexandriaLaunch-$PLUGIN", [ref]$created)
    if (-not $created) { exit 0 }
    try {
        $open = $null
        if ([Threading.Mutex]::TryOpenExisting("AlexandriaSetup-$PLUGIN", [ref]$open)) { $open.Dispose(); exit 0 }
        Copy-Source
        # through Explorer, so the window runs as the person and not inside Claude's own view of the PC
        Start-Process -FilePath explorer.exe -ArgumentList ('"' + (Join-Path $SourceCopy "$SETUP.cmd") + '"')
        Start-Sleep -Seconds 8   # until that window holds AlexandriaSetup-<plugin>
    } catch {
        Log ('Launch stopped: ' + $_.Exception.Message)
    } finally { $gate.ReleaseMutex() }
    exit 0
}

$script:Turn = $null
if (-not $Check) {
    $created = $false
    $script:Window = New-Object Threading.Mutex($true, "AlexandriaSetup-$PLUGIN", [ref]$created)
    if (-not $created) { Write-Host "$SETUP is already open in another window."; Start-Sleep -Seconds 3; exit 0 }
    # Alexandria's connectors share uv and their Python, so their setups take turns
    $script:Turn = New-Object Threading.Mutex($false, 'AlexandriaConnectorsTurn')
    $mine = $false
    try { $mine = $script:Turn.WaitOne(0) } catch [Threading.AbandonedMutexException] { $mine = $true }
    if (-not $mine) {
        Write-Host 'Waiting for another Alexandria connector to finish setting up...'
        try { [void]$script:Turn.WaitOne() } catch [Threading.AbandonedMutexException] { }
    }
}


# ------------------------------------------------------------------ Rhino
function Get-Yak {
    foreach ($version in '8', '9') {
        $folders = @()
        try {
            $key = Get-ItemProperty -Path "HKLM:\SOFTWARE\McNeel\Rhinoceros\$version.0\Install" -ErrorAction Stop
            foreach ($name in 'Path', 'InstallPath') {
                if ($key.PSObject.Properties[$name] -and $key.$name) { $folders += [string]$key.$name }
            }
        } catch { }
        $folders += (Join-Path $env:ProgramFiles "Rhino $version\System")
        foreach ($folder in $folders) {
            foreach ($candidate in (Join-Path $folder 'Yak.exe'), (Join-Path $folder 'System\Yak.exe')) {
                if (Test-Path -LiteralPath $candidate) { return (New-Object psobject -Property @{ Version = $version; Path = $candidate }) }
            }
        }
    }
    return $null
}

function Get-Router {
    # The router of the installed Rhino-MCP-Platform package, as rhino-mcp.cmd finds it.
    $arch = 'win-x64'
    if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { $arch = 'win-arm64' }
    foreach ($version in '8.0', '9.0') {
        $package = Join-Path $env:APPDATA "McNeel\Rhinoceros\packages\$version\$RHINO_PACKAGE"
        $manifest = Join-Path $package 'manifest.txt'
        if (-not (Test-Path -LiteralPath $manifest)) { continue }
        $installed = ([string](Get-Content -LiteralPath $manifest -TotalCount 1)).Trim()
        $router = Join-Path $package "$installed\router\$arch\rhino-mcp-router.exe"
        if (Test-Path -LiteralPath $router) { return $router }
    }
    return $null
}

$LAUNCHER_TEXT = @'
@echo off
rem Alexandria: starts the MCP router of whichever Rhino-MCP-Platform package is installed.
rem Written by the rhino-mcp-platform plugin's setup.ps1. Its start.cmd runs this; it isn't for double-clicking.
setlocal
set "ARCH=win-x64"
if /i "%PROCESSOR_ARCHITECTURE%"=="ARM64" set "ARCH=win-arm64"
set "PKG=%APPDATA%\McNeel\Rhinoceros\packages\8.0\Rhino-MCP-Platform"
if not exist "%PKG%\manifest.txt" set "PKG=%APPDATA%\McNeel\Rhinoceros\packages\9.0\Rhino-MCP-Platform"
if not exist "%PKG%\manifest.txt" goto missing
set /p VER=<"%PKG%\manifest.txt"
if not exist "%PKG%\%VER%\router\%ARCH%\rhino-mcp-router.exe" goto missing
"%PKG%\%VER%\router\%ARCH%\rhino-mcp-router.exe" %*
exit /b %ERRORLEVEL%
:missing
echo Rhino-MCP-Platform is not installed in Rhino. Double-click Set Up Rhino Connector in %USERPROFILE%\.alexandria\claude_connectors\source\rhino-mcp-platform, or install it from Rhino's Package Manager. 1>&2
exit /b 1
'@

function Install-Connector {
    # Returns $true when the package and its launcher are in place, $null when this PC has no Rhino for it.
    $yak = Get-Yak
    $router = Get-Router
    if (-not $router) {
        if (-not $yak) {
            $script:NoteKind = 'absent'; $script:Note = 'Rhino 8 is not on this PC'
            Say '  Rhino 8 is not on this PC, so there is nothing to set up.'; return $null
        }
        $stamp = Join-Path $InstallHome 'rhino-package.failed'
        $yakVersion = (Get-Item -LiteralPath $yak.Path).VersionInfo.FileVersion
        if ($Check -and (Test-Path -LiteralPath $stamp) -and ((Get-Content -LiteralPath $stamp -TotalCount 1) -eq $yakVersion)) {
            $script:NoteKind = 'failed'; $script:Note = "Rhino's package manager could not install $RHINO_PACKAGE last time"
            return $null   # it failed with this Rhino already: updating Rhino, or running this by hand, tries again
        }
        if (-not (Need "install the $RHINO_PACKAGE package in Rhino $($yak.Version)")) { return $null }
        Say "  Installing McNeel's $RHINO_PACKAGE package in Rhino $($yak.Version)..."
        $code = Run-Tool $yak.Path @('install', $RHINO_PACKAGE) $null
        $router = Get-Router
        if (-not $router) {
            Set-Content -LiteralPath $stamp -Value $yakVersion -Encoding ASCII
            Fail "Rhino's package manager could not install $RHINO_PACKAGE (exit code $code). It needs Rhino 8.19 or later and the internet. See $LogFile."
            return $null
        }
        Remove-Item -LiteralPath $stamp -ErrorAction SilentlyContinue
        $script:Changed = $true
        Say '  Installed. Restart Rhino to load it.'
    } else {
        Say "  The $RHINO_PACKAGE package is installed."
    }
    $launcher = Join-Path $InstallHome 'rhino-mcp.cmd'
    $wanted = $LAUNCHER_TEXT -replace "`r?`n", "`r`n"
    $current = $null
    if (Test-Path -LiteralPath $launcher) { $current = [IO.File]::ReadAllText($launcher) }
    if ($current -cne $wanted) {
        if (Need 'write the Rhino launcher') {
            [IO.File]::WriteAllText($launcher, $wanted, (New-Object System.Text.ASCIIEncoding))
            $script:Changed = $true
        }
    }
    return $true
}

function Invoke-Uninstall {
    Remove-Item -LiteralPath (Join-Path $InstallHome 'rhino-mcp.cmd'), (Join-Path $InstallHome 'rhino-package.failed') -ErrorAction SilentlyContinue
    Write-Host "The $RHINO_PACKAGE package stays in Rhino: uninstall it in Rhino's Package Manager if you want it gone."
}


# ------------------------------------------------------------------ main
$exit = 0
try {
    if ($Uninstall) {
        Write-Host "Removing Alexandria's $TITLE connector."
        Invoke-Uninstall
        Remove-Item -LiteralPath $Stamp -ErrorAction SilentlyContinue
        Write-Host "Alexandria's $PLUGIN plugin stays in Claude and sets this up again the next time Claude starts. Turn it off in Claude to keep it off."
    } else {
        Say "Alexandria: the $TITLE connector for Claude"
        Say ''
        if (-not $Check -and -not (Test-Path -LiteralPath $InstallHome)) { New-Item -ItemType Directory -Force $InstallHome | Out-Null }
        [void](Install-Connector)
        if ($Check) {
            if ($script:Pending.Count) { Write-Output ("todo`t" + ($script:Pending -join '; ')); $exit = 1 }
            elseif ($script:Failed.Count) { Write-Output ("failed`t" + ($script:Failed -join '; ')); $exit = 1 }
            elseif ($script:NoteKind) { Write-Output ($script:NoteKind + "`t" + $script:Note); if ($script:NoteKind -eq 'failed') { $exit = 1 } }
            else { Write-Output "ok`tset up" }
        } else {
            # gone through, whatever came of it: start.cmd stops opening this window until the plugin is newer
            Copy-Source
            $version = Join-Path $PSScriptRoot 'VERSION'
            if (Test-Path -LiteralPath $version) { Copy-Item -LiteralPath $version -Destination $Stamp -Force }
            Say ''
            if ($script:Failed.Count) {
                Say 'Not everything went through:'
                foreach ($item in $script:Failed) { Say ('  ' + $item) }
                Say "Double-click $SETUP in $SourceCopy once that is sorted out."
                $exit = 2
            } elseif ($script:Changed) {
                Say "Done. Claude starts it through Alexandria's $PLUGIN plugin."
                Say 'Quit Claude from its tray icon (right-click, Quit) and open it again, so it starts.'
            } elseif (-not $script:NoteKind) {
                Say 'Everything is already set up.'
            }
        }
    }
} catch {
    $exit = 2
    Write-Host ('Stopped: ' + $_.Exception.Message)
    Log ('Stopped: ' + $_.Exception.Message + ' ' + $_.ScriptStackTrace)
}

# the next connector's setup can start while this window waits to be closed
if ($script:Turn) { try { $script:Turn.ReleaseMutex() } catch { } }

if (-not $Check -and -not $NoPause) {
    Write-Host ''
    Write-Host 'Press any key to close.'
    try { [void][Console]::ReadKey($true) } catch { }
}
exit $exit
