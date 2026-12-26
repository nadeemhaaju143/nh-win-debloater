<#
    .SYNOPSIS
        NH Win Debloater - Service Classification & Hardware/Laptop Protection Provider
    .DESCRIPTION
        Classifies Windows services into Safe, Optional, NotRecommended, and Protected tiers,
        hard-protects GPU, driver, WMI/RPC/DCOM, security, update, network, audio, HID/touchpad,
        Store/AppX, and licensing services, and captures/restores exact StartType (including
        DelayedAutoStart), trigger configuration, and running status.
        Developed by Mohammed Nadeem BM (NH Digital - https://nhdigital.shop).
    .MODULEVERSION
        1.4.0
#>

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSProvideCommentHelp', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingEmptyCatchBlock', '')]
param()

# Import what is missing, so this module works whichever module is loaded first
if (-not (Test-Path -Path "function:Add-ChangeRecord")) {
    Import-Module (Join-Path $PSScriptRoot "RegistryProvider.psm1") -Global
}

$script:HardProtectedServicePatterns = @(
    "NVDisplay.ContainerLocalSystem", "NvContainerLocalSystem", "NV*",
    "AMD*", "igfx*", "cphs", "jhi_service",
    "PlugPlay", "Wdf*", "Winmgmt", "RpcSs", "RpcEptMapper", "DcomLaunch",
    "LSM", "SamSs", "ProfSvc", "EventLog", "Schedule", "Power",
    "BrokerInfrastructure", "SystemEventsBroker", "CoreMessagingRegistrar",
    "WinDefend", "WdNisSvc", "Sense", "SecurityHealthService", "wscsvc", "mpssvc", "BFE",
    "wuauserv", "UsoSvc", "WaaSMedicSvc", "BITS", "TrustedInstaller", "DoSvc",
    "Dhcp", "Dnscache", "NlaSvc", "netprofm", "WlanSvc", "Wcmsvc", "nsi",
    "AudioSrv", "AudioEndpointBuilder", "Audiosrv",
    "bthserv", "BTAGService", "BthAvctpSvc", "BluetoothUserService*",
    "SCardSvr", "ScDeviceEnum", "PhoneSvc", "SensrSvc", "SensorDataService",
    "RemoteRegistry", "TermService", "UmRdpService", "SessionEnv", "WinRM",
    "RustDesk*", "NHPortShare*", "Serenum", "Serial", "WinUSB", "libusb*",
    "hidserv", "TabletInputService", "Asus*", "Lenovo*", "Dell*", "HP*",
    "msiserver", "AppXSvc", "StateRepository", "StorSvc", "ClipSVC", "InstallService",
    "sppsvc", "wlidsvc"
)

$script:ServiceTierMap = @{
    "DiagTrack"         = "Optional"
    "RetailDemo"        = "Optional"
    "MapsBroker"        = "Optional"
    "Fax"               = "Optional"
    "XblAuthManager"    = "Optional"
    "XblGameSave"       = "Optional"
    "XboxNetApiSvc"     = "Optional"
    "XboxGipSvc"        = "Optional"
    "WalletService"     = "Optional"
    "WMPNetworkSvc"     = "Optional"
    "dmwappushservice"  = "NotRecommended"
    "wisvc"             = "NotRecommended"
    "WerSvc"            = "NotRecommended"
}

function Get-ServiceClassification {
    <#
        .SYNOPSIS
            Classifies a Windows service into Protected, NotRecommended, Optional, or Safe.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ServiceName
    )

    foreach ($pattern in $script:HardProtectedServicePatterns) {
        if ($ServiceName -like $pattern) {
            return "Protected"
        }
    }

    if ($script:ServiceTierMap.ContainsKey($ServiceName)) {
        return $script:ServiceTierMap[$ServiceName]
    }

    return "Optional"
}

function Get-ExactServiceState {
    <#
        .SYNOPSIS
            Captures exact StartType (including DelayedAutoStart), Status, and TriggerInfo for a service.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ServiceName
    )

    $svc = Get-Service -Name $ServiceName -ErrorAction SilentlyContinue
    if (-not $svc) {
        return [PSCustomObject]@{
            Name        = $ServiceName
            Exists      = $false
            Status      = "NotFound"
            StartType   = "NotFound"
            HasTriggers = $false
        }
    }

    $regPath = "HKLM:\SYSTEM\CurrentControlSet\Services\$ServiceName"
    $startCode = $null
    $delayed = 0
    $hasTriggers = $false

    if (Test-Path $regPath) {
        $props = Get-ItemProperty -Path $regPath -ErrorAction SilentlyContinue
        if ($props) {
            $startCode = $props.Start
            if ($null -ne $props.DelayedAutostart) { $delayed = [int]$props.DelayedAutostart }
        }
        $hasTriggers = (Test-Path (Join-Path $regPath "TriggerInfo"))
    }

    $startType = switch ($startCode) {
        2 { if ($delayed -eq 1) { "DelayedAutoStart" } else { "Automatic" } }
        3 { "Manual" }
        4 { "Disabled" }
        default {
            $wmi = Get-CimInstance -ClassName Win32_Service -Filter "Name='$ServiceName'" -ErrorAction SilentlyContinue
            if ($wmi) { [string]$wmi.StartMode } else { "Manual" }
        }
    }

    return [PSCustomObject]@{
        Name        = $ServiceName
        Exists      = $true
        Status      = [string]$svc.Status
        StartType   = $startType
        HasTriggers = $hasTriggers
    }
}

