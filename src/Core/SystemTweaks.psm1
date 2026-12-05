<#
    .SYNOPSIS
        NH Win Debloater - System Tweaks & Recovery Engine
    .DESCRIPTION
        Disables Windows consumer features and promotional lock screen ads,
        manages classic context menu, mouse precision, sticky keys, fast startup,
        storage sense, Windows Update reboot policies, and optional Windows features
        (Sandbox, WSL), creates System Restore Points, and captures pre-modification
        registry snapshots for transactional rollback.
    .MODULEVERSION
        1.4.0
#>

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSProvideCommentHelp', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingEmptyCatchBlock', '')]
param()

function Set-TweakRegistryValue {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [object]$Value,

        [ValidateSet("DWord", "String", "Binary", "MultiString", "ExpandString", "QWord")]
        [string]$PropertyType = "DWord"
    )

    if ($env:NH_DEBLOAT_TARGET_SCOPE -eq "CurrentUser" -and $Path -like "HKLM:\*") {
        return [PSCustomObject]@{
            Path   = $Path
            Name   = $Name
            Value  = $Value
            Status = "Skipped (CurrentUser scope)"
        }
    }

    if ($PSCmdlet.ShouldProcess("Key: $Path, Name: $Name", "Set Registry Value to $Value")) {
        try {
            if (-not (Test-Path $Path)) {
                New-Item -Path $Path -Force -ErrorAction Stop | Out-Null
            }
            New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType $PropertyType -Force -ErrorAction Stop | Out-Null
            return [PSCustomObject]@{
                Path   = $Path
                Name   = $Name
                Value  = $Value
                Status = "Success"
            }
        }
        catch {
            return [PSCustomObject]@{
                Path   = $Path
                Name   = $Name
                Value  = $Value
                Status = "Error: $($_.Exception.Message)"
            }
        }
    }
    else {
        return [PSCustomObject]@{
            Path   = $Path
            Name   = $Name
            Value  = $Value
            Status = "Preview"
        }
    }
}

function Set-ConsumerFeatureTweak {
    <#
        .SYNOPSIS
            Disables Windows consumer features and silent background app installations.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$Disable = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $cloudPolicyVal = if ($Disable) { 1 } else { 0 }
    $cdmVal = if ($Disable) { 0 } else { 1 }

    $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent" -Name "DisableWindowsConsumerFeatures" -Value $cloudPolicyVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent" -Name "DisableCloudOptimizedContent" -Value $cloudPolicyVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))

    $cdmPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"
    $ops.Add((Set-TweakRegistryValue -Path $cdmPath -Name "ContentDeliveryAllowed" -Value $cdmVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $cdmPath -Name "OemPreInstalledAppsEnabled" -Value $cdmVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $cdmPath -Name "PreInstalledAppsEnabled" -Value $cdmVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $cdmPath -Name "SilentInstalledAppsEnabled" -Value $cdmVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))

    return $ops.ToArray()
}

function Set-LockScreenTweak {
    <#
        .SYNOPSIS
            Disables tips, fun facts, and promotional suggestions on the Windows lock screen.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$Disable = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $cdmVal = if ($Disable) { 0 } else { 1 }
    $cdmPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"

    $ops.Add((Set-TweakRegistryValue -Path $cdmPath -Name "SubscribedContent-338387Enabled" -Value $cdmVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $cdmPath -Name "SubscribedContent-338388Enabled" -Value $cdmVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $cdmPath -Name "SubscribedContent-338389Enabled" -Value $cdmVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $cdmPath -Name "SubscribedContent-310093Enabled" -Value $cdmVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $cdmPath -Name "RotatingLockScreenOverlayEnabled" -Value $cdmVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))

    return $ops.ToArray()
}

function Set-ClassicContextMenuTweak {
    <#
        .SYNOPSIS
            Restores the Windows 10 classic context menu on Windows 11.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$EnableClassic = $true
    )

    $clsidPath = "HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32"

    if ($EnableClassic) {
        return (Set-TweakRegistryValue -Path $clsidPath -Name "(Default)" -Value "" -PropertyType "String" -WhatIf:$WhatIfPreference)
    } else {
        if ($PSCmdlet.ShouldProcess("CLSID: {86ca1aa0-34aa-4e8b-a509-50c905bae2a2}", "Revert to Windows 11 Modern Context Menu")) {
            $rootClsid = "HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}"
            if (Test-Path $rootClsid) {
                Remove-Item -Path $rootClsid -Recurse -Force -ErrorAction SilentlyContinue
            }
            return [PSCustomObject]@{ Path = $rootClsid; Name = ""; Value = "Removed"; Status = "Success" }
        } else {
            return [PSCustomObject]@{ Path = $clsidPath; Name = ""; Value = "Removed"; Status = "Preview" }
        }
    }
}

function Set-MousePrecisionTweak {
    <#
        .SYNOPSIS
            Disables mouse acceleration / Enhance Pointer Precision for 1:1 input.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableAcceleration = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $speed = if ($DisableAcceleration) { "0" } else { "1" }
    $mousePath = "HKCU:\Control Panel\Mouse"

    $ops.Add((Set-TweakRegistryValue -Path $mousePath -Name "MouseSpeed" -Value $speed -PropertyType "String" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $mousePath -Name "MouseThreshold1" -Value "0" -PropertyType "String" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $mousePath -Name "MouseThreshold2" -Value "0" -PropertyType "String" -WhatIf:$WhatIfPreference))

    return $ops.ToArray()
}

function Set-StickyKeysTweak {
    <#
        .SYNOPSIS
            Disables the Sticky Keys activation shortcut dialog (pressing Shift 5x).
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableShortcut = $true
    )

    $flags = if ($DisableShortcut) { "506" } else { "510" }
    return (Set-TweakRegistryValue -Path "HKCU:\Control Panel\Accessibility\StickyKeys" -Name "Flags" -Value $flags -PropertyType "String" -WhatIf:$WhatIfPreference)
}

function Set-FastStartupTweak {
    <#
        .SYNOPSIS
            Enables or disables Windows Fast Startup hybrid hibernation.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableFastStartup = $true
    )

    $val = if ($DisableFastStartup) { 0 } else { 1 }
    return (Set-TweakRegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power" -Name "HiberbootEnabled" -Value $val -PropertyType "DWord" -WhatIf:$WhatIfPreference)
}

function Set-StorageSenseTweak {
    <#
        .SYNOPSIS
            Configures Storage Sense automatic disk cleanup policy.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableStorageSense = $true
    )

    $val = if ($DisableStorageSense) { 0 } else { 1 }
    return (Set-TweakRegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\StorageSense\Parameters\StoragePolicy" -Name "01" -Value $val -PropertyType "DWord" -WhatIf:$WhatIfPreference)
}

function Set-WindowsUpdatePolicyTweak {
    <#
        .SYNOPSIS
            Configures Windows Update reboot deadlines and third-party driver exclusion.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$PreventAutoReboot = $true,

        [Parameter(Mandatory = $false)]
        [bool]$ExcludeDrivers = $false
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()

    if ($PreventAutoReboot) {
        $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -Name "NoAutoRebootWithLoggedOnUsers" -Value 1 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    }
    if ($ExcludeDrivers) {
        $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" -Name "ExcludeWUDriversInQualityUpdate" -Value 1 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    }

    return $ops.ToArray()
}

function Set-OptionalFeatureState {
    <#
        .SYNOPSIS
            Enables or disables optional Windows features (Windows Sandbox, WSL).
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet("WindowsSandbox", "WSL")]
        [string]$FeatureId,

        [Parameter(Mandatory = $false)]
        [bool]$Enable = $true
    )

    $featureName = switch ($FeatureId) {
        "WindowsSandbox" { "Containers-DisposableClientVM" }
        "WSL"            { "Microsoft-Windows-Subsystem-Linux" }
    }

    if ($PSCmdlet.ShouldProcess("Feature: $FeatureId ($featureName)", "Set State: $(if ($Enable) { 'Enable' } else { 'Disable' })")) {
        try {
            if ($Enable) {
                Enable-WindowsOptionalFeature -Online -FeatureName $featureName -NoRestart -ErrorAction Stop | Out-Null
            } else {
                Disable-WindowsOptionalFeature -Online -FeatureName $featureName -NoRestart -ErrorAction Stop | Out-Null
            }
            return [PSCustomObject]@{
                FeatureId   = $FeatureId
                FeatureName = $featureName
                Status      = "Success"
                Enabled     = $Enable
            }
        }
        catch {
            return [PSCustomObject]@{
                FeatureId   = $FeatureId
                FeatureName = $featureName
                Status      = "Error: $($_.Exception.Message)"
                Enabled     = $Enable
            }
        }
    }
    else {
        return [PSCustomObject]@{
            FeatureId   = $FeatureId
            FeatureName = $featureName
            Status      = "Preview"
            Enabled     = $Enable
        }
    }
}

