<#
    .SYNOPSIS
        NH Win Debloater - Registry Writer & Change Recorder
    .DESCRIPTION
        The single place that writes tweak values to the registry. While recording is active every change
        is saved to the session's changes.jsonl before it is made, so it can be undone exactly: values and
        keys that did not exist are deleted again, others get their old data and type back.
        Developed by Mohammed Nadeem BM (NH Digital - https://nhdigital.shop).
    .MODULEVERSION
        1.5.0
#>

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSProvideCommentHelp', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingEmptyCatchBlock', '')]
param()

# Stored in the AppDomain, not in the module, so every module (and a re-imported copy) sees the same recording.
$script:RecordingSlot = "NHWinDebloater.ChangeRecording"

# Every registry value this tool writes or wrote in older versions: "Category|Key|Names".
# Used to label changes and to limit what an old snapshot or a session file may write back.
$script:KnownTweakValues = @{}
foreach ($line in @(
        "Privacy|HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection|AllowTelemetry"
        "Privacy|HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection|AllowTelemetry"
        "Privacy|HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy|TailoredExperiencesWithDiagnosticDataEnabled"
        "Privacy|HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo|Enabled"
        "Privacy|HKLM:\SOFTWARE\Policies\Microsoft\Windows\System|PublishUserActivities,EnableActivityFeed,UploadUserActivities"
        "Privacy|HKCU:\Software\Policies\Microsoft\Windows\Explorer|DisableSearchBoxSuggestions"
        "Privacy|HKCU:\Software\Microsoft\Windows\CurrentVersion\Search|BingSearchEnabled,CortanaConsent"
        "Privacy|HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search|ConnectedSearchUseWeb,DisableWebSearch"
        "AI|HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot|TurnOffWindowsCopilot"
        "AI|HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot|TurnOffWindowsCopilot"
        "AI|HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced|ShowCopilotButton"
        "AI|HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI|DisableAIDataAnalysis,DisableClickToDo,AllowSnapshotStore"
        "AI|HKCU:\Software\Policies\Microsoft\Windows\WindowsAI|DisableAIDataAnalysis,DisableClickToDo,AllowSnapshotStore"
        "AI|HKLM:\SOFTWARE\Policies\Microsoft\Windows\ClickToDo|ClickToDoAllowed"
        "AI|HKCU:\Software\Microsoft\Windows\CurrentVersion\ClickToDo|ClickToDoAllowed"
        "AI|HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint|DisableCocreator,DisableGenerativeFill,DisableImageCreator"
        "AI|HKLM:\SOFTWARE\Policies\WindowsNotepad|DisableAIFeatures"
        "AI|HKCU:\Software\Microsoft\Paint\Settings|EnableCocreator"
        "AI|HKCU:\Software\Policies\Microsoft\Paint|DisableCocreator"
        "AI|HKCU:\Software\Microsoft\Notepad|EnableAI"
        "AI|HKCU:\Software\Policies\Microsoft\Notepad|DisableCowriter"
        "AI|HKLM:\SOFTWARE\Policies\Microsoft\Edge|HubsSidebarEnabled,ComposeInlineEnabled"
        "Shell|HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced|TaskbarAl,TaskbarDa,TaskbarMn,ShowTaskViewButton,HideFileExt,Hidden,LaunchTo,UseCompactMode,SearchboxTaskbarMode,SnapAssist,EnableTaskGroups,EnableSnapAssistFlyout,EnableSnapBar,Start_TrackProgs,Start_AccountNotifications"
        "Shell|HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings|TaskbarEndTask"
        "Shell|HKCU:\Software\Microsoft\Windows\CurrentVersion\Search|SearchboxTaskbarMode"
        "Shell|HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings|IsDynamicSearchBoxEnabled,IsDeviceSearchHistoryEnabled"
        "Shell|HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search|EnableDynamicContentInWSB"
        "Shell|HKLM:\SOFTWARE\Policies\Microsoft\Dsh|AllowNewsAndInterests"
        "Shell|HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer|HideRecommendedSection"
        "Shell|HKCU:\Software\Policies\Microsoft\Windows\Explorer|HideRecommendedSection"
        "Shell|HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32|(Default)"
        "Shell|HKCU:\Software\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}|System.IsPinnedToNameSpaceTree"
        "Shell|HKCU:\Software\Classes\CLSID\{e88865ea-0e1c-4e20-9aa6-edcd0212c87c}|System.IsPinnedToNameSpaceTree"
        "Shell|HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\MyComputer\NameSpace\{0DB7E03F-FC29-4DC6-9020-FF41B59E513A}|(Key),(Default)"
        "Gaming|HKCU:\System\GameConfigStore|GameDVR_Enabled,GameDVR_FSEBehaviorMode"
        "Gaming|HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR|AllowGameDVR"
        "Gaming|HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR|AppCaptureEnabled"
        "Gaming|HKCU:\Software\Microsoft\GameBar|ShowStartupPanel,UseNexusForGameBarEnabled"
        "Gaming|HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization|DODownloadMode"
        "Gaming|HKCU:\Software\Microsoft\Windows\CurrentVersion\DeliveryOptimization|SystemSettingsDownloadMode"
        "Gaming|HKLM:\SOFTWARE\Policies\Microsoft\Edge|StartupBoostEnabled,BackgroundModeEnabled"
        "Extras|HKLM:\SOFTWARE\Policies\Microsoft\Edge|NewTabPageContentEnabled,EdgeShoppingAssistantEnabled,ShowRecommendationsEnabled,PersonalizationReportingEnabled"
        "Extras|HKCU:\Software\Policies\Microsoft\Edge|HubsSidebarEnabled,NewTabPageContentEnabled,EdgeShoppingAssistantEnabled,ShowRecommendationsEnabled,PersonalizationReportingEnabled"
        "Extras|HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent|DisableWindowsConsumerFeatures,DisableCloudOptimizedContent"
        "Extras|HKCU:\Software\Policies\Microsoft\Windows\CloudContent|DisableWindowsSpotlightFeatures,DisableWindowsSpotlightOnActionCenter,DisableWindowsSpotlightOnSettings,DisableWindowsSpotlightWindowsWelcomeExperience"
        "Extras|HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager|ContentDeliveryAllowed,OemPreInstalledAppsEnabled,PreInstalledAppsEnabled,PreInstalledAppsEverEnabled,SilentInstalledAppsEnabled,SystemPaneSuggestionsEnabled,RotatingLockScreenEnabled,RotatingLockScreenOverlayEnabled,SubscribedContent-310093Enabled,SubscribedContent-338387Enabled,SubscribedContent-338388Enabled,SubscribedContent-338389Enabled,SubscribedContent-338393Enabled,SubscribedContent-353694Enabled,SubscribedContent-353696Enabled,SubscribedContent-353698Enabled"
        "Extras|HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced|ShowSettingsHome"
        "Extras|HKCU:\Control Panel\Mouse|MouseSpeed,MouseThreshold1,MouseThreshold2"
        "Extras|HKCU:\Control Panel\Accessibility\StickyKeys|Flags"
        "Extras|HKCU:\Software\Microsoft\Windows\CurrentVersion\StorageSense\Parameters\StoragePolicy|01"
        "Extras|HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications|GlobalUserDisabled"
        "Extras|HKCU:\Software\Microsoft\Windows\CurrentVersion\Search|BackgroundAppGlobalToggle"
        "Extras|HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy|LetAppsRunInBackground"
        "Extras|HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power|HiberbootEnabled"
        "Extras|HKLM:\SYSTEM\CurrentControlSet\Control\BitLocker|PreventDeviceEncryption"
        "Extras|HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate|ExcludeWUDriversInQualityUpdate"
        "Extras|HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU|NoAutoRebootWithLoggedOnUsers"
        "Extras|HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\54533251-82be-4824-96c1-47b60b740d00\be337238-0d82-4146-a960-4f3749d470c7|Attributes"
        "Extras|HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\2a737441-1930-4402-8d77-b2bebba308a3\48e6b7a6-50f5-4782-a5d4-53bb8f07e226|Attributes"
        "Extras|HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\501a4d13-42af-4429-9fd1-a8218c268e20\ee12f906-d277-404b-b6da-e5fa1a576df5|Attributes"
        # Settings of SettingCatalog.psm1
        "Privacy|HKLM:\SOFTWARE\Policies\Microsoft\Windows\LocationAndSensors|DisableLocation"
        "Privacy|HKLM:\SOFTWARE\Policies\Microsoft\FindMyDevice|AllowFindMyDevice"
        "Privacy|HKCU:\Software\Microsoft\InputPersonalization|RestrictImplicitTextCollection,RestrictImplicitInkCollection"
        "Privacy|HKCU:\Software\Microsoft\InputPersonalization\TrainedDataStore|HarvestContacts"
        "Privacy|HKCU:\Software\Microsoft\Personalization\Settings|AcceptedPrivacyPolicy"
        "Privacy|HKCU:\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy|HasAccepted"
        "Privacy|HKCU:\Control Panel\International\User Profile|HttpAcceptLanguageOptOut"
        "Privacy|HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced|Start_TrackDocs"
        "Extras|HKCU:\Software\Microsoft\Siuf\Rules|NumberOfSIUFInPeriod"
        "Extras|HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection|DoNotShowFeedbackNotifications"
        "Extras|HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement|ScoobeSystemSettingEnabled"
        "Extras|HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced|ShowSyncProviderNotifications,TaskbarAnimations"
        "Shell|HKCU:\Software\Microsoft\Windows\CurrentVersion\Start\Companions\Microsoft.YourPhone_8wekyb3d8bbwe|IsEnabled"
        "Shell|HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced|Start_Layout,LastActiveClick,ShowSecondsInSystemClock,TaskbarGlomLevel,MMTaskbarMode,MultiTaskingAltTabFilter"
        "Shell|HKCU:\Software\Microsoft\Windows\CurrentVersion\Start|AllAppsViewMode"
        "Shell|HKCU:\Software\Classes\CLSID\{f874310e-b6b7-47dc-bc84-b9e6b38f5903}|System.IsPinnedToNameSpaceTree"
        "Shell|HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer|ShowDriveLettersFirst"
        "Shell|HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\CabinetState|FullPath"
        "Shell|HKCU:\Software\Microsoft\Windows\CurrentVersion\Shell Extensions\Blocked|{e2bf9676-5f8f-435c-97eb-11607a5bedf7},{f81e9010-6ea4-11ce-a7ff-00aa003ca9f6},{3dad6c5d-2167-4cae-9914-f99e41c12cfa}"
        "Shell|HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\DelegateFolders\{F5FB2C77-0E2F-4A16-A381-3E560C68BC83}|(Key),(Default)"
        "Shell|HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\DelegateFolders\{F5FB2C77-0E2F-4A16-A381-3E560C68BC83}|(Key),(Default)"
        "Extras|HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize|AppsUseLightTheme,SystemUsesLightTheme,EnableTransparency"
        "Extras|HKCU:\Control Panel\Desktop\WindowMetrics|MinAnimate"
        "Shell|HKCU:\Control Panel\Desktop|WindowArrangementActive"
        "Extras|HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications|ToastEnabled"
        "Extras|HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize|StartupDelayInMSec"
        "Extras|HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization|NoLockScreen"
        "Extras|HKLM:\SOFTWARE\Policies\Microsoft\Power\PowerSettings\f15576e8-98b7-4186-b944-eafa664402d9|ACSettingIndex,DCSettingIndex"
        "Extras|HKCU:\Control Panel\Keyboard|InitialKeyboardIndicators"
        "Extras|HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings|IsContinuousInnovationOptedIn"
        "Extras|HKLM:\SOFTWARE\Policies\Microsoft\Windows\Device Metadata|PreventDeviceMetadataFromNetwork"
        "AI|HKLM:\SOFTWARE\Policies\Google\Chrome|GenAiDefaultSettings,GeminiSettings"
        "Gaming|HKLM:\SOFTWARE\Policies\Google\Chrome|BackgroundModeEnabled"
        "Extras|HKLM:\SOFTWARE\Policies\BraveSoftware\Brave|BraveRewardsDisabled,BraveWalletDisabled,BraveVPNDisabled,BraveAIChatEnabled"
        "Apps|HKCU:\Software\Microsoft\Windows\CurrentVersion\Run|OneDrive,OneDriveSetup"
        "Apps|HKLM:\SOFTWARE\Microsoft\WindowsUpdate\Orchestrator\UScheduler_Oobe|BlockedOobeUpdaters"
    )) {
    $category, $keyPath, $names = $line -split "\|"
    foreach ($valueName in ($names -split ",")) { $script:KnownTweakValues["$keyPath\$valueName"] = $category }
}

