<#
    .SYNOPSIS
        Pester 5 tests for the app removal engine (AppManager.psm1).
    .DESCRIPTION
        Windows is simulated: every command that reads or changes packages, programs, services or the
        registry is replaced by a mock that works on a fake PC. Nothing on the real PC is changed.
#>

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $presetsPath = Join-Path $repoRoot "src\Presets"
    Import-Module (Join-Path $repoRoot "src\Core\AppManager.psm1") -Force

    # Stand-ins for the shared registry recorder, always mocked below
    function global:Set-RecordedRegistryValue { param($Path, $Name, $Value, $PropertyType, $Category) }
    function global:Remove-RecordedRegistryValue { param($Path, $Name, $Category) }

    $me = "S-1-5-21-1-1-1-1001"
    $other = "S-1-5-21-1-1-1-1002"

    # The fake PC. Fail lists package names (or name|sid) whose removal is refused, Fake those that only claim success.
    function Reset-FakePc {
        $global:FakePc = @{ Installed = @(); Provisioned = @(); Fail = @{}; Fake = @(); Pending = @(); DenyAllUsers = $false; DenyProvisioned = $false; Calls = @(); Keys = @() }
    }

    function Add-FakeApp {
        param([string]$Name, [string]$Suffix = "8wekyb3d8bbwe", [string[]]$Sid = @($me), [switch]$NoBundle, [switch]$Provisioned, [hashtable]$Extra = @{})
        $kinds = if ($NoBundle) { @("Main") } else { @("Main", "Bundle") }
        foreach ($kind in $kinds) {
            $row = @{
                Name              = $Name
                PackageFullName   = if ($kind -eq "Bundle") { "${Name}_1.0.0.0_neutral_~_$Suffix" } else { "${Name}_1.0.0.0_x64__$Suffix" }
                PackageFamilyName = "${Name}_$Suffix"
                IsBundle          = ($kind -eq "Bundle")
                IsFramework       = $false
                NonRemovable      = $false
                SignatureKind     = "Store"
                Dependencies      = @()
                Sids              = @($Sid)
            }
            foreach ($key in $Extra.Keys) { $row[$key] = $Extra[$key] }
            $global:FakePc.Installed += [PSCustomObject]$row
        }
        if ($Provisioned) { Add-FakeProvisioned -Name $Name -Suffix $Suffix }
    }

    function Add-FakeProvisioned {
        param([string]$Name, [string]$Suffix = "8wekyb3d8bbwe")
        $global:FakePc.Provisioned += [PSCustomObject]@{ DisplayName = $Name; PackageName = "${Name}_1.0.0.0_neutral_~_$Suffix" }
    }

    function Remove-One {
        param([string[]]$Id, [string]$Scope, $Inventory)
        Remove-DebloatApp -AppIdList $Id -TargetScope $Scope -PresetsPath $presetsPath -Inventory $Inventory -Confirm:$false -WarningAction SilentlyContinue
    }

    function Get-InstalledSid {
        param([string]$Name)
        @($global:FakePc.Installed | Where-Object { $_.Name -eq $Name } | ForEach-Object { $_.Sids } | Select-Object -Unique | Sort-Object)
    }
}

AfterAll {
    Remove-Item function:global:Set-RecordedRegistryValue, function:global:Remove-RecordedRegistryValue -ErrorAction SilentlyContinue
    Remove-Variable -Name FakePc -Scope Global -ErrorAction SilentlyContinue
    Remove-Module AppManager -ErrorAction SilentlyContinue
}

