<#
Alexandria: the CorelDRAW connector (MCP server) for Claude, on this Windows PC.

    powershell -NoProfile -ExecutionPolicy Bypass -File setup.ps1 [-Check] [-Uninstall] [-NoPause]

This is part of Alexandria's coreldraw-live plugin, which the team's Claude organization has. The plugin only
starts a server: this puts that server, and what it needs, on the PC. Nobody downloads it. The plugin's
start.cmd runs it with -Launch the first time Claude starts the connector on a PC, and again whenever
the plugin is newer than what the PC has; that copies the plugin's files to source\coreldraw-live in the
folder below and opens "Set Up CorelDRAW Connector.cmd" there in a window of its own. Double-click that file to run it
again at any time: it only does what is still missing, and updates what it installed.

CorelDRAW  The coreldraw-live server in app\ beside this script, copied to this PC with its own Python
           (uv installs both, and the pinned packages in app\requirements.txt). Only on a PC that has
           CorelDRAW. About 150 MB.

Everything goes in %USERPROFILE%\.alexandria\claude_connectors, a folder Alexandria's three connector
plugins share (not AppData: the Claude Desktop app from the Microsoft Store sees its own private copy of
AppData). coreldraw-live.version there is the plugin version that set this connector up.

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

$PLUGIN = 'coreldraw-live'
$TITLE = 'CorelDRAW'
$SETUP = 'Set Up CorelDRAW Connector'                      # the launcher beside this script, as messages name it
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
$PYTHON_VERSION = '3.12'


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