function Get-DefaultHiveRoot {
    # In a function so tests can point it at a harmless key
    return "HKLM:\NHDefaultUser"
}

function Get-NormalizedRegistryPath {
    param([string]$Path)
    $clean = $Path -replace '^(Microsoft\.PowerShell\.Core\\)?Registry::', ''
    $clean = $clean -replace '^(HKEY_CURRENT_USER|HKCU):?\\', 'HKCU:\' -replace '^(HKEY_LOCAL_MACHINE|HKLM):?\\', 'HKLM:\'
    return $clean.TrimEnd('\')
}

function Get-KnownTweakKey {
    param([string]$Path, [string]$Name)
    $clean = Get-NormalizedRegistryPath -Path $Path
    $hiveRoot = Get-DefaultHiveRoot
    if ($clean -like "$hiveRoot\*") { $clean = "HKCU:\" + $clean.Substring($hiveRoot.Length + 1) }
    return "$clean\$Name"
}

function Test-KnownTweakValue {
    <#
        .SYNOPSIS
            Tells whether this tool, in this or an older version, writes the given registry value.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Name
    )
    return $script:KnownTweakValues.ContainsKey((Get-KnownTweakKey -Path $Path -Name $Name))
}

function Get-ChangeCategory {
    <#
        .SYNOPSIS
            Returns the category (Privacy, Shell, Gaming, AI, Extras, Apps) of a registry value, or Other.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Name
    )
    $category = $script:KnownTweakValues[(Get-KnownTweakKey -Path $Path -Name $Name)]
    if ($category) { return $category }
    return "Other"
}