function New-DebloatRestorePoint {
    <#
        .SYNOPSIS
            Creates a System Restore checkpoint before applying modifications.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $false)]
        [string]$Description = "NH Win Debloater Pre-Debloat Checkpoint",

        [Parameter(Mandatory = $false)]
        [int]$TimeoutSeconds = 18
    )

    if ($PSCmdlet.ShouldProcess("System Restore Point", "Create checkpoint: '$Description'")) {
        $job = $null
        try {
            $job = Start-Job -ScriptBlock {
                Checkpoint-Computer -Description $using:Description -RestorePointType "MODIFY_SETTINGS" -ErrorAction Stop
            }

            $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
            while ($job.State -eq "Running" -and (Get-Date) -lt $deadline) {
                Start-Sleep -Milliseconds 200
                try {
                    if ([System.Windows.Forms.Application]) {
                        [System.Windows.Forms.Application]::DoEvents()
                    }
                } catch {}
            }

            if ($job.State -eq "Running") {
                Stop-Job -Job $job -ErrorAction SilentlyContinue
                Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
                return [PSCustomObject]@{
                    Status      = "Error"
                    Description = $Description
                    Timestamp   = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
                    Message     = "System Restore Point timed out after ${TimeoutSeconds}s."
                }
            }

            $null = Receive-Job -Job $job -ErrorAction Stop
            Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
            return [PSCustomObject]@{
                Status      = "Success"
                Description = $Description
                Timestamp   = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
            }
        }
        catch {
            if ($job) {
                Stop-Job -Job $job -ErrorAction SilentlyContinue
                Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
            }
            return [PSCustomObject]@{
                Status      = "Error"
                Description = $Description
                Timestamp   = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
                Message     = $_.Exception.Message
            }
        }
    }
    else {
        return [PSCustomObject]@{
            Status      = "Preview"
            Description = "WhatIf: System restore point '$Description' would be created."
            Timestamp   = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
        }
    }
}

function Export-RegistrySnapshot {
    <#
        .SYNOPSIS
            Exports current registry values of targeted paths to a JSON snapshot file.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$RegistryPaths,

        [Parameter(Mandatory = $false)]
        [string]$BackupDirectory
    )

    if ([string]::IsNullOrWhiteSpace($BackupDirectory)) {
        $BackupDirectory = Join-Path $env:LOCALAPPDATA "NHWinDebloater\Backups"
    }

    if (-not (Test-Path $BackupDirectory)) {
        New-Item -Path $BackupDirectory -ItemType Directory -Force -ErrorAction Stop | Out-Null
    }

    $timestamp = (Get-Date).ToString("yyyyMMdd_HHmmss")
    $snapshotFile = Join-Path $BackupDirectory "RegistrySnapshot_$timestamp.json"

    $snapshotData = [System.Collections.Generic.List[PSCustomObject]]::new()

    foreach ($path in $RegistryPaths) {
        if (Test-Path $path) {
            $key = Get-Item -Path $path -ErrorAction SilentlyContinue
            $item = Get-ItemProperty -Path $path -ErrorAction SilentlyContinue
            if ($item) {
                $propNames = $item.PSObject.Properties |
                    Where-Object { $_.Name -notmatch "^PS" } |
                    Select-Object -ExpandProperty Name

                foreach ($prop in $propNames) {
                    $propType = "String"
                    $propVal = $item.$prop
                    if ($key) {
                        try {
                            $queryName = if ($prop -eq "(Default)") { "" } else { $prop }
                            $propType = [string]$key.GetValueKind($queryName)
                            $propVal = $key.GetValue($queryName, $propVal, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                        } catch {
                            if ($propVal -is [int]) { $propType = "DWord" }
                            elseif ($propVal -is [long]) { $propType = "QWord" }
                            elseif ($propVal -is [byte[]]) { $propType = "Binary" }
                            elseif ($propVal -is [string[]]) { $propType = "MultiString" }
                        }
                    }
                    $snapshotData.Add([PSCustomObject]@{
                        Path         = $path
                        Name         = $prop
                        Value        = $propVal
                        PropertyType = $propType
                    })
                }
            }
        }
    }

    $snapshotData | ConvertTo-Json -Depth 4 | Set-Content -Path $snapshotFile -Encoding UTF8
    return $snapshotFile
}

function Restore-RegistrySnapshot {
    <#
        .SYNOPSIS
            Restores previous registry values from a JSON snapshot file.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [string]$SnapshotPath,

        [Parameter(Mandatory = $false)]
        [string[]]$Categories
    )

    if (-not (Test-Path $SnapshotPath)) {
        Write-Error "Registry snapshot file not found: $SnapshotPath"
        return @()
    }

    $data = Get-Content -Path $SnapshotPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $results = [System.Collections.Generic.List[PSCustomObject]]::new()

    $hasCategoryFilter = ($null -ne $Categories -and $Categories.Count -gt 0 -and ($Categories -notcontains "All") -and ($Categories -notcontains "Tweaks"))

    foreach ($entry in $data) {
        $entryCategory = "Tweaks"
        if ($entry.Path -match "Copilot|WindowsAI|ClickToDo|Paint|Notepad|\\Edge") { $entryCategory = "AI" }
        elseif ($entry.Path -match "DataCollection|Privacy|AdvertisingInfo|SearchSettings") { $entryCategory = "Privacy" }
        elseif ($entry.Path -match "Explorer|ContentDeliveryManager|CloudContent") { $entryCategory = "Shell" }
        elseif ($entry.Path -match "GameDVR|GameBar|DeliveryOptimization|DiagTrack") { $entryCategory = "Gaming" }
        elseif ($entry.Path -match "Control Panel|StickyKeys|Power|WindowsUpdate|StorageSense|BitLocker") { $entryCategory = "Extras" }

        if ($hasCategoryFilter -and ($Categories -notcontains $entryCategory)) {
            continue
        }

        if ($PSCmdlet.ShouldProcess("Registry Key: $($entry.Path), Name: $($entry.Name)", "Restore previous value: $($entry.Value)")) {
            try {
                if (-not (Test-Path $entry.Path)) {
                    New-Item -Path $entry.Path -Force -ErrorAction Stop | Out-Null
                }
                $propType = if ($entry.PSObject.Properties["PropertyType"] -and -not [string]::IsNullOrWhiteSpace($entry.PropertyType) -and $entry.PropertyType -ne "Unknown") {
                    [string]$entry.PropertyType
                } else {
                    $null
                }
                if ($propType) {
                    $valToWrite = $entry.Value
                    if ($propType -eq "Binary" -and $valToWrite -is [System.Collections.IEnumerable] -and $valToWrite -isnot [byte[]] -and $valToWrite -isnot [string]) {
                        $valToWrite = [byte[]]$valToWrite
                    } elseif ($propType -eq "MultiString" -and $valToWrite -is [System.Collections.IEnumerable] -and $valToWrite -isnot [string[]]) {
                        $valToWrite = [string[]]$valToWrite
                    }
                    New-ItemProperty -Path $entry.Path -Name $entry.Name -Value $valToWrite -PropertyType $propType -Force -ErrorAction Stop | Out-Null
                } else {
                    New-ItemProperty -Path $entry.Path -Name $entry.Name -Value $entry.Value -Force -ErrorAction Stop | Out-Null
                }
                $results.Add([PSCustomObject]@{
                    Path     = $entry.Path
                    Name     = $entry.Name
                    Value    = $entry.Value
                    Category = $entryCategory
                    Status   = "Restored"
                })
            }
            catch {
                $results.Add([PSCustomObject]@{
                    Path     = $entry.Path
                    Name     = $entry.Name
                    Value    = $entry.Value
                    Category = $entryCategory
                    Status   = "Error: $($_.Exception.Message)"
                })
            }
        }
        else {
            $results.Add([PSCustomObject]@{
                Path     = $entry.Path
                Name     = $entry.Name
                Value    = $entry.Value
                Category = $entryCategory
                Status   = "Preview"
            })
        }
    }

    return @($results.ToArray())
}