# ------------------------------------------------------------------ CorelDRAW
function Get-FolderHash([string]$folder) {
    $sha = [Security.Cryptography.SHA256]::Create()
    $lines = New-Object System.Collections.ArrayList
    $files = Get-ChildItem -LiteralPath $folder -Recurse -File | Where-Object {
        $_.FullName -notmatch '\\(\.venv|logs|__pycache__)\\' -and $_.Name -ne 'source.sha256' } | Sort-Object FullName
    foreach ($file in $files) {
        $hash = [BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($file.FullName))) -replace '-', ''
        [void]$lines.Add($file.FullName.Substring($folder.Length).TrimStart('\').ToLowerInvariant() + ' ' + $hash)
    }
    $all = [Text.Encoding]::UTF8.GetBytes(($lines -join "`n"))
    return ([BitConverter]::ToString($sha.ComputeHash($all)) -replace '-', '')
}

function Get-Uv {
    $command = Get-Command uv.exe -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }
    foreach ($candidate in (Join-Path $env:USERPROFILE '.local\bin\uv.exe'), (Join-Path $InstallHome 'uv\uv.exe')) {
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    return $null
}

function Install-Uv {
    # uv, Astral's Python installer, into our own folder: no PATH or profile changes.
    $folder = Join-Path $InstallHome 'uv'
    Say '  Downloading uv, which installs Python and its packages...'
    $bootstrap = "[Net.ServicePointManager]::SecurityProtocol = 'Tls12'; " +
              "`$env:UV_UNMANAGED_INSTALL = '$($folder -replace "'", "''")'; " +
              "Invoke-RestMethod https://astral.sh/uv/install.ps1 | Invoke-Expression"
    $code = Run-Tool 'powershell.exe' @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', $bootstrap) $null
    $uv = Join-Path $folder 'uv.exe'
    if (Test-Path -LiteralPath $uv) { return $uv }
    Log "uv install exit code $code"
    return $null
}

function Get-UvEnvironment {
    # Pythons uv installs go in our own folder, shared by the servers that need one.
    return @{ UV_PYTHON_INSTALL_DIR = (Join-Path $InstallHome 'python'); UV_PYTHON_PREFERENCE = 'only-managed'
              UV_LINK_MODE = 'copy'; UV_NO_PROGRESS = '1' }
}

function Install-Connector {
    # Returns $true when the server is in place, $null when this PC has no CorelDRAW or the install failed.
    if (-not (Test-Path 'Registry::HKEY_CLASSES_ROOT\CorelDRAW.Application')) {
        $script:NoteKind = 'absent'; $script:Note = 'CorelDRAW is not on this PC'
        Say '  CorelDRAW is not on this PC, so there is nothing to set up.'
        return $null
    }
    $from = $Source
    $to = Join-Path $InstallHome 'coreldraw'
    $python = Join-Path $to '.venv\Scripts\python.exe'
    if (-not (Test-Path -LiteralPath (Join-Path $from 'server\server.py'))) {
        Fail "The CorelDRAW server is missing from $from."
        return $null
    }

    # the server's files
    $wanted = Get-FolderHash $from
    $stamp = Join-Path $to 'source.sha256'
    $have = $null
    if (Test-Path -LiteralPath $stamp) { $have = ([string](Get-Content -LiteralPath $stamp -TotalCount 1)).Trim() }
    if ($have -ne $wanted) {
        if (-not (Need 'copy the CorelDRAW server to this PC')) { return $null }
        Say '  Copying the CorelDRAW server...'
        New-Item -ItemType Directory -Force $to | Out-Null
        Remove-Item -LiteralPath (Join-Path $to 'server') -Recurse -Force -ErrorAction SilentlyContinue
        foreach ($item in Get-ChildItem -LiteralPath $from -Force) {
            if ($item.Name -in '.venv', 'logs', '__pycache__') { continue }
            Copy-Item -LiteralPath $item.FullName -Destination $to -Recurse -Force
        }
        Set-Content -LiteralPath $stamp -Value $wanted -Encoding ASCII
        $script:Changed = $true
    }

    # its Python and packages
    $requirements = Join-Path $to 'requirements.txt'
    $wanted = (Get-FileHash -LiteralPath (Join-Path $from 'requirements.txt') -Algorithm SHA256).Hash
    $stamp = Join-Path $to '.venv\requirements.sha256'
    $have = $null
    if (Test-Path -LiteralPath $stamp) { $have = ([string](Get-Content -LiteralPath $stamp -TotalCount 1)).Trim() }
    if ($have -ne $wanted -or -not (Test-Path -LiteralPath $python)) {
        if (-not (Need 'install Python and the packages the CorelDRAW server needs')) { return $null }
        $uv = Get-Uv
        if (-not $uv) { $uv = Install-Uv }
        if (-not $uv) { Fail "uv could not be downloaded from astral.sh. Check the internet connection. See $LogFile."; return $null }
        $environment = Get-UvEnvironment
        Say "  Installing Python $PYTHON_VERSION and the server's packages. This takes a minute or two the first time..."
        $venv = Join-Path $to '.venv'
        if (Test-Path -LiteralPath $venv) {
            try { Remove-Item -LiteralPath $venv -Recurse -Force }
            catch { Fail 'The CorelDRAW server is running, so it could not be updated. Quit Claude, then run this again.'; return $null }
        }
        $code = Run-Tool $uv @('venv', $venv, '--python', $PYTHON_VERSION) $environment
        if ($code -eq 0) { $code = Run-Tool $uv @('pip', 'install', '--python', $python, '--require-hashes', '-r', $requirements) $environment }
        if ($code -eq 0) { $code = Run-Tool $python @('-c', 'import fastmcp, win32com.client, pythoncom, pydantic_settings, loguru, dotenv') $null }
        if ($code -ne 0) {
            Fail "Python or the CorelDRAW server's packages could not be installed (exit code $code). See $LogFile."
            return $null
        }
        Set-Content -LiteralPath $stamp -Value $wanted -Encoding ASCII
        $script:Changed = $true
    }
    Say '  The CorelDRAW server is installed.'
    return $true
}

function Invoke-Uninstall {
    $folder = Join-Path $InstallHome 'coreldraw'
    if (Test-Path -LiteralPath $folder) {
        try { Remove-Item -LiteralPath $folder -Recurse -Force; Write-Host "  Deleted $folder." }
        catch { Write-Host "  Could not delete all of $folder. Quit Claude, and delete it by hand." }
    }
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