Describe "App removal engine" {
    BeforeEach {
        Reset-FakePc

        Mock -ModuleName AppManager Get-CurrentUserSid { "S-1-5-21-1-1-1-1001" }
        Mock -ModuleName AppManager Test-ElevatedAsOtherUser { $false }
        Mock -ModuleName AppManager Start-Sleep { }
        Mock -ModuleName AppManager Get-Process { }
        Mock -ModuleName AppManager Stop-Process { throw "must not stop a real process" }
        Mock -ModuleName AppManager Start-Process { throw "must not start a real process" }
        Mock -ModuleName AppManager New-Item { throw "must not create a real key" }
        Mock -ModuleName AppManager Remove-Item { throw "must not delete a real key" }
        Mock -ModuleName AppManager Add-AppxPackage { throw "must not register a real package" }
        Mock -ModuleName AppManager Get-WingetPackageState { "NotInstalled" }
        Mock -ModuleName AppManager Invoke-WingetUninstallRetry { $global:FakePc.Calls += "winget $PackageId"; $false }
        Mock -ModuleName AppManager Set-RecordedRegistryValue { $global:FakePc.Calls += "set $Path $Name"; [PSCustomObject]@{ Status = "Success" } }
        Mock -ModuleName AppManager Remove-RecordedRegistryValue { $global:FakePc.Calls += "del $Path $Name"; [PSCustomObject]@{ Status = "Success" } }
        Mock -ModuleName AppManager Register-DeprovisionedAppxKey { $global:FakePc.Keys += $PackageFamilyName; $true }

        Mock -ModuleName AppManager Get-AppxPackage {
            if ($AllUsers -and $global:FakePc.DenyAllUsers) { throw "Access is denied." }
            foreach ($row in $global:FakePc.Installed) {
                if ($Name -and $row.Name -notlike $Name) { continue }
                if (-not $AllUsers -and $row.Sids -notcontains "S-1-5-21-1-1-1-1001") { continue }
                $copy = $row.PSObject.Copy()
                $users = @(if ($AllUsers) {
                    foreach ($sid in $row.Sids) {
                        [PSCustomObject]@{ UserSecurityId = [PSCustomObject]@{ Sid = $sid; Username = "User$($sid.Substring($sid.Length - 4))" }; InstallState = $(if ($global:FakePc.Pending -contains $sid) { "Installed(pending removal)" } else { "Installed" }) }
                    }
                    [PSCustomObject]@{ UserSecurityId = [PSCustomObject]@{ Sid = "S-1-5-18"; Username = "" }; InstallState = "Staged" }
                })
                $copy | Add-Member -NotePropertyName PackageUserInformation -NotePropertyValue $users
                $copy
            }
        }
        Mock -ModuleName AppManager Get-AppxProvisionedPackage {
            if ($global:FakePc.DenyProvisioned) { throw "The requested operation requires elevation." }
            $global:FakePc.Provisioned
        }
        Mock -ModuleName AppManager Remove-AppxProvisionedPackage {
            $global:FakePc.Calls += "prov $PackageName"
            $appName = ($PackageName -split "_")[0]
            if ($global:FakePc.Fail.ContainsKey("prov:$appName")) { throw $global:FakePc.Fail["prov:$appName"] }
            $global:FakePc.Provisioned = @($global:FakePc.Provisioned | Where-Object { $_.PackageName -ne $PackageName })
            [PSCustomObject]@{ RestartNeeded = $false }
        }
        Mock -ModuleName AppManager Remove-AppxPackage {
            $target = [string]$Package
            $global:FakePc.Calls += "remove $target$(if ($AllUsers) { ' all' })$(if ($User) { " user $User" })"
            $row = $global:FakePc.Installed | Where-Object { $_.PackageFullName -eq $target } | Select-Object -First 1
            if (-not $row) { throw "0x80073CF1: package was not found." }
            foreach ($key in @("$($row.Name)|$User", $target, $row.Name)) {
                if ($global:FakePc.Fail.ContainsKey($key) -and -not ($User -and $key -eq $row.Name -and $global:FakePc.Fail.ContainsKey("allow-user"))) { throw $global:FakePc.Fail[$key] }
            }
            if ($global:FakePc.Fake -contains $row.Name) { return }
            $gone = if ($AllUsers) { @($row.Sids) } elseif ($User) { @([string]$User) } else { @("S-1-5-21-1-1-1-1001") }
            foreach ($item in @($global:FakePc.Installed | Where-Object { $_.PackageFamilyName -eq $row.PackageFamilyName -and ($row.IsBundle -or $_.PackageFullName -eq $target -or $_.IsBundle) })) {
                $item.Sids = @($item.Sids | Where-Object { $gone -notcontains $_ })
            }
            $global:FakePc.Installed = @($global:FakePc.Installed | Where-Object { $_.Sids.Count -gt 0 })
        }
    }

    Context "All users" {
        It "Removes a bundled app for both accounts and for new accounts, bundle first" {
            Add-FakeApp -Name "Microsoft.BingNews" -Sid $me, $other -Provisioned
            $res = Remove-One -Id "Microsoft.BingNews" -Scope AllUsers
            $res.Status | Should -Be "Success"
            $res.Verified | Should -BeTrue
            $res.RemainingPackages.Count | Should -Be 0
            $res.PackageFamilyNames | Should -Be @("Microsoft.BingNews_8wekyb3d8bbwe")
            $res.StoreId | Should -Be "9WZDNCRFHVFW"
            $FakePc.Installed.Count | Should -Be 0
            $FakePc.Provisioned.Count | Should -Be 0
            $FakePc.Keys | Should -Be @("Microsoft.BingNews_8wekyb3d8bbwe")
            $FakePc.Calls[0] | Should -BeLike "prov *"
            $FakePc.Calls[1] | Should -Be "remove Microsoft.BingNews_1.0.0.0_neutral_~_8wekyb3d8bbwe all"
        }

        It "Removes an app that exists only for new accounts and blocks its return" {
            Add-FakeProvisioned -Name "Microsoft.Todos"
            $res = Remove-One -Id "Microsoft.Todos" -Scope AllUsers
            $res.Status | Should -Be "Success"
            $FakePc.Provisioned.Count | Should -Be 0
            $FakePc.Keys | Should -Contain "Microsoft.Todos_8wekyb3d8bbwe"
        }

        It "Never calls an app removed that is still present after a removal without an error" {
            Add-FakeApp -Name "Microsoft.GetHelp" -Sid $me, $other
            $FakePc.Fake = @("Microsoft.GetHelp")
            $res = Remove-One -Id "Microsoft.GetHelp" -Scope AllUsers
            $res.Status | Should -Be "Failed"
            $res.Verified | Should -BeFalse
            $res.RemainingPackages.Count | Should -Be 2
            $res.Message | Should -Match "User1002"
        }

        It "Falls back to single accounts and names the account that keeps the app" {
            Add-FakeApp -Name "Microsoft.GetHelp" -Sid $me, $other -NoBundle
            $FakePc.Fail = @{ "Microsoft.GetHelp" = "0x80073D02 in use"; "allow-user" = 1; "Microsoft.GetHelp|$other" = "0x80073D02 in use" }
            $res = Remove-One -Id "Microsoft.GetHelp" -Scope AllUsers
            $res.Status | Should -Be "Failed"
            $res.Message | Should -Match "Still installed for: User1002"
            Get-InstalledSid "Microsoft.GetHelp" | Should -Be @($other)
        }

        It "Reports the access error instead of 'not installed'" {
            Add-FakeApp -Name "Microsoft.BingNews"
            $FakePc.Fail = @{ "Microsoft.BingNews" = "Access is denied." }
            $res = Remove-One -Id "Microsoft.BingNews" -Scope AllUsers
            $res.Status | Should -Be "Failed"
            $res.Message | Should -Match "Access is denied"
        }

        It "Treats a refused scan as an error, never as 'not installed'" {
            $FakePc.DenyAllUsers = $true
            $FakePc.DenyProvisioned = $true
            $res = Remove-One -Id "Microsoft.BingNews" -Scope AllUsers
            $res.Status | Should -Be "Failed"
            $res.Message | Should -Match "Access is denied"
        }

        It "Does not claim success when the check afterwards is refused" {
            Add-FakeApp -Name "Microsoft.BingNews"
            $scan = New-AppInventory -AllUsers
            $FakePc.DenyAllUsers = $true
            $res = Remove-One -Id "Microsoft.BingNews" -Scope AllUsers -Inventory $scan
            $res.Status | Should -Not -Be "Success"
            $res.Status | Should -Not -BeLike "Skipped*"
            $res.Verified | Should -BeFalse
        }

        It "Goes on after one of two packages fails and reports Partial" {
            Add-FakeApp -Name "Microsoft.Copilot" -NoBundle
            Add-FakeApp -Name "Microsoft.Windows.Ai.Copilot.Provider" -NoBundle
            $FakePc.Fail = @{ "Microsoft.Copilot" = "0x80073CF6 failed" }
            $res = Remove-One -Id "Microsoft.Copilot" -Scope AllUsers
            $res.Status | Should -Be "Partial"
            $res.Verified | Should -BeFalse
            $res.RemovedPackages | Should -Contain "Microsoft.Windows.Ai.Copilot.Provider_1.0.0.0_x64__8wekyb3d8bbwe"
            $res.RemainingPackages | Should -Contain "Microsoft.Copilot_1.0.0.0_x64__8wekyb3d8bbwe"
        }

        It "Reports Partial when only the copy for new accounts could not be removed" {
            Add-FakeApp -Name "Microsoft.BingNews" -Provisioned
            $FakePc.Fail = @{ "prov:Microsoft.BingNews" = "0x80070005" }
            $res = Remove-One -Id "Microsoft.BingNews" -Scope AllUsers
            $res.Status | Should -Be "Partial"
            $res.Message | Should -Match "New accounts still get this app"
        }

        It "Reports Partial when the block against a return cannot be written" {
            Add-FakeApp -Name "Microsoft.BingNews" -Provisioned
            Mock -ModuleName AppManager Register-DeprovisionedAppxKey { $false }
            (Remove-One -Id "Microsoft.BingNews" -Scope AllUsers).Status | Should -Be "Partial"
        }

        It "Reports a part of Windows as OS protected" {
            Add-FakeApp -Name "Contoso.Part" -NoBundle
            $FakePc.Fail = @{ "Contoso.Part" = "0x80073CFA, error 0x80070032: This app is part of Windows" }
            (Remove-One -Id "Contoso.Part" -Scope AllUsers).Status | Should -Be "SkippedOSProtected"
        }

        It "Does not count a package that is only staged on disk as installed" {
            Add-FakeApp -Name "Microsoft.BingNews" -Sid @()
            (Remove-One -Id "Microsoft.BingNews" -Scope AllUsers).Status | Should -Be "Skipped - Not Installed"
        }

        It "Accepts a removal that Windows finishes when the other account signs in, and says so" {
            Add-FakeApp -Name "Microsoft.BingNews" -Sid $me, $other
            Mock -ModuleName AppManager Remove-AppxPackage {
                $global:FakePc.Installed | ForEach-Object { $_.Sids = @("S-1-5-21-1-1-1-1002") }
                $global:FakePc.Pending = @("S-1-5-21-1-1-1-1002")
            }
            $res = Remove-One -Id "Microsoft.BingNews" -Scope AllUsers
            $res.Status | Should -Be "Success"
            $res.RebootRequired | Should -BeTrue
            $res.Message | Should -Match "User1002 at the next sign-in"
        }

        It "Uses one scan for many absent apps" {
            $scan = New-AppInventory -AllUsers
            $res = @(Remove-One -Id "Microsoft.BingNews", "Microsoft.Todos", "SlingTV" -Scope AllUsers -Inventory $scan)
            $res.Count | Should -Be 3
            @($res | Where-Object { $_.Status -eq "Skipped - Not Installed" }).Count | Should -Be 3
            Should -Invoke -ModuleName AppManager Get-AppxPackage -Times 1 -Exactly
            Should -Invoke -ModuleName AppManager Get-AppxProvisionedPackage -Times 1 -Exactly
        }
    }

    Context "Current user" {
        It "Leaves the other account and new accounts alone and says so" {
            Add-FakeApp -Name "Microsoft.BingNews" -Sid $me, $other -Provisioned
            $res = Remove-One -Id "Microsoft.BingNews" -Scope CurrentUser
            $res.Status | Should -Be "Success"
            $res.Message | Should -Match "new accounts still get"
            Get-InstalledSid "Microsoft.BingNews" | Should -Be @($other)
            $FakePc.Provisioned.Count | Should -Be 1
            $FakePc.Keys.Count | Should -Be 0
        }

        It "Uses winget only when something is left" {
            Add-FakeApp -Name "Microsoft.BingNews"
            $null = Remove-One -Id "Microsoft.BingNews" -Scope CurrentUser
            @($FakePc.Calls | Where-Object { $_ -like "winget*" }).Count | Should -Be 0

            Add-FakeApp -Name "Microsoft.Todos"
            $FakePc.Fail = @{ "Microsoft.Todos" = "0x80073CF6" }
            $null = Remove-One -Id "Microsoft.Todos" -Scope CurrentUser
            $FakePc.Calls | Should -Contain "winget 9NBLGGH5R558"
        }

        It "Refuses to act on the wrong account" {
            Add-FakeApp -Name "Microsoft.BingNews"
            Mock -ModuleName AppManager Test-ElevatedAsOtherUser { $true }
            (Remove-One -Id "Microsoft.BingNews" -Scope CurrentUser).Status | Should -Be "Failed"
            $FakePc.Installed.Count | Should -Be 2
        }
    }

    Context "New accounts only" {
        It "Leaves the signed-in account untouched" {
            Add-FakeApp -Name "Microsoft.BingNews" -Sid $me, $other -Provisioned
            $res = Remove-One -Id "Microsoft.BingNews" -Scope DefaultUser
            $res.Status | Should -Be "Success"
            $res.Message | Should -Match "Existing accounts keep it"
            Get-InstalledSid "Microsoft.BingNews" | Should -Be @($me, $other)
            $FakePc.Provisioned.Count | Should -Be 0
            Should -Invoke -ModuleName AppManager Remove-AppxPackage -Times 0 -Exactly
        }

        It "Does not touch this account's Copilot, not even with winget" {
            Add-FakeApp -Name "Microsoft.Copilot" -Provisioned
            Mock -ModuleName AppManager Get-WingetPackageState { "Installed" }
            (Remove-One -Id "Microsoft.Copilot" -Scope DefaultUser).Status | Should -Be "Success"
            Get-InstalledSid "Microsoft.Copilot" | Should -Be @($me)
            @($FakePc.Calls | Where-Object { $_ -like "winget*" -or $_ -like "*HKLM:*" }).Count | Should -Be 0
        }

        It "Does not uninstall this account's OneDrive" {
            Mock -ModuleName AppManager Get-OneDriveInstallInfo { [PSCustomObject]@{ Win32Installed = $true; PerUserInstalled = $true; MachineInstalled = $true; SetupPath = "C:\x\OneDriveSetup.exe"; MachineSetupPath = "C:\y\OneDriveSetup.exe" } }
            Mock -ModuleName AppManager Invoke-HiddenProcess { throw "must not run" }
            Mock -ModuleName AppManager Remove-DefaultProfileOneDrive { [PSCustomObject]@{ Status = "Success"; Message = "" } }
            (Remove-One -Id "Microsoft.OneDrive" -Scope DefaultUser).Status | Should -Be "Success"
            Should -Invoke -ModuleName AppManager Invoke-HiddenProcess -Times 0 -Exactly
        }
    }

    Context "Matching and protection" {
        It "Removes only the exact name, not every name that contains it" {
            Add-FakeApp -Name "Claude" -NoBundle
            Add-FakeApp -Name "Contoso.ClaudeHelper" -NoBundle
            (Remove-One -Id "Claude" -Scope AllUsers).Status | Should -Be "Success"
            $FakePc.Installed.Name | Should -Be @("Contoso.ClaudeHelper")
        }

        It "Finds preset entries by their old short names, and by a pattern" {
            Add-FakeApp -Name "Flipboard.Flipboard" -NoBundle
            Add-FakeApp -Name "PandoraMediaInc.29680B314EFC2" -NoBundle
            @(Remove-One -Id "Flipboard", "PandoraMediaInc" -Scope AllUsers | Where-Object { $_.Status -eq "Success" }).Count | Should -Be 2
            $rule = [PSCustomObject]@{ Aliases = @("SlingTV"); Patterns = @("*.SlingTV") }
            InModuleScope AppManager -Parameters @{ Rule = $rule } { param($Rule) Test-AppNameMatch -Definition $Rule -Name "Any1234.SlingTV" } | Should -BeTrue
        }

        It "Treats Telegram as an ordinary app and AMD software as protected" {
            Add-FakeApp -Name "TelegramMessengerLLP.TelegramDesktop" -NoBundle
            Add-FakeApp -Name "AdvancedMicroDevicesInc-2.AMDRadeonSoftware" -NoBundle
            (Remove-One -Id "TelegramMessengerLLP.TelegramDesktop" -Scope AllUsers).Status | Should -Be "Success"
            (Remove-One -Id "AdvancedMicroDevicesInc-2.AMDRadeonSoftware" -Scope AllUsers).Status | Should -Be "SkippedProtected"
            $FakePc.Installed.Name | Should -Be @("AdvancedMicroDevicesInc-2.AMDRadeonSoftware")
        }

        It "Never removes NonRemovable, framework or System packages, whatever their name" {
            Add-FakeApp -Name "Contoso.One" -NoBundle -Extra @{ NonRemovable = $true }
            Add-FakeApp -Name "Contoso.Two" -NoBundle -Extra @{ IsFramework = $true }
            Add-FakeApp -Name "Contoso.Three" -NoBundle -Extra @{ SignatureKind = "System" }
            $res = @(Remove-One -Id "Contoso.One", "Contoso.Two", "Contoso.Three" -Scope AllUsers)
            @($res | Where-Object { $_.Status -eq "SkippedOSProtected" }).Count | Should -Be 3
            $FakePc.Installed.Count | Should -Be 3
        }

        It "Keeps a package that a protected app needs" {
            Add-FakeApp -Name "Microsoft.WindowsCalculator" -NoBundle -Extra @{ Dependencies = @("Contoso.Runtime_1.0.0.0_x64__8wekyb3d8bbwe") }
            Add-FakeApp -Name "Contoso.Runtime" -NoBundle
            (Remove-One -Id "Contoso.Runtime" -Scope AllUsers).Status | Should -Be "SkippedProtectedDependency"
        }

        It "Protects <_>" -ForEach @(
            "Microsoft.WindowsStore", "Microsoft.StorePurchaseApp", "Microsoft.DesktopAppInstaller", "Microsoft.Winget.Source", "Microsoft.SecHealthUI",
            "Microsoft.Edge", "XPFFTQ037JWMHS", "Microsoft.MicrosoftEdge.Stable", "Microsoft.MicrosoftEdgeDevToolsClient", "Microsoft.EdgeWebView2Runtime", "Microsoft.Win32WebViewHost",
            "Microsoft.HEVCVideoExtension", "Microsoft.HEVCVideoExtensions", "Microsoft.AVCEncoderVideoExtension", "Microsoft.HEIFImageExtension", "Microsoft.WebMediaExtensions", "Microsoft.VP9VideoExtensions",
            "Microsoft.VCLibs.140.00.UWPDesktop", "Microsoft.UI.Xaml.2.8", "Microsoft.UI.Xaml.CBS", "Microsoft.NET.Native.Runtime.2.2", "MicrosoftCorporationII.WinAppRuntime.Main.2", "MicrosoftCorporationII.WinAppRuntime.Singleton", "Microsoft.Ink.Handwriting.Main.en-IN.1.0.1",
            "NVIDIACorp.NVIDIAControlPanel", "AppUp.IntelGraphicsExperience", "AppUp.IntelArcSoftware", "AppUp.ThunderboltControlCenter", "AdvancedMicroDevicesInc-RSXCM.AMDSoftware", "RealtekSemiconductorCorp.RealtekAudioControl",
            "DolbyLaboratories.DolbyAccess", "DTSInc.DTSXUltra", "B9ECED6F.ASUSPCAssistant", "B9ECED6F.ArmouryCrate", "28017CharlesMilette.TranslucentTB", "WinRAR.ShellExtension",
            "Microsoft.WindowsCalculator", "Microsoft.WindowsTerminalPreview", "Microsoft.PowerShellPreview", "Microsoft.ZuneMusic", "Microsoft.Windows.Photos", "Microsoft.WindowsAlarms", "Microsoft.MicrosoftStickyNotes",
            "Microsoft.StartExperiencesApp", "Windows.PrintDialog", "Windows.CBSPreview", "Microsoft.Windows.OOBENetworkConnectionFlow", "MicrosoftWindows.UndockedDevKit"
        ) {
            Test-IsProtectedApp -AppId $_ -PresetsPath $presetsPath | Should -BeTrue
        }

        It "Does not protect <_>" -ForEach @("TelegramMessengerLLP.TelegramDesktop", "Contoso.ProgramManager", "Contoso.IntelligentNotes", "ACGMediaPlayer", "PandoraMediaInc.29680B314EFC2", "Microsoft", "Microsoft.Windows") {
            Test-IsProtectedApp -AppId $_ -PresetsPath $presetsPath | Should -BeFalse
            Test-IsCoreSystemFramework -AppId $_ | Should -BeFalse
        }

        It "Has presets without protected or duplicate ids, and a protection file equal to the built-in rules" {
            foreach ($preset in "Default", "Minimal", "Deep") {
                $apps = @(Get-DebloatPreset -PresetName $preset -PresetsPath $presetsPath)
                @($apps.AppId | Group-Object | Where-Object { $_.Count -gt 1 }).Count | Should -Be 0
                foreach ($name in $apps.Aliases) {
                    (Test-IsProtectedApp -AppId $name -PresetsPath $presetsPath) -or (Test-IsCoreSystemFramework -AppId $name) | Should -BeFalse -Because $name
                }
            }
            $json = Get-Content (Join-Path $presetsPath "ProtectedApps.json") -Raw | ConvertFrom-Json
            @(Compare-Object $json (Get-ProtectedApp)).Count | Should -Be 0
        }
    }

    Context "Preview and lists" {
        It "Changes nothing in preview and shows only what is there" {
            Add-FakeApp -Name "Microsoft.BingNews" -Provisioned
            $res = @(Remove-DebloatApp -AppIdList "Microsoft.BingNews", "Microsoft.Todos" -TargetScope AllUsers -PresetsPath $presetsPath -WhatIf)
            $res[0].Status | Should -Be "Preview"
            $res[1].Status | Should -Be "Skipped - Not Installed"
            $FakePc.Calls.Count | Should -Be 0
        }

        It "Resolves a preset to what is really on the PC" {
            Mock -ModuleName AppManager Get-OneDriveInstallInfo { [PSCustomObject]@{ Win32Installed = $false; IsInstalled = $false } }
            Add-FakeApp -Name "Flipboard.Flipboard" -Sid $other -NoBundle
            Add-FakeProvisioned -Name "Microsoft.Todos"
            $rows = @(Resolve-PresetApp -PresetsPath $presetsPath -Preset Default -Inventory (New-AppInventory -AllUsers))
            $flipboard = $rows | Where-Object { $_.AppId -eq "Flipboard.Flipboard" }
            $flipboard.IsInstalled | Should -BeTrue
            $flipboard.InstalledForCurrentUser | Should -BeFalse
            $flipboard.PackageNames | Should -Be @("Flipboard.Flipboard")
            $todo = $rows | Where-Object { $_.AppId -eq "Microsoft.Todos" }
            $todo.IsInstalled | Should -BeFalse
            $todo.IsProvisioned | Should -BeTrue
            @($rows | Where-Object { $_.IsInstalled -or $_.IsProvisioned }).Count | Should -Be 2
        }

        It "Marks system parts as protected in the live list" {
            Mock -ModuleName AppManager Get-OneDriveInstallInfo { [PSCustomObject]@{ IsInstalled = $false } }
            Add-FakeApp -Name "windows.immersivecontrolpanel" -NoBundle -Extra @{ NonRemovable = $true }
            Add-FakeApp -Name "TelegramMessengerLLP.TelegramDesktop" -NoBundle
            $rows = @(Get-InstalledDebloatApp -PresetsPath $presetsPath -ExcludeCoreFrameworks)
            ($rows | Where-Object { $_.AppId -eq "windows.immersivecontrolpanel" }).IsProtected | Should -BeTrue
            ($rows | Where-Object { $_.AppId -like "Telegram*" }).IsProtected | Should -BeFalse
        }
    }

    Context "OneDrive" {
        BeforeEach {
            $global:FakePc.OneDrive = @{ User = $true; Machine = $false }
            Mock -ModuleName AppManager Get-OneDriveInstallInfo {
                $state = $global:FakePc.OneDrive
                [PSCustomObject]@{ Win32Installed = ($state.User -or $state.Machine); PerUserInstalled = $state.User; MachineInstalled = $state.Machine; SetupPath = "C:\u\OneDriveSetup.exe"; MachineSetupPath = "C:\m\OneDriveSetup.exe" }
            }
            Mock -ModuleName AppManager Test-OneDriveFolderRedirect { [PSCustomObject]@{ IsRedirected = $false; Folders = @() } }
            Mock -ModuleName AppManager Get-OneDriveOtherUser { @() }
            Mock -ModuleName AppManager Get-ItemProperty { }
            Mock -ModuleName AppManager Remove-DefaultProfileOneDrive { [PSCustomObject]@{ Status = "Success"; Message = "" } }
            Mock -ModuleName AppManager Invoke-HiddenProcess {
                $global:FakePc.Calls += "run $FilePath $ArgumentList"
                if ($ArgumentList -match "allusers") { $global:FakePc.OneDrive.Machine = $false } else { $global:FakePc.OneDrive.User = $false }
            }
        }

        It "Removes both kinds of installation for all users" {
            $FakePc.OneDrive.Machine = $true
            $res = Remove-One -Id "Microsoft.OneDrive" -Scope AllUsers
            $res.Status | Should -Be "Success"
            $FakePc.Calls | Should -Be @("run C:\u\OneDriveSetup.exe /uninstall", "run C:\m\OneDriveSetup.exe /uninstall /allusers")
        }

        It "Reports Partial while another account still has its own copy" {
            Mock -ModuleName AppManager Get-OneDriveOtherUser { "C:\Users\Second" }
            $res = Remove-One -Id "Microsoft.OneDrive" -Scope AllUsers
            $res.Status | Should -Be "Partial"
            $res.Message | Should -Match "Second"
        }

        It "Reports a failed uninstall as Failed" {
            Mock -ModuleName AppManager Invoke-HiddenProcess { }
            (Remove-One -Id "Microsoft.OneDrive" -Scope CurrentUser).Status | Should -Be "Failed"
        }

        It "Does not remove a whole-PC installation in Current User scope" {
            $FakePc.OneDrive = @{ User = $false; Machine = $true }
            $res = Remove-One -Id "Microsoft.OneDrive" -Scope CurrentUser
            $res.Status | Should -Be "Failed"
            $res.Message | Should -Match "Choose All Users"
            $FakePc.Calls.Count | Should -Be 0
        }

        It "Reports Partial when the profile for new accounts could not be cleaned" {
            Mock -ModuleName AppManager Remove-DefaultProfileOneDrive { [PSCustomObject]@{ Status = "Error: not loaded"; Message = "New accounts may still get OneDrive" } }
            (Remove-One -Id "Microsoft.OneDrive" -Scope AllUsers).Status | Should -Be "Partial"
        }
    }
}

