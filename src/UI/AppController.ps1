<#
    .SYNOPSIS
        NH Win Debloater - window logic
    .DESCRIPTION
        Fills and drives MainWindow.xaml. Texts are in Translations.json, colours in the XAML, and all changes to
        Windows are made by the modules in src\Core. The settings table (Get-SettingTable) and the app catalog
        (Get-AppCatalog) are the only sources for the lists, the review page, the run and the result page.
#>

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')]
param()

$script:Ui = @{}
$script:State = @{}
$script:Text = @{}
$script:Settings = @()

# Publisher names of PC makers: HP, Acer, ASUS, Samsung, MSI, Lenovo, LG and Dell
$script:MakerPattern = '^(AD2F1837|AcerInc|B9ECED6F|SAMSUNG|9426MICRO|E0469640|E046963F|Lenovo|LGElectronics|DellInc)'

# Advertising, registration and extras of PC makers: ticked by default. Tools for battery, keys, drivers and support are not
$script:MakerExtraPattern = '^(AD2F1837\.HP(AIExperienceCenter|ConnectedMusic|ConnectedPhoto\w*|EasyClean|FileViewer|JumpStarts|QuickDrop|Registration|SystemInformation|Welcome|WorkWell)|AcerIncorporated\.Acer(Registration|Collection\w*)|B9ECED6F\.Glidex|DellInc\.(PartnerPromo|DellCustomerConnect|DellMobileConnect)|SAMSUNGELECTRONICSCO\.?LTD\.(SamsungWelcome|Bixby|PENUP))$'

# Apps that many people install themselves: listed only when Windows also gives them to new accounts, so they came with the PC
$script:EverydayPattern = 'WhatsApp|Spotify|Netflix|PrimeVideo|Amazon\.com|^Disney\.|HULU|^FACEBOOK\.|TikTok|LinkedIn|Pandora|Flipboard|Duolingo|AdobePhotoshop|SketchBook|PicsArt|WinZip'

# Drop-downs: only one option of each can be chosen
$script:Choices = [ordered]@{
    AppsView    = @("AppsByCategory", "AppsGrid", "AppsList")
    SearchStyle = @("SearchHidden", "SearchIcon", "SearchIconLabel", "SearchBox")
    Combine     = @("CombineAlways", "CombineFull", "CombineNever")
    Screens     = @("ScreensAll", "ScreensMainAndOwn", "ScreensOwn")
    OpenAt      = @("OpenHome", "LaunchToThisPC", "OpenDownloads")
    Letters     = @("LettersFirst", "LettersLast", "LettersHidden")
    AltTab      = @("AltTabNone", "AltTabThree", "AltTabFive")
    NumLock     = @("NumLockOn", "NumLockOff")
}

# Cards of the settings page, in order. A name with * is a drop-down.
$script:Cards = [ordered]@{
    Privacy  = @("Telemetry", "ActivityHistory", "AdvertisingId", "TailoredExp", "TypingData", "OnlineSpeech", "WebsiteLanguage", "RecentFiles", "FindMyDevice", "Location", "ScheduledTasks")
    Taskbar  = @("*SearchStyle", "AlignLeft", "HideWidgets", "HideChat", "HideTaskView", "EnableEndTask", "LastActiveClick", "ClockSeconds", "*Combine", "*Screens")
    Explorer = @("*OpenAt", "ShowExt", "ShowHidden", "ClassicContextMenu", "HideOneDriveNav", "HideHomeNav", "HideGalleryNav", "Hide3DObjects", "DuplicateDrives", "CompactExplorer", "FullPathTitle", "*Letters", "MenuShare", "MenuGiveAccess", "MenuLibrary")
    Tips     = @("ConsumerFeatures", "LockScreenAds", "SettingsHome", "FeedbackPrompts", "FinishSetup", "ExplorerAds", "DisableSpotlight")
    Start    = @("BingSearch", "SearchHighlights", "StartRecommended", "StartMorePins", "StartPhone", "*AppsView", "ClearStartPins")
    System   = @("BackgroundApps", "Notifications", "StorageSense", "FastStartup", "StartupDelay", "LockScreen", "StandbyNetwork", "BitLocker")
    AI       = @("CopilotPolicy", "*CopilotAppx", "RecallAI", "PaintAI", "NotepadAI")
    Update   = @("DeliveryOpt", "AutoRestart", "EarlyUpdates", "DriverUpdates", "DeviceApps")
    Browsers = @("EdgeBackground", "EdgeAds", "EdgeAI", "ChromeAI", "ChromeBackground", "BraveExtras")
    Windows  = @("Snapping", "Multitasking", "SnapFlyout", "*AltTab")
    Input    = @("MousePrecision", "StickyKeys", "*NumLock")
    Look     = @("DarkMode", "Transparency", "Animations")
    Games    = @("GameDVR")
}

#region Texts, colours, small helpers

function Get-UiText {
    <#
        .SYNOPSIS
            Returns a text in the chosen language, with English for what is not translated.
    #>
    param([string]$Key, [object[]]$Value)
    $text = [string]$script:Text[$Key]
    if ($null -ne $Value -and $Value.Count -gt 0) { return ($text -f $Value) }
    return $text
}