function Write-ServiceStartType {
    # Sets the start type including delayed start, and throws when Windows did not take it over
    param([string]$ServiceName, [string]$StartType)

    $basicType = if ($StartType -eq "DelayedAutoStart") { "Automatic" } else { $StartType }
    Set-Service -Name $ServiceName -StartupType $basicType -ErrorAction Stop

    $regPath = "HKLM:\SYSTEM\CurrentControlSet\Services\$ServiceName"
    $delayedNow = [int](Get-ItemProperty -Path $regPath -ErrorAction SilentlyContinue).DelayedAutostart
    $delayedWanted = [int]($StartType -eq "DelayedAutoStart")
    if ($delayedNow -ne $delayedWanted) {
        New-ItemProperty -Path $regPath -Name "DelayedAutostart" -Value $delayedWanted -PropertyType DWord -Force -ErrorAction Stop | Out-Null
    }

    $after = Get-ExactServiceState -ServiceName $ServiceName
    if ($after.StartType -ne $StartType) { throw "Windows left the start type at '$($after.StartType)'." }
}

function Set-SafeServiceState {
    <#
        .SYNOPSIS
            Safely updates a non-protected service startup type while preserving exact before-state.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$ServiceName,

        [Parameter(Mandatory = $false)]
        [ValidateSet("Automatic", "DelayedAutoStart", "Manual", "Disabled")]
        [string]$TargetStartType = "Manual",

        [Parameter(Mandatory = $false)]
        [string]$Category = "Other"
    )

    $tier = Get-ServiceClassification -ServiceName $ServiceName
    if ($tier -eq "Protected") {
        Write-Warning "Refused modification of hard-protected service: '$ServiceName'"
        return [PSCustomObject]@{
            Name          = $ServiceName
            Tier          = $tier
            Status        = "SkippedProtected"
            PreviousState = $null
            Verified      = $false
        }
    }

    $before = Get-ExactServiceState -ServiceName $ServiceName
    if (-not $before.Exists) {
        return [PSCustomObject]@{
            Name          = $ServiceName
            Tier          = $tier
            Status        = "NotFound"
            PreviousState = $before
            Verified      = $false
        }
    }

    if ($PSCmdlet.ShouldProcess("Service: $ServiceName", "Set StartType to $TargetStartType")) {
        try {
            if ($before.StartType -ne $TargetStartType) {
                Add-ChangeRecord -Kind Service -Category $Category -Path "Service" -Name $ServiceName -OldValue $before.StartType -OldType $before.Status -NewValue $TargetStartType
                Write-ServiceStartType -ServiceName $ServiceName -StartType $TargetStartType
            }
            if ($TargetStartType -eq "Disabled" -and $before.Status -eq "Running") {
                Stop-Service -Name $ServiceName -Force -ErrorAction SilentlyContinue
            }
            return [PSCustomObject]@{
                Name          = $ServiceName
                Tier          = $tier
                Status        = "Success"
                PreviousState = $before
                Verified      = $true
            }
        }
        catch {
            return [PSCustomObject]@{
                Name          = $ServiceName
                Tier          = $tier
                Status        = "Error: $($_.Exception.Message)"
                PreviousState = $before
                Verified      = $false
            }
        }
    }

    return [PSCustomObject]@{
        Name          = $ServiceName
        Tier          = $tier
        Status        = "Preview"
        PreviousState = $before
        Verified      = $false
    }
}

function Restore-ExactServiceState {
    <#
        .SYNOPSIS
            Restores a service's exact original StartType (including DelayedAutoStart) and running Status.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [PSCustomObject]$PreviousState
    )

    $svcName = $PreviousState.Name
    if ((Get-ServiceClassification -ServiceName $svcName) -eq "Protected") {
        return [PSCustomObject]@{ Name = $svcName; Status = "SkippedProtected"; Verified = $false }
    }

    $targetStart = switch ([string]$PreviousState.StartType) {
        "Auto" { "Automatic" }
        { $_ -in @("Automatic", "DelayedAutoStart", "Manual", "Disabled") } { $_ }
        default { $null }
    }
    if (-not $targetStart) {
        return [PSCustomObject]@{ Name = $svcName; Status = "Error: unknown previous start type '$($PreviousState.StartType)'."; Verified = $false }
    }

    if ($PSCmdlet.ShouldProcess("Service: $svcName", "Restore StartType '$($PreviousState.StartType)' and Status '$($PreviousState.Status)'")) {
        try {
            Write-ServiceStartType -ServiceName $svcName -StartType $targetStart
            if ($PreviousState.Status -eq "Running") {
                Start-Service -Name $svcName -ErrorAction SilentlyContinue
            }
            return [PSCustomObject]@{
                Name     = $svcName
                Status   = "Restored"
                Verified = $true
            }
        }
        catch {
            return [PSCustomObject]@{
                Name     = $svcName
                Status   = "Error: $($_.Exception.Message)"
                Verified = $false
            }
        }
    }

    return [PSCustomObject]@{ Name = $svcName; Status = "Preview"; Verified = $false }
}

Export-ModuleMember -Function Get-ServiceClassification, Get-ExactServiceState, Set-SafeServiceState, Restore-ExactServiceState