function Set-GameDVRPlaybackTweak {
    <#
        .SYNOPSIS
            Disables Windows Game DVR background recording and Xbox Game Bar broadcast.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableGameDVR = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $dvrVal = if ($DisableGameDVR) { 0 } else { 1 }
    $fseVal = if ($DisableGameDVR) { 2 } else { 0 }

    $ops.Add((Set-TweakRegistryValue -Path "HKCU:\System\GameConfigStore" -Name "GameDVR_Enabled" -Value $dvrVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKCU:\System\GameConfigStore" -Name "GameDVR_FSEBehaviorMode" -Value $fseVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR" -Name "AllowGameDVR" -Value $dvrVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR" -Name "AppCaptureEnabled" -Value $dvrVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKCU:\Software\Microsoft\GameBar" -Name "ShowStartupPanel" -Value $dvrVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKCU:\Software\Microsoft\GameBar" -Name "UseNexusForGameBarEnabled" -Value $dvrVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))

    return $ops.ToArray()
}

function Set-DeliveryOptimizationTweak {
    <#
        .SYNOPSIS
            Disables peer-to-peer Windows Update Delivery Optimization over the Internet.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableP2P = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $modeVal = if ($DisableP2P) { 0 } else { 3 }

    $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization" -Name "DODownloadMode" -Value $modeVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\DeliveryOptimization" -Name "SystemSettingsDownloadMode" -Value $modeVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))

    return $ops.ToArray()
}

function Set-TelemetryServiceTweak {
    <#
        .SYNOPSIS
            Disables the Connected User Experiences and Telemetry background services (DiagTrack and dmwappushservice).
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableServices = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $targetServices = @("DiagTrack", "dmwappushservice")
    $startType = if ($DisableServices) { "Disabled" } else { "Automatic" }

    foreach ($svcName in $targetServices) {
        if ($PSCmdlet.ShouldProcess("Service: $svcName", "Set StartupType to $startType")) {
            try {
                $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
                if ($svc) {
                    if ($DisableServices -and $svc.Status -eq "Running") {
                        Stop-Service -Name $svcName -Force -ErrorAction SilentlyContinue
                    }
                    Set-Service -Name $svcName -StartupType $startType -ErrorAction SilentlyContinue
                    $ops.Add([PSCustomObject]@{ Path = "Service:\$svcName"; Name = "StartupType"; Value = $startType; Status = "Success" })
                } else {
                    $ops.Add([PSCustomObject]@{ Path = "Service:\$svcName"; Name = "StartupType"; Value = $startType; Status = "Skipped (Not Found)" })
                }
            } catch {
                $ops.Add([PSCustomObject]@{ Path = "Service:\$svcName"; Name = "StartupType"; Value = $startType; Status = "Error: $($_.Exception.Message)" })
            }
        } else {
            $ops.Add([PSCustomObject]@{ Path = "Service:\$svcName"; Name = "StartupType"; Value = $startType; Status = "Preview" })
        }
    }

    return $ops.ToArray()
}

function Set-StartMenuRecommendedTweak {
    <#
        .SYNOPSIS
            Hides the Recommended section and recent item tracking in the Windows 11 Start Menu.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$HideRecommended = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $recVal = if ($HideRecommended) { 1 } else { 0 }
    $trackVal = if ($HideRecommended) { 0 } else { 1 }

    $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer" -Name "HideRecommendedSection" -Value $recVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "Start_TrackProgs" -Value $trackVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "Start_AccountNotifications" -Value $trackVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))

    return $ops.ToArray()
}

function Set-EdgeBackgroundTweak {
    <#
        .SYNOPSIS
            Disables Microsoft Edge startup boost and background extension processes.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableEdgeBackground = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $edgePolicyPath = "HKLM:\SOFTWARE\Policies\Microsoft\Edge"
    $val = if ($DisableEdgeBackground) { 0 } else { 1 }

    $ops.Add((Set-TweakRegistryValue -Path $edgePolicyPath -Name "StartupBoostEnabled" -Value $val -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $edgePolicyPath -Name "BackgroundModeEnabled" -Value $val -PropertyType "DWord" -WhatIf:$WhatIfPreference))

    return $ops.ToArray()
}