Describe "OneDrive entry of the Default profile" {
    BeforeEach {
        $global:FakePc = @{ Run = [PSCustomObject]@{ OneDriveSetup = "x"; Other = "y" } }
        Mock -ModuleName AppManager Test-Path { $true }
        Mock -ModuleName AppManager Get-ItemProperty { $global:FakePc.Run }
        Mock -ModuleName AppManager Remove-RecordedRegistryValue { $global:FakePc.Run.PSObject.Properties.Remove($Name); [PSCustomObject]@{ Status = "Success" } }
    }

    It "Removes only the OneDrive value and confirms it" {
        $res = Remove-DefaultProfileOneDrive -HiveRoot "HKLM:\NHTestHive" -Confirm:$false
        $res.Status | Should -Be "Success"
        $res.Removed | Should -Be @("OneDriveSetup")
        $FakePc.Run.PSObject.Properties.Name | Should -Be @("Other")
    }

    It "Reports an error when the value stays or the hive is not loaded" {
        Mock -ModuleName AppManager Remove-RecordedRegistryValue { [PSCustomObject]@{ Status = "Success" } }
        (Remove-DefaultProfileOneDrive -HiveRoot "HKLM:\NHTestHive" -Confirm:$false).Status | Should -BeLike "Error*"
        Mock -ModuleName AppManager Test-Path { $false }
        (Remove-DefaultProfileOneDrive -HiveRoot "HKLM:\NHTestHive" -Confirm:$false).Status | Should -BeLike "Error*"
    }
}

