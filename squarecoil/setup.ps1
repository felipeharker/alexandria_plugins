<#
Alexandria: the SquareCoil connector (MCP server) for Claude, on this Windows PC.

    powershell -NoProfile -ExecutionPolicy Bypass -File setup.ps1 [-Check] [-AskLogin] [-Uninstall] [-NoPause]

This is part of Alexandria's squarecoil plugin, which the team's Claude organization has. The plugin only
starts a server: this puts that server, and what it needs, on the PC. Nobody downloads it. The plugin's
start.cmd runs it with -Launch the first time Claude starts the connector on a PC, and again whenever
the plugin is newer than what the PC has; that copies the plugin's files to source\squarecoil in the
folder below and opens "Set Up SquareCoil Connector.cmd" there in a window of its own. Double-click that file to run it
again at any time: it only does what is still missing, and updates what it installed.

SquareCoil The squarecoil server in app\ beside this script (Python standard library only), copied to this
           PC with its own Python from uv. It reads Aria's design requests and projects with the person's
           own SquareCoil login, which this asks for once, checks against SquareCoil and keeps in Windows
           Credential Manager. Leaving the username empty skips it; -AskLogin, which the launcher beside
           this passes, asks again.

Everything goes in %USERPROFILE%\.alexandria\claude_connectors, a folder Alexandria's three connector
plugins share (not AppData: the Claude Desktop app from the Microsoft Store sees its own private copy of
AppData). squarecoil.version there is the plugin version that set this connector up.

-Check      Changes nothing. Prints one line, state<TAB>what: ok, todo, absent (its program isn't on this
            PC), skipped or failed. Exit code 1 for todo and failed.
-AskLogin   Asks for the SquareCoil login even after it was skipped.
-Uninstall  Takes this connector off the PC, and its login out of Credential Manager. The plugin stays in Claude and sets it
            up again the next time Claude starts, unless it is turned off there.
-NoPause    Doesn't wait for a key at the end.
-Launch     What start.cmd runs: opens the setup window unless one is open already, and returns.
-InstallHome is for testing: another folder than the one above.

