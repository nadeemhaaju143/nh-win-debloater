<#
    .SYNOPSIS
        NH Win Debloater - settings that only need registry values
    .DESCRIPTION
        One table holds each setting: its undo category, the first Windows build that knows it, and the values it writes.
        Every write goes through Set-RecordedRegistryValue, so it follows the chosen scope and can be undone.
        Test-SettingApplied compares the preview of any setting with the registry, so the window can show what is already on.
#>

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '', Justification = 'WhatIf is passed on to the recorded registry functions, which call ShouldProcess')]
param()

# Import what is missing, so this module works whichever module is loaded first
if (-not (Test-Path -Path "function:Set-RecordedRegistryValue")) {
    Import-Module (Join-Path $PSScriptRoot "RegistryProvider.psm1") -Global
}

$windows = "HKCU:\Software\Microsoft\Windows\CurrentVersion"
$explorer = "$windows\Explorer"
$advanced = "$explorer\Advanced"
$machine = "HKLM:\SOFTWARE\Policies\Microsoft"
$blocked = "$windows\Shell Extensions\Blocked"

# Write has "key|name|value|type"; a value without a type is a number. RemoveKey lists keys that are deleted.
$script:SettingCatalog = [ordered]@{
    # Privacy
    Location          = @{ Group = "Privacy"; Write = @("$machine\Windows\LocationAndSensors|DisableLocation|1") }
    FindMyDevice      = @{ Group = "Privacy"; Write = @("$machine\FindMyDevice|AllowFindMyDevice|0") }
    TypingData        = @{ Group = "Privacy"; Write = @(
            "HKCU:\Software\Microsoft\InputPersonalization|RestrictImplicitTextCollection|1"
            "HKCU:\Software\Microsoft\InputPersonalization|RestrictImplicitInkCollection|1"
            "HKCU:\Software\Microsoft\InputPersonalization\TrainedDataStore|HarvestContacts|0"
            "HKCU:\Software\Microsoft\Personalization\Settings|AcceptedPrivacyPolicy|0") }
    OnlineSpeech      = @{ Group = "Privacy"; Write = @("HKCU:\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy|HasAccepted|0") }
    WebsiteLanguage   = @{ Group = "Privacy"; Write = @("HKCU:\Control Panel\International\User Profile|HttpAcceptLanguageOptOut|1") }
    RecentFiles       = @{ Group = "Privacy"; Write = @("$advanced|Start_TrackDocs|0") }

    # Tips and advertising
    FeedbackPrompts   = @{ Group = "Extras"; Write = @(
            "HKCU:\Software\Microsoft\Siuf\Rules|NumberOfSIUFInPeriod|0"
            "$machine\Windows\DataCollection|DoNotShowFeedbackNotifications|1") }
    FinishSetup       = @{ Group = "Extras"; Write = @("$windows\UserProfileEngagement|ScoobeSystemSettingEnabled|0") }
    ExplorerAds       = @{ Group = "Extras"; Write = @("$advanced|ShowSyncProviderNotifications|0") }

    # Start menu
    StartPhone        = @{ Group = "Shell"; MinBuild = 22621; Write = @("$windows\Start\Companions\Microsoft.YourPhone_8wekyb3d8bbwe|IsEnabled|0") }
    StartMorePins     = @{ Group = "Shell"; MinBuild = 22000; Write = @("$advanced|Start_Layout|1") }
    AppsByCategory    = @{ Group = "Shell"; MinBuild = 26100; Write = @("$windows\Start|AllAppsViewMode|0") }
    AppsGrid          = @{ Group = "Shell"; MinBuild = 26100; Write = @("$windows\Start|AllAppsViewMode|1") }
    AppsList          = @{ Group = "Shell"; MinBuild = 26100; Write = @("$windows\Start|AllAppsViewMode|2") }

    # Taskbar
    SearchHidden      = @{ Group = "Shell"; Write = @("$windows\Search|SearchboxTaskbarMode|0") }
    SearchIcon        = @{ Group = "Shell"; Write = @("$windows\Search|SearchboxTaskbarMode|1") }
    SearchBox         = @{ Group = "Shell"; Write = @("$windows\Search|SearchboxTaskbarMode|2") }
    SearchIconLabel   = @{ Group = "Shell"; MinBuild = 22000; Write = @("$windows\Search|SearchboxTaskbarMode|3") }
    HideTaskView      = @{ Group = "Shell"; Write = @("$advanced|ShowTaskViewButton|0") }
    LastActiveClick   = @{ Group = "Shell"; Write = @("$advanced|LastActiveClick|1") }
    ClockSeconds      = @{ Group = "Shell"; Write = @("$advanced|ShowSecondsInSystemClock|1") }
    CombineAlways     = @{ Group = "Shell"; Write = @("$advanced|TaskbarGlomLevel|0") }
    CombineFull       = @{ Group = "Shell"; Write = @("$advanced|TaskbarGlomLevel|1") }
    CombineNever      = @{ Group = "Shell"; Write = @("$advanced|TaskbarGlomLevel|2") }
    ScreensAll        = @{ Group = "Shell"; Write = @("$advanced|MMTaskbarMode|0") }
    ScreensMainAndOwn = @{ Group = "Shell"; Write = @("$advanced|MMTaskbarMode|1") }
    ScreensOwn        = @{ Group = "Shell"; Write = @("$advanced|MMTaskbarMode|2") }

    # File Explorer
    OpenHome          = @{ Group = "Shell"; Write = @("$advanced|LaunchTo|2") }
    OpenDownloads     = @{ Group = "Shell"; Write = @("$advanced|LaunchTo|3") }
    HideHomeNav       = @{ Group = "Shell"; MinBuild = 22621; Write = @("HKCU:\Software\Classes\CLSID\{f874310e-b6b7-47dc-bc84-b9e6b38f5903}|System.IsPinnedToNameSpaceTree|0") }
    LettersFirst      = @{ Group = "Shell"; Write = @("$explorer|ShowDriveLettersFirst|4") }
    LettersLast       = @{ Group = "Shell"; Write = @("$explorer|ShowDriveLettersFirst|0") }
    LettersHidden     = @{ Group = "Shell"; Write = @("$explorer|ShowDriveLettersFirst|2") }
    FullPathTitle     = @{ Group = "Shell"; Write = @("$explorer\CabinetState|FullPath|1") }
    MenuShare         = @{ Group = "Shell"; Write = @("$blocked|{e2bf9676-5f8f-435c-97eb-11607a5bedf7}||String") }
    MenuGiveAccess    = @{ Group = "Shell"; Write = @("$blocked|{f81e9010-6ea4-11ce-a7ff-00aa003ca9f6}||String") }
    MenuLibrary       = @{ Group = "Shell"; Write = @("$blocked|{3dad6c5d-2167-4cae-9914-f99e41c12cfa}||String") }
    DuplicateDrives   = @{ Group = "Shell"; RemoveKey = @(
            "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\DelegateFolders\{F5FB2C77-0E2F-4A16-A381-3E560C68BC83}"
            "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\DelegateFolders\{F5FB2C77-0E2F-4A16-A381-3E560C68BC83}") }

    # Look
    DarkMode          = @{ Group = "Extras"; Write = @("$windows\Themes\Personalize|AppsUseLightTheme|0", "$windows\Themes\Personalize|SystemUsesLightTheme|0") }
    Transparency      = @{ Group = "Extras"; Write = @("$windows\Themes\Personalize|EnableTransparency|0") }
    Animations        = @{ Group = "Extras"; Write = @("HKCU:\Control Panel\Desktop\WindowMetrics|MinAnimate|0|String", "$advanced|TaskbarAnimations|0") }

    # Windows side by side
    Snapping          = @{ Group = "Shell"; Write = @("HKCU:\Control Panel\Desktop|WindowArrangementActive|0|String") }
    AltTabNone        = @{ Group = "Shell"; Write = @("$advanced|MultiTaskingAltTabFilter|3") }
    AltTabThree       = @{ Group = "Shell"; Write = @("$advanced|MultiTaskingAltTabFilter|2") }
    AltTabFive        = @{ Group = "Shell"; Write = @("$advanced|MultiTaskingAltTabFilter|1") }

    # System
    Notifications     = @{ Group = "Extras"; Write = @("$windows\PushNotifications|ToastEnabled|0") }
    StartupDelay      = @{ Group = "Extras"; Write = @("$explorer\Serialize|StartupDelayInMSec|0") }
    LockScreen        = @{ Group = "Extras"; Write = @("$machine\Windows\Personalization|NoLockScreen|1") }
    StandbyNetwork    = @{ Group = "Extras"; Write = @(
            "$machine\Power\PowerSettings\f15576e8-98b7-4186-b944-eafa664402d9|ACSettingIndex|0"
            "$machine\Power\PowerSettings\f15576e8-98b7-4186-b944-eafa664402d9|DCSettingIndex|0") }
    NumLockOn         = @{ Group = "Extras"; Write = @("HKCU:\Control Panel\Keyboard|InitialKeyboardIndicators|2|String") }
    NumLockOff        = @{ Group = "Extras"; Write = @("HKCU:\Control Panel\Keyboard|InitialKeyboardIndicators|0|String") }

    # Windows Update
    EarlyUpdates      = @{ Group = "Extras"; Write = @("HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings|IsContinuousInnovationOptedIn|0") }
    DeviceApps        = @{ Group = "Extras"; Write = @("$machine\Windows\Device Metadata|PreventDeviceMetadataFromNetwork|1") }

    # Browsers (documented policies of Google and Brave)
    ChromeAI          = @{ Group = "AI"; Write = @("HKLM:\SOFTWARE\Policies\Google\Chrome|GenAiDefaultSettings|2", "HKLM:\SOFTWARE\Policies\Google\Chrome|GeminiSettings|1") }
    ChromeBackground  = @{ Group = "Gaming"; Write = @("HKLM:\SOFTWARE\Policies\Google\Chrome|BackgroundModeEnabled|0") }
    BraveExtras       = @{ Group = "Extras"; Write = @(
            "HKLM:\SOFTWARE\Policies\BraveSoftware\Brave|BraveRewardsDisabled|1"
            "HKLM:\SOFTWARE\Policies\BraveSoftware\Brave|BraveWalletDisabled|1"
            "HKLM:\SOFTWARE\Policies\BraveSoftware\Brave|BraveVPNDisabled|1"
            "HKLM:\SOFTWARE\Policies\BraveSoftware\Brave|BraveAIChatEnabled|0") }
}