Describe "Folders inside OneDrive" {
    It "Detects redirected folders" {
        Mock -ModuleName AppManager Get-ItemProperty { [PSCustomObject]@{ Desktop = "C:\Users\A\OneDrive - Contoso\Desktop"; Personal = "C:\Users\A\Documents"; "My Pictures" = "C:\Users\A\Pictures" } }
        $res = Test-OneDriveFolderRedirect
        $res.IsRedirected | Should -BeTrue
        $res.Folders | Should -Be @("C:\Users\A\OneDrive - Contoso\Desktop")
    }

    It "Does not report ordinary folders" {
        Mock -ModuleName AppManager Get-ItemProperty { [PSCustomObject]@{ Desktop = "C:\Users\A\Desktop"; Personal = "C:\Users\A\OneDriveBackup"; "My Pictures" = "" } }
        (Test-OneDriveFolderRedirect).IsRedirected | Should -BeFalse
    }
}

Describe "Outlook on Windows 10" {
    It "Adds MS_Outlook to an existing list and leaves Windows 11 alone" {
        Mock -ModuleName AppManager Get-ItemProperty { [PSCustomObject]@{ BlockedOobeUpdaters = '["Other"]' } }
        Mock -ModuleName AppManager Get-WindowsBuildNumber { 19045 }
        Mock -ModuleName AppManager Set-RecordedRegistryValue { [PSCustomObject]@{ Status = "Success" } }
        InModuleScope AppManager { Invoke-OutlookReturnBlock } | Should -BeNullOrEmpty
        Should -Invoke -ModuleName AppManager Set-RecordedRegistryValue -Times 1 -Exactly -ParameterFilter { $Value -eq '["Other","MS_Outlook"]' }

        Mock -ModuleName AppManager Get-WindowsBuildNumber { 26100 }
        $null = InModuleScope AppManager { Invoke-OutlookReturnBlock }
        Should -Invoke -ModuleName AppManager Set-RecordedRegistryValue -Times 1 -Exactly
    }
}