Keep this file ASCII: Windows PowerShell 5.1 reads a script without a BOM as ANSI.
#>
[CmdletBinding()]
param(
    [switch]$Check,
    [switch]$AskLogin,
    [switch]$Uninstall,
    [switch]$NoPause,
    [switch]$Launch,
    [string]$InstallHome
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2

$PLUGIN = 'squarecoil'
$TITLE = 'SquareCoil'
$SETUP = 'Set Up SquareCoil Connector'                      # the launcher beside this script, as messages name it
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
$SQUARECOIL_TARGET = 'alexandria/squarecoil/ariasigns'   # its login in Windows Credential Manager, as squarecoil.py names it
$LOGIN_SKIPPED = 3                                         # squarecoil.py login's exit code when the username is left empty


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


# ------------------------------------------------------------------ SquareCoil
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

function Get-SquareCoilUser {
    # The SquareCoil username stored in Credential Manager, or $null when there is none.
    $lines = @(& cmdkey.exe "/list:$SQUARECOIL_TARGET" 2>$null)
    if (-not ($lines -match [regex]::Escape($SQUARECOIL_TARGET))) { return $null }
    foreach ($line in $lines) { if ($line -match '^\s*User:\s*(.+?)\s*$') { return $Matches[1] } }
    return '(stored)'
}

function Install-Connector {
    # Returns $true when the server is in place and signed in, $null when it is skipped or the install failed.
    $from = $Source
    $to = Join-Path $InstallHome 'squarecoil'
    $python = Join-Path $to '.venv\Scripts\python.exe'
    if (-not (Test-Path -LiteralPath (Join-Path $from 'server.py'))) { Fail "The SquareCoil server is missing from $from."; return $null }
    $skipped = Join-Path $InstallHome 'squarecoil.skipped'
    $user = Get-SquareCoilUser
    if (-not $user -and (Test-Path -LiteralPath $skipped) -and -not $AskLogin) {
        $script:NoteKind = 'skipped'; $script:Note = 'no SquareCoil login: it was skipped'
        Say '  No SquareCoil login, so the SquareCoil connector is skipped. Set Up SquareCoil Connector asks for it again.'
        return $null
    }

    # the server's files
    $wanted = Get-FolderHash $from
    $stamp = Join-Path $to 'source.sha256'
    $have = $null
    if (Test-Path -LiteralPath $stamp) { $have = ([string](Get-Content -LiteralPath $stamp -TotalCount 1)).Trim() }
    if ($have -ne $wanted) {
        if (-not (Need 'copy the SquareCoil server to this PC')) { return $null }
        Say '  Copying the SquareCoil server...'
        New-Item -ItemType Directory -Force $to | Out-Null
        foreach ($item in Get-ChildItem -LiteralPath $from -Force) {
            if ($item.Name -in '.venv', 'logs', '__pycache__') { continue }
            Copy-Item -LiteralPath $item.FullName -Destination $to -Recurse -Force
        }
        Set-Content -LiteralPath $stamp -Value $wanted -Encoding ASCII
        $script:Changed = $true
    }

    # its Python: the standard library is all it needs
    if (-not (Test-Path -LiteralPath $python)) {
        if (-not (Need 'install Python for the SquareCoil server')) { return $null }
        $uv = Get-Uv
        if (-not $uv) { $uv = Install-Uv }
        if (-not $uv) { Fail "uv could not be downloaded from astral.sh. Check the internet connection. See $LogFile."; return $null }
        Say "  Installing Python $PYTHON_VERSION for the SquareCoil server..."
        $code = Run-Tool $uv @('venv', (Join-Path $to '.venv'), '--python', $PYTHON_VERSION) (Get-UvEnvironment)
        if ($code -ne 0 -or -not (Test-Path -LiteralPath $python)) {
            Fail "Python could not be installed for the SquareCoil server (exit code $code). See $LogFile."
            return $null
        }
        $script:Changed = $true
    }

    # the person's own login, asked for here, in this window
    if (-not $user) {
        if (-not (Need 'sign in to SquareCoil')) { return $null }
        Write-Host ''
        # in this window, with nothing redirected, so it can ask; its output stays out of what this returns
        $login = Start-Process -FilePath $python -ArgumentList ('-I "' + (Join-Path $to 'squarecoil.py') + '" login') `
            -NoNewWindow -Wait -PassThru
        $code = $login.ExitCode
        Write-Host ''
        if ($code -eq $LOGIN_SKIPPED) {
            Set-Content -LiteralPath $skipped -Value (Get-Date -Format 'yyyy-MM-dd') -Encoding ASCII
            $script:NoteKind = 'skipped'; $script:Note = 'no SquareCoil login: it was skipped'
            Say '  SquareCoil skipped. Set Up SquareCoil Connector asks for the login again.'
            return $null
        }
        $user = Get-SquareCoilUser
        if ($code -ne 0 -or -not $user) { Fail 'No SquareCoil login was stored, so the SquareCoil connector cannot sign in.'; return $null }
        $script:Changed = $true
    }
    Remove-Item -LiteralPath $skipped -ErrorAction SilentlyContinue
    Say "  The SquareCoil server is installed, signed in as $user."
    return $true
}

function Invoke-Uninstall {
    if (Get-SquareCoilUser) {
        [void](& cmdkey.exe "/delete:$SQUARECOIL_TARGET")
        Write-Host '  Took the SquareCoil login out of Windows Credential Manager.'
    }
    Remove-Item -LiteralPath (Join-Path $InstallHome 'squarecoil.skipped') -ErrorAction SilentlyContinue
    $folder = Join-Path $InstallHome 'squarecoil'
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
