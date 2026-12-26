<#
    .SYNOPSIS
        NH Win Debloater - System Tweaks & Recovery Engine
    .DESCRIPTION
        Disables Windows consumer features and promotional lock screen ads,
        manages classic context menu, mouse precision, sticky keys, fast startup,
        storage sense, Windows Update reboot policies, and optional Windows features
        (Sandbox, WSL), creates System Restore Points, and loads the profile for new
        accounts. Registry values are written by RegistryProvider.psm1, which records them for undo.
    .MODULEVERSION
        1.4.0
#>

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSProvideCommentHelp', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingEmptyCatchBlock', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '', Justification = 'WhatIf is passed on to Set-RecordedRegistryValue, which calls ShouldProcess')]
param()

# Import what is missing, so this module works whichever module is loaded first
foreach ($dependency in @{ RegistryProvider = "Set-RecordedRegistryValue"; ServiceProvider = "Set-SafeServiceState"; TaskProvider = "Set-ScheduledTaskEnabledState" }.GetEnumerator()) {
    if (-not (Test-Path -Path "function:$($dependency.Value)")) {
        Import-Module (Join-Path $PSScriptRoot "$($dependency.Key).psm1") -Global
    }
}

$script:EnterpriseOnlyNote = "Windows Home and Pro ignore this policy; the per-user values do the work there."

function Set-TweakRegistryValue {
    # Kept as the name every tweak uses; Set-RecordedRegistryValue does the work
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [object]$Value,

        [ValidateSet("DWord", "String", "Binary", "MultiString", "ExpandString", "QWord")]
        [string]$PropertyType = "DWord",

        [string]$Category
    )
    return Set-RecordedRegistryValue -Path $Path -Name $Name -Value $Value -PropertyType $PropertyType -Category $Category -WhatIf:$WhatIfPreference
}

function Add-ResultNote {
    # Adds a plain remark to tweak results, for example when Windows only partly supports the value
    param([object[]]$Result, [string]$Note)
    foreach ($row in $Result) {
        $text = (@($row.Message, $Note) | Where-Object { $_ }) -join " "
        $row | Add-Member -MemberType NoteProperty -Name Message -Value $text -Force
    }
}

function Test-CurrentUserScope {
    return ($env:NH_DEBLOAT_TARGET_SCOPE -eq "CurrentUser")
}