function Test-EnterpriseEdition {
    <#
        .SYNOPSIS
            True on Windows Enterprise, Education and Server, the editions that honour enterprise-only policies.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()
    $edition = (Get-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -ErrorAction SilentlyContinue).EditionID
    return ([string]$edition -match '^(IoT)?Enterprise|^Education|^Server')
}

function Resolve-RegistryKey {
    param([string]$Path)
    $clean = Get-NormalizedRegistryPath -Path $Path
    if ($clean -notmatch '^(HKCU:|HKLM:|HKU:|HKEY_USERS)\\(.+)$') { throw "Unsupported registry path '$Path'." }
    $rootName = $Matches[1]
    $subKey = $Matches[2]
    $root = switch ($rootName) {
        "HKCU:" { [Microsoft.Win32.Registry]::CurrentUser }
        "HKLM:" { [Microsoft.Win32.Registry]::LocalMachine }
        default { [Microsoft.Win32.Registry]::Users }
    }
    return [PSCustomObject]@{ Root = $root; SubKey = $subKey }
}

function Get-TypedRegistryState {
    <#
        .SYNOPSIS
            Captures exact existence, value, and RegistryValueKind for a registry path and value name.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    $state = [PSCustomObject]@{
        Path       = $Path
        Name       = $Name
        KeyExisted = $false
        Existed    = $false
        Value      = $null
        ValueKind  = "Unknown"
        ReadError  = ""
    }

    $key = $null
    try {
        # .NET keys are closed at once; the PowerShell provider would keep a mounted hive locked
        $target = Resolve-RegistryKey -Path $Path
        $key = $target.Root.OpenSubKey($target.SubKey, $false)
        if ($key) {
            $state.KeyExisted = $true
            $queryName = if ($Name -eq "(Default)") { "" } else { $Name }
            if (@($key.GetValueNames()) -contains $queryName) {
                $state.Value = $key.GetValue($queryName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                $state.ValueKind = [string]$key.GetValueKind($queryName)
                $state.Existed = $true
            }
        }
    }
    catch {
        $state.ReadError = $_.Exception.GetBaseException().Message
        Write-Verbose "Could not read registry state '$Path\$Name': $($state.ReadError)"
    }
    finally {
        if ($key) { $key.Dispose() }
    }

    return $state
}

function ConvertTo-RegistryData {
    # Values read back from JSON lose their type; give the registry exactly what it needs
    param([object]$Value, [string]$Kind)
    if ($Kind -eq "DWord") {
        $number = [long]$Value
        if ($number -gt [int]::MaxValue) { $number -= 4294967296 }
        return [int]$number
    }
    if ($Kind -eq "QWord") { return [long]$Value }
    if ($Kind -eq "MultiString") { return , [string[]]@($Value) }
    if ($Kind -in @("String", "ExpandString")) { return [string]$Value }
    return , [byte[]]@($Value)
}

function Test-SameRegistryData {
    param([object]$First, [object]$Second)
    return ((@($First) -join "`0") -ceq (@($Second) -join "`0"))
}

function Write-RegistryValue {
    # Writes one value and reads it back; throws when Windows refused or changed it
    param([string]$Path, [string]$Name, [object]$Value, [string]$Kind)
    $target = Resolve-RegistryKey -Path $Path
    $valueKind = if ($Kind -in @("Unknown", "None")) { "Binary" } else { $Kind }
    $data = ConvertTo-RegistryData -Value $Value -Kind $valueKind
    $queryName = if ($Name -eq "(Default)") { "" } else { $Name }
    $key = $target.Root.CreateSubKey($target.SubKey)
    try { $key.SetValue($queryName, $data, [Microsoft.Win32.RegistryValueKind]$valueKind) }
    finally { $key.Dispose() }

    $after = Get-TypedRegistryState -Path $Path -Name $Name
    if (-not $after.Existed -or $after.ValueKind -ne $valueKind -or -not (Test-SameRegistryData -First $after.Value -Second $data)) {
        throw "Windows did not keep the new value."
    }
}

function Clear-RegistryValueData {
    # Deletes one value and checks that it is gone; throws otherwise
    param([string]$Path, [string]$Name)
    $target = Resolve-RegistryKey -Path $Path
    $queryName = if ($Name -eq "(Default)") { "" } else { $Name }
    $key = $target.Root.OpenSubKey($target.SubKey, $true)
    if ($key) {
        try { $key.DeleteValue($queryName, $false) }
        finally { $key.Dispose() }
    }
    $after = Get-TypedRegistryState -Path $Path -Name $Name
    if ($after.Existed -or $after.ReadError) { throw "The value is still there. $($after.ReadError)".Trim() }
}

function Start-ChangeRecording {
    <#
        .SYNOPSIS
            Starts saving every change to changes.jsonl in the given session folder.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [string]$SessionPath
    )
    if ($PSCmdlet.ShouldProcess($SessionPath, "Start recording changes")) {
        if (-not (Test-Path -LiteralPath $SessionPath)) {
            New-Item -Path $SessionPath -ItemType Directory -Force -ErrorAction Stop | Out-Null
        }
        [AppDomain]::CurrentDomain.SetData($script:RecordingSlot, (Join-Path $SessionPath "changes.jsonl"))
    }
}

