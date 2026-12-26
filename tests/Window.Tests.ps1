<#
    .SYNOPSIS
        Tests of the window: texts, selection, run, result, undo and profiles.
    .DESCRIPTION
        The window is built but not shown. Every command that changes Windows is mocked.
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')]
param()

BeforeAll {
    $projectRoot = Split-Path -Parent $PSScriptRoot
    $uiPath = Join-Path $projectRoot "src\UI"
    $script:RealAppData = $env:LOCALAPPDATA
    $env:LOCALAPPDATA = Join-Path $TestDrive "LocalAppData"
    $null = New-Item -Path $env:LOCALAPPDATA -ItemType Directory -Force
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
    . (Join-Path $uiPath "AppController.ps1")

    function Open-TestWindow {
        param([switch]$DryRun, [bool]$IsAdmin = $true, [bool]$OtherAccount = $false)
        $null = Show-DebloaterWindow -ProjectRoot $projectRoot -DryRun:$DryRun -OnWindowReady { }
        $script:State.IsAdmin = $IsAdmin
        $script:State.OtherAccount = $OtherAccount
        Sync-Language -Language "en-US"
        if ($IsAdmin) { $script:Ui.RadioScopeAllUsers.IsChecked = $true }
        $script:State.Inventory = [PSCustomObject]@{ Installed = @(); QueryErrors = @() }
        $script:State.Apps = @(
            New-TestApp -AppId "Test.One" -Group "Recommended"
            New-TestApp -AppId "Test.Two" -Group "Recommended"
            New-TestApp -AppId "Test.Careful" -Group "Deep" -Risk "Unsafe"
            New-TestApp -AppId "Test.Absent" -Group "Recommended" -Absent
        )
        # The settings only note that they ran
        $global:NHTestCalls = [System.Collections.Generic.List[string]]::new()
        foreach ($setting in $script:Settings) {
            $setting.Run = {
                param($Preview, $Id)
                $global:NHTestCalls.Add("setting:$($env:NH_DEBLOAT_TARGET_SCOPE):$Preview")
                [PSCustomObject]@{ Path = "Test"; Name = "Test"; Status = $(if ($Preview) { "Preview" } else { "Success" }) }
            }
        }
        Sync-Selection
    }

    function New-TestApp {
        param([string]$AppId, [string]$Group, [string]$Risk = "Safe", [switch]$Absent)
        $groups = [System.Collections.Generic.List[string]]::new()
        $groups.Add($Group)
        [PSCustomObject]@{
            AppId = $AppId; Name = "App $AppId"; Description = "Description of $AppId"; Risk = $Risk; LossKey = ""; Groups = $groups; DefaultTick = $true
            Installed = -not $Absent; InstalledForMe = -not $Absent; Provisioned = $false; Names = @($AppId); StoreId = "9TEST"; Box = $null
        }
    }

    function Get-ListText {
        param([System.Windows.Controls.ItemsControl]$List)
        @($List.Items | ForEach-Object { if ($_ -is [System.Windows.Controls.TextBlock]) { $_.Text } else { $_.Content.Title } })
    }
}

AfterAll {
    $env:LOCALAPPDATA = $script:RealAppData
    $env:NH_DEBLOAT_TARGET_SCOPE = $null
    Remove-Variable -Name NHTestCalls -Scope Global -ErrorAction SilentlyContinue
}