function Set-ConsumerFeatureTweak {
    <#
        .SYNOPSIS
            Disables Windows consumer features and silent background app installations.
        .DESCRIPTION
            ContentDeliveryAllowed is left alone, because Windows Spotlight pictures use the same service.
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

    foreach ($policy in @("DisableWindowsConsumerFeatures", "DisableCloudOptimizedContent")) {
        $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent" -Name $policy -Value $cloudPolicyVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    }
    if (-not (Test-EnterpriseEdition)) { Add-ResultNote -Result $ops -Note $script:EnterpriseOnlyNote }

    $cdmPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"
    foreach ($valueName in @("OemPreInstalledAppsEnabled", "PreInstalledAppsEnabled", "SilentInstalledAppsEnabled")) {
        $ops.Add((Set-TweakRegistryValue -Path $cdmPath -Name $valueName -Value $cdmVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    }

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

    $rootClsid = "HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}"
    if ($EnableClassic) {
        return (Set-TweakRegistryValue -Path "$rootClsid\InprocServer32" -Name "(Default)" -Value "" -PropertyType "String" -WhatIf:$WhatIfPreference)
    }
    return (Remove-RecordedRegistryKey -Path $rootClsid -Category "Shell" -WhatIf:$WhatIfPreference)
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

function Get-LatestRestorePoint {
    # Newest restore point as SequenceNumber and Time, or nothing. Throws without administrator rights.
    $point = @(Get-ComputerRestorePoint -ErrorAction Stop | Sort-Object -Property SequenceNumber -Descending)[0]
    if (-not $point) { return }
    $time = if ($point.CreationTime -is [datetime]) { $point.CreationTime } else { [System.Management.ManagementDateTimeConverter]::ToDateTime($point.CreationTime) }
    return [PSCustomObject]@{ SequenceNumber = [int]$point.SequenceNumber; Time = $time }
}

function New-DebloatRestorePoint {
    <#
        .SYNOPSIS
            Creates a System Restore checkpoint before applying modifications and checks that it really exists.
        .DESCRIPTION
            Status is Success (a new point exists), Existing (Windows made none because there is one from the
            last 24 hours, see Message and RestorePointTime), Preview, or Error with the reason in Message.
            OnWait runs about five times a second while waiting, so a window can stay responsive.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $false)]
        [string]$Description = "NH Win Debloater Pre-Debloat Checkpoint",

        [Parameter(Mandatory = $false)]
        [int]$TimeoutSeconds = 150,

        [Parameter(Mandatory = $false)]
        [scriptblock]$OnWait
    )

    $result = [PSCustomObject]@{
        Status           = "Preview"
        Description      = $Description
        Timestamp        = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
        Message          = "System restore point '$Description' would be created."
        RestorePointTime = $null
    }
    if (-not $PSCmdlet.ShouldProcess("System Restore Point", "Create checkpoint: '$Description'")) { return $result }

    $job = $null
    $problem = ""
    try {
        $before = Get-LatestRestorePoint
        $lastNumber = if ($before) { $before.SequenceNumber } else { 0 }

        $job = Start-Job -ScriptBlock {
            Checkpoint-Computer -Description $using:Description -RestorePointType "MODIFY_SETTINGS" -ErrorAction Stop
        }
        $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
        while ($job.State -in @("NotStarted", "Running") -and (Get-Date) -lt $deadline) {
            Start-Sleep -Milliseconds 200
            if ($OnWait) { & $OnWait | Out-Null }
        }
        if ($job.State -in @("NotStarted", "Running")) {
            $problem = "Windows did not finish the restore point within $TimeoutSeconds seconds."
        }
        else {
            try { $null = Receive-Job -Job $job -ErrorAction Stop -WarningAction SilentlyContinue }
            catch { $problem = $_.Exception.Message }
        }

        # What counts is the list of restore points, not whether the command complained
        $after = Get-LatestRestorePoint
        if ($after -and $after.SequenceNumber -gt $lastNumber) {
            $result.Status = "Success"
            $result.Message = "Restore point created."
            $result.RestorePointTime = $after.Time
        }
        elseif ($after -and $after.Time -gt (Get-Date).AddHours(-24)) {
            $result.Status = "Existing"
            $result.Message = "Windows already has a restore point from $($after.Time.ToString('yyyy-MM-dd HH:mm')); no new one was made."
            $result.RestorePointTime = $after.Time
        }
        else {
            $result.Status = "Error"
            $result.Message = if ($problem) { $problem } else { "Windows made no restore point. Check that System Protection is on for the Windows drive." }
        }
    }
    catch {
        $result.Status = "Error"
        $result.Message = $_.Exception.Message
    }
    finally {
        if ($job) {
            Stop-Job -Job $job -ErrorAction SilentlyContinue
            Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
        }
    }
    return $result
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

    # Checked before it gets its final name, so a full disk cannot leave a useless snapshot behind
    $tempFile = "$snapshotFile.tmp"
    ConvertTo-Json -InputObject $snapshotData.ToArray() -Depth 4 | Set-Content -Path $tempFile -Encoding UTF8 -ErrorAction Stop
    $saved = Get-Content -Path $tempFile -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
    if (@($saved).Count -ne $snapshotData.Count) { throw "The registry snapshot could not be saved completely." }
    Move-Item -Path $tempFile -Destination $snapshotFile -Force -ErrorAction Stop
    return $snapshotFile
}

function Restore-RegistrySnapshot {
    <#
        .SYNOPSIS
            Restores registry values from a snapshot file of an older version.
        .DESCRIPTION
            Such a file holds every value of whole keys. Only values this tool is known to write are restored;
            the others are the user's own and are counted in one 'Skipped' row. Values that did not exist when the
            snapshot was made are not in the file and cannot be removed with it; Undo-DebloatSession can do that.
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
    $filterCategories = ($Categories -and $Categories -notcontains "All" -and $Categories -notcontains "Tweaks")
    $foreignCount = 0

    foreach ($entry in $data) {
        if (-not (Test-KnownTweakValue -Path $entry.Path -Name $entry.Name)) {
            $foreignCount++
            continue
        }
        $category = Get-ChangeCategory -Path $entry.Path -Name $entry.Name
        if ($filterCategories -and $Categories -notcontains $category) { continue }

        # The oldest snapshots have no type
        $kind = [string]$entry.PropertyType
        if (-not $kind -or $kind -eq "Unknown") { $kind = if ($entry.Value -is [int]) { "DWord" } else { "String" } }

        $apply = $PSCmdlet.ShouldProcess("Registry Key: $($entry.Path), Name: $($entry.Name)", "Restore previous value: $($entry.Value)")
        $previous = [PSCustomObject]@{ Path = $entry.Path; Name = $entry.Name; Existed = $true; Value = $entry.Value; ValueKind = $kind }
        $restored = Restore-TypedRegistryEntry -PreviousState $previous -Confirm:$false -WhatIf:(-not $apply)
        $results.Add([PSCustomObject]@{
                Path     = $entry.Path
                Name     = $entry.Name
                Value    = $entry.Value
                Category = $category
                Status   = $restored.Status
            })
    }

    if ($foreignCount -gt 0 -and -not $filterCategories) {
        $results.Add([PSCustomObject]@{
                Path     = $SnapshotPath
                Name     = ""
                Value    = $null
                Category = "Other"
                Status   = "Skipped ($foreignCount values that this tool does not write were left alone)"
            })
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

    # Windows defaults: DiagTrack starts automatically, dmwappushservice on demand
    foreach ($service in @(@{ Name = "DiagTrack"; Default = "Automatic" }, @{ Name = "dmwappushservice"; Default = "Manual" })) {
        $startType = if ($DisableServices) { "Disabled" } else { $service.Default }
        Set-RecordedServiceStart -ServiceName $service.Name -StartType $startType -Category "Privacy" -WhatIf:$WhatIfPreference
    }
}

function Set-RecordedServiceStart {
    # Set-SafeServiceState with the result shape that the tweaks use
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([string]$ServiceName, [string]$StartType, [string]$Category)

    $status = "Skipped (CurrentUser scope)"
    if (-not (Test-CurrentUserScope)) {
        $status = (Set-SafeServiceState -ServiceName $ServiceName -TargetStartType $StartType -Category $Category -Confirm:$false -WhatIf:$WhatIfPreference).Status
        if ($status -eq "NotFound") { $status = "Skipped (Not Found)" }
        elseif ($status -eq "SkippedProtected") { $status = "Skipped (Protected)" }
    }
    return [PSCustomObject]@{ Path = "Service:\$ServiceName"; Name = "StartupType"; Value = $StartType; Status = $status }
}

function Set-StartMenuRecommendedTweak {
    <#
        .SYNOPSIS
            Hides the Recommended section, app-launch tracking and account notices in the Windows 11 Start Menu.
        .DESCRIPTION
            HideRecommendedSection exists as a machine and as a user policy. For 'all users' the machine policy is
            used, otherwise the user policy, so only the selected account or only new accounts are changed.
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
    $policyPath = if ($env:NH_DEBLOAT_TARGET_SCOPE -in @("CurrentUser", "DefaultUser")) {
        "HKCU:\Software\Policies\Microsoft\Windows\Explorer"
    } else {
        "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer"
    }

    $ops.Add((Set-TweakRegistryValue -Path $policyPath -Name "HideRecommendedSection" -Value $recVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    foreach ($valueName in @("Start_TrackProgs", "Start_AccountNotifications")) {
        $ops.Add((Set-TweakRegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name $valueName -Value $trackVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    }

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
        .DESCRIPTION
            The Compatibility Appraiser is matched by the start of its name, because newer Windows 11 builds call it
            'Microsoft Compatibility Appraiser Exp'. Tasks belong to the whole PC, so 'current user' skips them.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableTasks = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $action = if ($DisableTasks) { "Disable Task" } else { "Enable Task" }
    $tasks = @(
        @{ Path = "\Microsoft\Windows\Customer Experience Improvement Program\"; Name = "Consolidator" },
        @{ Path = "\Microsoft\Windows\Application Experience\"; Name = "Microsoft Compatibility Appraiser*" },
        @{ Path = "\Microsoft\Windows\Application Experience\"; Name = "ProgramDataUpdater" }
    )

    foreach ($t in $tasks) {
        if (Test-CurrentUserScope) {
            $ops.Add([PSCustomObject]@{ Path = $t.Path; Name = $t.Name; Value = $action; Status = "Skipped (CurrentUser scope)" })
            continue
        }
        $found = @(Get-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction SilentlyContinue)
        if ($found.Count -eq 0) {
            $ops.Add([PSCustomObject]@{ Path = $t.Path; Name = $t.Name; Value = $action; Status = "Skipped (Not Found)" })
        }
        foreach ($task in $found) {
            $change = if ($DisableTasks) {
                Disable-TelemetryScheduledTask -TaskPath $t.Path -TaskName $task.TaskName -Confirm:$false -WhatIf:$WhatIfPreference
            } else {
                Set-ScheduledTaskEnabledState -TaskPath $t.Path -TaskName $task.TaskName -Enabled $true -Confirm:$false -WhatIf:$WhatIfPreference
            }
            $ops.Add([PSCustomObject]@{ Path = $t.Path; Name = $task.TaskName; Value = $action; Status = $change.Status })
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
            $process = Start-Process -FilePath "powercfg.exe" -ArgumentList $arg -NoNewWindow -Wait -PassThru -ErrorAction Stop
            if ($process.ExitCode -ne 0) { throw "powercfg returned $($process.ExitCode)." }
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
            Turns off Windows 11 Snap Assist suggestions, snap groups and the snap bar.
        .DESCRIPTION
            The layout popup on the maximize button has its own option (DisableSnapFlyout) and Alt+Tab is not changed.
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

    foreach ($valueName in @("SnapAssist", "EnableTaskGroups", "EnableSnapBar")) {
        $ops.Add((Set-TweakRegistryValue -Path $advPath -Name $valueName -Value $val -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    }

    return $ops.ToArray()
}

function Set-SettingsHomeTweak {
    <#
        .SYNOPSIS
            Turns off suggested content in the Windows Settings app.
        .DESCRIPTION
            The Home page itself stays. Microsoft documents no value that removes its cards, so none is written.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableHomeRecommendations = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $cdmPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"
    $val = if ($DisableHomeRecommendations) { 0 } else { 1 }

    foreach ($valueName in @("SubscribedContent-338393Enabled", "SubscribedContent-353694Enabled", "SubscribedContent-353696Enabled")) {
        $ops.Add((Set-TweakRegistryValue -Path $cdmPath -Name $valueName -Value $val -PropertyType "DWord" -WhatIf:$WhatIfPreference))
    }
    Add-ResultNote -Result $ops -Note "Suggested content is off; the Settings Home page itself stays."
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
    if (-not (Test-EnterpriseEdition)) { Add-ResultNote -Result $ops -Note $script:EnterpriseOnlyNote }
    $ops.Add((Set-TweakRegistryValue -Path $cdmPath -Name "RotatingLockScreenEnabled" -Value $cdmVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))

    return $ops.ToArray()
}

function Set-CopilotAITweak {
    <#
        .SYNOPSIS
            Disables the old Windows Copilot sidebar and taskbar button, and optionally removes the Copilot app.
        .DESCRIPTION
            Microsoft's TurnOffWindowsCopilot policy does not cover the current Copilot app; only removing it does.
            The app is removed through Remove-DebloatApp for the selected scope.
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

    # Removing only the app must not switch the policy back on
    if ($DisableCopilot -or -not $RemoveAppxPackage) {
        $copilotVal = if ($DisableCopilot) { 1 } else { 0 }
        $btnVal = if ($DisableCopilot) { 0 } else { 1 }
        $ops.Add((Set-TweakRegistryValue -Path "HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot" -Name "TurnOffWindowsCopilot" -Value $copilotVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot" -Name "TurnOffWindowsCopilot" -Value $copilotVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        $ops.Add((Set-TweakRegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "ShowCopilotButton" -Value $btnVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        Add-ResultNote -Result $ops -Note "Covers the old Copilot sidebar and button, not the Copilot app."
    }

    if ($RemoveAppxPackage -and -not $env:NH_DEBLOAT_TARGET_SCOPE) {
        # Never guess for whom an app should be removed
        $ops.Add([PSCustomObject]@{ Path = "AppX"; Name = "Microsoft.Copilot"; Value = "Removed"; Status = "Skipped (no target scope selected)" })
    } elseif ($RemoveAppxPackage) {
        if (-not (Test-Path -Path "function:Remove-DebloatApp")) {
            Import-Module (Join-Path $PSScriptRoot "AppManager.psm1") -Global
        }
        $presetsPath = Join-Path (Split-Path -Parent $PSScriptRoot) "Presets"
        foreach ($removal in @(Remove-DebloatApp -AppIdList @("Microsoft.Copilot") -TargetScope $env:NH_DEBLOAT_TARGET_SCOPE -PresetsPath $presetsPath -Confirm:$false -WhatIf:$WhatIfPreference)) {
            $status = switch -Wildcard ($removal.Status) {
                "Failed" { "Error: $($removal.Message)" }
                "Partial" { "Error: only partly removed. $($removal.Message)" }
                default { $removal.Status }
            }
            $ops.Add([PSCustomObject]@{ Path = "AppX"; Name = $removal.AppId; Value = "Removed"; Status = $status; Message = $removal.Message; Removal = $removal })
        }
    }

    return $ops.ToArray()
}

function Set-RecallAITweak {
    <#
        .SYNOPSIS
            Disables Windows Recall snapshots and Click to Do on Copilot+ PCs.
        .DESCRIPTION
            Windows deletes snapshots that were already saved as soon as Recall is disabled; undo cannot bring them back.
            Microsoft currently documents DisableClickToDo for Windows Insider builds only.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$DisableRecall = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $aiVal = if ($DisableRecall) { 1 } else { 0 }

    foreach ($root in @("HKLM:\SOFTWARE", "HKCU:\Software")) {
        foreach ($policy in @("DisableAIDataAnalysis", "DisableClickToDo")) {
            $ops.Add((Set-TweakRegistryValue -Path "$root\Policies\Microsoft\Windows\WindowsAI" -Name $policy -Value $aiVal -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        }
    }
    if ($DisableRecall) { Add-ResultNote -Result $ops -Note "Recall snapshots already saved are deleted for good. Click to Do is documented for Insider builds only." }

    return $ops.ToArray()
}

function Set-ApplicationAITweak {
    <#
        .SYNOPSIS
            Disables integrated AI features in Microsoft Edge, Paint and Notepad.
        .DESCRIPTION
            The Paint and Notepad policies are machine-wide. Paint needs build 22621.4870 or 26100.3360 and is documented
            for Pro and above; Notepad needs version 11.2503.16.0.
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
        foreach ($policy in @("HubsSidebarEnabled", "ComposeInlineEnabled")) {
            $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Edge" -Name $policy -Value 0 -PropertyType "DWord" -Category "AI" -WhatIf:$WhatIfPreference))
        }
        Add-ResultNote -Result $ops -Note "The Copilot icon in Edge can stay; turn it off in Edge under Settings > Copilot and sidebar."
    }

    if ($DisablePaintAI) {
        foreach ($policy in @("DisableCocreator", "DisableGenerativeFill", "DisableImageCreator")) {
            $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint" -Name $policy -Value 1 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        }
    }

    if ($DisableNotepadAI) {
        $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\WindowsNotepad" -Name "DisableAIFeatures" -Value 1 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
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
        [hashtable]$TweakFlags = @{},

        # Recommendation of every selected app: safe, optional or unsafe
        [Parameter(Mandatory = $false)]
        [string[]]$SelectedAppTier = @()
    )

    $highImpactKeys = @("WindowsSandbox", "WSL")
    $cautionKeys = @("TelemetryService", "Hibernation", "FastStartup", "StorageSense", "SafeServicesOptional", "PowerUltimate",
        "BackgroundApps", "ClearStartPins", "ScheduledTasks", "StartRecommended", "RecallAI", "StickyKeys", "MousePrecision",
        "Notifications", "Location", "BitLocker", "DriverUpdates", "LockScreen")

    $hasHigh = @($SelectedAppTier | Where-Object { $_ -in @("unsafe", "high") }).Count -gt 0
    $hasCaution = @($SelectedAppTier | Where-Object { $_ -in @("optional", "caution", "moderate") }).Count -gt 0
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
            Description   = "Includes apps or features that you may rely on. Check the list before you continue."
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
            Description   = "Some selected items change how Windows or your apps behave. Check the list before you continue."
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

function Get-StartMenuStateFolder {
    return "$env:LOCALAPPDATA\Packages\Microsoft.Windows.StartMenuExperienceHost_cw5n1h2txyewy\LocalState"
}

function Get-StartMenuBackupFolder {
    return (Join-Path $env:LOCALAPPDATA "NHWinDebloater\Backups\StartMenu")
}

function Backup-StartMenuLayout {
    <#
        .SYNOPSIS
            Backs up the Windows Start Menu pinned layout files (start.bin and start2.bin). Throws if a copy is not identical.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory = $false)]
        [string]$BackupDirectory
    )

    if ([string]::IsNullOrWhiteSpace($BackupDirectory)) { $BackupDirectory = Get-StartMenuBackupFolder }
    $timestamp = (Get-Date).ToString("yyyyMMdd_HHmmssfff")
    $backedFiles = [System.Collections.Generic.List[string]]::new()

    foreach ($bin in @(Get-ChildItem -Path (Get-StartMenuStateFolder) -Filter "start*.bin" -ErrorAction SilentlyContinue)) {
        $dest = Join-Path $BackupDirectory "$($bin.BaseName)_$timestamp$($bin.Extension)"
        if ($PSCmdlet.ShouldProcess($dest, "Backup Start Menu layout $($bin.Name)")) {
            if (-not (Test-Path $BackupDirectory)) {
                New-Item -Path $BackupDirectory -ItemType Directory -Force -ErrorAction Stop | Out-Null
            }
            Copy-Item -Path $bin.FullName -Destination $dest -Force -ErrorAction Stop
            if ((Get-FileHash -Path $dest).Hash -ne (Get-FileHash -Path $bin.FullName).Hash) {
                throw "The backup of '$($bin.Name)' is not identical to the original."
            }
            $backedFiles.Add($dest)
        }
    }

    return $backedFiles.ToArray()
}

function Restore-StartMenuLayout {
    <#
        .SYNOPSIS
            Restores the Windows Start Menu pinned layout from a backup.
        .DESCRIPTION
            Without BackupFile the first backup is used: later ones were made after the pins had already been reset.
            The pins of today are backed up before they are replaced.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [string]$BackupFile
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $backupDir = Get-StartMenuBackupFolder
    $filesToRestore = [System.Collections.Generic.List[string]]::new()

    if (-not [string]::IsNullOrWhiteSpace($BackupFile)) {
        if (Test-Path $BackupFile) { $filesToRestore.Add($BackupFile) }
    } elseif (Test-Path $backupDir) {
        foreach ($prefix in @("start", "start2")) {
            # The name holds the time, so sorting by name puts the oldest first
            $first = Get-ChildItem -Path $backupDir -Filter "${prefix}_*.bin" -ErrorAction SilentlyContinue |
                Sort-Object Name |
                Select-Object -First 1
            if ($first) { $filesToRestore.Add($first.FullName) }
        }
    }

    if ($filesToRestore.Count -eq 0) {
        Write-Warning "No Start Menu layout backup file found in: $backupDir"
        $ops.Add([PSCustomObject]@{ Path = "StartMenu"; Name = "start.bin"; Value = "Not Found"; Status = "Skipped" })
        return $ops.ToArray()
    }

    $targetDir = Get-StartMenuStateFolder
    $currentIsSafe = $false
    foreach ($file in $filesToRestore) {
        $targetFileName = if ([System.IO.Path]::GetFileName($file) -match "^start2_") { "start2.bin" } else { "start.bin" }
        $targetPath = Join-Path $targetDir $targetFileName
        $status = "Preview"

        if ($PSCmdlet.ShouldProcess("Start Menu Layout: $targetPath", "Restore from backup $file")) {
            try {
                if (-not (Test-Path $targetDir)) { throw "The Start menu folder of this account was not found." }
                if (-not $currentIsSafe) {
                    $null = Backup-StartMenuLayout -Confirm:$false
                    $currentIsSafe = $true
                }
                # The running Start menu would write its own layout back
                Stop-Process -Name "StartMenuExperienceHost" -Force -ErrorAction SilentlyContinue
                Copy-Item -Path $file -Destination $targetPath -Force -ErrorAction Stop
                if ((Get-FileHash -Path $file).Hash -ne (Get-FileHash -Path $targetPath).Hash) { throw "The restored file is not identical to the backup." }
                $status = "Restored"
            } catch {
                $status = "Error: $($_.Exception.Message)"
            }
        }
        $ops.Add([PSCustomObject]@{ Path = $targetPath; Name = $targetFileName; Value = $file; Status = $status })
    }

    if (@($ops | Where-Object { $_.Status -eq "Restored" }).Count -gt 0) {
        Stop-Process -Name "StartMenuExperienceHost" -Force -ErrorAction SilentlyContinue
    }

    return $ops.ToArray()
}

function Clear-StartMenuCloudStubs {
    <#
        .SYNOPSIS
            Resets the Start menu pins to the Windows default and prevents silent download of promoted apps.
        .DESCRIPTION
            All pins of the signed-in account are reset, not only promoted ones. They are deleted only after an
            identical backup exists. New accounts have no pins file, so that part is skipped for them.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [bool]$CleanLayout = $true
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()

    # 1. Consumer features and promoted content
    foreach ($policy in @("DisableWindowsConsumerFeatures", "DisableCloudOptimizedContent")) {
        $ops.Add((Set-TweakRegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent" -Name $policy -Value 1 -PropertyType "DWord" -Category "Shell" -WhatIf:$WhatIfPreference))
    }
    if (-not (Test-EnterpriseEdition)) { Add-ResultNote -Result $ops -Note $script:EnterpriseOnlyNote }

    $cdmPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"
    $cdmKeys = @(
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
        $ops.Add((Set-TweakRegistryValue -Path $cdmPath -Name $k -Value 0 -PropertyType "DWord" -Category "Shell" -WhatIf:$WhatIfPreference))
    }

    # 2. Pinned layout of the signed-in account
    if (-not $CleanLayout) { return $ops.ToArray() }
    if ($env:NH_DEBLOAT_TARGET_SCOPE -eq "DefaultUser") {
        $ops.Add([PSCustomObject]@{ Path = "StartMenu"; Name = "Pins"; Value = "Reset"; Status = "Skipped (new accounts have no pins to reset)" })
        return $ops.ToArray()
    }

    $backups = @()
    $backupError = ""
    try { $backups = @(Backup-StartMenuLayout -Confirm:$false -WhatIf:$WhatIfPreference) }
    catch { $backupError = $_.Exception.Message }

    foreach ($pins in @(Get-ChildItem -Path (Get-StartMenuStateFolder) -Filter "start*.bin" -ErrorAction SilentlyContinue)) {
        $status = "Preview"
        if ($PSCmdlet.ShouldProcess("Layout File: $($pins.FullName)", "Reset Start menu pins")) {
            try {
                $backup = @($backups | Where-Object { [System.IO.Path]::GetFileName($_) -like "$($pins.BaseName)_*" })[0]
                if ($backupError -or -not $backup) { throw "No backup of the pins could be made, so they were left alone. $backupError" }
                Add-ChangeRecord -Kind File -Category "Shell" -Path $pins.FullName -Name $pins.Name -OldValue ([string]$backup) -NewType "None" -Hive User
                Stop-Process -Name "StartMenuExperienceHost" -Force -ErrorAction SilentlyContinue
                Remove-Item -Path $pins.FullName -Force -ErrorAction Stop
                $status = "Success"
            } catch {
                $status = "Error: $($_.Exception.Message)"
            }
        }
        $ops.Add([PSCustomObject]@{ Path = $pins.FullName; Name = $pins.Name; Value = "Reset"; Status = $status; Message = "All Start pins of this account." })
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
    if (-not $WhatIfPreference -and -not (Test-Path $serviceBackupDir)) {
        New-Item -Path $serviceBackupDir -ItemType Directory -Force -ErrorAction SilentlyContinue | Out-Null
    }
    $timestamp = (Get-Date).ToString("yyyyMMdd_HHmmss")
    $serviceBackupFile = if (-not [string]::IsNullOrWhiteSpace($SnapshotPath)) {
        $SnapshotPath
    } else {
        Join-Path $serviceBackupDir "ServiceSnapshot_$timestamp.json"
    }
    $backupData = [System.Collections.Generic.List[PSCustomObject]]::new()
    $plan = [System.Collections.Generic.List[hashtable]]::new()

    foreach ($svcItem in $targetList) {
        $svcName = $svcItem.Name
        if ($protectedServices -contains $svcName) { continue }

        $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
        if ($svc) {
            $before = Get-ExactServiceState -ServiceName $svcName
            $backupData.Add([PSCustomObject]@{
                Name        = $svcName
                StartupType = $before.StartType
                Status      = $before.Status
            })
            $targetStartup = if ($DisableServices) { $svcItem.TargetStartup } else { "Automatic" }
            $plan.Add(@{ Name = $svcName; StartType = $targetStartup })
        }
    }

    # The old start types are saved before the first service is changed
    if ($backupData.Count -gt 0 -and -not $WhatIfPreference) {
        ConvertTo-Json -InputObject $backupData.ToArray() -Depth 3 | Set-Content -Path $serviceBackupFile -Encoding UTF8 -ErrorAction Stop
    }
    foreach ($item in $plan) {
        $ops.Add((Set-RecordedServiceStart -ServiceName $item.Name -StartType $item.StartType -Category "Gaming" -WhatIf:$WhatIfPreference))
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
            Restores background services to the startup types saved in a service snapshot. Without a snapshot nothing is changed.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [string]$SnapshotPath
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $serviceBackupDir = Join-Path $env:LOCALAPPDATA "NHWinDebloater\Backups"

    if ([string]::IsNullOrWhiteSpace($SnapshotPath) -and (Test-Path $serviceBackupDir)) {
        $latest = Get-ChildItem -Path $serviceBackupDir -Filter "ServiceSnapshot_*.json" -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending |
            Select-Object -First 1
        if ($latest) { $SnapshotPath = $latest.FullName }
    }

    if (-not $SnapshotPath -or -not (Test-Path $SnapshotPath)) {
        $ops.Add([PSCustomObject]@{ Path = "Service:\"; Name = "StartupType"; Value = ""; Status = "Skipped (no service changes recorded)" })
        return $ops.ToArray()
    }

    try {
        $entries = Get-Content -Path $SnapshotPath -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        $ops.Add([PSCustomObject]@{ Path = $SnapshotPath; Name = "StartupType"; Value = ""; Status = "Error: the service snapshot is damaged." })
        return $ops.ToArray()
    }

    foreach ($entry in $entries) {
        $status = "Skipped (Not Found)"
        if (Get-Service -Name $entry.Name -ErrorAction SilentlyContinue) {
            $apply = $PSCmdlet.ShouldProcess("Service: $($entry.Name)", "Restore startup type to $($entry.StartupType)")
            $previous = [PSCustomObject]@{ Name = $entry.Name; StartType = $entry.StartupType; Status = $entry.Status }
            $status = (Restore-ExactServiceState -PreviousState $previous -Confirm:$false -WhatIf:(-not $apply)).Status
            if ($status -eq "SkippedProtected") { $status = "Skipped (Protected)" }
        }
        $ops.Add([PSCustomObject]@{ Path = "Service:\$($entry.Name)"; Name = "StartupType"; Value = $entry.StartupType; Status = $status })
    }

    return $ops.ToArray()
}

function Get-DefaultProfileHivePath {
    # Windows keeps the profile that new accounts are copied from here; it is not always on C:
    $folder = (Get-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList" -ErrorAction SilentlyContinue).Default
    if (-not $folder) { $folder = Join-Path $env:SystemDrive "\Users\Default" }
    return (Join-Path ([Environment]::ExpandEnvironmentVariables($folder)) "NTUSER.DAT")
}

function Invoke-RegTool {
    # The only place that starts reg.exe
    param([string[]]$Arguments)
    $output = & "$env:SystemRoot\System32\reg.exe" @Arguments 2>&1
    return [PSCustomObject]@{ ExitCode = $LASTEXITCODE; Output = (@($output) -join " ").Trim() }
}

function Test-LoadedHive {
    param([string]$KeyName)
    return ([Microsoft.Win32.Registry]::LocalMachine.GetSubKeyNames() -contains $KeyName)
}

function Mount-DefaultUserHive {
    <#
        .SYNOPSIS
            Loads the profile that new Windows accounts are copied from under HKLM\NHDefaultUser.
        .DESCRIPTION
            Returns true only when the hive is loaded, and then sets NH_DEFAULT_HIVE_MOUNTED to 1 so the registry
            writer uses it. Always call Dismount-DefaultUserHive in a finally block.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([bool])]
    param(
        [string]$HivePath,
        [string]$KeyName = "NHDefaultUser"
    )

    if (-not $HivePath) { $HivePath = Get-DefaultProfileHivePath }
    if (-not $PSCmdlet.ShouldProcess("Hive: $HivePath -> HKLM\$KeyName", "Mount Registry Hive")) { return $true }

    $mounted = $false
    try {
        if (Test-LoadedHive -KeyName $KeyName) {
            Write-Verbose "Registry hive HKLM\$KeyName is already mounted."
            $mounted = $true
        }
        elseif (-not (Test-Path -LiteralPath $HivePath)) {
            Write-Warning "Default user profile hive was not found at '$HivePath'."
        }
        else {
            $load = Invoke-RegTool -Arguments @("load", "HKLM\$KeyName", $HivePath)
            $mounted = ($load.ExitCode -eq 0)
            if (-not $mounted) { Write-Warning "Failed to mount Default User hive: $($load.Output)" }
        }
    }
    catch {
        Write-Warning "Exception encountered while mounting Default User hive: $($_.Exception.Message)"
    }

    $env:NH_DEFAULT_HIVE_MOUNTED = if ($mounted) { "1" } else { $null }
    return $mounted
}

function Dismount-DefaultUserHive {
    <#
        .SYNOPSIS
            Unloads HKLM\NHDefaultUser again. Returns true only when it is no longer loaded.
        .DESCRIPTION
            Tries several times, because an antivirus or a key that was just closed can still hold the hive for a moment.
            While it stays loaded, Windows can fail to create new accounts; a restart releases it.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([bool])]
    param(
        [string]$KeyName = "NHDefaultUser"
    )

    if (-not $PSCmdlet.ShouldProcess("HKLM\$KeyName", "Dismount Registry Hive")) { return $true }

    $lastOutput = ""
    for ($attempt = 1; $attempt -le 6; $attempt++) {
        if (-not (Test-LoadedHive -KeyName $KeyName)) {
            $env:NH_DEFAULT_HIVE_MOUNTED = $null
            return $true
        }
        [System.GC]::Collect()
        [System.GC]::WaitForPendingFinalizers()
        $unload = Invoke-RegTool -Arguments @("unload", "HKLM\$KeyName")
        $lastOutput = $unload.Output
        if ($unload.ExitCode -ne 0) { Start-Sleep -Milliseconds 500 }
    }
    if (-not (Test-LoadedHive -KeyName $KeyName)) {
        $env:NH_DEFAULT_HIVE_MOUNTED = $null
        return $true
    }
    Write-Warning "Failed to dismount Default User hive: $lastOutput"
    return $false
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
            $ops.Add((Set-TweakRegistryValue -Path $edgePath -Name $propName -Value $val -PropertyType "DWord" -Category "Extras" -WhatIf:$WhatIfPreference))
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

Export-ModuleMember -Function Set-ConsumerFeatureTweak, Set-LockScreenTweak, Set-ClassicContextMenuTweak, Set-MousePrecisionTweak, Set-StickyKeysTweak, Set-FastStartupTweak, Set-StorageSenseTweak, Set-WindowsUpdatePolicyTweak, Set-OptionalFeatureState, Set-GameDVRPlaybackTweak, Set-DeliveryOptimizationTweak, Set-TelemetryServiceTweak, Set-StartMenuRecommendedTweak, Set-EdgeBackgroundTweak, Set-EdgeAdsTweak, Set-BackgroundAppsTweak, Set-TelemetryScheduledTasksTweak, Set-HibernationStorageTweak, Set-MultitaskingTweak, Set-SettingsHomeTweak, Set-BitLockerAutoEncryptTweak, Set-WindowsSpotlightTweak, Set-PowerOptionTweak, Restore-PowerOptions, Set-CopilotAITweak, Set-RecallAITweak, Set-ApplicationAITweak, Get-DebloatSafetyImpact, New-DebloatRestorePoint, Export-RegistrySnapshot, Restore-RegistrySnapshot, Backup-StartMenuLayout, Restore-StartMenuLayout, Clear-StartMenuCloudStubs, Set-SafeServiceOptimization, Restore-ServiceOptimization, Mount-DefaultUserHive, Dismount-DefaultUserHive