function Stop-ChangeRecording {
    <#
        .SYNOPSIS
            Stops saving changes.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param()
    if ($PSCmdlet.ShouldProcess("Current session", "Stop recording changes")) {
        [AppDomain]::CurrentDomain.SetData($script:RecordingSlot, $null)
    }
}

function Add-ChangeRecord {
    <#
        .SYNOPSIS
            Saves the state before one change. Does nothing when recording is off; throws when the record cannot be saved.
        .DESCRIPTION
            Call it before the change and do not make the change if it throws.
            Task: Path = task path, Name = task name, OldValue/NewValue = Enabled or Disabled.
            Service: Path = 'Service', Name = service name, OldValue/NewValue = start type, OldType = status before.
            File (Start menu pins only): Path = file, OldValue = full path of the backup copy.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet("Registry", "Task", "Service", "File")]
        [string]$Kind,

        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Name,

        [string]$Category = "Other",
        [bool]$KeyExisted = $true,
        [bool]$Existed = $true,
        [object]$OldValue = $null,
        [string]$OldType = "",
        [object]$NewValue = $null,
        [string]$NewType = "",

        [ValidateSet("Machine", "User", "DefaultUser")]
        [string]$Hive = "Machine",

        # Topmost registry key that the change creates, so undo can remove it again
        [string]$CreatedKey = ""
    )

    $file = [AppDomain]::CurrentDomain.GetData($script:RecordingSlot)
    if (-not $file) { return }

    $line = [ordered]@{
        Kind       = $Kind
        Category   = $Category
        Path       = $Path
        Name       = $Name
        KeyExisted = $KeyExisted
        Existed    = $Existed
        OldValue   = $OldValue
        OldType    = $OldType
        NewValue   = $NewValue
        NewType    = $NewType
        Hive       = $Hive
        CreatedKey = $CreatedKey
        Time       = (Get-Date).ToString("o")
    } | ConvertTo-Json -Compress -Depth 4

    $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes("$line`n")
    $stream = [System.IO.FileStream]::new($file, [System.IO.FileMode]::Append, [System.IO.FileAccess]::Write, [System.IO.FileShare]::Read)
    try {
        $stream.Write($bytes, 0, $bytes.Length)
        $stream.Flush($true)
    }
    finally { $stream.Dispose() }
}