Describe "Texts" {
    BeforeAll {
        $code = [System.IO.File]::ReadAllText((Join-Path $uiPath "AppController.ps1"))
        $xaml = [System.IO.File]::ReadAllText((Join-Path $uiPath "MainWindow.xaml"), [System.Text.Encoding]::UTF8)
        $texts = [System.IO.File]::ReadAllText((Join-Path $uiPath "Translations.json"), [System.Text.Encoding]::UTF8) | ConvertFrom-Json
        $english = @($texts."en-US".PSObject.Properties.Name)
    }

    It "Has an English text for every key in the layout and the code" {
        $keys = @([regex]::Matches($xaml, 'DynamicResource S\.(\w+)') | ForEach-Object { $_.Groups[1].Value })
        $keys += @([regex]::Matches($code, 'Get-UiText "(\w+)"') | ForEach-Object { $_.Groups[1].Value })
        $keys += @([regex]::Matches($code, '"((Loss|Skip|Limit|Hive)[A-Z]\w+)"') | ForEach-Object { $_.Groups[1].Value })
        foreach ($match in [regex]::Matches($code, '@\{ Key = "(\w+)"')) { $keys += "Set$($match.Groups[1].Value)", "Note$($match.Groups[1].Value)" }
        $keys += @($script:Choices.Keys | ForEach-Object { "Pick$_" }) + @($script:Cards.Keys | ForEach-Object { "Card$_" })
        foreach ($name in @("Done", "Partly", "Failed", "Skipped", "Preview", "Restored", "Conflict", "Open")) { $keys += "Res$name" }
        foreach ($name in @("Done", "Partly", "Failed", "Stopped", "Dry", "Nothing")) { $keys += "Result$name", "Result${name}Text" }
        @($keys | Select-Object -Unique | Where-Object { $english -notcontains $_ }) | Should -BeNullOrEmpty
    }

    It "Has the same keys and placeholders in Hindi" {
        $hindi = @($texts."hi-IN".PSObject.Properties.Name)
        @(Compare-Object $english $hindi) | Should -BeNullOrEmpty
        foreach ($key in $english) {
            $inEnglish = @([regex]::Matches($texts."en-US".$key, '\{\d\}') | ForEach-Object { $_.Value } | Sort-Object -Unique) -join ""
            $inHindi = @([regex]::Matches($texts."hi-IN".$key, '\{\d\}') | ForEach-Object { $_.Value } | Sort-Object -Unique) -join ""
            $inHindi | Should -Be $inEnglish -Because "$key must show the same values"
        }
    }

    It "Uses only elements that the layout has" {
        $names = @([regex]::Matches($xaml, 'x:Name="(\w+)"') | ForEach-Object { $_.Groups[1].Value })
        $used = @([regex]::Matches($code, '\$(?:script:Ui|ui)\.(\w+)') | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -ne "Window" } | Select-Object -Unique)
        @($used | Where-Object { $names -notcontains $_ }) | Should -BeNullOrEmpty
    }
}

