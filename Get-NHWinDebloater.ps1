<#
    .SYNOPSIS
        NH Win Debloater - one-line launcher
    .DESCRIPTION
        Downloads the current main branch of NH Win Debloater from GitHub over HTTPS and starts it.
        Asks once for administrator rights; the elevated window then downloads its own copy into a new folder
        that only administrators can change. That folder is deleted when the program ends.
        There is no published hash or signature yet, so the download is not verified beyond HTTPS.
        Exit codes: 0 done, 1 some changes failed, 2 stopped before any change, 5 no administrator rights.
        Developed by Nadeem - NH Digital (https://nhdigital.shop).
    .PARAMETER DryRun
        Only shows what would be changed. Needs no administrator rights.
    .PARAMETER CLI
        Shows the text menu instead of the window.
    .PARAMETER Silent
        Applies the privacy and system settings without questions. Never asks for administrator rights: exits with 5.
    .PARAMETER Branch
        Branch to download.
    .PARAMETER Elevated
        Set by the launcher itself after the administrator prompt, so it never asks twice.
    .EXAMPLE
        irm https://nhdigital.shop/debloat | iex
    .EXAMPLE
        irm https://raw.githubusercontent.com/nadeemhaaju143/nh-win-debloater/main/Get-NHWinDebloater.ps1 | iex
    .EXAMPLE
        .\Get-NHWinDebloater.ps1 -CLI
    .EXAMPLE
        .\Get-NHWinDebloater.ps1 -DryRun
#>
[CmdletBinding()]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
param(
    [switch]$DryRun,
    [switch]$CLI,
    [switch]$Silent,
    [string]$Branch = "main",
    [switch]$Elevated
)

function Test-NHAdministrator {
    <#
        .SYNOPSIS
            True when this process has administrator rights.
    #>
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    return ([Security.Principal.WindowsPrincipal]$identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-NHPowerShellPath {
    <#
        .SYNOPSIS
            Full path of Windows PowerShell, so no other program with that name can be started.
    #>
    return (Join-Path ([Environment]::SystemDirectory) "WindowsPowerShell\v1.0\powershell.exe")
}

function Initialize-NHWorkFolder {
    <#
        .SYNOPSIS
            Creates a new, empty folder for this run and returns its path.
        .DESCRIPTION
            With -Protected the folder lies in ProgramData and gets its permissions in the same step in which it is
            created: full access for administrators and SYSTEM, nothing for anybody else. OWNER RIGHTS is limited too,
            because the owner of a file could otherwise change its permissions.
    #>
    param([switch]$Protected)

    if (-not $Protected) {
        $folder = Join-Path $env:TEMP "NHWinDebloater_$([guid]::NewGuid().ToString('N').Substring(0, 8))"
        New-Item -ItemType Directory -Path $folder -ErrorAction Stop | Out-Null
        return $folder
    }

    # Not $env:ProgramData, which a user can redirect
    $folder = Join-Path ([Environment]::GetFolderPath("CommonApplicationData")) "NHWinDebloater_$([guid]::NewGuid().ToString('N'))"
    if (Test-Path -LiteralPath $folder) { throw "The folder '$folder' already exists." }
    $security = New-Object System.Security.AccessControl.DirectorySecurity
    $security.SetSecurityDescriptorSddlForm("O:BAD:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)(A;OICI;RC;;;OW)")
    if ($PSVersionTable.PSVersion.Major -ge 6) {
        [System.IO.FileSystemAclExtensions]::Create([System.IO.DirectoryInfo]::new($folder), $security)
    } else {
        [System.IO.Directory]::CreateDirectory($folder, $security) | Out-Null
    }
    return $folder
}

function Get-NHElevatedArgument {
    <#
        .SYNOPSIS
            Command line for the elevated PowerShell window.
        .DESCRIPTION
            A copy on this PC is started directly. Otherwise the elevated window downloads the launcher itself,
            so nothing that ordinary programs can change is run with administrator rights.
    #>
    param([string]$LocalEntrypoint, [string]$Branch, [switch]$CLI)

    $cliSwitch = if ($CLI) { " -CLI" } else { "" }
    if ($LocalEntrypoint) {
        return "-NoProfile -ExecutionPolicy Bypass -STA -File `"$LocalEntrypoint`"$cliSwitch"
    }
    $url = "https://raw.githubusercontent.com/nadeemhaaju143/nh-win-debloater/$Branch/Get-NHWinDebloater.ps1"
    $command = "try { [Net.ServicePointManager]::SecurityProtocol = 'Tls12'; " +
        "`$launcher = [ScriptBlock]::Create((Invoke-RestMethod -Uri '$url' -UseBasicParsing -ErrorAction Stop)) } " +
        "catch { Write-Host `$_.Exception.Message -ForegroundColor Red; Read-Host 'The download failed. Press Enter to close'; exit 2 }; " +
        "& `$launcher -Elevated -Branch '$Branch'$cliSwitch; exit `$LASTEXITCODE"
    return "-NoProfile -ExecutionPolicy Bypass -STA -Command `"$command`""
}

function Invoke-NHPowerShell {
    <#
        .SYNOPSIS
            Starts Windows PowerShell, waits for it and returns its exit code.
        .DESCRIPTION
            Waits for that one process only. Start-Process -Wait would also wait for a restarted Explorer.
    #>
    param([string]$ArgumentList, [switch]$AsAdministrator)

    $mode = if ($AsAdministrator) { @{ Verb = "RunAs" } } else { @{ NoNewWindow = $true } }
    $process = Start-Process -FilePath (Get-NHPowerShellPath) -ArgumentList $ArgumentList -PassThru -ErrorAction Stop @mode
    $null = $process.Handle # without this the exit code is lost
    $process.WaitForExit()
    return [int]$process.ExitCode
}

function Clear-NHStatusLine {
    <#
        .SYNOPSIS
            Removes the last status lines from the console and leaves everything above them.
    #>
    param([int]$Count)

    try {
        $blank = " " * ([Console]::BufferWidth - 1)
        $current = [Console]::CursorTop
        $first = [Math]::Max(0, $current - $Count)
        for ($line = $first; $line -le $current; $line++) {
            [Console]::SetCursorPosition(0, $line)
            [Console]::Write($blank)
        }
        [Console]::SetCursorPosition(0, $first)
    } catch {
        Write-Verbose "This console has no cursor control: $($_.Exception.Message)"
    }
}

function Invoke-NHWinDebloaterBootstrap {
    <#
        .SYNOPSIS
            Gets administrator rights, downloads the program if needed, runs it and cleans up. Sets LASTEXITCODE.
    #>
    param(
        [switch]$DryRun,
        [switch]$CLI,
        [switch]$Silent,
        # The branch becomes part of a command line, so only plain characters are allowed
        [ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9._/-]*\z')]
        [string]$Branch = "main",
        [switch]$Elevated
    )

    Write-Host "NH Debloater"

    # A copy on this PC is used as it is
    $localEntrypoint = if ($PSScriptRoot) { Join-Path $PSScriptRoot "src\Core\Entrypoint.ps1" } else { "" }
    if ($localEntrypoint -and -not (Test-Path -LiteralPath $localEntrypoint)) { $localEntrypoint = "" }

    $isAdmin = Test-NHAdministrator
    if (-not $isAdmin -and -not $DryRun) {
        if ($Silent -or $Elevated) {
            Write-Host "Nothing was changed: administrator rights are needed. Start this from an administrator PowerShell window." -ForegroundColor Red
            $global:LASTEXITCODE = 5
            return
        }
        Write-Host "Windows now asks for administrator rights. The program opens in a new window."
        try {
            $elevatedArgument = Get-NHElevatedArgument -LocalEntrypoint $localEntrypoint -Branch $Branch -CLI:$CLI
            $global:LASTEXITCODE = Invoke-NHPowerShell -ArgumentList $elevatedArgument -AsAdministrator
        } catch {
            Write-Host "Nothing was changed: administrator rights were not given ($($_.Exception.Message))" -ForegroundColor Red
            Write-Host "Run the command again and choose Yes, or add -DryRun to only look at the changes."
            $global:LASTEXITCODE = 5
        }
        return
    }

    $workFolder = ""
    try {
        $statusLines = 2
        $entrypoint = $localEntrypoint
        if (-not $entrypoint) {
            [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
            $workFolder = Initialize-NHWorkFolder -Protected:$isAdmin
            $zipFile = Join-Path $workFolder "download.zip"

            Write-Host "Downloading"
            $ProgressPreference = "SilentlyContinue" # the progress bar makes the download many times slower
            Invoke-WebRequest -Uri "https://github.com/nadeemhaaju143/nh-win-debloater/archive/refs/heads/$Branch.zip" -OutFile $zipFile -UseBasicParsing -ErrorAction Stop

            Write-Host "Extracting"
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            [System.IO.Compression.ZipFile]::ExtractToDirectory($zipFile, $workFolder)
            $entrypoint = @(Get-Item -Path (Join-Path $workFolder "*\src\Core\Entrypoint.ps1") -ErrorAction SilentlyContinue)[0].FullName
            if (-not $entrypoint) { throw "The download does not contain the program." }
            $statusLines = 4
        }

        Write-Host "Launching NH Debloater"
        $programArgument = "-NoProfile -ExecutionPolicy Bypass -STA -File `"$entrypoint`""
        if ($DryRun) { $programArgument += " -DryRun" }
        if ($CLI) { $programArgument += " -CLI" }
        if ($Silent) { $programArgument += " -Silent" }
        if (-not ($DryRun -or $CLI -or $Silent)) { Clear-NHStatusLine -Count $statusLines }

        $global:LASTEXITCODE = Invoke-NHPowerShell -ArgumentList $programArgument
    } catch {
        Write-Host "NH Win Debloater could not be started, nothing was changed: $($_.Exception.Message)" -ForegroundColor Red
        if ($Elevated) { $null = Read-Host "Press Enter to close this window" }
    } finally {
        # Only the folder of this run; logs, sessions and backups are in %LOCALAPPDATA%\NHWinDebloater
        if ($workFolder -and (Test-Path -LiteralPath $workFolder)) {
            try { Remove-Item -LiteralPath $workFolder -Recurse -Force -ErrorAction Stop }
            catch { Write-Host "Please delete this folder yourself: $workFolder" -ForegroundColor Yellow }
        }
    }
}

$global:LASTEXITCODE = 2 # stays like this if the program cannot be started
Invoke-NHWinDebloaterBootstrap -DryRun:$DryRun -CLI:$CLI -Silent:$Silent -Branch $Branch -Elevated:$Elevated

# Pass the result on, but never close a console into which the command was pasted
if ($PSScriptRoot) { exit $global:LASTEXITCODE }