function Get-TranslationTable {
    <#
        .SYNOPSIS
            Reads all texts of one language. 'auto' follows the Windows display language.
    #>
    param([string]$Path, [string]$Language)

    $all = [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    $names = @($all.PSObject.Properties.Name)
    if ($Language -eq "auto") {
        $short = (Get-UICulture).TwoLetterISOLanguageName
        $Language = @($names | Where-Object { $_ -like "$short-*" })[0]
    }

    $table = @{}
    foreach ($property in $all."en-US".PSObject.Properties) { $table[$property.Name] = [string]$property.Value }
    if ($Language -and $names -contains $Language) {
        foreach ($property in $all.$Language.PSObject.Properties) {
            if ($property.Value) { $table[$property.Name] = [string]$property.Value }
        }
    }
    return $table
}

function Sync-Language {
    <#
        .SYNOPSIS
            Loads the chosen language and refreshes every text in the window.
    #>
    param([string]$Language = "auto")

    $script:Text = Get-TranslationTable -Path $script:State.TranslationsPath -Language $Language
    $strings = [System.Windows.ResourceDictionary]::new()
    foreach ($key in $script:Text.Keys) { $strings["S.$key"] = $script:Text[$key] }
    $merged = $script:Ui.Window.Resources.MergedDictionaries
    if ($merged.Count -gt 1) { $merged[1] = $strings } else { $merged.Add($strings) }

    foreach ($setting in $script:Settings) {
        Sync-SettingBox -Setting $setting
    }
    Sync-SettingCard
    foreach ($app in @($script:State.Apps)) { if ($app.Box) { Sync-AppBox -App $app } }
    Sync-ScopeAccess
    Sync-Selection
    Show-Stage -Stage $script:State.Stage
}

function Sync-Theme {
    <#
        .SYNOPSIS
            Shows the window in dark or light colours. 'auto' follows the Windows app setting.
    #>
    param([ValidateSet("auto", "dark", "light")][string]$Theme = "auto")

    if ($Theme -eq "auto") {
        $personalize = Get-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" -ErrorAction SilentlyContinue
        $Theme = if ($personalize -and $personalize.AppsUseLightTheme -eq 1) { "light" } else { "dark" }
    }
    $resources = $script:Ui.Window.Resources
    $resources.MergedDictionaries[0] = if ($Theme -eq "light") { $resources["LightTheme"] } else { $script:State.DarkTheme }
}

function Sync-Animation {
    <#
        .SYNOPSIS
            Uses short fades only when Windows animations and the option in the window are both on.
    #>
    $script:State.Animate = ([System.Windows.SystemParameters]::ClientAreaAnimation -and [bool]$script:Ui.ChkPrefAnimations.IsChecked)
    $script:Ui.Window.Resources["MenuAnimation"] = if ($script:State.Animate) {
        [System.Windows.Controls.Primitives.PopupAnimation]::Fade
    } else {
        [System.Windows.Controls.Primitives.PopupAnimation]::None
    }
}

function ConvertTo-ListRow {
    <#
        .SYNOPSIS
            Creates the data of one list row, as the RowTemplate in the XAML shows it.
    #>
    param([string]$Label = "", [string]$Tone = "Blue", [string]$Title, [string]$Detail = "", [string]$Loss = "", [string]$Note = "")
    return [PSCustomObject]@{ Label = $Label; Tone = $Tone; Title = $Title; Detail = $Detail; Loss = $Loss; Note = $Note }
}

function Write-AccessibleName {
    <#
        .SYNOPSIS
            Gives a row the name that a screen reader reads.
    #>
    param([System.Windows.DependencyObject]$Element, [PSCustomObject]$Row)
    $name = @($Row.Title, $Row.Label, $Row.Detail, $Row.Loss, $Row.Note | Where-Object { $_ }) -join ". "
    [System.Windows.Automation.AutomationProperties]::SetName($Element, $name)
}

function Add-ListRow {
    <#
        .SYNOPSIS
            Adds one row, or a heading, to a list in the window.
    #>
    param([System.Windows.Controls.ItemsControl]$List, [PSCustomObject]$Row, [string]$Heading)

    if ($Heading) {
        $block = [System.Windows.Controls.TextBlock]::new()
        $block.Style = $script:Ui.Window.Resources["H2"]
        $block.Text = $Heading
        $block.Margin = [System.Windows.Thickness]::new(0, $(if ($List.Items.Count -gt 0) { 16 } else { 4 }), 0, 6)
        [System.Windows.Automation.AutomationProperties]::SetName($block, $Heading)
        $null = $List.Items.Add($block)
        return
    }
    $presenter = [System.Windows.Controls.ContentPresenter]::new()
    $presenter.ContentTemplate = $script:Ui.Window.Resources["RowTemplate"]
    $presenter.Content = $Row
    $presenter.Margin = [System.Windows.Thickness]::new(0, 5, 0, 5)
    $null = $List.Items.Add($presenter)
}

function Invoke-UiRefresh {
    <#
        .SYNOPSIS
            Lets the window draw and take clicks while work is going on.
    #>
    $script:Ui.Window.Dispatcher.Invoke([Action] { }, [System.Windows.Threading.DispatcherPriority]::Background)
}

function Show-Busy {
    <#
        .SYNOPSIS
            Shows a short text while the window is busy; without a text the box is hidden again.
    #>
    param([string]$Message)
    $script:Ui.TxtBusy.Text = $Message
    $script:Ui.BusyBox.Visibility = if ($Message) { "Visible" } else { "Collapsed" }
    $script:Ui.Window.Cursor = if ($Message) { [System.Windows.Input.Cursors]::Wait } else { $null }
    # Clicks made during the wait arrive in this refresh and are ignored, because IsBusy is still set
    if ($Message) { $script:State.IsBusy = $true }
    Invoke-UiRefresh
    if (-not $Message) { $script:State.IsBusy = $false }
}

function Open-Target {
    <#
        .SYNOPSIS
            Opens a web page, folder or Windows page for the user.
    #>
    param([string]$Target)
    try { Start-Process -FilePath $Target -ErrorAction Stop }
    catch { Show-Message -Title (Get-UiText "ErrTitle") -Message (Get-UiText "ErrOpen" $Target, $_.Exception.Message) }
}

function Test-IsElevated {
    <#
        .SYNOPSIS
            True when the program runs with administrator rights.
    #>
    $principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

#endregion

#region Questions and dialogs

function Show-Modal {
    <#
        .SYNOPSIS
            Opens a dialog inside the window and keeps the keyboard in it.
    #>
    param([string]$Name, [string]$Focus)
    foreach ($popup in @("PopupSupport", "PopupQuickActions", "PopupAppCategories", "PopupSelectiveRestore")) { $script:Ui[$popup].IsOpen = $false }
    $script:Ui.BtnNext.IsDefault = $false
    $script:Ui[$Name].Visibility = "Visible"
    if ($Focus) { $null = $script:Ui[$Focus].Focus() }
}

function Hide-Modal {
    <#
        .SYNOPSIS
            Closes a dialog inside the window.
    #>
    param([string]$Name)
    $script:Ui[$Name].Visibility = "Collapsed"
    $script:Ui.BtnNext.IsDefault = $true
}

function Show-Question {
    <#
        .SYNOPSIS
            Asks in a dialog inside the window and returns true for yes. Esc and closing the window mean no.
    #>
    param([string]$Title, [string]$Message, [string]$Warning, [string]$Yes, [string]$No)

    $script:Ui.TxtConfirmTitle.Text = $Title
    $script:Ui.TxtConfirmText.Text = $Message
    $script:Ui.TxtConfirmWarning.Text = $Warning
    $script:Ui.BoxConfirmWarning.Visibility = if ($Warning) { "Visible" } else { "Collapsed" }
    $script:Ui.BtnConfirmYes.Content = $Yes
    $script:Ui.BtnConfirmNo.Content = $No
    $script:Ui.BtnConfirmNo.Visibility = if ($No) { "Visible" } else { "Collapsed" }

    $script:State.Answer = $false
    $script:State.QuestionFrame = [System.Windows.Threading.DispatcherFrame]::new()
    # The safe answer has the keyboard focus
    Show-Modal -Name "ModalConfirm" -Focus $(if ($No) { "BtnConfirmNo" } else { "BtnConfirmYes" })
    try { [System.Windows.Threading.Dispatcher]::PushFrame($script:State.QuestionFrame) }
    finally {
        $script:State.QuestionFrame = $null
        Hide-Modal -Name "ModalConfirm"
    }
    return $script:State.Answer
}

function Close-Question {
    <#
        .SYNOPSIS
            Ends the open question with the given answer.
    #>
    param([bool]$Answer)
    $script:State.Answer = $Answer
    if ($script:State.QuestionFrame) { $script:State.QuestionFrame.Continue = $false }
}

function Show-Message {
    <#
        .SYNOPSIS
            Shows a message with one button.
    #>
    param([string]$Title, [string]$Message, [string]$Warning)
    $null = Show-Question -Title $Title -Message $Message -Warning $Warning -Yes (Get-UiText "OkBtn")
}

#endregion

#region What can be changed

function Get-SettingTable {
    <#
        .SYNOPSIS
            Lists every setting: which checkbox it has, what Recommended and Custom select, whom it touches, what it runs.
        .DESCRIPTION
            Where: Machine = the whole PC, User = one account, Both = parts of both.
            Risk: Safe, Optional or Check (read the note first).
            Key is also the name in saved profiles; OldKey is accepted from older profiles.
    #>
    $shell = { param($Preview, $Id) Set-ShellSetting -SettingId $Id -Confirm:$false -WhatIf:$Preview }
    $privacy = { param($Preview, $Id) Set-PrivacySetting -SettingId $Id -Enable $true -Confirm:$false -WhatIf:$Preview }
    $catalog = { param($Preview, $Id) Set-CatalogSetting -SettingId $Id -Confirm:$false -WhatIf:$Preview }

    $table = @(
        @{ Key = "Telemetry"; Group = "Privacy"; Recommended = $true; Custom = $true; Where = "Machine"; Risk = "Safe"; Id = "DisableTelemetry"; Run = $privacy }
        @{ Key = "BingSearch"; Group = "Privacy"; Recommended = $true; Custom = $true; Where = "Both"; Risk = "Safe"; Id = "DisableBingSearch"; Run = $privacy }
        @{ Key = "AdvertisingId"; Group = "Privacy"; Recommended = $true; Custom = $true; Where = "User"; Risk = "Safe"; Id = "DisableAdvertisingId"; Run = $privacy }
        @{ Key = "ActivityHistory"; Group = "Privacy"; Recommended = $true; Custom = $true; Where = "Machine"; Risk = "Safe"; Id = "DisableActivityHistory"; Run = $privacy }
        @{ Key = "TailoredExp"; Group = "Privacy"; Recommended = $true; Custom = $true; Where = "User"; Risk = "Safe"; Id = "DisableTailoredExperiences"; Run = $privacy }

        @{ Key = "ShowExt"; Group = "Shell"; Recommended = $true; Custom = $true; Where = "User"; Risk = "Safe"; Id = "ShowFileExtensions"; Run = $shell }
        @{ Key = "ShowHidden"; Group = "Shell"; Recommended = $true; Custom = $true; Where = "User"; Risk = "Safe"; Id = "ShowHiddenFiles"; Run = $shell }
        @{ Key = "LaunchToThisPC"; OldKey = "ExplorerThisPC"; Group = "Shell"; Recommended = $true; Custom = $true; Where = "User"; Risk = "Safe"; Id = "ExplorerToThisPC"; Run = $shell }
        @{ Key = "ClassicContextMenu"; Group = "Shell"; Recommended = $true; Custom = $true; Where = "User"; Classes = $true; Risk = "Safe"; Run = { param($Preview) Set-ClassicContextMenuTweak -EnableClassic $true -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "HideWidgets"; Group = "Shell"; Recommended = $true; Custom = $true; Where = "Both"; Risk = "Safe"; Id = "HideWidgets"; Run = $shell }
        @{ Key = "HideChat"; Group = "Shell"; Recommended = $true; Custom = $true; Where = "User"; Risk = "Safe"; Id = "HideChat"; Run = $shell }
        @{ Key = "EnableEndTask"; Box = "ChkEndTask"; Group = "Shell"; Recommended = $true; Custom = $true; Where = "User"; Risk = "Safe"; Id = "EnableEndTask"; Run = $shell }
        @{ Key = "AlignLeft"; Group = "Shell"; Recommended = $true; Custom = $false; Where = "User"; Risk = "Optional"; Id = "TaskbarAlignLeft"; Run = $shell }
        @{ Key = "HideOneDriveNav"; Group = "Shell"; Recommended = $true; Custom = $false; Where = "User"; Classes = $true; Risk = "Optional"; Id = "HideOneDriveNav"; Run = $shell }
        @{ Key = "HideGalleryNav"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Classes = $true; Risk = "Optional"; Id = "HideGalleryNav"; Run = $shell }
        @{ Key = "ClearStartPins"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "Both"; Risk = "Check"; Run = { param($Preview) Clear-StartMenuCloudStubs -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "Hide3DObjects"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "Machine"; Risk = "Optional"; Id = "Hide3DObjects"; Run = $shell }
        @{ Key = "SearchHighlights"; Group = "Shell"; Recommended = $true; Custom = $true; Where = "Both"; Risk = "Safe"; Id = "HideSearchHighlights"; Run = $shell }
        @{ Key = "StartRecommended"; Group = "Shell"; Recommended = $true; Custom = $true; Where = "Both"; Risk = "Safe"; Run = { param($Preview) Set-StartMenuRecommendedTweak -HideRecommended $true -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "CompactExplorer"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Id = "ShowCompactExplorer"; Run = $shell }
        @{ Key = "Multitasking"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = { param($Preview) Set-MultitaskingTweak -DisableSnapSuggestions $true -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "SnapFlyout"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Id = "DisableSnapFlyout"; Run = $shell }

        @{ Key = "GameDVR"; Group = "Gaming"; Recommended = $false; Custom = $false; Where = "Both"; Risk = "Optional"; Run = { param($Preview) Set-GameDVRPlaybackTweak -DisableGameDVR $true -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "DeliveryOpt"; Group = "Gaming"; Recommended = $true; Custom = $true; Where = "Both"; Risk = "Safe"; Run = { param($Preview) Set-DeliveryOptimizationTweak -DisableP2P $true -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "EdgeBackground"; Group = "Gaming"; Recommended = $true; Custom = $true; Where = "Machine"; Risk = "Safe"; Run = { param($Preview) Set-EdgeBackgroundTweak -DisableEdgeBackground $true -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "ScheduledTasks"; Group = "Gaming"; Recommended = $false; Custom = $false; Where = "Machine"; Risk = "Optional"; Run = { param($Preview) Set-TelemetryScheduledTasksTweak -DisableTasks $true -Confirm:$false -WhatIf:$Preview } }

        @{ Key = "ConsumerFeatures"; Group = "Extras"; Recommended = $true; Custom = $true; Where = "Both"; Risk = "Safe"; Run = { param($Preview) Set-ConsumerFeatureTweak -Disable $true -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "LockScreenAds"; Group = "Extras"; Recommended = $true; Custom = $true; Where = "User"; Risk = "Safe"; Run = { param($Preview) Set-LockScreenTweak -Disable $true -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "MousePrecision"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = { param($Preview) Set-MousePrecisionTweak -DisableAcceleration $true -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "StickyKeys"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = { param($Preview) Set-StickyKeysTweak -DisableShortcut $true -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "StorageSense"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Check"; Run = { param($Preview) Set-StorageSenseTweak -DisableStorageSense $true -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "SettingsHome"; Group = "Extras"; Recommended = $true; Custom = $true; Where = "User"; Risk = "Safe"; Run = { param($Preview) Set-SettingsHomeTweak -DisableHomeRecommendations $true -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "DisableSpotlight"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = { param($Preview) Set-WindowsSpotlightTweak -Disable $true -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "EdgeAds"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "Both"; Risk = "Optional"; Run = { param($Preview) Set-EdgeAdsTweak -Disable $true -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "BackgroundApps"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "Both"; Risk = "Check"; Run = { param($Preview) Set-BackgroundAppsTweak -Disable $true -Confirm:$false -WhatIf:$Preview } }

        @{ Key = "CopilotPolicy"; Group = "AI"; Recommended = $true; Custom = $true; Where = "Both"; Risk = "Safe"; Run = { param($Preview) Set-CopilotAITweak -DisableCopilot $true -RemoveAppxPackage $false -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "RecallAI"; Group = "AI"; Recommended = $true; Custom = $true; Where = "Both"; Risk = "Check"; Run = { param($Preview) Set-RecallAITweak -DisableRecall $true -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "EdgeAI"; Group = "AI"; Recommended = $true; Custom = $true; Where = "Machine"; Risk = "Safe"; Run = { param($Preview) Set-ApplicationAITweak -DisableEdgeAI $true -DisablePaintAI $false -DisableNotepadAI $false -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "PaintAI"; Group = "AI"; Recommended = $true; Custom = $true; Where = "Machine"; Risk = "Optional"; Run = { param($Preview) Set-ApplicationAITweak -DisableEdgeAI $false -DisablePaintAI $true -DisableNotepadAI $false -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "NotepadAI"; Group = "AI"; Recommended = $true; Custom = $true; Where = "Machine"; Risk = "Optional"; Run = { param($Preview) Set-ApplicationAITweak -DisableEdgeAI $false -DisablePaintAI $false -DisableNotepadAI $true -Confirm:$false -WhatIf:$Preview } }

        @{ Key = "FastStartup"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "Machine"; Risk = "Optional"; Run = { param($Preview) Set-FastStartupTweak -DisableFastStartup $true -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "BitLocker"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "Machine"; Risk = "Check"; Run = { param($Preview) Set-BitLockerAutoEncryptTweak -Prevent $true -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "AutoRestart"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "Machine"; Risk = "Optional"; Run = { param($Preview) Set-WindowsUpdatePolicyTweak -PreventAutoReboot $true -ExcludeDrivers $false -Confirm:$false -WhatIf:$Preview } }
        @{ Key = "DriverUpdates"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "Machine"; Risk = "Check"; Run = { param($Preview) Set-WindowsUpdatePolicyTweak -PreventAutoReboot $false -ExcludeDrivers $true -Confirm:$false -WhatIf:$Preview } }

        @{ Key = "TypingData"; Group = "Privacy"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "OnlineSpeech"; Group = "Privacy"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "WebsiteLanguage"; Group = "Privacy"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "RecentFiles"; Group = "Privacy"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "Location"; Group = "Privacy"; Recommended = $false; Custom = $false; Where = "Machine"; Risk = "Check"; Run = $catalog }
        @{ Key = "FindMyDevice"; Group = "Privacy"; Recommended = $false; Custom = $false; Where = "Machine"; Risk = "Optional"; Run = $catalog }
        @{ Key = "FeedbackPrompts"; Group = "Extras"; Recommended = $true; Custom = $true; Where = "Both"; Risk = "Safe"; Run = $catalog }
        @{ Key = "FinishSetup"; Group = "Extras"; Recommended = $true; Custom = $true; Where = "User"; Risk = "Safe"; Run = $catalog }
        @{ Key = "ExplorerAds"; Group = "Extras"; Recommended = $true; Custom = $true; Where = "User"; Risk = "Safe"; Run = $catalog }
        @{ Key = "StartMorePins"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "StartPhone"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "AppsByCategory"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "AppsGrid"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "AppsList"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "SearchHidden"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "SearchIcon"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "SearchIconLabel"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "SearchBox"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "HideTaskView"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "LastActiveClick"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "ClockSeconds"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "CombineAlways"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "CombineFull"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "CombineNever"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "ScreensAll"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "ScreensMainAndOwn"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "ScreensOwn"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "OpenHome"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "OpenDownloads"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "HideHomeNav"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Classes = $true; Run = $catalog }
        @{ Key = "LettersFirst"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "LettersLast"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "LettersHidden"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "FullPathTitle"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "MenuShare"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "MenuGiveAccess"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "MenuLibrary"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "DuplicateDrives"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "Machine"; Risk = "Optional"; Run = $catalog }
        @{ Key = "DarkMode"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "Transparency"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "Animations"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "Snapping"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "AltTabNone"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "AltTabThree"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "AltTabFive"; Group = "Shell"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "Notifications"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Check"; Run = $catalog }
        @{ Key = "StartupDelay"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "LockScreen"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "Machine"; Risk = "Optional"; Run = $catalog }
        @{ Key = "StandbyNetwork"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "Machine"; Risk = "Optional"; Run = $catalog }
        @{ Key = "NumLockOn"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "NumLockOff"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "User"; Risk = "Optional"; Run = $catalog }
        @{ Key = "EarlyUpdates"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "Machine"; Risk = "Optional"; Run = $catalog }
        @{ Key = "DeviceApps"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "Machine"; Risk = "Optional"; Run = $catalog }
        @{ Key = "ChromeAI"; Group = "AI"; Recommended = $false; Custom = $false; Where = "Machine"; Risk = "Optional"; Run = $catalog }
        @{ Key = "ChromeBackground"; Group = "Gaming"; Recommended = $false; Custom = $false; Where = "Machine"; Risk = "Optional"; Run = $catalog }
        @{ Key = "BraveExtras"; Group = "Extras"; Recommended = $false; Custom = $false; Where = "Machine"; Risk = "Optional"; Run = $catalog }
    )

    $choiceOf = @{}
    foreach ($choice in $script:Choices.Keys) { foreach ($key in $script:Choices[$choice]) { $choiceOf[$key] = $choice } }
    $builds = @{}
    foreach ($entry in Get-CatalogSetting) { $builds[$entry.Id] = $entry.MinBuild }
    foreach ($entry in $table) {
        if (-not $entry.Id) { $entry.Id = $entry.Key }
        $entry.Choice = [string]$choiceOf[$entry.Key]
        $entry.MinBuild = [int]$builds[$entry.Key]
        $entry.Applied = $false
        # Options of a drop-down have a checkbox too, which is not shown: every part of the program reads the same ticks
        $entry.Box = [System.Windows.Controls.CheckBox]::new()
        $entry.Box.Name = "Chk$($entry.Key)"
        $entry.Box.Tag = $entry.Key
        $script:Ui[$entry.Box.Name] = $entry.Box
        [PSCustomObject]$entry
    }
}

function Get-SettingTitle {
    <#
        .SYNOPSIS
            Returns the name of a setting; for an option of a drop-down with the name of the drop-down before it.
    #>
    param([PSCustomObject]$Setting)
    $title = Get-UiText "Set$($Setting.Key)"
    if ($Setting.Choice) { return "$(Get-UiText "Pick$($Setting.Choice)"): $title" }
    return $title
}

function Get-RiskLabel {
    <#
        .SYNOPSIS
            Returns the label text and colour of a risk level.
    #>
    param([string]$Risk)
    switch ($Risk) {
        "Safe"     { return @((Get-UiText "TierSafe"), "Green") }
        "Optional" { return @((Get-UiText "TierOptional"), "Amber") }
        "Unsafe"   { return @((Get-UiText "TierRisk"), "Red") }
        "Check"    { return @((Get-UiText "TierCheck"), "Red") }
        default    { return @((Get-UiText "TierOther"), "Blue") }
    }
}

function ConvertTo-SettingRow {
    <#
        .SYNOPSIS
            Describes a setting in the chosen language, with its limit in the chosen scope.
    #>
    param([PSCustomObject]$Setting)
    $label, $tone = Get-RiskLabel -Risk $Setting.Risk
    $limit = Get-SettingLimit -Setting $Setting
    $loss = if ($limit) { Get-UiText $limit } else { "" }
    return ConvertTo-ListRow -Label $label -Tone $tone -Title (Get-SettingTitle -Setting $Setting) -Detail (Get-UiText "Note$($Setting.Key)") -Loss $loss -Note (Get-UiText "Where$($Setting.Where)")
}

function Get-SettingLimit {
    <#
        .SYNOPSIS
            Returns the text key of what a setting cannot do in the chosen scope. Keys that start with Skip mean it is not run.
    #>
    param([PSCustomObject]$Setting)
    if ($Setting.MinBuild -gt $script:State.Build) { return "SkipNeedsBuild" }
    switch (Get-SelectedScope) {
        "CurrentUser" {
            if ($Setting.Where -eq "Machine") { return "SkipNeedsAll" }
            if ($Setting.Where -eq "Both") { return "LimitPart" }
        }
        "DefaultUser" { if ($Setting.Classes) { return "SkipNotForNew" } }
        "AllUsers" {
            if ($script:State.OtherAccount -and $Setting.Classes) { return "SkipOtherAccount" }
            if ($script:State.OtherAccount -and $Setting.Where -ne "Machine") { return "LimitNewOnly" }
            if ($Setting.Classes) { return "LimitThisAccount" }
        }
    }
    return ""
}

function Get-SelectedScope {
    <#
        .SYNOPSIS
            Returns the scope that is chosen on the first page.
    #>
    if ($script:Ui.RadioScopeCurrentUser.IsChecked) { return "CurrentUser" }
    if ($script:Ui.RadioScopeDefaultUser.IsChecked) { return "DefaultUser" }
    return "AllUsers"
}

function Test-CustomMode {
    <#
        .SYNOPSIS
            True when the user chose Custom instead of Recommended.
    #>
    return [bool]$script:Ui.BtnCustomTuning.IsChecked
}

function Get-SelectedSetting {
    <#
        .SYNOPSIS
            Lists the settings that the run will process.
    #>
    $custom = Test-CustomMode
    return @($script:Settings | Where-Object { if ($custom) { [bool]$_.Box.IsChecked } else { $_.Recommended } })
}

#endregion

#region Apps

function Get-AppLossKey {
    <#
        .SYNOPSIS
            Returns the text key that says what the user loses with an app, or an empty text.
    #>
    param([string]$AppId, [string]$Risk)
    $rules = [ordered]@{
        'OneDrive'                                    = "LossOneDrive"
        'Copilot'                                     = "LossCopilot"
        'WhatsApp'                                    = "LossChat"
        'Teams|SkypeApp|Messaging'                    = "LossMeetings"
        'OutlookForWindows|windowscommunicationsapps' = "LossMail"
        'YourPhone|CrossDevice'                       = "LossPhone"
        'QuickAssist'                                 = "LossQuickAssist"
        'GetHelp'                                     = "LossGetHelp"
        'Todos|OneNote|Journal|SamsungNotes|Whiteboard' = "LossNotes"
        'MicrosoftFamily'                             = "LossFamily"
        'WebExperience|WidgetsPlatform'               = "LossWidgets"
        'RemoteDesktop|Windows365'                    = "LossRemote"
        'Xbox|GamingApp'                              = "LossXbox"
        'Solitaire|king\.com|Asphalt|CookingFever|FarmVille|HiddenCity|MarchofEmpires|RoyalRevolt|MagicKingdoms|CaesarsSlots' = "LossGame"
        'Instagram|LinkedIn|Facebook\.Facebook|TikTok|Netflix|Spotify|PrimeVideo|Disney\.|Hulu|Pandora|Duolingo|Amazon' = "LossSignIn"
        'McAfee'                                      = "LossSecurity"
        $script:MakerPattern                          = "LossVendor"
    }
    if ($AppId -match $script:MakerExtraPattern) { return "" }
    foreach ($pattern in $rules.Keys) { if ($AppId -match $pattern) { return $rules[$pattern] } }
    if ($Risk -eq "Unsafe") { return "LossUnsafe" }
    return ""
}

function Test-DefaultTick {
    <#
        .SYNOPSIS
            True when a preset app is selected by default. These rules are the owner's choice.
    #>
    param([string]$AppId)
    $keep = @(
        "Microsoft.OutlookForWindows", "Microsoft.windowscommunicationsapps", "Microsoft.Office.OneNote", "5319275A.WhatsAppDesktop"
        # Help, phone and parental controls
        "Microsoft.GetHelp", "Microsoft.YourPhone", "MicrosoftWindows.CrossDevice", "MicrosoftCorporationII.MicrosoftFamily"
        "Microsoft.GamingApp", "5A894077.McAfeeSecurity"
    )
    if ($AppId -in $keep) { return $false }
    if ($AppId -match $script:MakerPattern) { return ($AppId -match $script:MakerExtraPattern) }
    return ($AppId -notmatch "Copilot|OneDrive|Xbox")
}

function Get-AppCatalog {
    <#
        .SYNOPSIS
            Lists the apps of the presets and of the PC maker, each once, with its state on this PC. Apps that the user installed are left out.
    #>
    param([PSCustomObject]$Inventory, [string]$PresetsPath)

    $catalog = [ordered]@{}
    $taken = @{}
    foreach ($preset in @("Default", "Minimal", "Deep")) {
        $group = if ($preset -eq "Default") { "Recommended" } else { $preset }
        foreach ($app in @(Resolve-PresetApp -PresetsPath $PresetsPath -Preset $preset -Inventory $Inventory)) {
            if (Test-IsProtectedApp -AppId $app.AppId -PresetsPath $PresetsPath) { continue }
            if ($app.AppId -match $script:EverydayPattern -and $app.IsInstalled -and -not $app.IsProvisioned) { continue }
            if (-not $catalog.Contains($app.AppId)) {
                $tick = Test-DefaultTick -AppId $app.AppId
                # 'Safe' is only for what is ticked by default; an app that people may use is their choice
                $risk = if ($app.Recommendation -eq "unsafe") { "Unsafe" } elseif ($tick) { "Safe" } else { "Optional" }
                $catalog[$app.AppId] = [PSCustomObject]@{
                    AppId        = $app.AppId
                    Name         = $app.DisplayName
                    Description  = [string]$app.Description
                    Risk         = $risk
                    LossKey      = Get-AppLossKey -AppId $app.AppId -Risk $risk
                    Groups       = [System.Collections.Generic.List[string]]::new()
                    DefaultTick  = $tick
                    Installed    = [bool]$app.IsInstalled
                    InstalledForMe = [bool]$app.InstalledForCurrentUser
                    Provisioned  = [bool]$app.IsProvisioned
                    Names        = @(@($app.AppId) + @($app.Aliases) + @($app.PackageNames) | Where-Object { $_ })
                    StoreId      = [string]$app.StoreId
                    Box          = $null
                }
            }
            $entry = $catalog[$app.AppId]
            $entry.Groups.Add($group)
            foreach ($name in $entry.Names) { $taken[$name] = $true }
            if ($preset -eq "Deep") {
                if ($app.AppId -match $script:MakerPattern) { $entry.Groups.Add("Oem") }
                if ($app.AppId -match "Xbox|Gaming|GameOverlay") { $entry.Groups.Add("Xbox") }
                if ($app.AppId -match "BingNews|BingWeather|BingSports|BingFinance|Zune|Clipchamp|Photos") { $entry.Groups.Add("Media") }
            }
        }
    }

    $mySid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $forMe = @{}
    foreach ($package in @($Inventory.Installed)) {
        $users = @($package.Users | Where-Object { $_ })
        if ($users.Count -eq 0 -or @($users | Where-Object { $_.Sid -eq $mySid -and $_.InstallState -notin @("Staged", "NotInstalled") -and $_.InstallState -notlike "*pending removal*" }).Count -gt 0) {
            $forMe[$package.Name] = $true
        }
    }
    foreach ($app in @(Get-InstalledDebloatApp -PresetsPath $PresetsPath -ExcludeCoreFrameworks -Inventory $Inventory)) {
        if ($app.IsProtected -or $taken[$app.AppId]) { continue }
        if ($app.AppId -notmatch $script:MakerPattern) { continue }
        $tick = Test-DefaultTick -AppId $app.AppId
        $risk = if ($tick) { "Safe" } else { "Optional" }
        $groups = [System.Collections.Generic.List[string]]::new()
        if ($tick) { $groups.Add("Recommended") }
        $groups.Add("Deep")
        $groups.Add("Oem")
        $catalog[$app.AppId] = [PSCustomObject]@{
            AppId        = $app.AppId
            Name         = Format-AppDisplayName -PackageName $app.AppId
            Description  = ""
            Risk         = $risk
            LossKey      = Get-AppLossKey -AppId $app.AppId -Risk $risk
            Groups       = $groups
            DefaultTick  = $tick
            Installed    = $true
            InstalledForMe = [bool]$forMe[$app.AppId]
            Provisioned  = [bool]$app.IsProvisioned
            Names        = @($app.AppId)
            StoreId      = ""
            Box          = $null
        }
    }
    $order = @{ Safe = 0; Optional = 1; Unsafe = 2 }
    return @($catalog.Values | Sort-Object @{ Expression = { $order[$_.Risk] } }, Name)
}

function Invoke-AppSearch {
    <#
        .SYNOPSIS
            Scans the installed apps once and keeps the result until something was removed or installed.
    #>
    if ($script:State.Inventory) { return }
    Show-Busy -Message (Get-UiText "BusyScan")
    try {
        $inventory = New-AppInventory -AllUsers:$script:State.IsAdmin
        $script:State.Apps = @(Get-AppCatalog -Inventory $inventory -PresetsPath $script:State.PresetsPath)
        $script:State.Inventory = $inventory
    }
    finally { Show-Busy }
    foreach ($problem in @($inventory.QueryErrors)) { Write-RunLog -Message "App scan: $problem" -Level "WARN" }
    $script:Ui.ListAppsContainer.Items.Clear()
}

function Test-AppPresent {
    <#
        .SYNOPSIS
            True when the chosen scope has something to remove for this app.
    #>
    param([PSCustomObject]$App)
    # Windows can set OneDrive up for new accounts even when it is not installed now
    $isOneDrive = ($App.AppId -eq "Microsoft.OneDrive")
    switch (Get-SelectedScope) {
        "CurrentUser" { return $App.InstalledForMe }
        "DefaultUser" { return ($App.Provisioned -or $isOneDrive) }
        default       { return ($App.Installed -or $App.Provisioned -or $isOneDrive) }
    }
}

function Test-AppTicked {
    <#
        .SYNOPSIS
            True when an app is selected: by the user's own choice, or by default.
    #>
    param([PSCustomObject]$App)
    if (-not (Test-CustomMode)) { return ($App.DefaultTick -and $App.Groups.Contains("Recommended")) }
    if ($script:State.AppChoice.ContainsKey($App.AppId)) { return $script:State.AppChoice[$App.AppId] }
    return $App.DefaultTick
}

function Get-SelectedApp {
    <#
        .SYNOPSIS
            Lists the apps that the run will remove: selected and really there.
    #>
    return @($script:State.Apps | Where-Object { $_ -and (Test-AppPresent -App $_) -and (Test-AppTicked -App $_) })
}

function Test-AppShown {
    <#
        .SYNOPSIS
            True when an app matches the chosen lists, the search text and the 'on this PC' option.
    #>
    param([PSCustomObject]$App)
    if ($script:Ui.ChkOnlyInstalled.IsChecked -and -not (Test-AppPresent -App $App)) { return $false }
    if ($App.Groups.Count -gt 0 -and @($App.Groups | Where-Object { $script:State.Groups -contains $_ }).Count -eq 0) { return $false }
    $search = $script:Ui.TxtAppFilter.Text.Trim()
    if (-not $search) { return $true }
    return (@($App.Name, $App.AppId, $App.Description | Where-Object { $_.IndexOf($search, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 }).Count -gt 0)
}

function ConvertTo-AppRow {
    <#
        .SYNOPSIS
            Describes an app in the chosen language.
    #>
    param([PSCustomObject]$App)
    $label, $tone = Get-RiskLabel -Risk $App.Risk
    $note = ""
    if (-not (Test-AppPresent -App $App)) { $note = Get-UiText "NotOnPc" }
    elseif (-not $App.Installed) { $note = Get-UiText "ForNewAccounts" }
    elseif (-not $App.InstalledForMe) { $note = Get-UiText "ForOthers" }
    $loss = if ($App.LossKey) { Get-UiText $App.LossKey } else { "" }
    return ConvertTo-ListRow -Label $label -Tone $tone -Title $App.Name -Detail $App.Description -Loss $loss -Note $note
}

function Sync-AppBox {
    <#
        .SYNOPSIS
            Creates or refreshes the checkbox of an app.
    #>
    param([PSCustomObject]$App)
    if (-not $App.Box) {
        $App.Box = [System.Windows.Controls.CheckBox]::new()
        $App.Box.Style = $script:Ui.Window.Resources["RowCheck"]
        $App.Box.Tag = $App.AppId
        $App.Box.ToolTip = $App.AppId
        # Only a click by the user is remembered; everything else follows the lists
        $App.Box.Add_Click({
                $script:State.AppChoice[[string]$this.Tag] = [bool]$this.IsChecked
                Sync-Selection
            })
        $null = $script:Ui.ListAppsContainer.Items.Add($App.Box)
    }
    $row = ConvertTo-AppRow -App $App
    $App.Box.Content = $row
    $App.Box.IsEnabled = (Test-AppPresent -App $App)
    Write-AccessibleName -Element $App.Box -Row $row
}

function Show-AppList {
    <#
        .SYNOPSIS
            Shows the apps that match the filters. Ticks never change here.
    #>
    Sync-AppGroup
    foreach ($app in @($script:State.Apps)) {
        if (-not $app) { continue }
        $shown = Test-AppShown -App $app
        if ($shown) { Sync-AppBox -App $app }
        if ($app.Box) { $app.Box.Visibility = if ($shown) { "Visible" } else { "Collapsed" } }
    }
    Sync-Selection
}

function Select-ShownApp {
    <#
        .SYNOPSIS
            Selects, clears or inverts the apps that are visible in the list.
    #>
    param([ValidateSet("All", "None", "Invert")][string]$Mode)
    foreach ($app in @($script:State.Apps | Where-Object { $_ -and $_.Box -and $_.Box.IsEnabled -and $_.Box.Visibility -eq "Visible" })) {
        $script:State.AppChoice[$app.AppId] = switch ($Mode) {
            "All"  { $true }
            "None" { $false }
            default { -not (Test-AppTicked -App $app) }
        }
    }
    Sync-Selection
}

function Sync-AppGroup {
    <#
        .SYNOPSIS
            Reads which app lists are chosen and shows how many of their apps are on this PC.
    #>
    $names = [System.Collections.Generic.List[string]]::new()
    $script:State.Groups = @(foreach ($group in @("Recommended", "Minimal", "Deep", "Oem", "Xbox", "Media")) {
            $box = $script:Ui["ChkCat$group"]
            $count = @($script:State.Apps | Where-Object { $_ -and $_.Groups.Contains($group) -and (Test-AppPresent -App $_) }).Count
            $box.Content = Get-UiText "Cat$group" $count
            if ($box.IsChecked) {
                $names.Add((Get-UiText "CatShort$group"))
                $group
            }
        })
    $script:Ui.TxtToggleAppCategoriesText.Text = if ($names.Count -gt 0) { Get-UiText "CatButton" ($names -join ", ") } else { Get-UiText "CatNone" }
}

#endregion

#region Settings page

function Sync-SettingBox {
    <#
        .SYNOPSIS
            Writes the name, label and 'already on' mark of a setting in the chosen language.
    #>
    param([PSCustomObject]$Setting)
    $row = ConvertTo-SettingRow -Setting $Setting
    $row | Add-Member -MemberType NoteProperty -Name Mark -Value $(if ($Setting.Applied) { Get-UiText "AlreadyOn" } else { "" })
    $Setting.Box.Content = $row
    $missing = ($Setting.MinBuild -gt $script:State.Build)
    $Setting.Box.IsEnabled = -not $missing
    $Setting.Box.ToolTip = if ($missing) { Get-UiText "SkipNeedsBuild" } else { $null }
    Write-AccessibleName -Element $Setting.Box -Row $row
}

function Show-SettingInfo {
    <#
        .SYNOPSIS
            Explains one row in the strip under the cards.
    #>
    param([object]$Row)
    $script:Ui.InfoSetting.Content = $Row
    $script:Ui.TxtSettingInfoHint.Visibility = if ($Row) { "Collapsed" } else { "Visible" }
}

function Add-SettingCard {
    <#
        .SYNOPSIS
            Creates one card with its checkboxes and drop-downs.
    #>
    param([string]$Name, [string]$Icon)

    $resources = $script:Ui.Window.Resources
    $frame = [System.Windows.Controls.Border]::new()
    $frame.Style = $resources["Card"]
    $frame.Margin = [System.Windows.Thickness]::new(0, 0, 10, 10)
    $panel = [System.Windows.Controls.StackPanel]::new()
    $frame.Child = $panel

    $head = [System.Windows.Controls.DockPanel]::new()
    $head.Margin = [System.Windows.Thickness]::new(0, 0, 0, 6)
    $path = [System.Windows.Shapes.Path]::new()
    $path.Data = $resources[$Icon]
    $path.Stretch = "Uniform"
    $path.Width = 15
    $path.Height = 15
    $path.Margin = [System.Windows.Thickness]::new(0, 0, 8, 0)
    $path.SetResourceReference([System.Windows.Shapes.Shape]::FillProperty, "AccentText")
    $count = [System.Windows.Controls.TextBlock]::new()
    $count.FontSize = 12
    $count.FontWeight = "Bold"
    $count.VerticalAlignment = "Center"
    $count.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "AccentText")
    [System.Windows.Controls.DockPanel]::SetDock($count, "Right")
    $title = [System.Windows.Controls.TextBlock]::new()
    $title.Style = $resources["H2"]
    foreach ($part in @($path, $count, $title)) { $null = $head.Children.Add($part) }
    $null = $panel.Children.Add($head)

    $boxes = [System.Collections.Generic.List[object]]::new()
    $items = [System.Collections.Generic.List[object]]::new()
    foreach ($entry in $script:Cards[$Name]) {
        $choice = $entry.TrimStart("*")
        if ($script:Choices.Contains($choice)) {
            $label = [System.Windows.Controls.TextBlock]::new()
            $label.FontSize = 12.5
            $label.TextWrapping = "Wrap"
            $label.Margin = [System.Windows.Thickness]::new(0, 0, 0, 4)
            $picker = [System.Windows.Controls.ComboBox]::new()
            $picker.Tag = $choice
            $picker.Add_SelectionChanged({ if (-not $script:State.IsPicking) { Select-Choice -Choice $this.Tag -Key $this.SelectedItem.Tag } })
            $holder = [System.Windows.Controls.StackPanel]::new()
            $holder.Margin = [System.Windows.Thickness]::new(0, 5, 0, 7)
            $null = $holder.Children.Add($label)
            $null = $holder.Children.Add($picker)
            foreach ($key in $script:Choices[$choice]) { $boxes.Add($script:Ui["Chk$key"]) }
            $script:State.Pickers[$choice] = @{ Box = $picker; Label = $label }
            $picker.Add_MouseEnter({ Show-ChoiceInfo -Choice $this.Tag })
            $picker.Add_GotKeyboardFocus({ Show-ChoiceInfo -Choice $this.Tag })
            $element = $holder
        }
        else {
            if ($choice -eq "CopilotAppx") {
                $script:Ui["ChkCopilotAppx"] = [System.Windows.Controls.CheckBox]::new()
            } else { $boxes.Add($script:Ui["Chk$choice"]) }
            $element = $script:Ui["Chk$choice"]
            $element.Style = $resources["SettingCheck"]
            $element.Add_MouseEnter({ Show-SettingInfo -Row $this.Content })
            $element.Add_GotKeyboardFocus({ Show-SettingInfo -Row $this.Content })
        }
        $null = $panel.Children.Add($element)
        $items.Add([PSCustomObject]@{ Name = $choice; IsChoice = $script:Choices.Contains($choice); Element = $element })
    }
    return [PSCustomObject]@{ Name = $Name; Frame = $frame; Title = $title; Count = $count; Boxes = $boxes; Items = $items }
}

function Initialize-SettingPage {
    <#
        .SYNOPSIS
            Creates all cards once; Sync-CardColumn places them.
    #>
    $icons = @{
        Privacy = "IconShieldLock"; Taskbar = "IconBar"; Explorer = "IconFolder"; Tips = "IconBell"; Start = "IconAppGrid"; System = "IconSettingsExtras"
        AI = "IconSparklesAI"; Update = "IconRefresh"; Browsers = "IconGlobe"; Windows = "IconPanels"; Input = "IconKeys"; Look = "IconContrast"; Games = "IconGamepadGaming"
    }
    $script:State.Cards = @(foreach ($name in $script:Cards.Keys) { Add-SettingCard -Name $name -Icon $icons[$name] })
    Sync-CardColumn
}

function Sync-CardColumn {
    <#
        .SYNOPSIS
            Spreads the cards over one to three columns of similar height, depending on the width of the window.
            Cards without a match go to the end, so what a search finds starts at the top left.
    #>
    $width = $script:Ui.ScrollSettings.ActualWidth
    $wanted = if ($width -eq 0 -or $width -ge 840) { 3 } elseif ($width -ge 540) { 2 } else { 1 }
    $cards = @($script:State.Cards | Where-Object { $_.Frame.Visibility -eq "Visible" })
    $order = "$wanted $($cards.Name)"
    if ($order -eq $script:State.CardOrder) { return }
    $script:State.CardOrder = $order

    $grid = $script:Ui.GridSettings
    foreach ($column in $grid.Children) { $column.Children.Clear() }
    $grid.Children.Clear()
    $grid.Columns = $wanted
    $height = @(0) * $wanted
    foreach ($number in 1..$wanted) { $null = $grid.Children.Add([System.Windows.Controls.StackPanel]::new()) }
    foreach ($card in $cards + @($script:State.Cards | Where-Object { $_.Frame.Visibility -ne "Visible" })) {
        $lowest = 0
        for ($i = 1; $i -lt $wanted; $i++) { if ($height[$i] -lt $height[$lowest]) { $lowest = $i } }
        $null = $grid.Children[$lowest].Children.Add($card.Frame)
        $shown = @($card.Items | Where-Object { $_.Element.Visibility -eq "Visible" })
        $height[$lowest] += 3 + $shown.Count + 1.5 * @($shown | Where-Object { $_.IsChoice }).Count
    }
}

function Sync-SettingCard {
    <#
        .SYNOPSIS
            Writes the titles of the cards and the options of the drop-downs in the chosen language.
    #>
    foreach ($card in $script:State.Cards) { $card.Title.Text = Get-UiText "Card$($card.Name)" }
    $script:State.IsPicking = $true
    try {
        foreach ($choice in $script:State.Pickers.Keys) {
            $picker = $script:State.Pickers[$choice]
            $picker.Label.Text = Get-UiText "Pick$choice"
            [System.Windows.Automation.AutomationProperties]::SetName($picker.Box, $picker.Label.Text)
            $picker.Box.Items.Clear()
            foreach ($key in @("") + $script:Choices[$choice]) {
                $item = [System.Windows.Controls.ComboBoxItem]::new()
                $item.Tag = $key
                $setting = @($script:Settings | Where-Object { $key -and $_.Key -eq $key })[0]
                $item.Content = if (-not $key) { Get-UiText "PickNothing" }
                elseif ($setting.Applied) { "$(Get-UiText "Set$key") ($(Get-UiText "AlreadyOn"))" }
                else { Get-UiText "Set$key" }
                $item.IsEnabled = (-not $key -or $setting.Box.IsEnabled)
                $null = $picker.Box.Items.Add($item)
            }
        }
    }
    finally { $script:State.IsPicking = $false }
    Sync-Choice
    Show-SettingInfo
    Show-SettingList
}

function Sync-Choice {
    <#
        .SYNOPSIS
            Shows the ticked option in every drop-down. When a file or list ticks two options of one drop-down, the first counts.
    #>
    $script:State.IsPicking = $true
    try {
        foreach ($choice in $script:State.Pickers.Keys) {
            $chosen = ""
            foreach ($key in $script:Choices[$choice]) {
                $box = $script:Ui["Chk$key"]
                if ($box.IsChecked -and $chosen) { $box.IsChecked = $false }
                elseif ($box.IsChecked) { $chosen = $key }
            }
            $list = $script:State.Pickers[$choice].Box
            foreach ($item in $list.Items) { if ($item.Tag -eq $chosen) { $list.SelectedItem = $item } }
        }
    }
    finally { $script:State.IsPicking = $false }
}

function Select-Choice {
    <#
        .SYNOPSIS
            Ticks one option of a drop-down and clears its others. Without a key nothing of it is changed in Windows.
    #>
    param([string]$Choice, [string]$Key)
    foreach ($option in $script:Choices[$Choice]) { $script:Ui["Chk$option"].IsChecked = ($option -eq $Key) }
    Sync-Selection
    Show-ChoiceInfo -Choice $Choice
}

function Show-ChoiceInfo {
    <#
        .SYNOPSIS
            Explains the chosen option of a drop-down.
    #>
    param([string]$Choice)
    $setting = @($script:Settings | Where-Object { $_.Choice -eq $Choice -and $_.Box.IsChecked })[0]
    if ($setting) { Show-SettingInfo -Row $setting.Box.Content }
    else { Show-SettingInfo -Row (ConvertTo-ListRow -Title (Get-UiText "Pick$Choice") -Detail (Get-UiText "PickNothingText")) }
}

function Show-SettingList {
    <#
        .SYNOPSIS
            Shows the settings that match the search text and the 'hide what is already on' option. Ticks never change here.
    #>
    $ui = $script:Ui
    $search = $ui.TxtSettingFilter.Text.Trim()
    $hide = [bool]$ui.ChkHideApplied.IsChecked
    $ui.TxtSettingHint.Visibility = if ($ui.TxtSettingFilter.Text) { "Collapsed" } else { "Visible" }
    $any = $false
    foreach ($card in $script:State.Cards) {
        $cardMatches = ($search -and $card.Title.Text.IndexOf($search, [System.StringComparison]::OrdinalIgnoreCase) -ge 0)
        $visible = 0
        foreach ($item in $card.Items) {
            $keys = if ($item.IsChoice) { $script:Choices[$item.Name] } else { @($item.Name) }
            $words = @($keys | ForEach-Object { Get-UiText "Set$_"; Get-UiText "Note$_" })
            if ($item.IsChoice) { $words += Get-UiText "Pick$($item.Name)" }
            $shown = (-not $search -or $cardMatches -or @($words | Where-Object { $_.IndexOf($search, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 }).Count -gt 0)
            if ($shown -and $hide -and -not $item.IsChoice) {
                $shown = @($script:Settings | Where-Object { $_.Key -eq $item.Name -and $_.Applied }).Count -eq 0
            }
            $item.Element.Visibility = if ($shown) { "Visible" } else { "Collapsed" }
            if ($shown) { $visible++ }
        }
        $card.Frame.Visibility = if ($visible -gt 0) { "Visible" } else { "Collapsed" }
        if ($visible -gt 0) { $any = $true }
    }
    Sync-CardColumn
    $ui.TxtNoSettings.Visibility = if ($any) { "Collapsed" } else { "Visible" }
}

function Read-AppliedState {
    <#
        .SYNOPSIS
            Finds out for some settings whether Windows already has them. Each is asked what it would write; nothing is changed.
    #>
    param([PSCustomObject[]]$Setting)
    $scope = Get-SelectedScope
    $saved = $env:NH_DEBLOAT_TARGET_SCOPE
    try {
        $env:NH_DEBLOAT_TARGET_SCOPE = $scope
        foreach ($item in $Setting) {
            # The personal values that can be read here belong to this account only.
            # Scheduled tasks are no registry values and take seconds to read, so they never get a mark.
            $readable = ($item.Key -ne "ScheduledTasks" -and ($item.Where -eq "Machine" -or ($scope -ne "DefaultUser" -and -not $script:State.OtherAccount)))
            $applied = $false
            if ($readable -and (Get-SettingLimit -Setting $item) -notlike "Skip*") {
                try { $applied = Test-SettingApplied -Row @(& $item.Run $true $item.Id) }
                catch { Write-DebloatLog -Message "State of $($item.Key): $($_.Exception.Message)" -Level "WARN" -NoConsole }
            }
            if ($item.Applied -ne [bool]$applied) {
                $item.Applied = [bool]$applied
                $script:State.MarksChanged = $true
                Sync-SettingBox -Setting $item
            }
        }
    }
    finally { $env:NH_DEBLOAT_TARGET_SCOPE = $saved }
}

function Sync-AppliedMark {
    <#
        .SYNOPSIS
            Reads the marks of the settings page a few at a time while the window is idle, so the page opens at once.
        .DESCRIPTION
            A newer call or leaving the page stops an older reading. That way nothing is read during a run.
    #>
    param([int]$First = 0, [int]$Ticket = 0)
    if ($First -eq 0) {
        $script:State.MarkTicket++
        $Ticket = $script:State.MarkTicket
        $script:State.MarksChanged = $false
    }
    elseif ($Ticket -ne $script:State.MarkTicket -or $script:State.Stage -ne 2 -or $script:State.IsRunning) { return }

    if ($First -gt 0) { Read-AppliedState -Setting @($script:Settings | Select-Object -Skip ($First - 1) -First 5) }
    $next = if ($First -eq 0) { 1 } else { $First + 5 }
    if ($next -le $script:Settings.Count) {
        $null = $script:Ui.Window.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::ApplicationIdle,
            [System.Action[int, int]] { param($From, $Number) Sync-AppliedMark -First $From -Ticket $Number }, $next, @($Ticket))
    }
    elseif ($script:State.MarksChanged) { Sync-SettingCard }
}

#endregion

#region Pages

function Sync-ScopeAccess {
    <#
        .SYNOPSIS
            Blocks scopes this account cannot change and says why.
        .DESCRIPTION
            Without administrator rights only the own account can be changed. When the program runs under another
            account than the signed-in one, 'only my account' would change the wrong account.
    #>
    $ui = $script:Ui
    $isAdmin = $script:State.IsAdmin
    $other = $script:State.OtherAccount
    $wholePc = @($ui.RadioScopeAllUsers, $ui.RadioScopeDefaultUser)
    foreach ($radio in $wholePc) {
        $radio.IsEnabled = $isAdmin
        $radio.ToolTip = if ($isAdmin) { $null } else { Get-UiText "ReasonAdmin" }
    }
    $ui.RadioScopeCurrentUser.IsEnabled = -not ($isAdmin -and $other)
    $ui.RadioScopeCurrentUser.ToolTip = if ($ui.RadioScopeCurrentUser.IsEnabled) { $null } else { Get-UiText "ReasonOther" }
    if (-not $isAdmin) { $ui.RadioScopeCurrentUser.IsChecked = $true }
    elseif ($other -and $ui.RadioScopeCurrentUser.IsChecked) { $ui.RadioScopeAllUsers.IsChecked = $true }

    $ui.TxtNotice.Text = if (-not $isAdmin) { Get-UiText "NoticeAdmin" } elseif ($other) { Get-UiText "NoticeOther" $env:USERNAME } else { "" }
    $ui.BarNotice.Visibility = if ($ui.TxtNotice.Text) { "Visible" } else { "Collapsed" }
    $ui.BtnRestartAdmin.Visibility = if ($isAdmin) { "Collapsed" } else { "Visible" }
    $ui.TxtElevationStatus.Text = if ($isAdmin) { Get-UiText "ElevYes" } else { Get-UiText "ElevNo" }
    $tone = if ($isAdmin) { "GreenText" } else { "AmberText" }
    $ui.TxtElevationStatus.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, $tone)
    $ui.DotElevationStatus.SetResourceReference([System.Windows.Shapes.Shape]::FillProperty, $tone)
}

function Sync-ImpactBadge {
    <#
        .SYNOPSIS
            Shows how much the selection changes.
    #>
    param([string]$Badge, [string]$Icon, [string]$Text, [PSCustomObject]$Impact)
    $tone, $shape = switch ($Impact.Level) {
        "High"     { "Red"; "IconAlertOctagon" }
        "Moderate" { "Amber"; "IconAlertTriangle" }
        default    { "Green"; "IconCheckCircle" }
    }
    $script:Ui[$Text].Text = Get-UiText "Impact$($Impact.Level)"
    $script:Ui[$Badge].SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "${tone}Bg")
    $script:Ui[$Text].SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "${tone}Text")
    $script:Ui[$Icon].SetResourceReference([System.Windows.Shapes.Shape]::FillProperty, "${tone}Text")
    $script:Ui[$Icon].Data = $script:Ui.Window.Resources[$shape]
}

function Sync-Selection {
    <#
        .SYNOPSIS
            Refreshes every counter and tick from the one selection.
    #>
    $ui = $script:Ui
    Sync-AppGroup
    $apps = @(Get-SelectedApp)
    $settings = @(Get-SelectedSetting)
    $shown = 0
    $shownSelected = 0
    foreach ($app in @($script:State.Apps | Where-Object { $_ -and $_.Box })) {
        $app.Box.IsChecked = ((Test-AppPresent -App $app) -and (Test-AppTicked -App $app))
        if ($app.Box.Visibility -eq "Visible") {
            $shown++
            if ($app.Box.IsChecked) { $shownSelected++ }
        }
    }
    # The same choice appears in the AI card
    $copilot = @($script:State.Apps | Where-Object { $_ -and $_.AppId -eq "Microsoft.Copilot" })[0]
    $copilotPresent = ($copilot -and (Test-AppPresent -App $copilot))
    $ui["ChkCopilotAppx"].IsEnabled = [bool]$copilotPresent
    $ui["ChkCopilotAppx"].IsChecked = [bool]($copilotPresent -and (Test-AppTicked -App $copilot))
    $copilotRow = ConvertTo-ListRow -Label (Get-UiText "TierOptional") -Tone "Amber" -Title (Get-UiText "SetCopilotAppx") -Detail (Get-UiText "NoteCopilotAppx") -Loss (Get-UiText "LossCopilot") -Note $(if ($copilotPresent) { "" } else { Get-UiText "NotOnPc" })
    $copilotRow | Add-Member -MemberType NoteProperty -Name Mark -Value ""
    $ui["ChkCopilotAppx"].Content = $copilotRow
    Write-AccessibleName -Element $ui["ChkCopilotAppx"] -Row $copilotRow

    $hidden = $apps.Count - $shownSelected
    $summary = Get-UiText "AppsShown" $shown, $shownSelected
    if ($hidden -gt 0) { $summary += " " + (Get-UiText "AppsHidden" $hidden) }
    if ($script:State.Inventory -and @($script:State.Inventory.QueryErrors).Count -gt 0) { $summary += " " + (Get-UiText "ScanProblem") }
    $ui.TxtAppsSummary.Text = $summary
    $ui.TxtTabAppsCount.Text = "$($apps.Count)"
    Sync-Choice
    $ui.TxtTabSettingsCount.Text = "$(@($script:Settings | Where-Object { $_.Box.IsChecked }).Count)"
    foreach ($card in @($script:State.Cards)) { if ($card) { $card.Count.Text = "$(@($card.Boxes | Where-Object { $_.IsChecked }).Count)" } }
    $ui.TxtFilterHint.Visibility = if ($ui.TxtAppFilter.Text) { "Collapsed" } else { "Visible" }

    $count = Get-UiText "SelSummary" $apps.Count, $settings.Count
    $ui.TxtGlobalSelectionSummary.Text = $count
    $ui.TxtStage3Summary.Text = $count
    $flags = @{}
    foreach ($setting in $settings) { $flags[$setting.Key] = $true }
    $tiers = @($apps | ForEach-Object { switch ($_.Risk) { "Safe" { "safe" } "Unsafe" { "unsafe" } default { "optional" } } })
    $impact = Get-DebloatSafetyImpact -AppCount $apps.Count -TweakFlags $flags -SelectedAppTier $tiers
    Sync-ImpactBadge -Badge "BadgeLiveImpact" -Icon "IconLiveImpact" -Text "TxtLiveImpact" -Impact $impact
    Sync-ImpactBadge -Badge "BadgeStage3Impact" -Icon "IconStage3Impact" -Text "TxtStage3Impact" -Impact $impact

    $nothing = ($apps.Count + $settings.Count -eq 0)
    $ui.BtnApply.IsEnabled = (-not $nothing -and -not $script:State.IsRunning)
    $ui.TxtBtnApply.Text = if ($nothing) { Get-UiText "ApplyNothing" } elseif (Test-DryRun) { Get-UiText "ApplyDry" } else { Get-UiText "ApplyBtn" $apps.Count, $settings.Count }
}

function Show-Stage {
    <#
        .SYNOPSIS
            Shows one page: 1 start, 2 custom selection, 3 review, 4 working, 5 result, 6 undo and reinstall.
    #>
    param([ValidateRange(1, 6)][int]$Stage)

    $ui = $script:Ui
    $changed = ($script:State.Stage -ne $Stage)
    $script:State.Stage = $Stage
    $views = @("ViewStage1", "ViewStage2", "ViewStage3", "ViewStage4", "ViewStage5", "ViewRestore")
    for ($i = 0; $i -lt $views.Count; $i++) {
        $ui[$views[$i]].Visibility = if ($i + 1 -eq $Stage) { "Visible" } else { "Collapsed" }
    }

    # Step 2 is only there for Custom
    $custom = Test-CustomMode
    $ui.PillStage2.Visibility = if ($custom) { "Visible" } else { "Collapsed" }
    $ui.StepArrow2.Visibility = $ui.PillStage2.Visibility
    $ui.StepBar.Opacity = if ($Stage -eq 6) { 0.45 } else { 1 }
    $number = 0
    foreach ($step in 1..5) {
        if ($step -ne 2 -or $custom) { $number++ }
        $done = ($step -lt $Stage -and $Stage -le 5)
        $active = ($step -eq $Stage)
        $ui["TxtStepNum$step"].Text = "$number"
        $ui["TxtStepNum$step"].Visibility = if ($done) { "Hidden" } else { "Visible" }
        $ui["CheckStep$step"].Visibility = if ($done) { "Visible" } else { "Collapsed" }
        $textKey = if ($active) { "AccentText" } else { "TextSecondary" }
        $lineKey = if ($active) { "AccentLine" } else { "CardBorder" }
        $backKey = if ($active) { "SurfaceElevated" } else { "BgDark" }
        $ui["StepTag$step"].SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, $textKey)
        $ui["StepTag$step"].FontWeight = if ($active) { "SemiBold" } else { "Normal" }
        $ui["PillStage$step"].SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, $lineKey)
        $ui["PillStage$step"].SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, $backKey)
    }

    $ui.BtnBack.Visibility = if ($Stage -in @(1, 4)) { "Collapsed" } else { "Visible" }
    $ui.BtnNext.Visibility = if ($Stage -le 2) { "Visible" } else { "Collapsed" }
    $ui.BtnApply.Visibility = if ($Stage -eq 3) { "Visible" } else { "Collapsed" }
    $ui.BtnFinish.Visibility = if ($Stage -eq 5) { "Visible" } else { "Collapsed" }
    $ui.LegendBottomBar.Visibility = if ($Stage -in @(2, 3)) { "Visible" } else { "Collapsed" }

    if ($Stage -eq 2) {
        Show-AppList
        Sync-AppliedMark
    }
    if ($Stage -eq 3) { Show-Review }
    if ($Stage -eq 5) { Show-Result }
    if ($changed) { Show-Fade -Element $ui[$views[$Stage - 1]] }
}

function Show-Fade {
    <#
        .SYNOPSIS
            Lets a page appear with a short fade, if animations are on.
    #>
    param([System.Windows.FrameworkElement]$Element)
    if (-not $script:State.Animate) { return }
    $time = [System.Windows.Duration]::new([TimeSpan]::FromMilliseconds(160))
    $Element.BeginAnimation([System.Windows.UIElement]::OpacityProperty, [System.Windows.Media.Animation.DoubleAnimation]::new(0.0, 1.0, $time))
    $Element.RenderTransform.BeginAnimation([System.Windows.Media.TranslateTransform]::YProperty, [System.Windows.Media.Animation.DoubleAnimation]::new(6.0, 0.0, $time))
}

function Show-NextStage {
    <#
        .SYNOPSIS
            Goes one page forward; the first time it scans the installed apps.
    #>
    if ($script:State.IsBusy) { return }
    Invoke-AppSearch
    if ($script:State.Stage -eq 1 -and (Test-CustomMode)) { Show-Stage -Stage 2 } else { Show-Stage -Stage 3 }
}

function Show-PreviousStage {
    <#
        .SYNOPSIS
            Goes one page back.
    #>
    if ($script:State.IsBusy) { return }
    switch ($script:State.Stage) {
        3       { Show-Stage -Stage $(if (Test-CustomMode) { 2 } else { 1 }) }
        6       { Show-Stage -Stage $script:State.ReturnStage }
        default { Show-Stage -Stage 1 }
    }
}

function Test-DryRun {
    <#
        .SYNOPSIS
            True when the run must not change anything.
    #>
    return ($script:State.ForceDryRun -or [bool]$script:Ui.ChkDryRunStage3.IsChecked)
}

function Get-ScopeKey {
    <#
        .SYNOPSIS
            Returns the text key of the chosen scope.
    #>
    switch (Get-SelectedScope) { "CurrentUser" { "ScopeCur" } "DefaultUser" { "ScopeDef" } default { "ScopeAll" } }
}

function Show-Review {
    <#
        .SYNOPSIS
            Names every app and setting of the run. Items that need a second look come first.
    #>
    $list = $script:Ui.ListReview
    $list.Items.Clear()
    $scopeKey = Get-ScopeKey
    $script:Ui.TxtStage3Scope.Text = Get-UiText $scopeKey
    $script:Ui.TxtStage3ScopeText.Text = Get-UiText "${scopeKey}Text"

    $apps = @(Get-SelectedApp)
    $settings = @(Get-SelectedSetting)
    $checkApps = @($apps | Where-Object { $_.Risk -eq "Unsafe" })
    $checkSettings = @($settings | Where-Object { $_.Risk -eq "Check" })
    if ($checkApps.Count + $checkSettings.Count -gt 0) {
        Add-ListRow -List $list -Heading (Get-UiText "RevCheck" ($checkApps.Count + $checkSettings.Count))
        foreach ($app in $checkApps) { Add-ListRow -List $list -Row (ConvertTo-AppRow -App $app) }
        foreach ($setting in $checkSettings) { Add-ListRow -List $list -Row (ConvertTo-SettingRow -Setting $setting) }
    }
    $others = @($apps | Where-Object { $_.Risk -ne "Unsafe" })
    Add-ListRow -List $list -Heading (Get-UiText "RevApps" $others.Count)
    foreach ($app in $others) { Add-ListRow -List $list -Row (ConvertTo-AppRow -App $app) }
    if ($apps.Count -eq 0) { Add-ListRow -List $list -Row (ConvertTo-ListRow -Title (Get-UiText "RevNoApps")) }

    $others = @($settings | Where-Object { $_.Risk -ne "Check" })
    Add-ListRow -List $list -Heading (Get-UiText "RevSettings" $others.Count)
    foreach ($setting in $others) { Add-ListRow -List $list -Row (ConvertTo-SettingRow -Setting $setting) }
    if ($settings.Count -eq 0) { Add-ListRow -List $list -Row (ConvertTo-ListRow -Title (Get-UiText "RevNoSettings")) }
    $script:Ui.ScrollReview.ScrollToTop()
    Sync-Selection
}

function Copy-RecommendedToCustom {
    <#
        .SYNOPSIS
            Opens the Custom page with exactly what the review page shows, so single items can be changed.
    #>
    if (-not (Test-CustomMode)) {
        foreach ($app in @($script:State.Apps)) { $script:State.AppChoice[$app.AppId] = [bool](Test-AppTicked -App $app) }
        foreach ($setting in $script:Settings) { $setting.Box.IsChecked = $setting.Recommended }
        $script:Ui.BtnCustomTuning.IsChecked = $true
    }
    Show-Stage -Stage 2
}

#endregion

#region Run

function Write-RunLog {
    <#
        .SYNOPSIS
            Writes a line to the log on the page and to the log file.
    #>
    param([string]$Message, [ValidateSet("INFO", "WARN", "ERROR", "SUCCESS", "PREVIEW")][string]$Level = "INFO")
    $script:Ui.TxtLiveLog.AppendText("[$((Get-Date).ToString('HH:mm:ss'))] $Message`r`n")
    $script:Ui.TxtLiveLog.ScrollToEnd()
    Write-DebloatLog -Message $Message -Level $Level -NoConsole
}

function Add-RunResult {
    <#
        .SYNOPSIS
            Adds one line to the result list. The counters on the result page are made from this list only.
    #>
    param([ValidateSet("App", "Setting", "Step")][string]$Kind, [string]$Name, [ValidateSet("Done", "Partly", "Failed", "Skipped", "Preview")][string]$Status, [string]$Message)
    $script:State.Results.Add([PSCustomObject]@{ Kind = $Kind; Name = $Name; Status = $Status; Message = $Message })
    $level = switch ($Status) { "Done" { "SUCCESS" } "Failed" { "ERROR" } "Partly" { "WARN" } "Preview" { "PREVIEW" } default { "INFO" } }
    Write-RunLog -Message "$(Get-UiText "Res$Status"): $Name. $Message" -Level $level
}

function Get-RowOutcome {
    <#
        .SYNOPSIS
            Turns the rows that a setting returned into one honest status and message.
    #>
    param([object[]]$Row)
    $rows = @($Row | Where-Object { $_ -and $_.Status })
    $failed = @($rows | Where-Object { $_.Status -like "Error*" })
    $skipped = @($rows | Where-Object { $_.Status -like "Skipped*" })
    $done = @($rows | Where-Object { $_.Status -eq "Success" })
    $preview = @($rows | Where-Object { $_.Status -eq "Preview" })

    $status = if ($failed.Count -gt 0) { if ($done.Count -gt 0) { "Partly" } else { "Failed" } }
    elseif ($done.Count -gt 0) { "Done" }
    elseif ($preview.Count -gt 0) { "Preview" }
    else { "Skipped" }

    $texts = @($failed | ForEach-Object { "$($_.Name): $($_.Status -replace '^Error:\s*', '')" })
    if ($status -in @("Skipped", "Done", "Partly")) { $texts += @($skipped | ForEach-Object { $_.Status -replace '^Skipped\s*\(?', '' -replace '\)$', '' }) }
    $texts += @($rows | ForEach-Object { $_.Message })
    return [PSCustomObject]@{ Status = $status; Message = (@($texts | Where-Object { $_ } | Select-Object -Unique) -join " ") }
}

function Add-JournalEntry {
    <#
        .SYNOPSIS
            Saves one result in the journal of the session. A journal problem is logged and does not stop the run.
    #>
    param([PSCustomObject]$Session, [string]$OperationId, [string]$Category, [string]$Target, [object]$PreviousState, [string]$Status, [string]$Message, [bool]$CanRestore)
    if (-not $Session -or $Status -eq "Preview") { return }
    $result = switch ($Status) { "Done" { "Success" } "Partly" { "Partial" } default { $Status } }
    $problem = if ($Status -in @("Failed", "Partly")) { $Message } else { "" }
    try {
        $null = Add-TransactionRecord -Session $Session -OperationId $OperationId -Category $Category -Target $Target -PreviousState $PreviousState `
            -Result $result -Verified ($Status -eq "Done") -RollbackAvailable ($CanRestore -and $Status -in @("Done", "Partly")) -ErrorDetail $problem
    }
    catch { Write-RunLog -Message "Journal: $($_.Exception.Message)" -Level "WARN" }
}

function Invoke-SettingItem {
    <#
        .SYNOPSIS
            Runs one setting and adds its result.
    #>
    param([PSCustomObject]$Setting, [PSCustomObject]$Session, [bool]$Preview)
    $name = Get-SettingTitle -Setting $Setting
    $limit = Get-SettingLimit -Setting $Setting
    if ($limit -like "Skip*") {
        Add-RunResult -Kind "Setting" -Name $name -Status "Skipped" -Message (Get-UiText $limit)
        return
    }
    try { $outcome = Get-RowOutcome -Row @(& $Setting.Run $Preview $Setting.Id) }
    catch { $outcome = [PSCustomObject]@{ Status = "Failed"; Message = $_.Exception.Message } }
    Add-RunResult -Kind "Setting" -Name $name -Status $outcome.Status -Message $outcome.Message
    # The old values are in changes.jsonl of the same session; that file is what undo reads
    Add-JournalEntry -Session $Session -OperationId "$($Setting.Group).$($Setting.Key)" -Category $Setting.Group -Target $Setting.Key `
        -PreviousState @{ RecordedIn = "changes.jsonl" } -Status $outcome.Status -Message $outcome.Message -CanRestore $true
}

function Invoke-AppItem {
    <#
        .SYNOPSIS
            Removes one app and adds its result.
    #>
    param([PSCustomObject]$App, [PSCustomObject]$Session, [string]$Scope, [bool]$Preview)
    try {
        $removal = @(Remove-DebloatApp -AppIdList $App.AppId -TargetScope $Scope -PresetsPath $script:State.PresetsPath -Inventory $script:State.Inventory -Confirm:$false -WhatIf:$Preview)[-1]
        if (-not $removal) { throw (Get-UiText "ErrNoAnswer") }
    }
    catch { $removal = [PSCustomObject]@{ Status = "Failed"; Message = $_.Exception.Message } }

    $status = switch -Wildcard ($removal.Status) {
        "Success"  { "Done"; break }
        "Partial"  { "Partly"; break }
        "Preview"  { "Preview"; break }
        "Skipped*" { "Skipped"; break }
        default    { "Failed" }
    }
    $message = [string]$removal.Message
    if ($removal.RebootRequired) { $message = ("$message " + (Get-UiText "NeedsRestart")).Trim() }
    Add-RunResult -Kind "App" -Name $App.Name -Status $status -Message $message

    $families = @($removal.PackageFamilyNames | Where-Object { $_ })
    $storeId = if ($removal.StoreId) { [string]$removal.StoreId } else { $App.StoreId }
    $before = @{ PackageFamilyNames = $families; StoreId = $storeId; DisplayName = $App.Name }
    Add-JournalEntry -Session $Session -OperationId "App.$($App.AppId)" -Category "Apps" -Target $App.AppId -PreviousState $before `
        -Status $status -Message $message -CanRestore ([bool]($storeId -and $families.Count -gt 0))
}

function Confirm-Run {
    <#
        .SYNOPSIS
            Asks before anything is changed and names what the user should know.
    #>
    param([PSCustomObject[]]$App, [PSCustomObject[]]$Setting)
    $warnings = [System.Collections.Generic.List[string]]::new()
    foreach ($item in @($App | Where-Object { $_ -and $_.LossKey -and $_.LossKey -ne "LossGame" })) { $warnings.Add("$($item.Name): $(Get-UiText $item.LossKey)") }
    if (@($App | Where-Object { $_ -and $_.AppId -eq "Microsoft.OneDrive" }).Count -gt 0) {
        $redirect = Test-OneDriveFolderRedirect
        if ($redirect.IsRedirected) { $warnings.Add((Get-UiText "WarnOneDrive" ($redirect.Folders -join ", "))) }
    }
    foreach ($item in @($Setting | Where-Object { $_ -and $_.Risk -eq "Check" -and (Get-SettingLimit -Setting $_) -notlike "Skip*" })) {
        $warnings.Add("$(Get-UiText "Set$($item.Key)"): $(Get-UiText "Note$($item.Key)")")
    }
    $text = @((Get-UiText "AskRunText" @($App).Count, @($Setting).Count, (Get-UiText (Get-ScopeKey))), (Get-UiText "$(Get-ScopeKey)Text"), (Get-UiText "AskRunUndo")) -join "`n`n"
    return Show-Question -Title (Get-UiText "AskRunTitle") -Message $text -Warning ($warnings -join "`n") -Yes (Get-UiText "AskRunYes") -No (Get-UiText "Cancel")
}

function Open-RunSession {
    <#
        .SYNOPSIS
            Creates the session folder and the restore point. Returns nothing when the user stops here.
    #>
    param([PSCustomObject[]]$App, [PSCustomObject[]]$Setting, [string]$Scope)
    $session = New-TransactionSession
    $plan = [PSCustomObject]@{
        Version  = $script:State.Version
        Scope    = $Scope
        Apps     = @($App | ForEach-Object { $_.AppId })
        Settings = @($Setting | ForEach-Object { $_.Key })
    }
    $wantsPoint = ([bool]$script:Ui.ChkCreateRestorePoint.IsChecked -and $script:State.IsAdmin)
    if ($wantsPoint) { $script:Ui.TxtProgressStatus.Text = Get-UiText "RunPoint" }
    Invoke-UiRefresh

    $gate = Save-SessionRecoveryData -Session $session -BeforeStateData $plan -AttemptRestorePoint $wantsPoint -OnWait { Invoke-UiRefresh }
    $pointName = Get-UiText "OptRestorePoint"
    if ($gate.Halted) {
        $missing = @($gate.MissingProtections) -join "`n"
        Write-RunLog -Message $missing -Level "WARN"
        $goOn = Show-Question -Title (Get-UiText "AskNoPointTitle") -Message (Get-UiText "AskNoPointText") -Warning $missing -Yes (Get-UiText "AskNoPointYes") -No (Get-UiText "Cancel")
        if (-not $goOn) { return }
        $null = Save-SessionRecoveryData -Session $session -BeforeStateData $plan -AttemptRestorePoint $false -ForceOverride
        Add-RunResult -Kind "Step" -Name $pointName -Status "Failed" -Message $missing
    }
    elseif ($wantsPoint) {
        # 'Existing' means Windows kept the point of the last 24 hours instead of making one
        Add-RunResult -Kind "Step" -Name $pointName -Status "Done" -Message $gate.RestorePointMessage
    }
    elseif ($script:Ui.ChkCreateRestorePoint.IsChecked) {
        Add-RunResult -Kind "Step" -Name $pointName -Status "Skipped" -Message (Get-UiText "SkipPointAdmin")
    }
    return $session
}

function Invoke-RunQueue {
    <#
        .SYNOPSIS
            Runs all selected settings and apps, one after the other, and always cleans up.
        .DESCRIPTION
            The profile for new accounts is loaded only after the recovery step, and its unloading is checked.
            If it cannot be loaded, 'new accounts only' stops and 'all users' goes on and reports it.
    #>
    param([PSCustomObject[]]$App, [PSCustomObject[]]$Setting, [string]$Scope, [bool]$Preview)

    $session = $null
    $mounted = $false
    try {
        if (-not $Preview) {
            $session = Open-RunSession -App $App -Setting $Setting -Scope $Scope
            if (-not $session) { return $false }
            if ($Scope -ne "CurrentUser") {
                $mounted = [bool](Mount-DefaultUserHive -Confirm:$false)
                if (-not $mounted) {
                    Add-RunResult -Kind "Step" -Name (Get-UiText "StepNewAccounts") -Status "Failed" -Message (Get-UiText $(if ($Scope -eq "DefaultUser") { "HiveStop" } else { "HiveGoOn" }))
                    if ($Scope -eq "DefaultUser") { return $true }
                }
            }
            $null = Start-ChangeRecording -SessionPath $session.SessionDir -Confirm:$false
        }
        # Under another account, personal values must not go to the administrator's own account
        $env:NH_DEBLOAT_TARGET_SCOPE = if ($script:State.OtherAccount -and $Scope -eq "AllUsers") { "DefaultUser" } else { $Scope }

        $total = @($Setting).Count + @($App).Count
        $number = 0
        $script:Ui.ProgExecution.Maximum = [Math]::Max(1, $total)
        foreach ($item in @(@($Setting) + @($App) | Where-Object { $_ })) {
            if ($script:State.StopRequested) {
                Add-RunResult -Kind "Step" -Name (Get-UiText "StepStopped") -Status "Skipped" -Message (Get-UiText "StoppedAt" $number, $total)
                break
            }
            $number++
            $isApp = [bool]$item.AppId
            $script:Ui.TxtProgressStatus.Text = if ($isApp) { Get-UiText "RunApp" $item.Name } else { Get-UiText "RunSetting" (Get-UiText "Set$($item.Key)") }
            $script:Ui.TxtRunCount.Text = Get-UiText "RunCount" $number, $total
            Invoke-UiRefresh
            if ($isApp) { Invoke-AppItem -App $item -Session $session -Scope $Scope -Preview $Preview }
            else { Invoke-SettingItem -Setting $item -Session $session -Preview $Preview }
            $script:Ui.ProgExecution.Value = $number
            Invoke-UiRefresh
        }
    }
    catch {
        Add-RunResult -Kind "Step" -Name (Get-UiText "StepRun") -Status "Failed" -Message $_.Exception.Message
    }
    finally {
        $env:NH_DEBLOAT_TARGET_SCOPE = $null
        if ($session) { $null = Stop-ChangeRecording -Confirm:$false }
        if ($mounted -and -not (Dismount-DefaultUserHive -Confirm:$false)) {
            Add-RunResult -Kind "Step" -Name (Get-UiText "StepNewAccounts") -Status "Failed" -Message (Get-UiText "HiveStuck")
        }
    }
    return $true
}

function Invoke-Run {
    <#
        .SYNOPSIS
            Asks, runs the selection and shows the result.
    #>
    if ($script:State.IsRunning -or $script:State.IsBusy) { return }
    $ui = $script:Ui
    $apps = @(Get-SelectedApp)
    $settings = @(Get-SelectedSetting)
    $scope = Get-SelectedScope
    $preview = Test-DryRun
    if ($apps.Count + $settings.Count -eq 0) { return }
    if (-not $preview -and -not (Confirm-Run -App $apps -Setting $settings)) { return }

    $script:State.Results = [System.Collections.Generic.List[PSCustomObject]]::new()
    $script:State.WasPreview = $preview
    $script:State.StopRequested = $false
    $script:State.IsRunning = $true
    $ui.TxtLiveLog.Clear()
    $ui.ProgExecution.Value = 0
    $ui.TxtRunCount.Text = ""
    $ui.TxtProgressStatus.Text = ""
    $ui.TxtRunTitle.Text = if ($preview) { Get-UiText "RunTitleDry" } else { Get-UiText "RunTitle" }
    $ui.BtnCancelRun.IsEnabled = $true
    $busyButtons = @("BtnSupport", "BtnPreferences", "BtnQuickActions", "BtnRestartAdmin")
    foreach ($name in $busyButtons) { $ui[$name].IsEnabled = $false }
    $finished = $true
    try {
        Show-Stage -Stage 4
        Write-RunLog -Message "Start: version $($script:State.Version), scope $scope, dry run $preview, $($apps.Count) apps, $($settings.Count) settings"
        $finished = Invoke-RunQueue -App $apps -Setting $settings -Scope $scope -Preview $preview
        if (-not $preview) {
            if ($finished) { $script:State.Inventory = $null }
            $changed = @($script:State.Results | Where-Object { $_.Kind -ne "Step" -and $_.Status -in @("Done", "Partly") }).Count -gt 0
            if ($changed -and $ui.ChkRestartExplorer.IsChecked) {
                $ui.TxtProgressStatus.Text = Get-UiText "RunExplorer"
                Invoke-UiRefresh
                $null = Restart-ShellExplorer -Confirm:$false
            }
        }
    }
    finally {
        $script:State.IsRunning = $false
        foreach ($name in $busyButtons) { $ui[$name].IsEnabled = $true }
        Show-Stage -Stage $(if ($finished) { 5 } else { 3 })
    }
    if ($script:State.CloseRequested) { $ui.Window.Close() }
}

function Show-Result {
    <#
        .SYNOPSIS
            Shows counters, a title that fits them, and every item with its reason. Problems come first.
    #>
    $ui = $script:Ui
    $results = @($script:State.Results)
    $count = @{}
    foreach ($status in @("Done", "Partly", "Failed", "Skipped", "Preview")) { $count[$status] = @($results | Where-Object { $_.Status -eq $status }).Count }

    $dry = $script:State.WasPreview
    $key, $tone, $icon = if ($dry) { "ResultDry"; "Blue"; "IconCheckCircle" }
    elseif ($count.Failed -gt 0) { "ResultFailed"; "Red"; "IconAlertOctagon" }
    elseif ($count.Partly -gt 0) { "ResultPartly"; "Amber"; "IconAlertTriangle" }
    elseif ($script:State.StopRequested) { "ResultStopped"; "Amber"; "IconAlertTriangle" }
    elseif ($count.Done -gt 0) { "ResultDone"; "Green"; "IconCheckCircle" }
    else { "ResultNothing"; "Blue"; "IconCheckCircle" }
    $ui.TxtResultTitle.Text = Get-UiText $key
    $ui.TxtResultSub.Text = Get-UiText "${key}Text" $results.Count
    $ui.TxtResultTitle.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "${tone}Text")
    $ui.IconResult.SetResourceReference([System.Windows.Shapes.Shape]::FillProperty, "${tone}Text")
    $ui.IconResult.Data = $ui.Window.Resources[$icon]

    $ui.TxtStatSuccess.Text = "$($count.Done + $count.Preview)"
    $ui.TxtStatSuccessLabel.Text = if ($dry) { Get-UiText "ResPreview" } else { Get-UiText "StatDone" }
    $ui.TxtStatPartial.Text = "$($count.Partly)"
    $ui.TxtStatFailed.Text = "$($count.Failed)"
    $ui.TxtStatSkipped.Text = "$($count.Skipped)"

    $ui.ListResults.Items.Clear()
    $tones = @{ Done = "Green"; Partly = "Amber"; Failed = "Red"; Skipped = "Blue"; Preview = "Blue" }
    foreach ($status in @("Failed", "Partly", "Done", "Preview", "Skipped")) {
        foreach ($item in @($results | Where-Object { $_.Status -eq $status })) {
            $row = ConvertTo-ListRow -Label (Get-UiText "Res$status") -Tone $tones[$status] -Title $item.Name -Detail $item.Message -Note (Get-UiText "Kind$($item.Kind)")
            Add-ListRow -List $ui.ListResults -Row $row
        }
    }
}

#endregion

#region Undo and reinstall

function Show-RestorePage {
    <#
        .SYNOPSIS
            Opens the page for undo and reinstall. Back returns to the page before it.
    #>
    if ($script:State.IsRunning -or $script:State.IsBusy) { return }
    if ($script:State.Stage -ne 6) { $script:State.ReturnStage = $script:State.Stage }
    $script:Ui.ListRestoreResults.Items.Clear()
    $script:Ui.TxtRestoreStatus.Text = Get-UiText "RestoreHint"
    Show-Busy -Message (Get-UiText "BusyRestore")
    try { Sync-RestorePage } finally { Show-Busy }
    Show-Stage -Stage 6
}

function Sync-RestorePage {
    <#
        .SYNOPSIS
            Lists earlier runs, removed apps and older registry snapshots.
    #>
    $ui = $script:Ui
    $ui.LstSessions.Items.Clear()
    foreach ($session in @(Get-DebloatSession)) {
        if (-not $session) { continue }
        $label, $tone = if ($session.Reverted) { (Get-UiText "SesUndone"), "Blue" }
        elseif (@($session.RevertedCategories).Count -gt 0) { (Get-UiText "SesPart"), "Amber" }
        elseif ($session.ChangeCount -gt 0) { (Get-UiText "SesActive"), "Green" }
        else { (Get-UiText "SesAppsOnly"), "Blue" }
        $row = ConvertTo-ListRow -Label $label -Tone $tone -Title ([datetime]$session.Time).ToString("g") -Detail (Get-UiText "SesDetail" $session.ChangeCount, $session.RemovedAppCount)
        $row | Add-Member -NotePropertyName Session -NotePropertyValue $session
        $null = $ui.LstSessions.Items.Add($row)
    }
    $ui.TxtNoSessions.Visibility = if ($ui.LstSessions.Items.Count -gt 0) { "Collapsed" } else { "Visible" }
    if ($ui.LstSessions.Items.Count -gt 0) { $ui.LstSessions.SelectedIndex = 0 }

    $ui.ListRemovedApps.Items.Clear()
    foreach ($app in @(Get-ReinstallableApp)) {
        if (-not $app) { continue }
        $box = [System.Windows.Controls.CheckBox]::new()
        $box.Content = $app.DisplayName
        $box.Tag = $app
        $box.Add_Click({ Sync-RestoreButton })
        $null = $ui.ListRemovedApps.Items.Add($box)
    }
    $ui.TxtNoRemovedApps.Visibility = if ($ui.ListRemovedApps.Items.Count -gt 0) { "Collapsed" } else { "Visible" }

    $ui.CboRegistrySnapshots.Items.Clear()
    foreach ($backup in @(Get-DebloatBackup)) {
        if (-not $backup) { continue }
        $item = [System.Windows.Controls.ComboBoxItem]::new()
        $item.Content = "$($backup.LastModified) ($($backup.SizeKb) KB)"
        $item.Tag = $backup
        $null = $ui.CboRegistrySnapshots.Items.Add($item)
    }
    if ($ui.CboRegistrySnapshots.Items.Count -gt 0) { $ui.CboRegistrySnapshots.SelectedIndex = 0 }
    Sync-RestoreButton
}

function Get-UndoCategory {
    <#
        .SYNOPSIS
            Returns the ticked categories. All of them together also cover values without a category.
    #>
    $chosen = @(foreach ($name in @("Privacy", "Shell", "Gaming", "Extras", "AI", "Apps")) { if ($script:Ui["ChkRestoreScope$name"].IsChecked) { $name } })
    if ($chosen.Count -eq 6) { return @("All") }
    return $chosen
}

function Sync-RestoreButton {
    <#
        .SYNOPSIS
            Turns the buttons of the undo page on and off to match the selection.
    #>
    $ui = $script:Ui
    $chosen = @(Get-UndoCategory)
    $session = if ($ui.LstSessions.SelectedItem) { $ui.LstSessions.SelectedItem.Session }
    $canUndo = ($session -and -not $session.Reverted -and $session.ChangeCount -gt 0 -and $chosen.Count -gt 0)
    $ui.BtnPreviewSession.IsEnabled = [bool]$canUndo
    $ui.BtnRestoreSelective.IsEnabled = [bool]$canUndo
    $ui.BtnUndoAll.IsEnabled = (@($ui.LstSessions.Items | Where-Object { -not $_.Session.Reverted -and $_.Session.ChangeCount -gt 0 }).Count -gt 0)
    $ui.BtnReinstallRemoved.IsEnabled = (@($ui.ListRemovedApps.Items | Where-Object { $_.IsChecked }).Count -gt 0)
    $hasSnapshot = ($null -ne $ui.CboRegistrySnapshots.SelectedItem)
    $ui.BtnPreviewSnapshot.IsEnabled = $hasSnapshot
    $ui.BtnRestoreSnapshot.IsEnabled = $hasSnapshot
    $ui.TxtToggleSelectiveRestoreText.Text = if ($chosen -contains "All") { Get-UiText "UndoScopeAll" } else { Get-UiText "UndoScopeSome" $chosen.Count }
}

function Show-RestoreResult {
    <#
        .SYNOPSIS
            Counts what an undo or reinstall really did and lists every row.
    #>
    param([object[]]$Row, [switch]$Preview, [string]$Hint)
    $list = $script:Ui.ListRestoreResults
    $list.Items.Clear()
    $count = @{ Restored = 0; Failed = 0; Left = 0; Preview = 0 }
    $lines = foreach ($item in @($Row | Where-Object { $_ })) {
        $status = [string]$item.Status
        $kind, $label, $tone = switch -Wildcard ($status) {
            "Restored"  { "Restored"; "ResRestored"; "Green"; break }
            "Success"   { "Restored"; "ResRestored"; "Green"; break }
            "Preview"   { "Preview"; "ResPreview"; "Blue"; break }
            "Error*"    { "Failed"; "ResFailed"; "Red"; break }
            "Failed"    { "Failed"; "ResFailed"; "Red"; break }
            "Conflict"  { "Left"; "ResConflict"; "Amber"; break }
            default     { "Left"; "ResSkipped"; "Blue" }
        }
        $count[$kind]++
        $reason = $status -replace '^(Error:?|Skipped)\s*', '' -replace '^(Restored|Success|Preview|Conflict|Failed)$', ''
        $title = if ($item.Title) { $item.Title } elseif ($item.Name) { $item.Name } else { Get-UiText "SesRun" }
        [PSCustomObject]@{ Order = @{ Failed = 0; Left = 1; Restored = 2; Preview = 3 }[$kind]
            Row = (ConvertTo-ListRow -Label (Get-UiText $label) -Tone $tone -Title $title -Detail (@($reason, $item.Message, $item.Path | Where-Object { $_ }) -join " ")) }
    }
    foreach ($line in @($lines | Sort-Object Order)) { Add-ListRow -List $list -Row $line.Row }

    $text = if ($Preview) { Get-UiText "UndoPreview" $count.Preview, $count.Left, $count.Failed }
    elseif ($count.Restored + $count.Left + $count.Failed -eq 0) { Get-UiText "UndoNothing" }
    else { Get-UiText "UndoCount" $count.Restored, $count.Left, $count.Failed }
    if ($Hint -and $count.Restored -gt 0) { $text += " $Hint" }
    $script:Ui.TxtRestoreStatus.Text = $text
    $tone = if ($count.Failed -gt 0) { "RedText" } elseif ($count.Restored -gt 0) { "GreenText" } else { "TextPrimary" }
    $script:Ui.TxtRestoreStatus.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, $tone)
}

function Invoke-RestoreWork {
    <#
        .SYNOPSIS
            Runs one undo or reinstall action with a busy text, and shows its rows or its error.
    #>
    param([scriptblock]$Work, [string]$Busy, [switch]$Preview, [string]$Hint)
    if ($script:State.IsRunning) { return }
    $script:State.IsRunning = $true
    $script:Ui.ViewRestore.IsEnabled = $false
    $script:Ui.BtnBack.IsEnabled = $false
    try {
        Show-Busy -Message $Busy
        try { $rows = @(& $Work) }
        catch { $rows = @([PSCustomObject]@{ Name = Get-UiText "SesRun"; Status = "Error: $($_.Exception.Message)" }) }
        foreach ($row in $rows) { if ($row) { Write-RunLog -Message "Restore: $($row.Status) $($row.Path) $($row.Name) $($row.Message)" -Level $(if ($row.Status -match "^(Error|Failed)") { "ERROR" } else { "INFO" }) } }
        if (-not $Preview) {
            $script:State.Inventory = $null
            Sync-RestorePage
        }
        Show-RestoreResult -Row $rows -Preview:$Preview -Hint $Hint
    }
    finally {
        Show-Busy
        $script:State.IsRunning = $false
        $script:Ui.ViewRestore.IsEnabled = $true
        $script:Ui.BtnBack.IsEnabled = $true
    }
    if ($script:State.CloseRequested) { $script:Ui.Window.Close() }
}

function Invoke-SessionUndo {
    <#
        .SYNOPSIS
            Undoes, or previews, the selected run for the ticked categories.
    #>
    param([switch]$Preview)
    $selected = $script:Ui.LstSessions.SelectedItem
    if (-not $selected) { return }
    $undo = @{ SessionId = $selected.Session.SessionId; Confirm = $false; WhatIf = [bool]$Preview }
    $chosen = @(Get-UndoCategory)
    if ($chosen -notcontains "All") { $undo.Category = $chosen }
    if (-not $Preview) {
        $message = (Get-UiText "AskUndoText" $selected.Title, $selected.Session.ChangeCount) + "`n`n" + (Get-UiText "UndoAppsNote")
        if (-not (Show-Question -Title (Get-UiText "AskUndoTitle") -Message $message -Yes (Get-UiText "UndoRun") -No (Get-UiText "Cancel"))) { return }
    }
    Invoke-RestoreWork -Work { Undo-DebloatSession @undo } -Busy (Get-UiText "BusyUndo") -Preview:$Preview -Hint (Get-UiText "UndoSignOut")
}

function Invoke-FullUndo {
    <#
        .SYNOPSIS
            Undoes all runs after a question.
    #>
    $message = (Get-UiText "AskUndoAllText") + "`n`n" + (Get-UiText "UndoAppsNote")
    if (-not (Show-Question -Title (Get-UiText "AskUndoAllTitle") -Message $message -Yes (Get-UiText "UndoAll") -No (Get-UiText "Cancel"))) { return }
    Invoke-RestoreWork -Work { Undo-AllDebloatSession -Confirm:$false } -Busy (Get-UiText "BusyUndo") -Hint (Get-UiText "UndoSignOut")
}

function Invoke-AppReturn {
    <#
        .SYNOPSIS
            Installs the ticked removed apps again from the Microsoft Store.
    #>
    $apps = @($script:Ui.ListRemovedApps.Items | Where-Object { $_.IsChecked } | ForEach-Object { $_.Tag })
    if ($apps.Count -eq 0) { return }
    $names = @($apps | ForEach-Object { $_.DisplayName }) -join ", "
    if (-not (Show-Question -Title (Get-UiText "AskReturnTitle") -Message (Get-UiText "AskReturnText" $names) -Yes (Get-UiText "ReinstallSelected") -No (Get-UiText "Cancel"))) { return }
    Invoke-RestoreWork -Busy (Get-UiText "BusyReturn") -Work {
        foreach ($app in $apps) {
            Show-Busy -Message (Get-UiText "RunReturn" $app.DisplayName)
            try { $answer = Restore-RemovedApp -PackageFamilyName $app.PackageFamilyName -StoreId $app.StoreId -Confirm:$false }
            catch { $answer = [PSCustomObject]@{ Status = "Failed"; Message = $_.Exception.Message } }
            [PSCustomObject]@{ Title = $app.DisplayName; Status = $answer.Status; Message = $answer.Message }
        }
    }
}

function Invoke-SnapshotRestore {
    <#
        .SYNOPSIS
            Restores, or previews, a registry snapshot of an older version.
    #>
    param([switch]$Preview)
    $item = $script:Ui.CboRegistrySnapshots.SelectedItem
    if (-not $item) { return }
    $file = $item.Tag.FilePath
    if (-not $Preview -and -not (Show-Question -Title (Get-UiText "RestoreSnapshot") -Message (Get-UiText "AskSnapshotText" $item.Tag.LastModified) -Yes (Get-UiText "RestoreSnapshot") -No (Get-UiText "Cancel"))) { return }
    Invoke-RestoreWork -Work { Restore-RegistrySnapshot -SnapshotPath $file -Confirm:$false -WhatIf:$Preview } -Busy (Get-UiText "BusyUndo") -Preview:$Preview -Hint (Get-UiText "UndoSignOut")
}

function Invoke-StartPinRestore {
    <#
        .SYNOPSIS
            Puts the Start menu pins back that were there before the first reset.
    #>
    if (-not (Show-Question -Title (Get-UiText "RestorePins") -Message (Get-UiText "AskPinsText") -Yes (Get-UiText "RestorePins") -No (Get-UiText "Cancel"))) { return }
    Invoke-RestoreWork -Work { Restore-StartMenuLayout -Confirm:$false } -Busy (Get-UiText "BusyUndo")
}

function Invoke-AppRepair {
    <#
        .SYNOPSIS
            Installs or registers the ticked basic Windows apps again.
    #>
    $ui = $script:Ui
    if ($script:State.IsRunning) { return }
    $names = @(@("Store", "Calculator", "Notepad", "Paint", "Photos", "Terminal") | Where-Object { $ui["ChkReinstall$_"].IsChecked })
    if ($names.Count -eq 0) {
        $ui.TxtReinstallLog.Text = Get-UiText "RepairNone"
        return
    }
    $preview = [bool]$ui.ChkReinstallDryRun.IsChecked
    $script:State.IsRunning = $true
    $ui.BtnExecuteReinstallApps.IsEnabled = $false
    $ui.BtnCloseReinstallModal.IsEnabled = $false
    $ui.TxtReinstallLog.Clear()
    try {
        foreach ($name in $names) {
            $ui.TxtReinstallLog.AppendText("$name...`r`n")
            Invoke-UiRefresh
            try { $answer = Install-CommonWindowsApp -AppName $name -Confirm:$false -WhatIf:$preview }
            catch { $answer = [PSCustomObject]@{ DisplayName = $name; Status = "Error"; Message = $_.Exception.Message } }
            $word = switch ($answer.Status) { "Success" { "ResDone" } "Preview" { "ResPreview" } "Error" { "ResFailed" } default { "ResOpen" } }
            $level = switch ($answer.Status) { "Success" { "SUCCESS" } "Preview" { "PREVIEW" } "Error" { "ERROR" } default { "WARN" } }
            $line = "$($answer.DisplayName): $(Get-UiText $word). $($answer.Message)"
            $ui.TxtReinstallLog.AppendText("$line`r`n")
            Write-RunLog -Message "Repair: $line" -Level $level
            $ui.TxtReinstallLog.ScrollToEnd()
        }
        if (-not $preview) { $script:State.Inventory = $null }
    }
    finally {
        $script:State.IsRunning = $false
        $ui.BtnExecuteReinstallApps.IsEnabled = $true
        $ui.BtnCloseReinstallModal.IsEnabled = $true
    }
    if ($script:State.CloseRequested) { $ui.Window.Close() }
}

#endregion

#region Profiles

function Export-Selection {
    <#
        .SYNOPSIS
            Saves the ticked parts of the selection as a profile file.
    #>
    param([string]$Path)
    Invoke-AppSearch
    $ui = $script:Ui
    $apps = @()
    if ($ui.ChkExportApps.IsChecked) { $apps = @(Get-SelectedApp | ForEach-Object { $_.AppId }) }
    $values = @{}
    if ($ui.ChkExportTweaks.IsChecked) {
        $selected = @(Get-SelectedSetting | ForEach-Object { $_.Key })
        foreach ($setting in $script:Settings) { $values[$setting.Key] = ($selected -contains $setting.Key) }
        $values["CopilotAppx"] = ($apps -contains "Microsoft.Copilot")
    }
    if ($ui.ChkExportOptions.IsChecked) {
        $values["OptionTargetScope"] = Get-SelectedScope
        $values["OptionCreateRestorePoint"] = [bool]$ui.ChkCreateRestorePoint.IsChecked
    }
    $null = Export-DebloatProfile -FilePath $Path -ProfileName "Custom" -SelectedApps $apps -SelectedTweaks $values -AppVersion $script:State.Version
}

function Import-Selection {
    <#
        .SYNOPSIS
            Loads a profile file into the Custom page and says what of it does not apply here.
    #>
    param([string]$Path)
    $loaded = Import-DebloatProfile -FilePath $Path
    $ui = $script:Ui
    $values = $loaded.SelectedTweaks
    Invoke-AppSearch

    $notes = [System.Collections.Generic.List[string]]::new()
    if ($values.ContainsKey("OptionTargetScope")) {
        $radio = $ui["RadioScope$($values.OptionTargetScope)"]
        if ($radio.IsEnabled) { $radio.IsChecked = $true } else { $notes.Add([string]$radio.ToolTip) }
    }
    if ($values.ContainsKey("OptionCreateRestorePoint")) { $ui.ChkCreateRestorePoint.IsChecked = $values.OptionCreateRestorePoint }

    $wanted = @($loaded.SelectedApps)
    foreach ($app in $script:State.Apps) {
        $script:State.AppChoice[$app.AppId] = (@($app.Names | Where-Object { $wanted -contains $_ }).Count -gt 0)
    }
    if ($values["CopilotAppx"]) { $script:State.AppChoice["Microsoft.Copilot"] = $true }
    foreach ($setting in $script:Settings) {
        foreach ($key in @($setting.Key, $setting.OldKey)) {
            if ($key -and $values.ContainsKey($key)) {
                $setting.Box.IsChecked = $values[$key]
                break
            }
        }
    }
    $ui.BtnCustomTuning.IsChecked = $true
    Show-Stage -Stage 2
    $missing = $wanted.Count - @(Get-SelectedApp | Where-Object { $app = $_; @($app.Names | Where-Object { $wanted -contains $_ }).Count -gt 0 }).Count
    if ($missing -gt 0) { $notes.Add((Get-UiText "LoadMissing" $missing)) }
    $summary = Get-UiText "SelSummary" @(Get-SelectedApp).Count, @(Get-SelectedSetting).Count
    Show-Message -Title (Get-UiText "LoadDone") -Message (@("$($loaded.ProfileName): $summary") + $notes -join "`n`n")
}

function Open-SaveDialog {
    <#
        .SYNOPSIS
            Asks for a file name and saves the profile.
    #>
    $ui = $script:Ui
    if (-not ($ui.ChkExportApps.IsChecked -or $ui.ChkExportTweaks.IsChecked -or $ui.ChkExportOptions.IsChecked)) { return }
    $dialog = [Microsoft.Win32.SaveFileDialog]::new()
    $dialog.Filter = "JSON (*.json)|*.json"
    $dialog.FileName = "NHWinDebloater_Profile.json"
    if ($dialog.ShowDialog($ui.Window) -ne $true) { return }
    Hide-Modal -Name "ModalSaveProfile"
    try {
        Export-Selection -Path $dialog.FileName
        Show-Message -Title (Get-UiText "SaveDone") -Message $dialog.FileName
    }
    catch { Show-Message -Title (Get-UiText "ErrTitle") -Message (Get-UiText "ErrSave") -Warning $_.Exception.Message }
}

function Open-LoadDialog {
    <#
        .SYNOPSIS
            Asks for a profile file and loads it.
    #>
    $dialog = [Microsoft.Win32.OpenFileDialog]::new()
    $dialog.Filter = "JSON (*.json)|*.json"
    if ($dialog.ShowDialog($script:Ui.Window) -ne $true) { return }
    try { Import-Selection -Path $dialog.FileName }
    catch { Show-Message -Title (Get-UiText "ErrTitle") -Message (Get-UiText "ErrLoad") -Warning $_.Exception.Message }
}

#endregion

#region Window

function Show-SystemInfo {
    <#
        .SYNOPSIS
            Fills in version, logo and PC details.
    #>
    param([string]$LogoPath)
    $ui = $script:Ui
    $ui.TxtVersion.Text = "v$($script:State.Version)"
    $ui.TxtAboutVersion.Text = "v$($script:State.Version)"
    foreach ($name in @("nh-lion-logo.png", "nhdigital-logo.png", "logo.png")) {
        $file = Join-Path $LogoPath $name
        if (-not (Test-Path $file)) { continue }
        try {
            $image = [System.Windows.Media.Imaging.BitmapImage]::new()
            $image.BeginInit()
            $image.UriSource = [Uri]$file
            $image.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
            $image.EndInit()
            $ui.ImgLogo.Source = $image
            $ui.ImgLogo.Visibility = "Visible"
            $ui.LogoFallbackBox.Visibility = "Collapsed"
            break
        }
        catch { Write-Verbose "Logo '$file': $($_.Exception.Message)" }
    }
    $icon = Join-Path $LogoPath "logo.ico"
    if (Test-Path $icon) {
        try { $ui.Window.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create([Uri]$icon, "None", "OnLoad") }
        catch { Write-Verbose "Icon '$icon': $($_.Exception.Message)" }
    }

    $cpu = (Get-ItemProperty "HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor\0" -ErrorAction SilentlyContinue).ProcessorNameString
    $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction SilentlyContinue
    $parts = @(([string]$cpu -replace '\s+', ' ').Trim())
    if ($os) {
        $parts += "$([math]::Round($os.TotalVisibleMemorySize / 1MB)) GB RAM"
        $ui.TxtOsCaption.Text = "$($os.Caption -replace '^Microsoft ', '') ($($os.BuildNumber))"
    }
    $ui.TxtHardwareSpecs.Text = @($parts | Where-Object { $_ }) -join " - "
}

function Hide-Console {
    <#
        .SYNOPSIS
            Minimises the console once the window is visible, or brings it back.
    #>
    param([switch]$Undo)
    try {
        if (-not ("NHWinDebloater.ConsoleWindow" -as [type])) {
            Add-Type -Namespace NHWinDebloater -Name ConsoleWindow -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern System.IntPtr GetConsoleWindow();
[DllImport("user32.dll")] public static extern bool ShowWindow(System.IntPtr window, int command);
'@
        }
        $console = [NHWinDebloater.ConsoleWindow]::GetConsoleWindow()
        # 6 = minimise, 9 = restore
        if ($console -ne [IntPtr]::Zero) { $null = [NHWinDebloater.ConsoleWindow]::ShowWindow($console, $(if ($Undo) { 9 } else { 6 })) }
    }
    catch { Write-Verbose "Console: $($_.Exception.Message)" }
}

function Invoke-ElevatedStart {
    <#
        .SYNOPSIS
            Starts the program again with administrator rights and closes this window.
        .DESCRIPTION
            The web installer deletes its folder when this process ends, so this one waits, minimised, for the new one.
    #>
    $entry = Join-Path $script:State.ProjectRoot "src\Core\Entrypoint.ps1"
    try {
        $process = Start-Process -FilePath "powershell.exe" -Verb RunAs -PassThru -ErrorAction Stop -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$entry`""
    }
    catch {
        Show-Message -Title (Get-UiText "ErrTitle") -Message (Get-UiText "ErrAdmin") -Warning $_.Exception.Message
        return
    }
    $script:Ui.Window.WindowState = "Minimized"
    $script:Ui.Window.ShowInTaskbar = $false
    while (-not $process.HasExited) {
        Invoke-UiRefresh
        Start-Sleep -Milliseconds 300
    }
    $script:Ui.Window.Close()
}

function Invoke-CloseRequest {
    <#
        .SYNOPSIS
            Handles closing the window. During a run it asks first and stops after the current item.
    #>
    param([System.ComponentModel.CancelEventArgs]$Request)
    if ($script:State.QuestionFrame) {
        $Request.Cancel = $true
        Close-Question -Answer $false
        return
    }
    if (-not $script:State.IsRunning) { return }
    $Request.Cancel = $true
    if ($script:State.StopRequested) { return }
    # The question needs its own turn: a window cannot open anything while it is closing
    $null = $script:Ui.Window.Dispatcher.BeginInvoke([Action] {
            if (-not $script:State.IsRunning) { return }
            $yes = Show-Question -Title (Get-UiText "AskCloseTitle") -Message (Get-UiText "AskCloseText") -Yes (Get-UiText "AskCloseYes") -No (Get-UiText "AskCloseNo")
            if (-not $yes) { return }
            if (-not $script:State.IsRunning) {
                $script:Ui.Window.Close()
                return
            }
            $script:State.CloseRequested = $true
            Invoke-StopRequest
        })
}

function Invoke-StopRequest {
    <#
        .SYNOPSIS
            Ends the run after the item that is being processed.
    #>
    $script:State.StopRequested = $true
    $script:Ui.BtnCancelRun.IsEnabled = $false
    $script:Ui.TxtRunTitle.Text = Get-UiText "RunStopping"
}

function Invoke-EscapeKey {
    <#
        .SYNOPSIS
            Closes what is on top: question, menu, dialog, undo page. Returns true when something was closed.
    #>
    if ($script:State.QuestionFrame) {
        Close-Question -Answer $false
        return $true
    }
    foreach ($name in @("PopupSupport", "PopupQuickActions", "PopupAppCategories", "PopupSelectiveRestore")) {
        if ($script:Ui[$name].IsOpen) {
            $script:Ui[$name].IsOpen = $false
            return $true
        }
    }
    if ($script:State.IsRunning) { return $false }
    foreach ($name in @("ModalReinstallApps", "ModalPreferences", "ModalSaveProfile", "ModalAbout")) {
        if ($script:Ui[$name].Visibility -eq "Visible") {
            Hide-Modal -Name $name
            return $true
        }
    }
    if ($script:State.Stage -eq 6) {
        Show-PreviousStage
        return $true
    }
    return $false
}

function Connect-Navigation {
    <#
        .SYNOPSIS
            Connects title bar, menu, footer and links.
    #>
    $ui = $script:Ui
    $ui.BtnClose.Add_Click({ $script:Ui.Window.Close() })
    $ui.BtnFinish.Add_Click({ $script:Ui.Window.Close() })
    $ui.BtnMinimize.Add_Click({ $script:Ui.Window.WindowState = "Minimized" })
    $ui.BtnBack.Add_Click({ Show-PreviousStage })
    $ui.BtnNext.Add_Click({ Show-NextStage })
    $ui.BtnApply.Add_Click({ Invoke-Run })
    $ui.BtnCancelRun.Add_Click({ Invoke-StopRequest })
    $ui.BtnRestartAdmin.Add_Click({ Invoke-ElevatedStart })
    $ui.BtnConfirmYes.Add_Click({ Close-Question -Answer $true })
    $ui.BtnConfirmNo.Add_Click({ Close-Question -Answer $false })

    $ui.BtnSupport.Add_Click({ $script:Ui.PopupSupport.IsOpen = $true })
    $ui.BtnQuickActions.Add_Click({ $script:Ui.PopupQuickActions.IsOpen = $true })
    $ui.BtnPreferences.Add_Click({ Show-Modal -Name "ModalPreferences" -Focus "BtnClosePreferences" })
    $ui.BtnClosePreferences.Add_Click({ Hide-Modal -Name "ModalPreferences" })
    $ui.BtnActionAbout.Add_Click({ Show-Modal -Name "ModalAbout" -Focus "BtnCloseAboutModal" })
    $ui.BtnCloseAboutModal.Add_Click({ Hide-Modal -Name "ModalAbout" })
    $ui.BtnActionSaveProfile.Add_Click({ Show-Modal -Name "ModalSaveProfile" -Focus "BtnConfirmSaveProfile" })
    $ui.BtnCancelSaveProfile.Add_Click({ Hide-Modal -Name "ModalSaveProfile" })
    $ui.BtnConfirmSaveProfile.Add_Click({ Open-SaveDialog })
    $ui.BtnActionLoadProfile.Add_Click({
            $script:Ui.PopupQuickActions.IsOpen = $false
            Open-LoadDialog
        })
    foreach ($name in @("BtnActionReinstallApps", "BtnStage5ReinstallApps")) {
        $ui[$name].Add_Click({ Show-Modal -Name "ModalReinstallApps" -Focus "BtnCloseReinstallModal" })
    }
    $ui.BtnCloseReinstallModal.Add_Click({ Hide-Modal -Name "ModalReinstallApps" })
    $ui.BtnExecuteReinstallApps.Add_Click({ Invoke-AppRepair })
    $ui.BtnActionRecoveryRollback.Add_Click({
            $script:Ui.PopupQuickActions.IsOpen = $false
            Show-RestorePage
        })
    $ui.BtnOpenRestore.Add_Click({ Show-RestorePage })

    $pages = @{
        BtnSupportOneTime    = "https://rzp.io/rzp/nh-win-debloater"
        BtnSupportMonthly    = "https://rzp.io/rzp/j9CGaaRR"
        BtnAboutSupport      = "https://rzp.io/rzp/nh-win-debloater"
        BtnActionWikiDocs    = "https://github.com/nadeemhaaju143/nh-win-debloater/wiki"
        BtnActionReportIssue = "https://github.com/nadeemhaaju143/nh-win-debloater/issues"
        BtnDesktopPrograms   = "ms-settings:appsfeatures"
    }
    foreach ($name in $pages.Keys) {
        $ui[$name].CommandParameter = $pages[$name]
        $ui[$name].Add_Click({ Open-Target -Target $this.CommandParameter })
    }
    $ui.LinkNhDigital.Add_RequestNavigate({
            param($Source, $Request)
            Open-Target -Target $Request.Uri.AbsoluteUri
            $Request.Handled = $true
        })
    foreach ($name in @("BtnActionOpenLogs", "BtnOpenLog")) { $ui[$name].Add_Click({ Open-Target -Target $script:State.LogFile }) }
    $ui.BtnOpenBackups.Add_Click({
            $folder = Join-Path $env:LOCALAPPDATA "NHWinDebloater"
            Open-Target -Target $folder
        })
    $ui.BtnRestartExplorer.Add_Click({ Restart-ShellExplorer -Confirm:$false })

    $ui.Window.Add_PreviewKeyDown({
            param($Source, $Key)
            if ($Key.Key -eq [System.Windows.Input.Key]::Escape) { $Key.Handled = [bool](Invoke-EscapeKey) }
        })
    $ui.Window.Add_Closing({
            param($Source, $Request)
            Invoke-CloseRequest -Request $Request
        })
}

function Connect-Selection {
    <#
        .SYNOPSIS
            Connects the pages where the user chooses.
    #>
    $ui = $script:Ui
    foreach ($name in @("RadioScopeAllUsers", "RadioScopeCurrentUser", "RadioScopeDefaultUser")) {
        $ui[$name].Add_Checked({
                foreach ($app in @($script:State.Apps)) { if ($app -and $app.Box) { Sync-AppBox -App $app } }
                foreach ($setting in $script:Settings) { Sync-SettingBox -Setting $setting }
                if ($script:State.Stage -eq 2) { Sync-AppliedMark }
                Sync-Selection
            })
    }
    foreach ($name in @("BtnRecommendedSetup", "BtnCustomTuning")) { $ui[$name].Add_Checked({ Show-Stage -Stage $script:State.Stage }) }
    foreach ($setting in $script:Settings) { $setting.Box.Add_Click({ Sync-Selection }) }
    $ui.BtnTicksUsual.Add_Click({
            foreach ($setting in $script:Settings) { $setting.Box.IsChecked = $setting.Custom }
            Sync-Selection
        })
    $ui.BtnTicksNone.Add_Click({
            foreach ($setting in $script:Settings) { $setting.Box.IsChecked = $false }
            Sync-Selection
        })
    $ui.TxtSettingFilter.Add_TextChanged({ Show-SettingList })
    $ui.ChkHideApplied.Add_Click({ Show-SettingList })
    $ui.ScrollSettings.Add_SizeChanged({ Sync-CardColumn })
    $ui["ChkCopilotAppx"].Add_Click({
            $script:State.AppChoice["Microsoft.Copilot"] = [bool]$this.IsChecked
            Sync-Selection
        })

    foreach ($group in @("Recommended", "Minimal", "Deep", "Oem", "Xbox", "Media")) { $ui["ChkCat$group"].Add_Click({ Show-AppList }) }
    foreach ($name in @("BtnCatSelectAll", "BtnCatClear")) {
        $ui[$name].CommandParameter = ($name -eq "BtnCatSelectAll")
        $ui[$name].Add_Click({
                foreach ($group in @("Recommended", "Minimal", "Deep", "Oem", "Xbox", "Media")) { $script:Ui["ChkCat$group"].IsChecked = $this.CommandParameter }
                Show-AppList
                # 'Select all' ticks the apps too, not only the lists
                if ($this.CommandParameter) { Select-ShownApp -Mode "All" }
            })
    }
    $ui.ChkOnlyInstalled.Add_Click({ Show-AppList })
    $ui.TxtAppFilter.Add_TextChanged({ Show-AppList })
    $ui.BtnSelectAllApps.Add_Click({ Select-ShownApp -Mode "All" })
    $ui.BtnDeselectAllApps.Add_Click({ Select-ShownApp -Mode "None" })
    $ui.BtnInvertSelection.Add_Click({ Select-ShownApp -Mode "Invert" })
    $ui.BtnClearEveryApp.Add_Click({
            foreach ($app in @($script:State.Apps)) { if ($app) { $script:State.AppChoice[$app.AppId] = $false } }
            Sync-Selection
        })

    $ui.BtnEditSelection.Add_Click({ Copy-RecommendedToCustom })
    $ui.ChkDryRunStage3.Add_Click({ Sync-Selection })
    # Two boxes, one option
    $ui.ChkPrefRestorePoint.Add_Click({ $script:Ui.ChkCreateRestorePoint.IsChecked = $this.IsChecked })
    $ui.ChkCreateRestorePoint.Add_Click({ $script:Ui.ChkPrefRestorePoint.IsChecked = $this.IsChecked })
}

function Connect-RestorePage {
    <#
        .SYNOPSIS
            Connects the undo page and the preferences.
    #>
    $ui = $script:Ui
    $ui.LstSessions.Add_SelectionChanged({ Sync-RestoreButton })
    $ui.CboRegistrySnapshots.Add_SelectionChanged({ Sync-RestoreButton })
    $ui.BtnPreviewSession.Add_Click({ Invoke-SessionUndo -Preview })
    $ui.BtnRestoreSelective.Add_Click({ Invoke-SessionUndo })
    $ui.BtnUndoAll.Add_Click({ Invoke-FullUndo })
    $ui.BtnReinstallRemoved.Add_Click({ Invoke-AppReturn })
    $ui.BtnPreviewSnapshot.Add_Click({ Invoke-SnapshotRestore -Preview })
    $ui.BtnRestoreSnapshot.Add_Click({ Invoke-SnapshotRestore })
    $ui.BtnActionStartMenuRollback.Add_Click({ Invoke-StartPinRestore })
    $categories = @("Privacy", "Shell", "Gaming", "Extras", "AI", "Apps")
    foreach ($name in $categories) { $ui["ChkRestoreScope$name"].Add_Click({ Sync-RestoreButton }) }
    $choices = @{
        BtnRestoreScopeAll        = $categories
        BtnRestoreScopeTweaksOnly = @("Privacy", "Shell", "Gaming", "Extras", "AI")
        BtnRestoreScopeAppsOnly   = @("Apps")
        BtnRestoreScopeClear      = @()
    }
    foreach ($name in $choices.Keys) {
        $ui[$name].Tag = $null
        $ui[$name].CommandParameter = $choices[$name]
        $ui[$name].Add_Click({
                $chosen = @($this.CommandParameter)
                foreach ($category in @("Privacy", "Shell", "Gaming", "Extras", "AI", "Apps")) { $script:Ui["ChkRestoreScope$category"].IsChecked = ($chosen -contains $category) }
                Sync-RestoreButton
            })
    }

    $ui.RadioThemeAuto.Add_Checked({ Sync-Theme -Theme "auto" })
    $ui.RadioThemeDark.Add_Checked({ Sync-Theme -Theme "dark" })
    $ui.RadioThemeLight.Add_Checked({ Sync-Theme -Theme "light" })
    $ui.CmbLanguage.Add_SelectionChanged({ if ($script:Ui.CmbLanguage.SelectedItem) { Sync-Language -Language $script:Ui.CmbLanguage.SelectedItem.Tag } })
    $ui.ChkPrefAnimations.Add_Click({ Sync-Animation })
}

function Show-DebloaterWindow {
    <#
        .SYNOPSIS
            Shows the NH Win Debloater window and returns when it is closed.
        .DESCRIPTION
            OnWindowReady is for tests and screenshots: it runs with the finished window as argument, and the window
            is then not shown at all.
    #>
    [CmdletBinding()]
    param(
        [string]$ProjectRoot,
        [switch]$DryRun,
        [scriptblock]$OnWindowReady
    )

    if (-not $ProjectRoot) { $ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot) }
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

    foreach ($name in @("RegistryProvider", "ServiceProvider", "TaskProvider", "AppManager", "SettingCatalog", "PrivacySearch", "ShellCustomization", "SystemTweaks", "ExecutionLog", "PreflightValidator", "TransactionJournal", "RollbackEngine")) {
        if (-not (Get-Module -Name $name)) { Import-Module (Join-Path $ProjectRoot "src\Core\$name.psm1") -Global }
    }

    $versionFile = Join-Path $ProjectRoot "VERSION.txt"
    $version = if (Test-Path $versionFile) { (Get-Content -Path $versionFile -Raw).Trim() } else { "?" }
    $script:Ui = @{}
    $script:Settings = @()
    $script:State = @{
        ProjectRoot = $ProjectRoot; PresetsPath = (Join-Path $ProjectRoot "src\Presets"); TranslationsPath = (Join-Path $ProjectRoot "src\UI\Translations.json")
        Version = $version; LogFile = (Initialize-DebloatLogger -Version $version); ForceDryRun = [bool]$DryRun
        IsAdmin = (Test-IsElevated); OtherAccount = $false; Animate = $false
        Build = [Environment]::OSVersion.Version.Build; Cards = @(); Pickers = @{}; CardOrder = ""; IsPicking = $false; MarkTicket = 0; MarksChanged = $false
        Stage = 1; ReturnStage = 1; IsRunning = $false; IsBusy = $false; StopRequested = $false; CloseRequested = $false; QuestionFrame = $null; Answer = $false
        Inventory = $null; Apps = @(); Groups = @("Recommended"); Results = [System.Collections.Generic.List[PSCustomObject]]::new(); WasPreview = $false
        # Custom has always removed the Copilot app by default, Recommended never
        AppChoice = @{ "Microsoft.Copilot" = $true }
    }

    $xaml = [System.IO.File]::ReadAllText((Join-Path $ProjectRoot "src\UI\MainWindow.xaml"), [System.Text.Encoding]::UTF8)
    $window = [System.Windows.Markup.XamlReader]::Parse($xaml)
    $script:Ui.Window = $window
    foreach ($match in [regex]::Matches($xaml, 'x:Name="(\w+)"')) {
        $element = $window.FindName($match.Groups[1].Value)
        if ($element) { $script:Ui[$match.Groups[1].Value] = $element }
    }
    $script:State.DarkTheme = $window.Resources.MergedDictionaries[0]

    # Fits small screens; the pages scroll
    $area = [System.Windows.SystemParameters]::WorkArea
    $window.MinHeight = [Math]::Min($window.MinHeight, $area.Height)
    $window.MinWidth = [Math]::Min($window.MinWidth, $area.Width)
    $window.Height = [Math]::Min($window.Height, $area.Height)
    $window.Width = [Math]::Min($window.Width, $area.Width)
    $window.MaxHeight = $area.Height
    $window.MaxWidth = $area.Width

    $script:Settings = @(Get-SettingTable)
    foreach ($setting in $script:Settings) { $setting.Box.IsChecked = $setting.Custom }
    Initialize-SettingPage
    if ($DryRun) {
        $script:Ui.ChkDryRunStage3.IsChecked = $true
        $script:Ui.ChkDryRunStage3.IsEnabled = $false
    }
    Sync-Theme -Theme "auto"
    Sync-Animation
    Sync-Language -Language "auto"
    Connect-Navigation
    Connect-Selection
    Connect-RestorePage

    $logoPath = Join-Path $ProjectRoot "assets\logo"
    if ($OnWindowReady) {
        Show-SystemInfo -LogoPath $logoPath
        return (& $OnWindowReady $window)
    }

    # Slower questions wait until the window is visible
    $window.Add_ContentRendered({
            Show-SystemInfo -LogoPath $logoPath
            $script:State.OtherAccount = [bool](Test-ElevatedAsOtherUser)
            Sync-ScopeAccess
            Sync-Selection
            Hide-Console
        })
    $window.Dispatcher.Add_UnhandledException({
            param($Source, $Problem)
            $Problem.Handled = $true
            Write-DebloatLog -Message "Window: $($Problem.Exception.GetBaseException().Message)" -Level "ERROR" -NoConsole
            if (-not $script:State.QuestionFrame) {
                Show-Message -Title (Get-UiText "ErrTitle") -Message (Get-UiText "ErrGeneral") -Warning $Problem.Exception.GetBaseException().Message
            }
        })
    try { $null = $window.ShowDialog() }
    finally {
        Hide-Console -Undo
        if ($script:Ui.ChkPrefCleanTempExit.IsChecked) { $null = Clear-DebloatTempSession -Confirm:$false }
    }
}

#endregion

if ($ExecutionContext.SessionState.Module) {
    Export-ModuleMember -Function Show-DebloaterWindow
}