Describe "Selection" {
    BeforeEach { Open-TestWindow }

    It "Has a checkbox for every setting, each used once" {
        @($script:Settings | Where-Object { -not $_.Box }).Count | Should -Be 0
        @($script:Settings.Key | Select-Object -Unique).Count | Should -Be $script:Settings.Count
        @($script:Settings | ForEach-Object { $_.Box.Name } | Select-Object -Unique).Count | Should -Be $script:Settings.Count
    }

    It "Selects the owner's defaults and nothing else" {
        @($script:Settings | Where-Object { $_.Recommended }).Key | Sort-Object | Should -Be @(
            "ActivityHistory", "AdvertisingId", "AlignLeft", "BingSearch", "ClassicContextMenu", "ConsumerFeatures", "CopilotPolicy", "DeliveryOpt", "EdgeAI",
            "EdgeBackground", "EnableEndTask", "ExplorerAds", "FeedbackPrompts", "FinishSetup", "HideChat", "HideOneDriveNav", "HideWidgets", "LaunchToThisPC",
            "LockScreenAds", "NotepadAI", "PaintAI", "RecallAI", "SearchHighlights", "SettingsHome", "ShowExt", "ShowHidden", "StartRecommended",
            "TailoredExp", "Telemetry")
        @($script:Settings | Where-Object { $_.Recommended -ne $_.Custom }).Key | Sort-Object | Should -Be @("AlignLeft", "HideOneDriveNav")
        (Get-SelectedApp).AppId | Should -Be @("Test.One", "Test.Two")
    }

    It "Calls something safe only when it is ticked by default" {
        @($script:Settings | Where-Object { $_.Risk -eq "Safe" -and -not $_.Recommended }).Key | Should -BeNullOrEmpty
        $empty = [PSCustomObject]@{ Installed = @(); Provisioned = @(); QueryErrors = @(); OneDrive = $null }
        Mock Resolve-PresetApp { Get-DebloatPreset -PresetName $Preset -PresetsPath $PresetsPath }
        Mock Get-InstalledDebloatApp { [PSCustomObject]@{ AppId = "SAMSUNGELECTRONICSCoLtd.SamsungNotes"; IsProtected = $false; IsProvisioned = $false } }
        $catalog = @(Get-AppCatalog -Inventory $empty -PresetsPath (Join-Path $projectRoot "src\Presets"))
        @($catalog | Where-Object { $_.Risk -eq "Safe" -and -not $_.DefaultTick }).AppId | Should -BeNullOrEmpty
        # An app of a PC maker is found by its publisher, also when no list names it
        $maker = $catalog | Where-Object { $_.AppId -eq "SAMSUNGELECTRONICSCoLtd.SamsungNotes" }
        $maker.Groups | Should -Contain "Oem"
        $maker.DefaultTick | Should -BeFalse
    }

    It "Leaves apps that the owner wants to keep without a tick" {
        $names = foreach ($file in @("DefaultApps", "MinimalApps", "DeepDebloatApps")) {
            $list = [System.IO.File]::ReadAllText((Join-Path $projectRoot "src\Presets\$file.json")) | ConvertFrom-Json
            foreach ($app in $list) { [PSCustomObject]@{ Id = $app.AppId; Name = $app.DisplayName } }
        }
        $keep = "WhatsApp|Mail and Calendar|OneNote|Get Help|Cross.?Device|Phone Link|Family|HP (Support|Power|PC )|^myHP|OMEN|Lenovo Vantage|SupportAssist|Digital Delivery|^MSI |ScreenXpert|OneDrive|Copilot|Xbox|Outlook|McAfee"
        $found = @($names | Where-Object { $_.Name -match $keep })
        $found.Count | Should -BeGreaterThan 25
        @($found | Where-Object { Test-DefaultTick -AppId $_.Id }).Name | Should -BeNullOrEmpty
        foreach ($id in @("Clipchamp.Clipchamp", "Microsoft.BingNews", "king.com.CandyCrushSaga", "MSTeams", "Microsoft.Todos", "AD2F1837.HPWelcome", "DellInc.PartnerPromo")) { Test-DefaultTick -AppId $id | Should -BeTrue }
    }

    It "Lists only what came with Windows or the PC, never what the user installed" {
        $user = @{ Sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value; InstallState = "Installed" }
        $names = @("Claude", "TelegramMessengerLLP.TelegramDesktop", "5319275A.WhatsAppDesktop", "SpotifyAB.SpotifyMusic", "Clipchamp.Clipchamp", "AcerIncorporated.AcerTest", "SAMSUNGELECTRONICSCO.LTD.SamsungWelcome")
        $installed = @(foreach ($name in $names) {
                [PSCustomObject]@{ Name = $name; PackageFullName = "${name}_1.0_x64__test"; PackageFamilyName = "${name}_test"; Version = "1.0"; SignatureKind = "Store"; NonRemovable = $false; IsFramework = $false; Users = @([PSCustomObject]$user) }
            })
        $spotify = [PSCustomObject]@{ DisplayName = "SpotifyAB.SpotifyMusic"; PackageName = "SpotifyAB.SpotifyMusic_1.0_x64__test"; PackageFamilyName = "SpotifyAB.SpotifyMusic_test" }
        $presets = Join-Path $projectRoot "src\Presets"
        $scan = [PSCustomObject]@{ Installed = $installed; Provisioned = @(); QueryErrors = @() }
        $listed = @(Get-AppCatalog -Inventory $scan -PresetsPath $presets | Where-Object { $_.Installed -and $_.AppId -ne "Microsoft.OneDrive" })
        $listed.AppId | Sort-Object | Should -Be @("AcerIncorporated.AcerTest", "Clipchamp.Clipchamp", "SAMSUNGELECTRONICSCO.LTD.SamsungWelcome")
        @($listed | Where-Object { $_.DefaultTick }).AppId | Sort-Object | Should -Be @("Clipchamp.Clipchamp", "SAMSUNGELECTRONICSCO.LTD.SamsungWelcome")
        # The PC maker put it there: Windows also gives it to new accounts
        $scan.Provisioned = @($spotify)
        (Get-AppCatalog -Inventory $scan -PresetsPath $presets | Where-Object { $_.AppId -eq "SpotifyAB.SpotifyMusic" }).DefaultTick | Should -BeTrue
    }

    It "Ticks every app that is there with 'Select all' in the lists" {
        $script:Ui.BtnCustomTuning.IsChecked = $true
        Show-Stage -Stage 2
        $script:Ui.BtnCatSelectAll.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        $present = @($script:State.Apps | Where-Object { Test-AppPresent -App $_ }).AppId | Sort-Object
        @(Get-SelectedApp).AppId | Sort-Object | Should -Be $present
    }

    It "Keeps ticks when the search text or the lists change" {
        $script:Ui.BtnCustomTuning.IsChecked = $true
        Show-Stage -Stage 2
        $script:State.AppChoice["Test.Two"] = $false
        Show-AppList
        $before = @(Get-SelectedApp).AppId
        $script:Ui.TxtAppFilter.Text = "nothing matches this"
        @(Get-SelectedApp).AppId | Should -Be $before
        $script:Ui.TxtAppFilter.Text = ""
        $script:Ui.ChkCatDeep.IsChecked = $true
        Show-AppList
        $script:Ui.ChkCatDeep.IsChecked = $false
        Show-AppList
        @(Get-SelectedApp).AppId | Should -Be $before
    }

    It "Never selects an app that is not on the PC" {
        $script:Ui.BtnCustomTuning.IsChecked = $true
        $script:Ui.ChkOnlyInstalled.IsChecked = $false
        Show-Stage -Stage 2
        Select-ShownApp -Mode "All"
        (Get-SelectedApp).AppId | Should -Not -Contain "Test.Absent"
    }

    It "Names every selected app and setting on the review page" {
        Show-Stage -Stage 3
        $listed = Get-ListText -List $script:Ui.ListReview
        foreach ($app in Get-SelectedApp) { $listed | Should -Contain $app.Name }
        foreach ($setting in Get-SelectedSetting) { $listed | Should -Contain (Get-SettingTitle -Setting $setting) }
    }

    It "Copies Recommended to Custom without changing it" {
        $apps = @(Get-SelectedApp).AppId
        $settings = @(Get-SelectedSetting).Key
        Copy-RecommendedToCustom
        @(Get-SelectedApp).AppId | Should -Be $apps
        @(Get-SelectedSetting).Key | Should -Be $settings
    }

    It "Allows only the own account without administrator rights, and says why" {
        Open-TestWindow -IsAdmin $false
        $script:Ui.RadioScopeAllUsers.IsEnabled | Should -BeFalse
        $script:Ui.RadioScopeDefaultUser.IsEnabled | Should -BeFalse
        $script:Ui.RadioScopeAllUsers.ToolTip | Should -Not -BeNullOrEmpty
        Get-SelectedScope | Should -Be "CurrentUser"
        $script:Ui.BarNotice.Visibility | Should -Be "Visible"
    }

    It "Blocks 'only my account' when the program runs under another account" {
        Open-TestWindow -OtherAccount $true
        $script:Ui.RadioScopeCurrentUser.IsEnabled | Should -BeFalse
        Get-SelectedScope | Should -Be "AllUsers"
    }

    It "Ignores clicks made while it is busy" {
        $script:State.IsBusy = $true
        Show-NextStage
        $script:State.Stage | Should -Be 1
    }
}