Describe "Reinstall of removed apps" {
    BeforeEach {
        $sessions = Join-Path $TestDrive "Sessions"
        $folder = New-Item -Path (Join-Path $sessions "20260101_100000_aaaa") -ItemType Directory -Force
        @(
            @{ category = "Apps"; operationId = "App.Microsoft.Todos"; result = "Success"; timestamp = "t"; previousState = @{ PackageFamilyNames = @("Microsoft.Todos_8wekyb3d8bbwe"); StoreId = "9NBLGGH5R558" } },
            @{ category = "Apps"; operationId = "App.Microsoft.BingNews"; result = "Failed"; timestamp = "t"; previousState = @{ PackageFamilyNames = @("Microsoft.BingNews_8wekyb3d8bbwe"); StoreId = "9WZDNCRFHVFW" } },
            @{ category = "Apps"; operationId = "App.Old"; result = "Success"; timestamp = "t"; previousState = "Installed" }
        ) | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $folder.FullName "journal.json") -Encoding UTF8
        $global:FakePc = @{ Present = @() }
        Mock -ModuleName AppManager Start-Sleep { }
        Mock -ModuleName AppManager Get-AppxPackage { $global:FakePc.Present }
    }

    It "Lists only apps that were really removed and are still absent" {
        $rows = @(Get-ReinstallableApp -SessionsPath $sessions)
        $rows.Count | Should -Be 1
        $rows[0].AppId | Should -Be "Microsoft.Todos"
        $rows[0].StoreId | Should -Be "9NBLGGH5R558"

        $FakePc.Present = @([PSCustomObject]@{ Name = "Microsoft.Todos"; PackageFamilyName = "Microsoft.Todos_8wekyb3d8bbwe" })
        @(Get-ReinstallableApp -SessionsPath $sessions).Count | Should -Be 0
    }

    It "Deletes only that family's key, installs and verifies" {
        Mock -ModuleName AppManager Get-Command { $true }
        Mock -ModuleName AppManager Test-Path { $true }
        Mock -ModuleName AppManager Remove-Item { }
        Mock -ModuleName AppManager Register-DeprovisionedAppxKey { $true }
        Mock -ModuleName AppManager Invoke-HiddenProcess {
            $global:FakePc.Present = @([PSCustomObject]@{ Name = "Microsoft.Todos"; PackageFamilyName = "Microsoft.Todos_8wekyb3d8bbwe" })
            [PSCustomObject]@{ ExitCode = 0 }
        }
        $res = Restore-RemovedApp -PackageFamilyName "Microsoft.Todos_8wekyb3d8bbwe" -StoreId "9NBLGGH5R558" -Confirm:$false
        $res.Status | Should -Be "Success"
        Should -Invoke -ModuleName AppManager Remove-Item -Times 1 -Exactly -ParameterFilter { $Path -like "*\Deprovisioned\Microsoft.Todos_8wekyb3d8bbwe" -and -not $Recurse }
        Should -Invoke -ModuleName AppManager Invoke-HiddenProcess -Times 1 -Exactly -ParameterFilter { $ArgumentList -like "install --id 9NBLGGH5R558 --source msstore*" }
    }

    It "Says Failed and restores the key when nothing was installed" {
        Mock -ModuleName AppManager Get-Command { $true }
        Mock -ModuleName AppManager Test-Path { $true }
        Mock -ModuleName AppManager Remove-Item { }
        Mock -ModuleName AppManager Register-DeprovisionedAppxKey { $true }
        Mock -ModuleName AppManager Invoke-HiddenProcess { [PSCustomObject]@{ ExitCode = 0 } }
        (Restore-RemovedApp -PackageFamilyName "Microsoft.Todos_8wekyb3d8bbwe" -StoreId "9NBLGGH5R558" -Confirm:$false).Status | Should -Be "Failed"
        Should -Invoke -ModuleName AppManager Register-DeprovisionedAppxKey -Times 1 -Exactly
    }

    It "Rejects names that could point to another key" {
        { Restore-RemovedApp -PackageFamilyName "..\Other" -StoreId "9NBLGGH5R558" -WhatIf } | Should -Throw
    }

    It "Registers only basic apps again for 'All'" {
        Mock -ModuleName AppManager Get-ChildItem { }
        $rows = @(Restore-DefaultApp -AppId "All" -Confirm:$false)
        $rows.AppId | Should -Contain "Microsoft.WindowsCalculator"
        foreach ($name in $rows.AppId) { Test-IsProtectedApp -AppId $name | Should -BeTrue }
    }
}

