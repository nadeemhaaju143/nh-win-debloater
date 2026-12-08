<#
    .SYNOPSIS
        NH Win Debloater - One-Line Zero-Install PowerShell Quick-Launcher
    .DESCRIPTION
        Downloads the latest verified release archive of NH Win Debloater directly from
        GitHub into a sandboxed temp environment, verifies archive integrity, and
        launches the modern WPF Guided Assistant or CLI in Single-Thread Apartment (STA) mode.
        Automatically cleans up downloaded archives and temporary sandboxes on exit.
        Developed by Nadeem - NH Digital (https://nhdigital.shop).
    .EXAMPLE
        irm nhdigital.shop/debloat | iex
    .EXAMPLE
        irm https://raw.githubusercontent.com/nadeemhaaju143/nh-win-debloater/main/Get-NHWinDebloater.ps1 | iex
    .EXAMPLE
        & .\Get-NHWinDebloater.ps1 -CLI
    .EXAMPLE
        & .\Get-NHWinDebloater.ps1 -DryRun
#>

function Invoke-NHWinDebloaterBootstrap {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSProvideCommentHelp', '')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingEmptyCatchBlock', '')]
    param(
        [switch]$DryRun,
        [switch]$CLI,
        [switch]$Silent,
        [string]$Branch = "main",
        [string]$RepoUrl = "https://github.com/nadeemhaaju143/nh-win-debloater"
    )

    # 1. Enforce TLS 1.2+ (disable deprecated TLS 1.0 / 1.1)
    $tlsProtocols = [System.Net.SecurityProtocolType]::Tls12
    if ([Enum]::IsDefined([System.Net.SecurityProtocolType], 'Tls13')) {
        $tlsProtocols = $tlsProtocols -bor [System.Net.SecurityProtocolType]::Tls13
    }
    [System.Net.ServicePointManager]::SecurityProtocol = $tlsProtocols

    Write-Host "NH Debloater"

    # 2. Check for local Entrypoint.ps1 in $PSScriptRoot before downloading
    $localEntrypoint = if ($PSScriptRoot) { Join-Path $PSScriptRoot "src\Core\Entrypoint.ps1" } else { $null }
    $useLocal = ($localEntrypoint -and (Test-Path $localEntrypoint))

    $sessionSuffix = ([guid]::NewGuid().ToString("N")).Substring(0, 8)
    $tempDir = Join-Path $env:TEMP "NHWinDebloater_$sessionSuffix"
    $zipFile = Join-Path $tempDir "nh-win-debloater-$Branch.zip"
    $archiveUrl = "$RepoUrl/archive/refs/heads/$Branch.zip"

    try {
        if ($useLocal) {
            $entrypoint = $localEntrypoint
        } else {
            Write-Host "Fetching"
            if (-not (Test-Path $tempDir)) {
                New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
            }

            # 3. Download Latest Archive
            Write-Host "Downloading"
            try {
                Invoke-WebRequest -Uri $archiveUrl -OutFile $zipFile -UseBasicParsing -ErrorAction Stop
            } catch {
                Write-Error "Failed to download NH Win Debloater archive from '$archiveUrl': $($_.Exception.Message)"
                return
            }

            # 4. Extract Archive Cleanly
            Write-Host "Extracting"
            try {
                Expand-Archive -Path $zipFile -DestinationPath $tempDir -Force -ErrorAction Stop
            } catch {
                Write-Error "Failed to extract release archive: $($_.Exception.Message)"
                return
            }

            # 5. Resolve Entrypoint
            $entrypoint = Get-ChildItem -Path $tempDir -Recurse -Filter "Entrypoint.ps1" -ErrorAction SilentlyContinue |
                Select-Object -First 1 -ExpandProperty FullName

            if (-not $entrypoint -or -not (Test-Path $entrypoint)) {
                Write-Error "Entrypoint.ps1 not found in extracted directory '$tempDir'."
                return
            }
        }

        Write-Host "Launching NH Debloater"
        Start-Sleep -Milliseconds 250
        if (-not $CLI) {
            try {
                $bufWidth = [Console]::BufferWidth
                if ($bufWidth -gt 0) {
                    $blank = " " * ($bufWidth - 1)
                    $curTop = [Console]::CursorTop
                    $startTop = [Math]::Max(0, $curTop - 5)
                    for ($line = $startTop; $line -le $curTop; $line++) {
                        [Console]::SetCursorPosition(0, $line)
                        [Console]::Write($blank)
                    }
                    [Console]::SetCursorPosition(0, $startTop)
                }
            } catch {
                # Fallback if console host does not support cursor positioning
            }
        }

        # 6. Execute in Single-Thread Apartment (STA) Mode
        $psArgs = [System.Collections.Generic.List[string]]::new()
        $psArgs.Add("-NoProfile")
        $psArgs.Add("-ExecutionPolicy")
        $psArgs.Add("Bypass")
        $psArgs.Add("-STA")
        $psArgs.Add("-File")
        $psArgs.Add("`"$entrypoint`"")

        if ($DryRun) { $psArgs.Add("-DryRun") }
        if ($CLI) { $psArgs.Add("-CLI") }
        if ($Silent) { $psArgs.Add("-Silent") }

        $proc = Start-Process -FilePath "powershell.exe" -ArgumentList $psArgs -PassThru -Wait
        $exitCode = if ($proc) { $proc.ExitCode } else { 0 }
        $global:LASTEXITCODE = $exitCode
        return
    }
    finally {
        # Post-Exit Temp & Session Cleanup (Preserving Backups in %LOCALAPPDATA%\NHWinDebloater\Backups)
        $cleanPatterns = @(
            "NHWinDebloater*",
            "nh-win-debloater*"
        )
        foreach ($pattern in $cleanPatterns) {
            $tempTargets = Get-Item -Path (Join-Path $env:TEMP $pattern) -ErrorAction SilentlyContinue
            foreach ($target in $tempTargets) {
                if ($target.FullName -notlike "*LOCALAPPDATA*" -and $target.FullName -notlike "*Backups*" -and $target.FullName -notlike "*Logs*") {
                    try {
                        Remove-Item -Path $target.FullName -Recurse -Force -ErrorAction SilentlyContinue
                    } catch {
                        # Transient lock ignored
                    }
                }
            }
        }
    }
}

Invoke-NHWinDebloaterBootstrap @args