Describe "Settings page" {
    BeforeEach { Open-TestWindow }

    It "Shows every setting exactly once" {
        $onPage = foreach ($card in $script:Cards.Keys) {
            foreach ($entry in $script:Cards[$card]) {
                $name = $entry.TrimStart("*")
                if ($script:Choices.Contains($name)) { $script:Choices[$name] } else { $name }
            }
        }
        @(Compare-Object ($onPage | Sort-Object) (@($script:Settings.Key) + "CopilotAppx" | Sort-Object)) | Should -BeNullOrEmpty
        @($script:Ui.GridSettings.Children | ForEach-Object { $_.Children.Count } | Measure-Object -Sum).Sum | Should -Be $script:Cards.Count
    }

    It "Lets only one option of a drop-down be chosen" {
        $script:Ui.BtnCustomTuning.IsChecked = $true
        $list = $script:State.Pickers["SearchStyle"].Box
        $list.SelectedIndex = 1
        $list.SelectedIndex = 4
        @(Get-SelectedSetting | Where-Object { $_.Choice -eq "SearchStyle" }).Key | Should -Be "SearchBox"
        $script:Ui.ChkSearchHidden.IsChecked = $true
        Sync-Selection
        @(Get-SelectedSetting | Where-Object { $_.Choice -eq "SearchStyle" }).Key | Should -Be "SearchHidden"
        $list.SelectedIndex = 0
        @(Get-SelectedSetting | Where-Object { $_.Choice -eq "SearchStyle" }).Count | Should -Be 0
    }

    It "Finds settings by text and keeps the ticks" {
        $before = @($script:Settings | Where-Object { $_.Box.IsChecked }).Key
        $script:Ui.TxtSettingFilter.Text = "Shift"
        @($script:State.Cards | Where-Object { $_.Frame.Visibility -eq "Visible" }).Name | Should -Be "Input"
        $script:Ui.GridSettings.Children[0].Children[0].Visibility | Should -Be "Visible" -Because "matches start at the top left"
        $script:Ui.TxtSettingFilter.Text = "nothing matches this"
        $script:Ui.TxtNoSettings.Visibility | Should -Be "Visible"
        $script:Ui.TxtSettingFilter.Text = ""
        @($script:State.Cards | Where-Object { $_.Frame.Visibility -ne "Visible" }).Count | Should -Be 0
        @($script:Settings | Where-Object { $_.Box.IsChecked }).Key | Should -Be $before
    }

    It "Marks and hides what Windows already has" {
        Mock Test-SettingApplied { return $true } -ParameterFilter { $Row[0].Name -eq "ShowExt" }
        Mock Test-SettingApplied { return $false }
        foreach ($setting in $script:Settings) { $setting.Run = { param($Preview, $Id) [PSCustomObject]@{ Name = $(if ($Id -eq "ShowFileExtensions") { "ShowExt" } else { $Id }); Status = "Preview" } } }
        $script:State.Stage = 2
        Sync-AppliedMark
        @($script:Settings | Where-Object { $_.Applied }).Count | Should -Be 0 -Because "the page opens before anything is read"
        $script:Ui.Window.Dispatcher.Invoke([Action] { }, [System.Windows.Threading.DispatcherPriority]::SystemIdle)
        @($script:Settings | Where-Object { $_.Applied }).Key | Should -Be "ShowExt"
        $script:Ui.ChkShowExt.Content.Mark | Should -Not -BeNullOrEmpty
        $script:Ui.ChkHideApplied.IsChecked = $true
        Show-SettingList
        $script:Ui.ChkShowExt.Visibility | Should -Be "Collapsed"
        $script:Ui.ChkShowHidden.Visibility | Should -Be "Visible"
    }

    It "Stops reading when the page is left" {
        foreach ($setting in $script:Settings) { $setting.Run = { throw "must not be read" } }
        Mock Write-DebloatLog { }
        $script:State.Stage = 2
        Sync-AppliedMark
        $script:State.Stage = 3
        $script:Ui.Window.Dispatcher.Invoke([Action] { }, [System.Windows.Threading.DispatcherPriority]::SystemIdle)
        Should -Invoke Write-DebloatLog -Times 0 -Exactly
    }

    It "Does not run what this Windows version does not have" {
        $script:State.Build = 19045
        $setting = $script:Settings | Where-Object { $_.Key -eq "AppsGrid" }
        Get-SettingLimit -Setting $setting | Should -Be "SkipNeedsBuild"
        Sync-SettingBox -Setting $setting
        $setting.Box.IsEnabled | Should -BeFalse
    }

    It "Restores the usual ticks" {
        foreach ($setting in $script:Settings) { $setting.Box.IsChecked = $false }
        $script:Ui.BtnTicksUsual.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))
        @($script:Settings | Where-Object { [bool]$_.Box.IsChecked -ne $_.Custom }).Key | Should -BeNullOrEmpty
    }
}