Describe "Deprovisioned key" {
    BeforeAll {
        $testRoot = "HKCU:\Software\NHWinDebloater_Test_Apps"
        InModuleScope AppManager { $script:DeprovisionedRoot = "HKCU:\Software\NHWinDebloater_Test_Apps" }
    }
    AfterAll {
        Remove-Item -Path "HKCU:\Software\NHWinDebloater_Test_Apps" -Recurse -Force -ErrorAction SilentlyContinue
        Import-Module (Join-Path $repoRoot "src\Core\AppManager.psm1") -Force
    }

    It "Writes one key per family, and nothing in preview" {
        Register-DeprovisionedAppxKey -PackageFamilyName "A.B_8wekyb3d8bbwe" -WhatIf | Should -BeTrue
        Test-Path "$testRoot\A.B_8wekyb3d8bbwe" | Should -BeFalse
        Register-DeprovisionedAppxKey -PackageFamilyName "A.B_8wekyb3d8bbwe" -Confirm:$false | Should -BeTrue
        Test-Path "$testRoot\A.B_8wekyb3d8bbwe" | Should -BeTrue
    }
}

Describe "Helpers" {
    It "Reads the exit code of a redirected program" {
        $run = InModuleScope AppManager { Invoke-HiddenProcess -FilePath "cmd.exe" -ArgumentList "/c echo hello & exit 7" -TimeoutSeconds 20 }
        $run.ExitCode | Should -Be 7
        $run.Output | Should -Match "hello"
    }

    It "Keeps the scope text of a profile and drops an unknown scope" {
        $file = Join-Path $TestDrive "profile.json"
        '{"SelectedApps":["A.B"],"SelectedTweaks":{"OptionTargetScope":"CurrentUser","X":true,"Y":false}}' | Set-Content $file -Encoding UTF8
        $tweaks = (Import-DebloatProfile -FilePath $file).SelectedTweaks
        $tweaks["OptionTargetScope"] | Should -Be "CurrentUser"
        $tweaks["X"] | Should -BeTrue
        $tweaks["Y"] | Should -BeFalse
        '{"SelectedTweaks":{"OptionTargetScope":"True"}}' | Set-Content $file -Encoding UTF8
        (Import-DebloatProfile -FilePath $file).SelectedTweaks.ContainsKey("OptionTargetScope") | Should -BeFalse
    }
}