function Get-ChangeTarget {
    # Decides which keys a change goes to in the selected scope
    param([string]$Path, [switch]$Preview)

    $scope = $env:NH_DEBLOAT_TARGET_SCOPE
    $hiveRoot = Get-DefaultHiveRoot
    $hiveReady = ($Preview -or $env:NH_DEFAULT_HIVE_MOUNTED -eq "1")
    $clean = Get-NormalizedRegistryPath -Path $Path
    $targets = [System.Collections.Generic.List[PSCustomObject]]::new()
    $status = ""
    $message = ""

    if ($clean -like "$hiveRoot\*") {
        if ($scope -eq "CurrentUser") { $status = "Skipped (CurrentUser scope)" }
        elseif (-not $hiveReady) { $status = "Error: the profile for new accounts is not loaded." }
        else { $targets.Add([PSCustomObject]@{ Path = $clean; Hive = "DefaultUser" }) }
    }
    elseif ($clean -like "HKCU:\*") {
        $defaultPath = "$hiveRoot\" + $clean.Substring(6)
        # Per-user classes live in UsrClass.dat, not in NTUSER.DAT, so new accounts cannot get them this way
        $isClasses = ($clean -match '^HKCU:\\Software\\Classes(\\|$)')
        if ($scope -eq "DefaultUser") {
            if ($isClasses) { $status = "Skipped (not possible for new accounts, current user only)" }
            elseif (-not $hiveReady) { $status = "Error: the profile for new accounts is not loaded, nothing was changed." }
            else { $targets.Add([PSCustomObject]@{ Path = $defaultPath; Hive = "DefaultUser" }) }
        }
        else {
            $targets.Add([PSCustomObject]@{ Path = $clean; Hive = "User" })
            if ($scope -ne "CurrentUser" -and $isClasses) { $message = "Current user only." }
            elseif ($scope -ne "CurrentUser" -and $env:NH_DEFAULT_HIVE_MOUNTED -eq "1") {
                $targets.Add([PSCustomObject]@{ Path = $defaultPath; Hive = "DefaultUser" })
            }
            elseif ($scope -eq "AllUsers") { $message = "Current user only, the profile for new accounts is not loaded." }
        }
    }
    elseif ($scope -eq "CurrentUser") { $status = "Skipped (CurrentUser scope)" }
    else { $targets.Add([PSCustomObject]@{ Path = $clean; Hive = "Machine" }) }

    return [PSCustomObject]@{ Targets = $targets.ToArray(); Status = $status; Message = $message }
}