Describe "Real commands of the settings" {
    It "Knows every value of the catalog for undo" {
        $null = Show-DebloaterWindow -ProjectRoot $projectRoot -OnWindowReady { }
        foreach ($setting in Get-CatalogSetting) {
            foreach ($value in $setting.Values) { Get-ChangeCategory -Path $value.Path -Name $value.Name | Should -Be $setting.Group -Because "$($setting.Id) $($value.Name)" }
            foreach ($key in $setting.RemoveKeys) { Test-KnownTweakValue -Path $key -Name "(Key)" | Should -BeTrue }
            ($setting.Values.Count + $setting.RemoveKeys.Count) | Should -BeGreaterThan 0
        }
    }

    It "Compares a preview with the registry" {
        $path = "HKCU:\Software\NHDebloaterTest_Applied"
        try {
            $null = New-Item -Path $path -Force
            $null = New-ItemProperty -Path $path -Name "A" -Value 1 -PropertyType DWord
            $row = { param($Name, $Value, $Status = "Preview") [PSCustomObject]@{ Path = $path; Name = $Name; Value = $Value; Status = $Status } }
            Test-SettingApplied -Row @((& $row "A" 1)) | Should -BeTrue
            Test-SettingApplied -Row @((& $row "A" 0)) | Should -BeFalse
            Test-SettingApplied -Row @((& $row "A" 1), (& $row "B" 1)) | Should -BeFalse
            Test-SettingApplied -Row @((& $row "B" "Removed")) | Should -BeTrue
            Test-SettingApplied -Row @((& $row "A" 1 "Skipped (scope)")) | Should -BeFalse
            Test-SettingApplied -Row @([PSCustomObject]@{ Path = "Service:\X"; Name = "StartupType"; Status = "Preview" }) | Should -BeFalse
        }
        finally { Remove-Item -Path $path -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It "Changes nothing in a preview" {
        $null = Show-DebloaterWindow -ProjectRoot $projectRoot -OnWindowReady { }
        Mock Write-Error { }
        $wrong = foreach ($scope in @("CurrentUser", "AllUsers", "DefaultUser")) {
            $env:NH_DEBLOAT_TARGET_SCOPE = $scope
            foreach ($setting in $script:Settings) {
                foreach ($row in @(& $setting.Run $true $setting.Id)) {
                    if ($row.Status -ne "Preview" -and $row.Status -notlike "Skipped*") { "$scope $($setting.Key): $($row.Status)" }
                }
            }
        }
        $env:NH_DEBLOAT_TARGET_SCOPE = $null
        @($wrong) | Should -BeNullOrEmpty
    }

    It "Builds the app catalog from the installed apps of this PC" {
        $inventory = New-AppInventory
        $catalog = @(Get-AppCatalog -Inventory $inventory -PresetsPath (Join-Path $projectRoot "src\Presets"))
        @($catalog.AppId | Select-Object -Unique).Count | Should -Be $catalog.Count
        @($catalog | Where-Object { Test-IsProtectedApp -AppId $_.AppId -PresetsPath (Join-Path $projectRoot "src\Presets") }).Count | Should -Be 0
    }
}

Describe "Run" {
    BeforeEach {
        Open-TestWindow
        Mock Show-Question { return $true }
        Mock Restart-ShellExplorer { }
        Mock New-TransactionSession { $global:NHTestCalls.Add("session"); [PSCustomObject]@{ SessionId = "T1"; SessionDir = $TestDrive } }
        Mock Save-SessionRecoveryData { $global:NHTestCalls.Add("recovery"); [PSCustomObject]@{ Halted = $false; RestorePointStatus = "Success"; RestorePointMessage = "ok"; MissingProtections = @() } }
        Mock Mount-DefaultUserHive { $global:NHTestCalls.Add("mount"); $true }
        Mock Dismount-DefaultUserHive { $global:NHTestCalls.Add("dismount"); $true }
        Mock Start-ChangeRecording { $global:NHTestCalls.Add("record") }
        Mock Stop-ChangeRecording { $global:NHTestCalls.Add("stop") }
        Mock Add-TransactionRecord { }
        Mock Test-OneDriveFolderRedirect { [PSCustomObject]@{ IsRedirected = $false; Folders = @() } }
        Mock Remove-DebloatApp { $global:NHTestCalls.Add("app:${TargetScope}"); [PSCustomObject]@{ AppId = "$AppIdList"; Status = $(if ($script:State.WasPreview) { "Preview" } else { "Success" }); Message = ""; PackageFamilyNames = @("Test_1"); StoreId = "9TEST" } }
    }

    It "Protects first, then changes, then cleans up" {
        Invoke-Run
        $order = @($global:NHTestCalls | ForEach-Object { ($_ -split ":")[0] })
        $order[0..3] | Should -Be @("session", "recovery", "mount", "record")
        $order[-2..-1] | Should -Be @("stop", "dismount")
        @($order | Where-Object { $_ -eq "setting" }).Count | Should -Be 29
        @($order | Where-Object { $_ -eq "app" }).Count | Should -Be 2
        $global:NHTestCalls | Should -Contain "app:AllUsers"
        $env:NH_DEBLOAT_TARGET_SCOPE | Should -BeNullOrEmpty
        $script:State.Stage | Should -Be 5
        $script:Ui.TxtResultTitle.Text | Should -Be (Get-UiText "ResultDone")
        $script:Ui.TxtStatFailed.Text | Should -Be "0"
    }

    It "Goes on after a failed app and never shows the green title" {
        Mock Remove-DebloatApp { throw "the app is in use" } -ParameterFilter { $AppIdList -contains "Test.One" }
        Invoke-Run
        $script:Ui.TxtResultTitle.Text | Should -Be (Get-UiText "ResultFailed")
        $script:Ui.TxtStatFailed.Text | Should -Be "1"
        $script:Ui.ListResults.Items[0].Content.Detail | Should -Be "the app is in use"
        @($script:State.Results | Where-Object { $_.Kind -eq "App" -and $_.Status -eq "Done" }).Count | Should -Be 1
    }

    It "Changes nothing in a dry run" {
        $script:Ui.ChkDryRunStage3.IsChecked = $true
        Invoke-Run
        Should -Invoke New-TransactionSession -Times 0 -Exactly
        Should -Invoke Mount-DefaultUserHive -Times 0 -Exactly
        Should -Invoke Restart-ShellExplorer -Times 0 -Exactly
        @($global:NHTestCalls | Where-Object { $_ -like "setting:*" -and $_ -notlike "*:True" }).Count | Should -Be 0
        Should -Invoke Remove-DebloatApp -Times 2 -Exactly -ParameterFilter { $WhatIf }
        Should -Invoke Remove-DebloatApp -Times 2 -Exactly
        $script:Ui.TxtResultTitle.Text | Should -Be (Get-UiText "ResultDry")
    }

    It "Changes nothing when the user says no" {
        Mock Show-Question { return $false }
        Invoke-Run
        $global:NHTestCalls.Count | Should -Be 0
        $script:State.Stage | Should -Be 1
    }

    It "Changes nothing when the restore point failed and the user stops" {
        Mock Save-SessionRecoveryData { [PSCustomObject]@{ Halted = $true; MissingProtections = @("Restore point"); RestorePointMessage = "" } }
        Mock Show-Question { return ($Title -eq (Get-UiText "AskRunTitle")) }
        Invoke-Run
        @($global:NHTestCalls | Where-Object { $_ -match "setting|app|mount" }).Count | Should -Be 0
        $script:State.Stage | Should -Be 3
        $script:State.IsRunning | Should -BeFalse
    }

    It "Stops 'only new accounts' when their profile cannot be opened" {
        $script:Ui.RadioScopeDefaultUser.IsChecked = $true
        foreach ($app in $script:State.Apps) { $app.Provisioned = $true }
        Mock Mount-DefaultUserHive { $false }
        Invoke-Run
        @($global:NHTestCalls | Where-Object { $_ -match "setting|app" }).Count | Should -Be 0
        $script:Ui.TxtResultTitle.Text | Should -Be (Get-UiText "ResultFailed")
    }

    It "Goes on for everyone and reports that new accounts are not covered" {
        Mock Mount-DefaultUserHive { $false }
        Invoke-Run
        @($global:NHTestCalls | Where-Object { $_ -like "app*" }).Count | Should -Be 2
        @($script:State.Results | Where-Object { $_.Status -eq "Failed" }).Message | Should -Be (Get-UiText "HiveGoOn")
        Should -Invoke Dismount-DefaultUserHive -Times 0 -Exactly
    }

    It "Does not write personal settings into the administrator's account" {
        Open-TestWindow -OtherAccount $true
        Invoke-Run
        @($global:NHTestCalls | Where-Object { $_ -like "setting:*" -and $_ -notlike "setting:DefaultUser:*" }).Count | Should -Be 0
        $global:NHTestCalls | Should -Contain "app:AllUsers"
    }

    It "Stops after the current item and says how far it came" {
        $script:Settings[0].Run = { Invoke-StopRequest; [PSCustomObject]@{ Name = "Test"; Status = "Success" } }
        Invoke-Run
        @($global:NHTestCalls | Where-Object { $_ -match "^(setting|app)" }).Count | Should -Be 0
        $script:Ui.TxtResultTitle.Text | Should -Be (Get-UiText "ResultStopped")
        $global:NHTestCalls[-1] | Should -Be "dismount"
    }

    It "Reports a setting that Windows refused, with the reason" {
        $outcome = Get-RowOutcome -Row @([PSCustomObject]@{ Name = "A"; Status = "Success" }, [PSCustomObject]@{ Name = "B"; Status = "Error: Access denied" })
        $outcome.Status | Should -Be "Partly"
        $outcome.Message | Should -Match "B: Access denied"
        (Get-RowOutcome -Row @()).Status | Should -Be "Skipped"
    }
}

Describe "Undo and reinstall" {
    BeforeEach {
        Open-TestWindow
        Mock Show-Question { return $true }
        Mock Get-DebloatBackup { @() }
        Mock Get-ReinstallableApp { [PSCustomObject]@{ DisplayName = "App One"; PackageFamilyName = "Test.One_8wekyb3d8bbwe"; StoreId = "9NBLGGH4NNS1" } }
        Mock Get-DebloatSession { [PSCustomObject]@{ SessionId = "T1"; Time = (Get-Date); ChangeCount = 4; RemovedAppCount = 1; Categories = @("Privacy"); RevertedCategories = @(); Reverted = $false } }
        Mock Undo-DebloatSession { [PSCustomObject]@{ Name = "A"; Path = "P"; Status = $(if ($WhatIf) { "Preview" } else { "Restored" }) } }
        Mock Restore-RemovedApp { [PSCustomObject]@{ Status = "Failed"; Message = "no connection" } }
        Show-RestorePage
    }

    It "Previews without changing" {
        Invoke-SessionUndo -Preview
        Should -Invoke Undo-DebloatSession -Times 1 -Exactly -ParameterFilter { $WhatIf -and $SessionId -eq "T1" }
        $script:Ui.TxtRestoreStatus.Text | Should -Match "Nothing was changed"
    }

    It "Undoes only the chosen groups" {
        foreach ($name in @("Shell", "Gaming", "Extras", "AI", "Apps")) { $script:Ui["ChkRestoreScope$name"].IsChecked = $false }
        Invoke-SessionUndo
        Should -Invoke Undo-DebloatSession -Times 1 -Exactly -ParameterFilter { -not $WhatIf -and "$Category" -eq "Privacy" }
    }

    It "Counts failures as failures" {
        Mock Undo-DebloatSession { [PSCustomObject]@{ Name = "A"; Path = "P"; Status = "Error: Access denied" } }
        Invoke-SessionUndo
        $script:Ui.TxtRestoreStatus.Text | Should -Match "^0 restored, 0 left as is, 1 failed"
        $script:State.IsRunning | Should -BeFalse
    }

    It "Shows why an app could not be installed again" {
        $script:Ui.ListRemovedApps.Items[0].IsChecked = $true
        Invoke-AppReturn
        Should -Invoke Restore-RemovedApp -Times 1 -Exactly -ParameterFilter { $StoreId -eq "9NBLGGH4NNS1" }
        $script:Ui.ListRestoreResults.Items[0].Content.Detail | Should -Match "no connection"
    }
}

Describe "Profiles, keyboard and closing" {
    BeforeEach { Open-TestWindow }

    It "Loads the same selection that was saved" {
        Mock Show-Message { }
        $script:Ui.BtnCustomTuning.IsChecked = $true
        $script:State.AppChoice["Test.Two"] = $false
        $script:Ui.ChkStorageSense.IsChecked = $true
        $script:Ui.ChkTelemetry.IsChecked = $false
        $file = Join-Path $TestDrive "profile.json"
        Export-Selection -Path $file
        $script:State.AppChoice["Test.Two"] = $true
        $script:Ui.ChkStorageSense.IsChecked = $false
        $script:Ui.ChkTelemetry.IsChecked = $true
        Import-Selection -Path $file
        (Get-SelectedApp).AppId | Should -Be @("Test.One", "Test.Careful")
        $script:Ui.ChkStorageSense.IsChecked | Should -BeTrue
        $script:Ui.ChkTelemetry.IsChecked | Should -BeFalse
        Get-SelectedScope | Should -Be "AllUsers"
    }

    It "Closes dialogs with Esc" {
        Show-Modal -Name "ModalPreferences"
        Invoke-EscapeKey | Should -BeTrue
        $script:Ui.ModalPreferences.Visibility | Should -Be "Collapsed"
        Invoke-EscapeKey | Should -BeFalse
    }

    It "Does not close during a run" {
        $script:State.IsRunning = $true
        $request = [System.ComponentModel.CancelEventArgs]::new()
        Mock Show-Question { return $true }
        Invoke-CloseRequest -Request $request
        $request.Cancel | Should -BeTrue
        Invoke-UiRefresh
        $script:State.StopRequested | Should -BeTrue
        $script:State.CloseRequested | Should -BeTrue
    }

    It "Changes language and colours without losing the selection" {
        $before = @(Get-SelectedApp).AppId
        foreach ($language in @("hi-IN", "kn-IN", "es-ES", "de-DE", "en-US")) { { Sync-Language -Language $language } | Should -Not -Throw }
        foreach ($theme in @("light", "dark", "auto")) { { Sync-Theme -Theme $theme } | Should -Not -Throw }
        @(Get-SelectedApp).AppId | Should -Be $before
    }
}