function Get-CatalogSetting {
    <#
        .SYNOPSIS
            Lists the settings of the table with their registry values.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param([string]$SettingId)

    foreach ($id in $script:SettingCatalog.Keys) {
        if ($SettingId -and $id -ne $SettingId) { continue }
        $entry = $script:SettingCatalog[$id]
        $values = @(foreach ($line in @($entry.Write | Where-Object { $_ })) {
                $path, $name, $value, $type = $line -split "\|"
                if (-not $type) { $type = "DWord" }
                [PSCustomObject]@{ Path = $path; Name = $name; Type = $type; Value = $(if ($type -eq "DWord") { [int]$value } else { [string]$value }) }
            })
        [PSCustomObject]@{ Id = $id; Group = $entry.Group; MinBuild = [int]$entry.MinBuild; Values = $values; RemoveKeys = @($entry.RemoveKey | Where-Object { $_ }) }
    }
}

function Set-CatalogSetting {
    <#
        .SYNOPSIS
            Applies one setting of the table for the chosen scope and returns one row for each value.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param([Parameter(Mandatory = $true)][string]$SettingId)

    $setting = Get-CatalogSetting -SettingId $SettingId
    if (-not $setting) { throw "Unknown setting '$SettingId'." }

    $build = [int](Get-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -ErrorAction SilentlyContinue).CurrentBuildNumber
    if ($build -lt $setting.MinBuild) {
        return [PSCustomObject]@{ Path = ""; Name = $SettingId; Value = $null; Status = "Skipped (this Windows version does not have it)" }
    }
    foreach ($value in $setting.Values) {
        Set-RecordedRegistryValue -Path $value.Path -Name $value.Name -Value $value.Value -PropertyType $value.Type -Category $setting.Group -WhatIf:$WhatIfPreference
    }
    foreach ($key in $setting.RemoveKeys) {
        Remove-RecordedRegistryKey -Path $key -Category $setting.Group -WhatIf:$WhatIfPreference
    }
}

function Test-SettingApplied {
    <#
        .SYNOPSIS
            True when everything a setting would write is already there. Takes the rows of the setting's preview.
        .DESCRIPTION
            Parts that are not registry values (services, tasks, files) cannot be compared; the answer is then false.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([object[]]$Row)

    $compared = 0
    foreach ($item in @($Row | Where-Object { $_ -and $_.Status -notlike "Skipped*" })) {
        if ($item.Status -ne "Preview" -or [string]$item.Path -notmatch '^HK(CU|LM):\\') { return $false }
        if ($item.Name -eq "(Key)" -or -not $item.Name) {
            if (Test-Path -LiteralPath $item.Path) { return $false }
        }
        else {
            $state = Get-TypedRegistryState -Path $item.Path -Name $item.Name
            if ($state.ReadError) { return $false }
            if ("$($item.Value)" -eq "Removed") { if ($state.Existed) { return $false } }
            elseif (-not $state.Existed -or (@($state.Value) -join ",") -ne (@($item.Value) -join ",")) { return $false }
        }
        $compared++
    }
    return ($compared -gt 0)
}

Export-ModuleMember -Function Get-CatalogSetting, Set-CatalogSetting, Test-SettingApplied