function Set-TelemetryScheduledTasksTweak {
    <#
        .SYNOPSIS
            Disables Windows Customer Experience Improvement Program and diagnostic scheduled tasks.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableTasks = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $tasks = @(
        @{ Path = "\Microsoft\Windows\Customer Experience Improvement Program\"; Name = "Consolidator" },
        @{ Path = "\Microsoft\Windows\Application Experience\"; Name = "Microsoft Compatibility Appraiser" },
        @{ Path = "\Microsoft\Windows\Application Experience\"; Name = "ProgramDataUpdater" }
    )

    foreach ($t in $tasks) {
        $taskFull = "$($t.Path)$($t.Name)"
        $action = if ($DisableTasks) { "Disable Task" } else { "Enable Task" }

        if ($PSCmdlet.ShouldProcess("Scheduled Task: $taskFull", $action)) {
            try {
                $existing = Get-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction SilentlyContinue
                if ($existing) {
                    if ($DisableTasks) {
                        Disable-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction SilentlyContinue | Out-Null
                    } else {
                        Enable-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction SilentlyContinue | Out-Null
                    }
                    $ops.Add([PSCustomObject]@{ Path = $t.Path; Name = $t.Name; Value = $action; Status = "Success" })
                } else {
                    $ops.Add([PSCustomObject]@{ Path = $t.Path; Name = $t.Name; Value = $action; Status = "Skipped (Not Found)" })
                }
            } catch {
                $ops.Add([PSCustomObject]@{ Path = $t.Path; Name = $t.Name; Value = $action; Status = "Error: $($_.Exception.Message)" })
            }
        } else {
            $ops.Add([PSCustomObject]@{ Path = $t.Path; Name = $t.Name; Value = $action; Status = "Preview" })
        }
    }

    return $ops.ToArray()
}

function Set-HibernationStorageTweak {
    <#
        .SYNOPSIS
            Disables Windows Hibernation to reclaim gigabytes of storage from hiberfil.sys.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableHibernation = $true
    )

    $action = if ($DisableHibernation) { "Disable Hibernation (powercfg /h off)" } else { "Enable Hibernation (powercfg /h on)" }

    if ($PSCmdlet.ShouldProcess("System Power Management", $action)) {
        try {
            $arg = if ($DisableHibernation) { "/hibernate off" } else { "/hibernate on" }
            Start-Process -FilePath "powercfg.exe" -ArgumentList $arg -NoNewWindow -Wait -ErrorAction Stop
            return [PSCustomObject]@{ Path = "powercfg.exe"; Name = "Hibernation"; Value = $arg; Status = "Success" }
        } catch {
            return [PSCustomObject]@{ Path = "powercfg.exe"; Name = "Hibernation"; Value = $action; Status = "Error: $($_.Exception.Message)" }
        }
    } else {
        return [PSCustomObject]@{ Path = "powercfg.exe"; Name = "Hibernation"; Value = $action; Status = "Preview" }
    }
}

function Set-MultitaskingTweak {
    <#
        .SYNOPSIS
            Configures Windows 11 Snap Assist and multitasking suggestions.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableSnapSuggestions = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $advPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
    $val = if ($DisableSnapSuggestions) { 0 } else { 1 }

    $ops.Add((Set-TweakRegistryValue -Path $advPath -Name "SnapAssist" -Value $val -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $advPath -Name "EnableTaskGroups" -Value $val -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $advPath -Name "EnableSnapAssistFlyout" -Value $val -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $advPath -Name "EnableSnapBar" -Value $val -PropertyType "DWord" -WhatIf:$WhatIfPreference))

    return $ops.ToArray()
}

function Set-SettingsHomeTweak {
    <#
        .SYNOPSIS
            Disables recommended cards, Microsoft 365 ads, and promotional suggestions on the Windows 11 Settings home page.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableHomeRecommendations = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $advPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
    $cdmPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"
    $val = if ($DisableHomeRecommendations) { 0 } else { 1 }

    $ops.Add((Set-TweakRegistryValue -Path $advPath -Name "ShowSettingsHome" -Value $val -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $cdmPath -Name "SubscribedContent-338393Enabled" -Value $val -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $cdmPath -Name "SubscribedContent-353694Enabled" -Value $val -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $cdmPath -Name "SubscribedContent-353696Enabled" -Value $val -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    return $ops.ToArray()
}

function Set-BitLockerAutoEncryptTweak {
    <#
        .SYNOPSIS
            Safely prevents automatic BitLocker device encryption during Windows setup without touching active BitLocker volumes.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$Prevent = $true
    )

    $val = if ($Prevent) { 1 } else { 0 }
    return (Set-TweakRegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Control\BitLocker" -Name "PreventDeviceEncryption" -Value $val -PropertyType "DWord" -WhatIf:$WhatIfPreference)
}

function Set-WindowsSpotlightTweak {
    <#
        .SYNOPSIS
            Disables Windows Spotlight promotional backgrounds and action center suggestions.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$Disable = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $policyVal = if ($Disable) { 1 } else { 0 }
    $cdmVal = if ($Disable) { 0 } else { 1 }
    $cloudPath = "HKCU:\Software\Policies\Microsoft\Windows\CloudContent"
    $cdmPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"

    $ops.Add((Set-TweakRegistryValue -Path $cloudPath -Name "DisableWindowsSpotlightFeatures" -Value $policyVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $cloudPath -Name "DisableWindowsSpotlightOnActionCenter" -Value $policyVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $cloudPath -Name "DisableWindowsSpotlightOnSettings" -Value $policyVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $cloudPath -Name "DisableWindowsSpotlightWindowsWelcomeExperience" -Value $policyVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path $cdmPath -Name "RotatingLockScreenEnabled" -Value $cdmVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))

    return $ops.ToArray()
}

function Set-CopilotAITweak {
    <#
        .SYNOPSIS
            Disables Windows Copilot policies, taskbar button, and optionally removes Copilot AppX packages.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableCopilot = $true,

        [Parameter(Mandatory = $false)]
        [bool]$RemoveAppxPackage = $false
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $copilotVal = if ($DisableCopilot) { 1 } else { 0 }
    $btnVal = if ($DisableCopilot) { 0 } else { 1 }

    $ops.Add((Set-TweakRegistryValue -Path "HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot" -Name "TurnOffWindowsCopilot" -Value $copilotVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot" -Name "TurnOffWindowsCopilot" -Value $copilotVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "ShowCopilotButton" -Value $btnVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))

    if ($RemoveAppxPackage) {
        $copilotPkgs = @("Microsoft.Copilot", "Microsoft.Windows.Copilot")
        foreach ($pkg in $copilotPkgs) {
            if ($PSCmdlet.ShouldProcess("AppX Package: $pkg", "Remove Copilot AppX Package")) {
                try {
                    $found = Get-AppxPackage -Name "*$pkg*" -ErrorAction SilentlyContinue
                    if ($found) {
                        foreach ($item in @($found)) {
                            Remove-AppxPackage -Package $item.PackageFullName -ErrorAction Stop
                            $ops.Add([PSCustomObject]@{ Path = "AppX"; Name = $item.Name; Value = "Removed"; Status = "Success" })
                        }
                    } else {
                        $ops.Add([PSCustomObject]@{ Path = "AppX"; Name = $pkg; Value = "Not Found"; Status = "Skipped" })
                    }
                } catch {
                    $ops.Add([PSCustomObject]@{ Path = "AppX"; Name = $pkg; Value = "Error"; Status = "Error: $($_.Exception.Message)" })
                }
            } else {
                $ops.Add([PSCustomObject]@{ Path = "AppX"; Name = $pkg; Value = "Remove Package"; Status = "Preview" })
            }
        }
    }

    return $ops.ToArray()
}

function Set-RecallAITweak {
    <#
        .SYNOPSIS
            Disables Windows Recall, screen analysis, Click to Do, and snapshot stores.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableRecall = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $aiVal = if ($DisableRecall) { 1 } else { 0 }
    $snapVal = if ($DisableRecall) { 0 } else { 1 }

    $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI" -Name "DisableAIDataAnalysis" -Value $aiVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKCU:\Software\Policies\Microsoft\Windows\WindowsAI" -Name "DisableAIDataAnalysis" -Value $aiVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI" -Name "AllowSnapshotStore" -Value $snapVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKCU:\Software\Policies\Microsoft\Windows\WindowsAI" -Name "AllowSnapshotStore" -Value $snapVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\ClickToDo" -Name "ClickToDoAllowed" -Value $snapVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\ClickToDo" -Name "ClickToDoAllowed" -Value $snapVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))

    return $ops.ToArray()
}

function Set-ApplicationAITweak {
    <#
        .SYNOPSIS
            Disables integrated AI features in Microsoft Edge, Paint (Cocreator), and Notepad (Cowriter).
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableEdgeAI = $true,

        [Parameter(Mandatory = $false)]
        [bool]$DisablePaintAI = $false,

        [Parameter(Mandatory = $false)]
        [bool]$DisableNotepadAI = $false
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()

    if ($DisableEdgeAI) {
        $edgePath = "HKLM:\SOFTWARE\Policies\Microsoft\Edge"
        $ops.Add((Set-TweakRegistryValue -Path $edgePath -Name "HubsSidebarEnabled" -Value 0 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        $ops.Add((Set-TweakRegistryValue -Path $edgePath -Name "ComposeInlineEnabled" -Value 0 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    }

    if ($DisablePaintAI) {
        $paintPath = "HKCU:\Software\Microsoft\Paint\Settings"
        $ops.Add((Set-TweakRegistryValue -Path $paintPath -Name "EnableCocreator" -Value 0 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        $ops.Add((Set-TweakRegistryValue -Path "HKCU:\Software\Policies\Microsoft\Paint" -Name "DisableCocreator" -Value 1 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    }

    if ($DisableNotepadAI) {
        $notepadPath = "HKCU:\Software\Microsoft\Notepad"
        $ops.Add((Set-TweakRegistryValue -Path $notepadPath -Name "EnableAI" -Value 0 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        $ops.Add((Set-TweakRegistryValue -Path "HKCU:\Software\Policies\Microsoft\Notepad" -Name "DisableCowriter" -Value 1 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    }

    return $ops.ToArray()
}

function Get-DebloatSafetyImpact {
    <#
        .SYNOPSIS
            Evaluates the combined safety and impact level of selected debloat actions.
        .DESCRIPTION
            Analyzes the quantity of packages and specific system tweak configurations,
            categorizing them into LOW / SAFE, MODERATE / CAUTION, or HIGH IMPACT.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $false)]
        [int]$AppCount = 0,

        [Parameter(Mandatory = $false)]
        [hashtable]$TweakFlags = @{}
    )

    $highImpactKeys = @("WindowsSandbox", "WSL")
    $cautionKeys = @("TelemetryService", "Hibernation", "FastStartup", "StorageSense", "PaintAI", "NotepadAI", "SafeServicesOptional", "PowerUltimate")

    $hasHigh = $false
    $hasCaution = $false
    $selectedTweakCount = 0

    foreach ($key in $TweakFlags.Keys) {
        if ($TweakFlags[$key] -eq $true) {
            $selectedTweakCount++
            if ($highImpactKeys -contains $key) {
                $hasHigh = $true
            }
            elseif ($cautionKeys -contains $key) {
                $hasCaution = $true
            }
        }
    }

    $totalOps = $AppCount + $selectedTweakCount

    if ($hasHigh) {
        return [PSCustomObject]@{
            Level         = "High"
            Rating        = "HIGH IMPACT"
            BadgeText     = "HIGH IMPACT"
            BgColor       = "#881337"
            BorderColor   = "#E11D48"
            FgColor       = "#F87171"
            IconKey       = "IconAlertOctagon"
            AppCount      = $AppCount
            TweakCount    = $selectedTweakCount
            TotalCount    = $totalOps
            SummaryText   = "$AppCount Apps - $selectedTweakCount Tweaks Selected"
            Description   = "System virtualization features selected (Hyper-V / WSL)."
        }
    }
    elseif ($hasCaution) {
        return [PSCustomObject]@{
            Level         = "Moderate"
            Rating        = "MODERATE / CAUTION"
            BadgeText     = "MODERATE / CAUTION"
            BgColor       = "#78350F"
            BorderColor   = "#D97706"
            FgColor       = "#FBBF24"
            IconKey       = "IconAlertTriangle"
            AppCount      = $AppCount
            TweakCount    = $selectedTweakCount
            TotalCount    = $totalOps
            SummaryText   = "$AppCount Apps - $selectedTweakCount Tweaks Selected"
            Description   = "Advanced tweaks selected (Services / Hibernation / App AI)."
        }
    }
    else {
        return [PSCustomObject]@{
            Level         = "Safe"
            Rating        = "LOW / SAFE"
            BadgeText     = "LOW / SAFE"
            BgColor       = "#064E3B"
            BorderColor   = "#059669"
            FgColor       = "#34D399"
            IconKey       = "IconCheckCircle"
            AppCount      = $AppCount
            TweakCount    = $selectedTweakCount
            TotalCount    = $totalOps
            SummaryText   = "$AppCount Apps - $selectedTweakCount Tweaks Selected"
            Description   = "All selected items are safe recommended optimizations."
        }
    }
}


function Remove-OneDriveDeep {
    <#
        .SYNOPSIS
            Performs complete deep removal of Microsoft OneDrive including processes, setup uninstall, AppX sync packages, Explorer navigation pane CLSID, and autostart keys.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableOnly = $false
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()

    # 1. Terminate running OneDrive processes
    if ($PSCmdlet.ShouldProcess("Process: OneDrive", "Terminate process")) {
        try {
            $oneDriveProc = Get-Process -Name "OneDrive" -ErrorAction SilentlyContinue
            if ($oneDriveProc) {
                Stop-Process -Name "OneDrive" -Force -ErrorAction SilentlyContinue
                $ops.Add([PSCustomObject]@{ Path = "Process"; Name = "OneDrive"; Value = "Terminated"; Status = "Success" })
            }
        } catch {
            $ops.Add([PSCustomObject]@{ Path = "Process"; Name = "OneDrive"; Value = "Error"; Status = "Error: $($_.Exception.Message)" })
        }
    }

    # 2. Execute OneDriveSetup /uninstall if not disable-only
    if (-not $DisableOnly) {
        $setupPaths = @(
            "$env:SystemRoot\System32\OneDriveSetup.exe",
            "$env:SystemRoot\SysWOW64\OneDriveSetup.exe",
            "$env:LOCALAPPDATA\Microsoft\OneDrive\Update\OneDriveSetup.exe"
        )
        foreach ($setupExe in $setupPaths) {
            if (Test-Path $setupExe) {
                if ($PSCmdlet.ShouldProcess("Executable: $setupExe", "Run uninstall")) {
                    try {
                        Start-Process -FilePath $setupExe -ArgumentList "/uninstall" -Wait -WindowStyle Hidden -ErrorAction SilentlyContinue
                        $ops.Add([PSCustomObject]@{ Path = "Setup"; Name = $setupExe; Value = "/uninstall"; Status = "Success" })
                        break
                    } catch {
                        $ops.Add([PSCustomObject]@{ Path = "Setup"; Name = $setupExe; Value = "/uninstall"; Status = "Error: $($_.Exception.Message)" })
                    }
                }
            }
        }

        # 3. Remove Microsoft.OneDriveSync AppX package if present
        $syncPkgs = @("Microsoft.OneDriveSync", "*OneDrive*")
        foreach ($pkgName in $syncPkgs) {
            try {
                $found = Get-AppxPackage -Name $pkgName -AllUsers -ErrorAction SilentlyContinue
                foreach ($f in $found) {
                    if ($PSCmdlet.ShouldProcess("AppX: $($f.Name)", "Remove AppX Package")) {
                        Remove-AppxPackage -Package $f.PackageFullName -AllUsers -ErrorAction SilentlyContinue
                        $ops.Add([PSCustomObject]@{ Path = "AppX"; Name = $f.Name; Value = "Removed"; Status = "Success" })
                    }
                }
            } catch {
                # Ignore AppX query failures
            }
        }
    }

    # 4. Remove Explorer Navigation Pane CLSID Pinning
    $clsidPaths = @(
        "HKCR:\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}",
        "HKCU:\Software\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}",
        "HKLM:\SOFTWARE\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}",
        "HKLM:\SOFTWARE\Wow6432Node\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}"
    )
    foreach ($cPath in $clsidPaths) {
        $ops.Add((Set-TweakRegistryValue -Path $cPath -Name "System.IsPinnedToNameSpaceTree" -Value 0 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    }

    # 5. Remove Autostart / Run Keys
    $runPaths = @(
        "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run",
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run"
    )
    foreach ($rPath in $runPaths) {
        if ($PSCmdlet.ShouldProcess("Registry Key: $rPath", "Remove OneDrive autostart value")) {
            try {
                if (Test-Path $rPath) {
                    $item = Get-ItemProperty -Path $rPath -Name "OneDrive" -ErrorAction SilentlyContinue
                    if ($item) {
                        Remove-ItemProperty -Path $rPath -Name "OneDrive" -Force -ErrorAction SilentlyContinue
                        $ops.Add([PSCustomObject]@{ Path = $rPath; Name = "OneDrive"; Value = "Removed"; Status = "Success" })
                    }
                }
            } catch {
                $ops.Add([PSCustomObject]@{ Path = $rPath; Name = "OneDrive"; Value = "Error"; Status = "Error: $($_.Exception.Message)" })
            }
        }
    }

    # 6. Prevent OneDrive file synchronization policy
    $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive" -Name "DisableFileSyncNGSC" -Value 1 -PropertyType "DWord" -WhatIf:$WhatIfPreference))

    return $ops.ToArray()
}

function Backup-StartMenuLayout {
    <#
        .SYNOPSIS
            Backs up the Windows Start Menu pinned layout files (start.bin and start2.bin) before layout reset.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $false)]
        [string]$BackupDirectory
    )

    if ([string]::IsNullOrWhiteSpace($BackupDirectory)) {
        $BackupDirectory = Join-Path $env:LOCALAPPDATA "NHWinDebloater\Backups\StartMenu"
    }

    $timestamp = (Get-Date).ToString("yyyyMMdd_HHmmss")
    $backedFiles = [System.Collections.Generic.List[string]]::new()

    $startMenuDirs = @(
        "$env:LOCALAPPDATA\Packages\Microsoft.Windows.StartMenuExperienceHost_cw5n1h2txyewy\LocalState"
    )

    foreach ($dir in $startMenuDirs) {
        if (Test-Path $dir) {
            $bins = Get-ChildItem -Path $dir -Filter "start*.bin" -ErrorAction SilentlyContinue
            foreach ($bin in $bins) {
                $dest = Join-Path $BackupDirectory "$($bin.BaseName)_$timestamp$($bin.Extension)"
                if ($PSCmdlet.ShouldProcess($dest, "Backup Start Menu layout $($bin.Name)")) {
                    if (-not (Test-Path $BackupDirectory)) {
                        New-Item -Path $BackupDirectory -ItemType Directory -Force -ErrorAction Stop | Out-Null
                    }
                    Copy-Item -Path $bin.FullName -Destination $dest -Force -ErrorAction SilentlyContinue
                    $backedFiles.Add($dest)
                }
            }
        }
    }

    return $backedFiles.ToArray()
}

function Restore-StartMenuLayout {
    <#
        .SYNOPSIS
            Restores the Windows Start Menu pinned layout from a previous backup.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [string]$BackupFile
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $backupDir = Join-Path $env:LOCALAPPDATA "NHWinDebloater\Backups\StartMenu"
    $filesToRestore = [System.Collections.Generic.List[string]]::new()

    if (-not [string]::IsNullOrWhiteSpace($BackupFile)) {
        if (Test-Path $BackupFile) {
            $filesToRestore.Add($BackupFile)
        }
    } elseif (Test-Path $backupDir) {
        foreach ($prefix in @("start", "start2")) {
            $latest = Get-ChildItem -Path $backupDir -Filter "${prefix}_*.bin" -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending |
                Select-Object -First 1
            if ($latest) {
                $filesToRestore.Add($latest.FullName)
            }
        }
    }

    if ($filesToRestore.Count -eq 0) {
        Write-Warning "No Start Menu layout backup file found in: $backupDir"
        $ops.Add([PSCustomObject]@{ Path = "StartMenu"; Name = "start.bin"; Value = "Not Found"; Status = "Skipped" })
        return $ops.ToArray()
    }

    $targetDir = "$env:LOCALAPPDATA\Packages\Microsoft.Windows.StartMenuExperienceHost_cw5n1h2txyewy\LocalState"
    $restoredAny = $false

    foreach ($file in $filesToRestore) {
        $targetFileName = if ([System.IO.Path]::GetFileName($file) -match "^start2_") { "start2.bin" } else { "start.bin" }
        $targetPath = Join-Path $targetDir $targetFileName

        if ($PSCmdlet.ShouldProcess("Start Menu Layout: $targetPath", "Restore from backup $file")) {
            try {
                if (-not (Test-Path $targetDir)) {
                    New-Item -Path $targetDir -ItemType Directory -Force -ErrorAction SilentlyContinue | Out-Null
                }
                Copy-Item -Path $file -Destination $targetPath -Force -ErrorAction Stop
                $restoredAny = $true
                $ops.Add([PSCustomObject]@{ Path = $targetPath; Name = $targetFileName; Value = $file; Status = "Restored" })
            } catch {
                $ops.Add([PSCustomObject]@{ Path = $targetPath; Name = $targetFileName; Value = $file; Status = "Error: $($_.Exception.Message)" })
            }
        } else {
            $ops.Add([PSCustomObject]@{ Path = $targetPath; Name = $targetFileName; Value = $file; Status = "Preview" })
        }
    }

    if ($restoredAny) {
        Stop-Process -Name "StartMenuExperienceHost" -Force -ErrorAction SilentlyContinue
    }

    return $ops.ToArray()
}

function Clear-StartMenuCloudStubs {
    <#
        .SYNOPSIS
            Cleans pre-installed cloud advertisement stubs and prevents silent download of promotional apps in the Start Menu.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$CleanLayout = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()

    # 1. Back up Start Menu layout first
    Backup-StartMenuLayout -WhatIf:$WhatIfPreference | Out-Null

    # 2. Disable Consumer Features & Cloud Content
    $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent" -Name "DisableWindowsConsumerFeatures" -Value 1 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent" -Name "DisableCloudOptimizedContent" -Value 1 -PropertyType "DWord" -WhatIf:$WhatIfPreference))

    # 3. Disable ContentDeliveryManager silent app installs & suggested content
    $cdmPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"
    $cdmKeys = @(
        "ContentDeliveryAllowed",
        "OemPreInstalledAppsEnabled",
        "PreInstalledAppsEnabled",
        "PreInstalledAppsEverEnabled",
        "SilentInstalledAppsEnabled",
        "SubscribedContent-310093Enabled",
        "SubscribedContent-338387Enabled",
        "SubscribedContent-338388Enabled",
        "SubscribedContent-338389Enabled",
        "SubscribedContent-353694Enabled",
        "SubscribedContent-353696Enabled",
        "SubscribedContent-353698Enabled",
        "SystemPaneSuggestionsEnabled"
    )

    foreach ($k in $cdmKeys) {
        $ops.Add((Set-TweakRegistryValue -Path $cdmPath -Name $k -Value 0 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    }

    # 4. Clean pinned stubs if requested
    if ($CleanLayout) {
        $localState = "$env:LOCALAPPDATA\Packages\Microsoft.Windows.StartMenuExperienceHost_cw5n1h2txyewy\LocalState"
        if (Test-Path $localState) {
            $stubs = Get-ChildItem -Path $localState -Filter "start*.bin" -ErrorAction SilentlyContinue
            foreach ($s in $stubs) {
                if ($PSCmdlet.ShouldProcess("Layout File: $($s.FullName)", "Reset pinned cloud stub layout")) {
                    try {
                        Remove-Item -Path $s.FullName -Force -ErrorAction SilentlyContinue
                        $ops.Add([PSCustomObject]@{ Path = $s.FullName; Name = $s.Name; Value = "Reset"; Status = "Success" })
                    } catch {
                        $ops.Add([PSCustomObject]@{ Path = $s.FullName; Name = $s.Name; Value = "Error"; Status = "Error: $($_.Exception.Message)" })
                    }
                }
            }
        }
    }

    return $ops.ToArray()
}

function Set-SafeServiceOptimization {
    <#
        .SYNOPSIS
            Safely optimizes non-essential background services (Xbox, Maps, RetailDemo, Wallet, Insider, WMP Sharing, RemoteRegistry, Fax, and optional hardware/location services) with snapshot backup.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableServices = $true,

        [Parameter(Mandatory = $false)]
        [bool]$IncludeRecommended = $true,

        [Parameter(Mandatory = $false)]
        [bool]$IncludeOptional = $false,

        [Parameter(Mandatory = $false)]
        [string[]]$ServiceNames,

        [Parameter(Mandatory = $false)]
        [string]$SnapshotPath
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()

    $recommendedServices = @(
        @{ Name = "XblAuthManager"; TargetStartup = "Manual" },
        @{ Name = "XblGameSave"; TargetStartup = "Manual" },
        @{ Name = "XboxNetApiSvc"; TargetStartup = "Manual" },
        @{ Name = "XboxGipSvc"; TargetStartup = "Manual" },
        @{ Name = "MapsBroker"; TargetStartup = "Manual" },
        @{ Name = "RetailDemo"; TargetStartup = "Disabled" },
        @{ Name = "WalletService"; TargetStartup = "Manual" },
        @{ Name = "wisvc"; TargetStartup = "Manual" },
        @{ Name = "WMPNetworkSvc"; TargetStartup = "Manual" },
        @{ Name = "Fax"; TargetStartup = "Manual" }
    )

    $optionalServices = @(
        @{ Name = "lfsvc"; TargetStartup = "Manual" },
        @{ Name = "WpcMonSvc"; TargetStartup = "Manual" }
    )

    $protectedServices = @(
        "WinDefend", "wuauserv", "AudioSrv", "AudioEndpointBuilder", "Dhcp", "Dnscache",
        "BFE", "mpssvc", "bthserv", "BTAGService", "BthAvctpSvc", "Spooler", "WSearch", "SysMain", "DoSvc", "BITS",
        "DPS", "CDPSvc", "WpnService", "fdPHost", "FDResPub", "AppXSvc", "msiserver", "VSS",
        "PlugPlay", "SCardSvr", "ScDeviceEnum", "PhoneSvc", "SensrSvc", "SensorDataService",
        "RemoteRegistry", "TermService", "UmRdpService", "SessionEnv", "WinRM", "RustDesk", "NHPortShare"
    )

    $targetList = [System.Collections.Generic.List[hashtable]]::new()
    $addedNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    if ($ServiceNames -and $ServiceNames.Count -gt 0) {
        $allMap = @{}
        foreach ($s in ($recommendedServices + $optionalServices)) { $allMap[$s.Name] = $s }
        foreach ($name in $ServiceNames) {
            if ($protectedServices -contains $name) { continue }
            if ($addedNames.Add($name)) {
                if ($allMap.ContainsKey($name)) {
                    $targetList.Add($allMap[$name])
                } else {
                    $targetList.Add(@{ Name = $name; TargetStartup = "Manual" })
                }
            }
        }
    } else {
        if ($IncludeRecommended) {
            foreach ($s in $recommendedServices) {
                if ($addedNames.Add($s.Name)) { $targetList.Add($s) }
            }
        }
        if ($IncludeOptional) {
            foreach ($s in $optionalServices) {
                if ($addedNames.Add($s.Name)) { $targetList.Add($s) }
            }
        }
    }

    $serviceBackupDir = Join-Path $env:LOCALAPPDATA "NHWinDebloater\Backups"
    if (-not (Test-Path $serviceBackupDir)) {
        New-Item -Path $serviceBackupDir -ItemType Directory -Force -ErrorAction SilentlyContinue | Out-Null
    }
    $timestamp = (Get-Date).ToString("yyyyMMdd_HHmmss")
    $serviceBackupFile = if (-not [string]::IsNullOrWhiteSpace($SnapshotPath)) {
        $SnapshotPath
    } else {
        Join-Path $serviceBackupDir "ServiceSnapshot_$timestamp.json"
    }
    $backupData = [System.Collections.Generic.List[PSCustomObject]]::new()

    foreach ($svcItem in $targetList) {
        $svcName = $svcItem.Name
        if ($protectedServices -contains $svcName) { continue }

        $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
        if ($svc) {
            $wmiSvc = Get-CimInstance -ClassName Win32_Service -Filter "Name='$svcName'" -ErrorAction SilentlyContinue
            $currentMode = if ($wmiSvc) { $wmiSvc.StartMode } else { "Unknown" }
            $backupData.Add([PSCustomObject]@{
                Name        = $svcName
                StartupType = $currentMode
            })

            $targetStartup = if ($DisableServices) { $svcItem.TargetStartup } else { "Automatic" }
            if ($PSCmdlet.ShouldProcess("Service: $svcName", "Set startup to $targetStartup")) {
                try {
                    if ($DisableServices -and $svc.Status -eq "Running") {
                        Stop-Service -Name $svcName -Force -ErrorAction SilentlyContinue
                    }
                    Set-Service -Name $svcName -StartupType $targetStartup -ErrorAction SilentlyContinue
                    $ops.Add([PSCustomObject]@{ Path = "Service:\$svcName"; Name = "StartupType"; Value = $targetStartup; Status = "Success" })
                } catch {
                    $ops.Add([PSCustomObject]@{ Path = "Service:\$svcName"; Name = "StartupType"; Value = $targetStartup; Status = "Error: $($_.Exception.Message)" })
                }
            } else {
                $ops.Add([PSCustomObject]@{ Path = "Service:\$svcName"; Name = "StartupType"; Value = $targetStartup; Status = "Preview" })
            }
        }
    }

    if ($backupData.Count -gt 0 -and -not $WhatIfPreference) {
        $backupData | ConvertTo-Json -Depth 3 | Set-Content -Path $serviceBackupFile -Encoding UTF8 -ErrorAction SilentlyContinue
    }

    return $ops.ToArray()
}

function Set-PowerOptionTweak {
    <#
        .SYNOPSIS
            Configures Advanced Power Options (Ultimate Performance, Classic Plans, Hidden Processor/USB/PCIe Attributes, and Hibernation) with snapshot backup.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$UnlockUltimatePerformance = $false,

        [Parameter(Mandatory = $false)]
        [bool]$UnhideClassicPlans = $false,

        [Parameter(Mandatory = $false)]
        [bool]$UnhidePowerAttributes = $false,

        [Parameter(Mandatory = $false)]
        [bool]$DisableHibernation = $false,

        [Parameter(Mandatory = $false)]
        [ValidateSet("AC", "DC", "Both")]
        [string]$PowerSource = "Both",

        [Parameter(Mandatory = $false)]
        [string]$SnapshotPath
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()

    # Capture current active scheme GUID for rollback
    $activeSchemeLine = (powercfg.exe /getactivescheme 2>$null) -join ""
    $prevGuid = $null
    if ($activeSchemeLine -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') {
        $prevGuid = $Matches[1]
    }

    $powerBackupDir = Join-Path $env:LOCALAPPDATA "NHWinDebloater\Backups"
    if (-not (Test-Path $powerBackupDir)) {
        New-Item -Path $powerBackupDir -ItemType Directory -Force -ErrorAction SilentlyContinue | Out-Null
    }
    $timestamp = (Get-Date).ToString("yyyyMMdd_HHmmss")
    $powerBackupFile = if (-not [string]::IsNullOrWhiteSpace($SnapshotPath)) {
        $SnapshotPath
    } else {
        Join-Path $powerBackupDir "PowerSnapshot_$timestamp.json"
    }
    $powExportFile = Join-Path $powerBackupDir "PowerScheme_$timestamp.pow"

    if (-not $WhatIfPreference) {
        if ($prevGuid) {
            try { powercfg.exe /export $powExportFile $prevGuid 2>$null | Out-Null } catch {}
        }
        $snapObj = [PSCustomObject]@{
            PreviousSchemeGuid = $prevGuid
            ExportedPowFile    = if (Test-Path $powExportFile) { $powExportFile } else { $null }
            PowerSource        = $PowerSource
            DisableHibernation = $DisableHibernation
            Timestamp          = $timestamp
        }
        $snapObj | ConvertTo-Json -Depth 3 | Set-Content -Path $powerBackupFile -Encoding UTF8 -ErrorAction SilentlyContinue
    }

    if ($UnlockUltimatePerformance) {
        if ($PSCmdlet.ShouldProcess("Power Plan: Ultimate Performance", "Duplicate and set active scheme")) {
            try {
                $dupOut = (powercfg.exe -duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61 2>&1) -join " "
                if ($dupOut -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') {
                    $newGuid = $Matches[1]
                    powercfg.exe /setactive $newGuid 2>$null
                }
                $ops.Add([PSCustomObject]@{ Path = "powercfg.exe"; Name = "UltimatePerformance"; Value = "Active"; Status = "Success" })
            } catch {
                $ops.Add([PSCustomObject]@{ Path = "powercfg.exe"; Name = "UltimatePerformance"; Value = "Active"; Status = "Error: $($_.Exception.Message)" })
            }
        } else {
            $ops.Add([PSCustomObject]@{ Path = "powercfg.exe"; Name = "UltimatePerformance"; Value = "Active"; Status = "Preview" })
        }
    }

    if ($UnhideClassicPlans) {
        if ($PSCmdlet.ShouldProcess("Power Plans: High Performance & Power Saver", "Unhide classic power schemes")) {
            try {
                $existingList = (powercfg.exe /list 2>$null) -join "`n"
                if ($existingList -notmatch '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c') {
                    powercfg.exe -duplicatescheme 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c 2>$null | Out-Null
                }
                if ($existingList -notmatch 'a1841308-3541-4fab-bc81-f71556f20b4a') {
                    powercfg.exe -duplicatescheme a1841308-3541-4fab-bc81-f71556f20b4a 2>$null | Out-Null
                }
                $ops.Add([PSCustomObject]@{ Path = "powercfg.exe"; Name = "ClassicPowerPlans"; Value = "Unhidden"; Status = "Success" })
            } catch {
                $ops.Add([PSCustomObject]@{ Path = "powercfg.exe"; Name = "ClassicPowerPlans"; Value = "Unhidden"; Status = "Error: $($_.Exception.Message)" })
            }
        } else {
            $ops.Add([PSCustomObject]@{ Path = "powercfg.exe"; Name = "ClassicPowerPlans"; Value = "Unhidden"; Status = "Preview" })
        }
    }

    if ($UnhidePowerAttributes) {
        $attrPaths = @(
            "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\54533251-82be-4824-96c1-47b60b740d00\be337238-0d82-4146-a960-4f3749d470c7",
            "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\2a737441-1930-4402-8d77-b2bebba308a3\48e6b7a6-50f5-4782-a5d4-53bb8f07e226",
            "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\501a4d13-42af-4429-9fd1-a8218c268e20\ee12f906-d277-404b-b6da-e5fa1a576df5"
        )
        foreach ($ap in $attrPaths) {
            $ops.Add((Set-TweakRegistryValue -Path $ap -Name "Attributes" -Value 2 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        }
    }

    if ($DisableHibernation) {
        $ops.Add((Set-HibernationStorageTweak -DisableHibernation $true -WhatIf:$WhatIfPreference))
    }

    return $ops.ToArray()
}

function Restore-PowerOptions {
    <#
        .SYNOPSIS
            Restores the previous active Windows power plan, hidden attribute states, and hibernation from snapshot.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [string]$SnapshotPath
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $powerBackupDir = Join-Path $env:LOCALAPPDATA "NHWinDebloater\Backups"

    if ([string]::IsNullOrWhiteSpace($SnapshotPath) -and (Test-Path $powerBackupDir)) {
        $latest = Get-ChildItem -Path $powerBackupDir -Filter "PowerSnapshot_*.json" -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending |
            Select-Object -First 1
        if ($latest) { $SnapshotPath = $latest.FullName }
    }

    $snapData = $null
    if ($SnapshotPath -and (Test-Path $SnapshotPath)) {
        try {
            $snapData = Get-Content -Path $SnapshotPath -Raw -Encoding UTF8 | ConvertFrom-Json
        } catch {
            Write-Warning "Could not parse power snapshot: $SnapshotPath"
        }
    }

    $restoreGuid = if ($snapData -and $snapData.PreviousSchemeGuid) { $snapData.PreviousSchemeGuid } else { "381b4222-f694-41f0-9685-ff5bb260df2e" }
    if ($PSCmdlet.ShouldProcess("Active Power Plan: $restoreGuid", "Restore previous power scheme")) {
        try {
            if ($snapData -and $snapData.ExportedPowFile -and (Test-Path $snapData.ExportedPowFile)) {
                powercfg.exe /import $snapData.ExportedPowFile $restoreGuid 2>$null | Out-Null
            }
            powercfg.exe /setactive $restoreGuid 2>$null
            $ops.Add([PSCustomObject]@{ Path = "powercfg.exe"; Name = "ActiveScheme"; Value = $restoreGuid; Status = "Restored" })
        } catch {
            $ops.Add([PSCustomObject]@{ Path = "powercfg.exe"; Name = "ActiveScheme"; Value = $restoreGuid; Status = "Error: $($_.Exception.Message)" })
        }
    } else {
        $ops.Add([PSCustomObject]@{ Path = "powercfg.exe"; Name = "ActiveScheme"; Value = $restoreGuid; Status = "Preview" })
    }

    $attrPaths = @(
        "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\54533251-82be-4824-96c1-47b60b740d00\be337238-0d82-4146-a960-4f3749d470c7",
        "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\2a737441-1930-4402-8d77-b2bebba308a3\48e6b7a6-50f5-4782-a5d4-53bb8f07e226",
        "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\501a4d13-42af-4429-9fd1-a8218c268e20\ee12f906-d277-404b-b6da-e5fa1a576df5"
    )
    foreach ($ap in $attrPaths) {
        $ops.Add((Set-TweakRegistryValue -Path $ap -Name "Attributes" -Value 1 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    }

    if ($snapData -and $snapData.DisableHibernation) {
        $ops.Add((Set-HibernationStorageTweak -DisableHibernation $false -WhatIf:$WhatIfPreference))
    }

    return $ops.ToArray()
}

function Restore-ServiceOptimization {
    <#
        .SYNOPSIS
            Restores background services to their previous startup types from a service snapshot or defaults.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [string]$SnapshotPath
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $serviceBackupDir = Join-Path $env:LOCALAPPDATA "NHWinDebloater\Backups"

    $serviceEntries = @()
    if ([string]::IsNullOrWhiteSpace($SnapshotPath) -and (Test-Path $serviceBackupDir)) {
        $latest = Get-ChildItem -Path $serviceBackupDir -Filter "ServiceSnapshot_*.json" -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending |
            Select-Object -First 1
        if ($latest) { $SnapshotPath = $latest.FullName }
    }

    if ($SnapshotPath -and (Test-Path $SnapshotPath)) {
        try {
            $serviceEntries = Get-Content -Path $SnapshotPath -Raw -Encoding UTF8 | ConvertFrom-Json
        } catch {
            Write-Warning "Could not parse service snapshot: $SnapshotPath"
        }
    }

    if ($serviceEntries.Count -eq 0) {
        $serviceEntries = @(
            [PSCustomObject]@{ Name = "DiagTrack"; StartupType = "Automatic" },
            [PSCustomObject]@{ Name = "dmwappushservice"; StartupType = "Manual" },
            [PSCustomObject]@{ Name = "RetailDemo"; StartupType = "Manual" },
            [PSCustomObject]@{ Name = "MapsBroker"; StartupType = "Automatic" },
            [PSCustomObject]@{ Name = "WerSvc"; StartupType = "Manual" },
            [PSCustomObject]@{ Name = "wisvc"; StartupType = "Manual" },
            [PSCustomObject]@{ Name = "Fax"; StartupType = "Manual" },
            [PSCustomObject]@{ Name = "PhoneSvc"; StartupType = "Manual" }
        )
    }

    foreach ($entry in $serviceEntries) {
        $svcName = $entry.Name
        $targetMode = switch ($entry.StartupType) {
            "Auto" { "Automatic" }
            "Automatic" { "Automatic" }
            "Manual" { "Manual" }
            "Disabled" { "Disabled" }
            default { "Manual" }
        }

        if ($PSCmdlet.ShouldProcess("Service: $svcName", "Restore startup type to $targetMode")) {
            try {
                $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
                if ($svc) {
                    Set-Service -Name $svcName -StartupType $targetMode -ErrorAction SilentlyContinue
                    $ops.Add([PSCustomObject]@{ Path = "Service:\$svcName"; Name = "StartupType"; Value = $targetMode; Status = "Restored" })
                }
            } catch {
                $ops.Add([PSCustomObject]@{ Path = "Service:\$svcName"; Name = "StartupType"; Value = $targetMode; Status = "Error: $($_.Exception.Message)" })
            }
        } else {
            $ops.Add([PSCustomObject]@{ Path = "Service:\$svcName"; Name = "StartupType"; Value = $targetMode; Status = "Preview" })
        }
    }

    return $ops.ToArray()
}

function Mount-DefaultUserHive {
    <#
        .SYNOPSIS
            Safely mounts the Windows Default User profile hive (C:\Users\Default\NTUSER.DAT)
            under HKLM\NHDefaultUser for Sysprep image preparation and new account inheritance.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([bool])]
    param(
        [string]$HivePath = "C:\Users\Default\NTUSER.DAT",
        [string]$KeyName = "NHDefaultUser"
    )

    if (-not (Test-Path -Path $HivePath)) {
        Write-Warning "Default user profile hive was not found at '$HivePath'."
        return $false
    }

    if ($PSCmdlet.ShouldProcess("Hive: $HivePath -> HKLM\$KeyName", "Mount Registry Hive")) {
        try {
            $regPath = "HKLM:\$KeyName"
            if (Test-Path -Path $regPath) {
                Write-Verbose "Registry hive HKLM\$KeyName is already mounted."
                return $true
            }

            $output = reg load "HKLM\$KeyName" $HivePath 2>&1
            if ($LASTEXITCODE -eq 0) {
                Write-Verbose "Successfully mounted Default User hive under HKLM\$KeyName."
                return $true
            }
            else {
                Write-Warning "Failed to mount Default User hive: $output"
                return $false
            }
        }
        catch {
            Write-Warning "Exception encountered while mounting Default User hive: $($_.Exception.Message)"
            return $false
        }
    }
    return $true
}

function Dismount-DefaultUserHive {
    <#
        .SYNOPSIS
            Safely dismounts the Windows Default User profile hive from HKLM\NHDefaultUser,
            running explicit garbage collection passes to release open file handles.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([bool])]
    param(
        [string]$KeyName = "NHDefaultUser"
    )

    if ($PSCmdlet.ShouldProcess("HKLM\$KeyName", "Dismount Registry Hive")) {
        try {
            # Force GC and flush handles before unload to prevent error 5 (Access Denied / File In Use)
            [System.GC]::Collect()
            [System.GC]::WaitForPendingFinalizers()
            Start-Sleep -Milliseconds 150

            $output = reg unload "HKLM\$KeyName" 2>&1
            if ($LASTEXITCODE -eq 0) {
                Write-Verbose "Successfully dismounted Default User hive from HKLM\$($KeyName). Result: $output"
                return $true
            }
            else {
                # Retry once after another GC collection
                [System.GC]::Collect()
                [System.GC]::WaitForPendingFinalizers()
                Start-Sleep -Milliseconds 300
                $retryOutput = reg unload "HKLM\$KeyName" 2>&1
                if ($LASTEXITCODE -eq 0) {
                    Write-Verbose "Successfully dismounted Default User hive on retry."
                    return $true
                }
                Write-Warning "Failed to dismount Default User hive: $retryOutput"
                return $false
            }
        }
        catch {
            Write-Warning "Exception encountered while dismounting Default User hive: $($_.Exception.Message)"
            return $false
        }
    }
    return $true
}

function Set-EdgeAdsTweak {
    <#
        .SYNOPSIS
            Disables Microsoft Edge newsfeed, shopping assistant, sidebar promos, and recommendations.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$Disable = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $val = if ($Disable) { 0 } else { 1 }
    foreach ($edgePath in @("HKLM:\SOFTWARE\Policies\Microsoft\Edge", "HKCU:\Software\Policies\Microsoft\Edge")) {
        foreach ($propName in @("HubsSidebarEnabled", "NewTabPageContentEnabled", "EdgeShoppingAssistantEnabled", "ShowRecommendationsEnabled", "PersonalizationReportingEnabled")) {
            $ops.Add((Set-TweakRegistryValue -Path $edgePath -Name $propName -Value $val -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        }
    }
    return $ops.ToArray()
}

function Set-BackgroundAppsTweak {
    <#
        .SYNOPSIS
            Disables UWP/Store background app wakeups to reduce RAM usage and battery drain without affecting Win32 apps or OS services.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$Disable = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $globalDisabled = if ($Disable) { 1 } else { 0 }
    $bgToggle = if ($Disable) { 0 } else { 1 }
    $policyVal = if ($Disable) { 2 } else { 0 }

    $ops.Add((Set-TweakRegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications" -Name "GlobalUserDisabled" -Value $globalDisabled -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Search" -Name "BackgroundAppGlobalToggle" -Value $bgToggle -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy" -Name "LetAppsRunInBackground" -Value $policyVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    return $ops.ToArray()
}

Export-ModuleMember -Function Set-ConsumerFeatureTweak, Set-LockScreenTweak, Set-ClassicContextMenuTweak, Set-MousePrecisionTweak, Set-StickyKeysTweak, Set-FastStartupTweak, Set-StorageSenseTweak, Set-WindowsUpdatePolicyTweak, Set-OptionalFeatureState, Set-GameDVRPlaybackTweak, Set-DeliveryOptimizationTweak, Set-TelemetryServiceTweak, Set-StartMenuRecommendedTweak, Set-EdgeBackgroundTweak, Set-EdgeAdsTweak, Set-BackgroundAppsTweak, Set-TelemetryScheduledTasksTweak, Set-HibernationStorageTweak, Set-MultitaskingTweak, Set-SettingsHomeTweak, Set-BitLockerAutoEncryptTweak, Set-WindowsSpotlightTweak, Set-PowerOptionTweak, Restore-PowerOptions, Set-CopilotAITweak, Set-RecallAITweak, Set-ApplicationAITweak, Get-DebloatSafetyImpact, New-DebloatRestorePoint, Export-RegistrySnapshot, Restore-RegistrySnapshot, Remove-OneDriveDeep, Backup-StartMenuLayout, Restore-StartMenuLayout, Clear-StartMenuCloudStubs, Set-SafeServiceOptimization, Restore-ServiceOptimization, Mount-DefaultUserHive, Dismount-DefaultUserHive