function Get-FirstMissingKey {
    # The topmost key that does not exist yet on the way to Path
    param([string]$Path)
    $missing = $Path
    while ($missing -match '^(.+:\\.+)\\[^\\]+$') {
        $parent = $Matches[1]
        if ((Get-TypedRegistryState -Path $parent -Name "(Default)").KeyExisted) { break }
        $missing = $parent
    }
    return $missing
}

function Invoke-RecordedValueChange {
    # Records and then changes one value in one key. NewType 'None' deletes it. Returns a status text.
    param([PSCustomObject]$Target, [string]$Name, [object]$Value, [string]$NewType, [string]$Category)

    $before = Get-TypedRegistryState -Path $Target.Path -Name $Name
    if ($before.ReadError) { return "Error: $($before.ReadError)" }

    $isDelete = ($NewType -eq "None")
    if ($isDelete -and -not $before.Existed) { return "Skipped (Not Found)" }
    if (-not $isDelete -and $before.Existed -and $before.ValueKind -eq $NewType -and (Test-SameRegistryData -First $before.Value -Second $Value)) {
        return "Success"
    }

    try {
        $createdKey = if ($before.KeyExisted) { "" } else { Get-FirstMissingKey -Path $Target.Path }
        Add-ChangeRecord -Kind Registry -Category $Category -Path $Target.Path -Name $Name -KeyExisted $before.KeyExisted `
            -Existed $before.Existed -OldValue $before.Value -OldType $(if ($before.Existed) { $before.ValueKind } else { "" }) `
            -NewValue $Value -NewType $NewType -Hive $Target.Hive -CreatedKey $createdKey
    }
    catch {
        return "Error: the undo record could not be saved, so nothing was changed. $($_.Exception.GetBaseException().Message)"
    }

    try {
        if ($isDelete) { Clear-RegistryValueData -Path $Target.Path -Name $Name }
        else { Write-RegistryValue -Path $Target.Path -Name $Name -Value $Value -Kind $NewType }
        return "Success"
    }
    catch {
        return "Error: $($_.Exception.GetBaseException().Message)"
    }
}

function Join-ChangeResult {
    # One result object for a change that may have gone to more than one hive
    param([string]$Path, [string]$Name, [object]$Value, [string]$Message, [PSCustomObject[]]$Results)

    $failed = @($Results | Where-Object { $_.Status -like "Error*" })
    $succeeded = @($Results | Where-Object { $_.Status -eq "Success" })
    $status = if ($failed.Count -gt 0) {
        $text = @($failed | ForEach-Object {
                $prefix = if ($_.Hive -eq "DefaultUser") { "new accounts: " } else { "" }
                $prefix + ($_.Status -replace '^Error:\s*', '')
            }) -join "; "
        "Error: $text"
    }
    elseif ($succeeded.Count -gt 0) { "Success" }
    else { $Results[0].Status }

    return [PSCustomObject]@{ Path = $Path; Name = $Name; Value = $Value; Status = $status; Message = $Message; Targets = $Results }
}

function Invoke-RecordedChange {
    # Shared by the set and remove functions: scope, preview, change, one result
    param([string]$Path, [string]$Name, [object]$Value, [string]$NewType, [string]$Category, [bool]$Apply)

    $label = if ($NewType -eq "None") { "Removed" } else { $Value }
    $plan = Get-ChangeTarget -Path $Path -Preview:(-not $Apply)
    if ($plan.Status -or -not $Apply) {
        $status = if ($plan.Status) { $plan.Status } else { "Preview" }
        return [PSCustomObject]@{ Path = $Path; Name = $Name; Value = $label; Status = $status; Message = $plan.Message; Targets = $plan.Targets }
    }

    if (-not $Category) { $Category = Get-ChangeCategory -Path $Path -Name $Name }
    $results = @(foreach ($target in $plan.Targets) {
            $status = Invoke-RecordedValueChange -Target $target -Name $Name -Value $Value -NewType $NewType -Category $Category
            [PSCustomObject]@{ Path = $target.Path; Hive = $target.Hive; Status = $status }
        })
    return Join-ChangeResult -Path $Path -Name $Name -Value $label -Message $plan.Message -Results $results
}

function Set-RecordedRegistryValue {
    <#
        .SYNOPSIS
            Records the old state, writes a registry value for the selected scope, and reads it back.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [object]$Value,

        [ValidateSet("DWord", "String", "Binary", "MultiString", "ExpandString", "QWord")]
        [string]$PropertyType = "DWord",

        [string]$Category
    )
    $apply = $PSCmdlet.ShouldProcess("Key: $Path, Name: $Name", "Set Registry Value to $Value")
    return Invoke-RecordedChange -Path $Path -Name $Name -Value $Value -NewType $PropertyType -Category $Category -Apply $apply
}

function Remove-RecordedRegistryValue {
    <#
        .SYNOPSIS
            Records and then deletes a registry value for the selected scope.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Name,

        [string]$Category
    )
    $apply = $PSCmdlet.ShouldProcess("Key: $Path, Name: $Name", "Remove Registry Value")
    return Invoke-RecordedChange -Path $Path -Name $Name -Value $null -NewType "None" -Category $Category -Apply $apply
}

function Get-RegistryTree {
    # Path of the key and of every key below it, parents first
    param([string]$Path)
    $Path
    $target = Resolve-RegistryKey -Path $Path
    $key = $target.Root.OpenSubKey($target.SubKey, $false)
    try { $children = @($key.GetSubKeyNames()) } finally { $key.Dispose() }
    foreach ($child in $children) { Get-RegistryTree -Path "$Path\$child" }
}

function Remove-RecordedRegistryKey {
    <#
        .SYNOPSIS
            Records and then deletes a registry key with all its values and subkeys.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [string]$Category
    )
    $apply = $PSCmdlet.ShouldProcess("Key: $Path", "Remove Registry Key")
    $plan = Get-ChangeTarget -Path $Path -Preview:(-not $apply)
    if ($plan.Status -or -not $apply) {
        $status = if ($plan.Status) { $plan.Status } else { "Preview" }
        return [PSCustomObject]@{ Path = $Path; Name = ""; Value = "Removed"; Status = $status; Message = $plan.Message; Targets = $plan.Targets }
    }

    $results = @(foreach ($target in $plan.Targets) {
            $status = "Success"
            try {
                $before = Get-TypedRegistryState -Path $target.Path -Name "(Default)"
                if ($before.ReadError) { throw $before.ReadError }
                if (-not $before.KeyExisted) { $status = "Skipped (Not Found)" }
                else {
                    $keyCategory = if ($Category) { $Category } else { Get-ChangeCategory -Path $target.Path -Name "(Key)" }
                    foreach ($keyPath in @(Get-RegistryTree -Path $target.Path)) {
                        Add-ChangeRecord -Kind Registry -Category $keyCategory -Path $keyPath -Name "(Key)" -OldType "Key" -NewType "None" -Hive $target.Hive
                        $resolved = Resolve-RegistryKey -Path $keyPath
                        $key = $resolved.Root.OpenSubKey($resolved.SubKey, $false)
                        try { $valueNames = @($key.GetValueNames()) } finally { $key.Dispose() }
                        foreach ($valueName in $valueNames) {
                            $shownName = if ($valueName -eq "") { "(Default)" } else { $valueName }
                            $state = Get-TypedRegistryState -Path $keyPath -Name $shownName
                            if ($state.ReadError) { throw $state.ReadError }
                            Add-ChangeRecord -Kind Registry -Category $keyCategory -Path $keyPath -Name $shownName -OldValue $state.Value -OldType $state.ValueKind -NewType "None" -Hive $target.Hive
                        }
                    }
                    $resolved = Resolve-RegistryKey -Path $target.Path
                    $resolved.Root.DeleteSubKeyTree($resolved.SubKey, $false)
                    if ((Get-TypedRegistryState -Path $target.Path -Name "(Default)").KeyExisted) { throw "The key is still there." }
                }
            }
            catch { $status = "Error: $($_.Exception.GetBaseException().Message)" }
            [PSCustomObject]@{ Path = $target.Path; Hive = $target.Hive; Status = $status }
        })
    return Join-ChangeResult -Path $Path -Name "" -Value "Removed" -Message $plan.Message -Results $results
}

function Remove-EmptyRegistryKey {
    <#
        .SYNOPSIS
            Deletes a key and its parents up to CreatedKey, but only those that are empty.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$CreatedKey
    )
    $current = $Path
    while ($current -eq $CreatedKey -or $current -like "$([WildcardPattern]::Escape($CreatedKey))\*") {
        $target = Resolve-RegistryKey -Path $current
        $key = $target.Root.OpenSubKey($target.SubKey, $false)
        if ($key) {
            try { $isEmpty = ($key.ValueCount -eq 0 -and $key.SubKeyCount -eq 0) } finally { $key.Dispose() }
            if (-not $isEmpty -or -not $PSCmdlet.ShouldProcess($current, "Remove empty registry key")) { return }
            $target.Root.DeleteSubKey($target.SubKey, $false)
        }
        $current = $current.Substring(0, $current.LastIndexOf('\'))
    }
}

function Set-TypedRegistryValue {
    <#
        .SYNOPSIS
            Writes a typed registry value after capturing its exact before-state, then verifies post-apply.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [object]$Value,

        [Parameter(Mandatory = $false)]
        [ValidateSet("DWord", "QWord", "String", "ExpandString", "Binary", "MultiString")]
        [string]$PropertyType = "DWord"
    )

    $result = [PSCustomObject]@{
        Path          = $Path
        Name          = $Name
        Value         = $Value
        ValueKind     = $PropertyType
        PreviousState = Get-TypedRegistryState -Path $Path -Name $Name
        Verified      = $false
        Status        = "Preview"
    }

    if ($PSCmdlet.ShouldProcess("Key: $Path, Name: $Name ($PropertyType)", "Set Value to $Value")) {
        try {
            Write-RegistryValue -Path $Path -Name $Name -Value $Value -Kind $PropertyType
            $result.Verified = $true
            $result.Status = "Success"
        }
        catch {
            $result.Status = "Error: $($_.Exception.GetBaseException().Message)"
        }
    }
    return $result
}

function Restore-TypedRegistryEntry {
    <#
        .SYNOPSIS
            Restores a registry entry to its exact previous value and type, or deletes it if Existed was false.
        .DESCRIPTION
            Returns Status Restored, Deleted, Conflict (the value was changed by someone else since), Preview or 'Error: ...'.
            Pass ExpectedAppliedType 'None' when the tool had deleted the value.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [PSCustomObject]$PreviousState,

        [Parameter(Mandatory = $false)]
        [object]$ExpectedAppliedValue = $null,

        [Parameter(Mandatory = $false)]
        [string]$ExpectedAppliedType = "",

        [Parameter(Mandatory = $false)]
        [switch]$ForceOverwrite
    )

    $path = $PreviousState.Path
    $name = $PreviousState.Name
    $result = [PSCustomObject]@{ Path = $path; Name = $name; Status = "Preview"; Verified = $false }

    $current = Get-TypedRegistryState -Path $path -Name $name
    if ($current.ReadError) {
        $result.Status = "Error: $($current.ReadError)"
        return $result
    }

    if ($name -eq "(Key)") {
        if ($PSCmdlet.ShouldProcess("Key: $path", "Create deleted registry key again")) {
            try {
                $target = Resolve-RegistryKey -Path $path
                $target.Root.CreateSubKey($target.SubKey).Dispose()
                $result.Status = "Restored"
                $result.Verified = $true
            }
            catch { $result.Status = "Error: $($_.Exception.GetBaseException().Message)" }
        }
        return $result
    }

    $kind = if ($PreviousState.ValueKind -and $PreviousState.ValueKind -ne "Unknown") { [string]$PreviousState.ValueKind } else { "String" }
    $isPrevious = if ($PreviousState.Existed) {
        $current.Existed -and $current.ValueKind -eq $kind -and (Test-SameRegistryData -First $current.Value -Second $PreviousState.Value)
    }
    else { -not $current.Existed }

    $isApplied = if ($ExpectedAppliedType -eq "None") { -not $current.Existed }
    elseif ($null -ne $ExpectedAppliedValue -or $ExpectedAppliedType) {
        $current.Existed -and (Test-SameRegistryData -First $current.Value -Second $ExpectedAppliedValue)
    }
    else { $true }

    if (-not $isPrevious -and -not $isApplied -and -not $ForceOverwrite) {
        Write-Verbose "'$path\$name' was changed after the tool ran and is left alone."
        $result.Status = "Conflict"
        return $result
    }

    $action = if ($PreviousState.Existed) { "Restore exact value ($kind)" } else { "Delete newly created registry value" }
    if ($PSCmdlet.ShouldProcess("Key: $path, Name: $name", $action)) {
        try {
            if (-not $isPrevious) {
                if ($PreviousState.Existed) { Write-RegistryValue -Path $path -Name $name -Value $PreviousState.Value -Kind $kind }
                else { Clear-RegistryValueData -Path $path -Name $name }
            }
            $result.Status = if ($PreviousState.Existed) { "Restored" } else { "Deleted" }
            $result.Verified = $true
        }
        catch { $result.Status = "Error: $($_.Exception.GetBaseException().Message)" }
    }
    return $result
}

Export-ModuleMember -Function Get-TypedRegistryState, Set-TypedRegistryValue, Restore-TypedRegistryEntry, Start-ChangeRecording, Stop-ChangeRecording, Add-ChangeRecord, Set-RecordedRegistryValue, Remove-RecordedRegistryValue, Remove-RecordedRegistryKey, Remove-EmptyRegistryKey, Test-KnownTweakValue, Get-ChangeCategory, Test-EnterpriseEdition
