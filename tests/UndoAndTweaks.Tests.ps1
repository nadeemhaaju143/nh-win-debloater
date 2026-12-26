# Tests for the recording registry writer, the session undo and the tweak functions.
# Real registry writes happen only below HKCU:\Software\NHWinDebloater_Test_UndoTweaks; everything else is mocked or -WhatIf.
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidGlobalVars', '', Justification = 'Mocks run in the module scope and can only share state this way')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
param()

BeforeAll {
    $corePath = Join-Path (Split-Path -Parent $PSScriptRoot) "src\Core"
    foreach ($module in @("AppManager", "PrivacySearch", "ShellCustomization", "SystemTweaks", "ExecutionLog", "PreflightValidator", "TransactionJournal", "RollbackEngine", "RegistryProvider", "ServiceProvider", "TaskProvider")) {
        Import-Module (Join-Path $corePath "$module.psm1") -Force
    }

    $testRoot = "HKCU:\Software\NHWinDebloater_Test_UndoTweaks"
    $savedScope = $env:NH_DEBLOAT_TARGET_SCOPE
    $savedHive = $env:NH_DEFAULT_HIVE_MOUNTED

    function Get-TestValue {
        param([string]$Path, [string]$Name)
        return (Get-TypedRegistryState -Path $Path -Name $Name)
    }

    function New-TestSession {
        param([string]$Id)
        $path = Join-Path $sessions $Id
        Start-ChangeRecording -SessionPath $path
        return $path
    }
}

AfterAll {
    Stop-ChangeRecording
    $env:NH_DEBLOAT_TARGET_SCOPE = $savedScope
    $env:NH_DEFAULT_HIVE_MOUNTED = $savedHive
    Remove-Item -Path "HKCU:\Software\NHWinDebloater_Test_UndoTweaks" -Recurse -Force -ErrorAction SilentlyContinue
}

Describe "Recording writer and undo" {
    BeforeEach {
        $env:NH_DEBLOAT_TARGET_SCOPE = "CurrentUser"
        $env:NH_DEFAULT_HIVE_MOUNTED = $null
        Remove-Item -Path $testRoot -Recurse -Force -ErrorAction SilentlyContinue
        New-Item -Path $testRoot -Force | Out-Null
        $sessions = Join-Path $TestDrive ([guid]::NewGuid().ToString("N"))
        New-Item -Path $sessions -ItemType Directory | Out-Null
    }

    AfterEach { Stop-ChangeRecording }

    It "Deletes a value and the keys that did not exist before" {
        $null = New-TestSession -Id "s1"
        (Set-RecordedRegistryValue -Path "$testRoot\New\Deep" -Name "Flag" -Value 1).Status | Should -Be "Success"
        Stop-ChangeRecording
        (Get-TestValue "$testRoot\New\Deep" "Flag").Value | Should -Be 1

        $rows = @(Undo-DebloatSession -SessionId "s1" -SessionsDirectory $sessions)
        $rows.Count | Should -Be 1
        $rows[0].Status | Should -Be "Restored"
        (Test-Path "$testRoot\New") | Should -BeFalse
        (Test-Path $testRoot) | Should -BeTrue
        @(Get-DebloatSession -SessionsDirectory $sessions)[0].Reverted | Should -BeTrue
    }

    It "Restores the old data and type of every kind" -ForEach @(
        @{ Kind = "DWord"; Old = -1; New = 5 }
        @{ Kind = "QWord"; Old = 5000000000; New = [long]7 }
        @{ Kind = "String"; Old = "before"; New = "after" }
        @{ Kind = "ExpandString"; Old = "%SystemRoot%\x"; New = "y" }
        @{ Kind = "MultiString"; Old = @("one"); New = @("a", "b") }
        @{ Kind = "Binary"; Old = [byte[]](1, 2, 255); New = [byte[]](9) }
    ) {
        New-ItemProperty -Path $testRoot -Name "Typed" -Value $Old -PropertyType $Kind | Out-Null
        $null = New-TestSession -Id "s1"
        (Set-RecordedRegistryValue -Path $testRoot -Name "Typed" -Value $New -PropertyType $Kind).Status | Should -Be "Success"
        Stop-ChangeRecording
        @(Undo-DebloatSession -SessionId "s1" -SessionsDirectory $sessions)[0].Status | Should -Be "Restored"
        $after = Get-TestValue $testRoot "Typed"
        $after.ValueKind | Should -Be $Kind
        ($after.Value -join ",") | Should -Be ($Old -join ",")
    }

    It "Handles the (Default) value" {
        $null = New-TestSession -Id "s1"
        (Set-RecordedRegistryValue -Path "$testRoot\Menu\InprocServer32" -Name "(Default)" -Value "" -PropertyType String).Status | Should -Be "Success"
        Stop-ChangeRecording
        $state = Get-TestValue "$testRoot\Menu\InprocServer32" "(Default)"
        $state.Existed | Should -BeTrue
        $state.Value | Should -Be ""
        @(Undo-DebloatSession -SessionId "s1" -SessionsDirectory $sessions)[0].Status | Should -Be "Restored"
        (Test-Path "$testRoot\Menu") | Should -BeFalse
    }

    It "Leaves a value alone that the user changed or deleted later" {
        New-ItemProperty -Path $testRoot -Name "Deleted" -Value 3 -PropertyType DWord | Out-Null
        $null = New-TestSession -Id "s1"
        $null = Set-RecordedRegistryValue -Path $testRoot -Name "Changed" -Value 1
        $null = Set-RecordedRegistryValue -Path $testRoot -Name "Deleted" -Value 1
        Stop-ChangeRecording
        Set-ItemProperty -Path $testRoot -Name "Changed" -Value 42
        Remove-ItemProperty -Path $testRoot -Name "Deleted"

        $rows = @(Undo-DebloatSession -SessionId "s1" -SessionsDirectory $sessions)
        @($rows | Where-Object { $_.Status -eq "Conflict" }).Count | Should -Be 2
        (Get-TestValue $testRoot "Changed").Value | Should -Be 42
        (Get-TestValue $testRoot "Deleted").Existed | Should -BeFalse
    }

    It "Reports a refused write as an error" {
        Mock Write-RegistryValue -ModuleName RegistryProvider { throw "Access is denied." }
        $null = New-TestSession -Id "s1"
        $result = Set-RecordedRegistryValue -Path $testRoot -Name "Refused" -Value 1
        $result.Status | Should -Be "Error: Access is denied."
    }

    It "Undoes the part of a tweak that worked when another part was refused" {
        New-ItemProperty -Path $testRoot -Name "Good" -Value 7 -PropertyType DWord | Out-Null
        $null = New-TestSession -Id "s1"
        $null = Set-RecordedRegistryValue -Path $testRoot -Name "Good" -Value 1
        # Windows refuses value names of more than 16383 characters
        (Set-RecordedRegistryValue -Path $testRoot -Name ("n" * 17000) -Value 1).Status | Should -BeLike "Error*"
        Stop-ChangeRecording
        $rows = @(Undo-DebloatSession -SessionId "s1" -SessionsDirectory $sessions)
        @($rows | Where-Object { $_.Status -ne "Restored" }).Status | Should -BeNullOrEmpty
        (Get-TestValue $testRoot "Good").Value | Should -Be 7
    }

    It "Does not write when the undo record cannot be saved" {
        $path = New-TestSession -Id "s1"
        New-Item -Path (Join-Path $path "changes.jsonl") -ItemType Directory | Out-Null
        $result = Set-RecordedRegistryValue -Path $testRoot -Name "NoRecord" -Value 1
        $result.Status | Should -BeLike "Error: the undo record could not be saved*"
        (Get-TestValue $testRoot "NoRecord").Existed | Should -BeFalse
    }

    It "Undoes two runs back to the state before the first" {
        New-ItemProperty -Path $testRoot -Name "Twice" -Value 1 -PropertyType DWord | Out-Null
        $null = New-TestSession -Id "s1"
        $null = Set-RecordedRegistryValue -Path $testRoot -Name "Twice" -Value 2
        Start-Sleep -Milliseconds 30
        $null = New-TestSession -Id "s2"
        $null = Set-RecordedRegistryValue -Path $testRoot -Name "Twice" -Value 3
        Stop-ChangeRecording
        @(Get-DebloatSession -SessionsDirectory $sessions)[0].SessionId | Should -Be "s2"

        $rows = @(Undo-AllDebloatSession -SessionsDirectory $sessions)
        ($rows.SessionId -join ",") | Should -Be "s2,s1"
        @($rows | Where-Object { $_.Status -ne "Restored" }).Count | Should -Be 0
        (Get-TestValue $testRoot "Twice").Value | Should -Be 1
        @(Undo-AllDebloatSession -SessionsDirectory $sessions).Count | Should -Be 0
    }

    It "Undoes one category and keeps the other until it is asked for" {
        $null = New-TestSession -Id "s1"
        $null = Set-RecordedRegistryValue -Path $testRoot -Name "A" -Value 1 -Category "Shell"
        $null = Set-RecordedRegistryValue -Path $testRoot -Name "B" -Value 1 -Category "AI"
        Stop-ChangeRecording
        $null = Undo-DebloatSession -SessionId "s1" -Category "AI" -SessionsDirectory $sessions
        (Get-TestValue $testRoot "A").Existed | Should -BeTrue
        (Get-TestValue $testRoot "B").Existed | Should -BeFalse
        @(Get-DebloatSession -SessionsDirectory $sessions)[0].Reverted | Should -BeFalse
        $null = Undo-DebloatSession -SessionId "s1" -SessionsDirectory $sessions
        (Get-TestValue $testRoot "A").Existed | Should -BeFalse
        @(Get-DebloatSession -SessionsDirectory $sessions)[0].Reverted | Should -BeTrue
    }

    It "Changes nothing with -WhatIf" {
        $path = New-TestSession -Id "s1"
        (Set-RecordedRegistryValue -Path $testRoot -Name "Dry" -Value 1 -WhatIf).Status | Should -Be "Preview"
        (Test-Path (Join-Path $path "changes.jsonl")) | Should -BeFalse
        $null = Set-RecordedRegistryValue -Path $testRoot -Name "Dry" -Value 1
        Stop-ChangeRecording
        @(Undo-DebloatSession -SessionId "s1" -SessionsDirectory $sessions -WhatIf)[0].Status | Should -Be "Preview"
        (Get-TestValue $testRoot "Dry").Value | Should -Be 1
        @(Get-DebloatSession -SessionsDirectory $sessions)[0].Reverted | Should -BeFalse
    }

    It "Records and restores a deleted key with its values and subkeys" {
        New-Item -Path "$testRoot\Tree\Child" -Force | Out-Null
        New-ItemProperty -Path "$testRoot\Tree\Child" -Name "V" -Value "x" | Out-Null
        $null = New-TestSession -Id "s1"
        (Remove-RecordedRegistryKey -Path "$testRoot\Tree").Status | Should -Be "Success"
        (Test-Path "$testRoot\Tree") | Should -BeFalse
        Stop-ChangeRecording
        $rows = @(Undo-DebloatSession -SessionId "s1" -SessionsDirectory $sessions)
        @($rows | Where-Object { $_.Status -ne "Restored" }).Count | Should -Be 0
        (Get-TestValue "$testRoot\Tree\Child" "V").Value | Should -Be "x"
    }

    It "Records and restores a deleted value" {
        New-ItemProperty -Path $testRoot -Name "Gone" -Value "x" | Out-Null
        $null = New-TestSession -Id "s1"
        (Remove-RecordedRegistryValue -Path $testRoot -Name "Gone").Status | Should -Be "Success"
        (Remove-RecordedRegistryValue -Path $testRoot -Name "Gone").Status | Should -Be "Skipped (Not Found)"
        Stop-ChangeRecording
        $null = Undo-DebloatSession -SessionId "s1" -SessionsDirectory $sessions
        (Get-TestValue $testRoot "Gone").Value | Should -Be "x"
    }

    It "Ignores a half-written last line but reports a damaged one in the middle" {
        $path = New-TestSession -Id "s1"
        $null = Set-RecordedRegistryValue -Path $testRoot -Name "A" -Value 1
        Stop-ChangeRecording
        $file = Join-Path $path "changes.jsonl"
        [System.IO.File]::AppendAllText($file, '{"Kind":"Regi')
        $rows = @(Undo-DebloatSession -SessionId "s1" -SessionsDirectory $sessions -WhatIf)
        @($rows | Where-Object { $_.Status -like "Error*" }).Count | Should -Be 0

        [System.IO.File]::AppendAllText($file, "`n" + (Get-Content $file -TotalCount 1) + "`n")
        $rows = @(Undo-DebloatSession -SessionId "s1" -SessionsDirectory $sessions)
        @($rows | Where-Object { $_.Status -like "Error*damaged*" }).Count | Should -Be 1
        @(Get-DebloatSession -SessionsDirectory $sessions)[0].Reverted | Should -BeFalse
    }

    It "Refuses machine-wide values in a session file that the tool never writes" {
        $path = Join-Path $sessions "s1"
        New-Item -Path $path -ItemType Directory | Out-Null
        $record = @{ Kind = "Registry"; Category = "Other"; Path = "HKLM:\SOFTWARE\NHWinDebloater_Test_Evil"; Name = "Run"; Existed = $true; OldValue = "bad.exe"; OldType = "String"; NewValue = 1; NewType = "DWord"; Hive = "Machine"; Time = (Get-Date).ToString("o") }
        $record | ConvertTo-Json -Compress | Set-Content (Join-Path $path "changes.jsonl")
        Mock Restore-TypedRegistryEntry -ModuleName RollbackEngine { throw "must not be called" }
        @(Undo-DebloatSession -SessionId "s1" -SessionsDirectory $sessions)[0].Status | Should -Be "Skipped"
        @(Undo-DebloatSession -SessionId "..\s1" -SessionsDirectory $sessions)[0].Status | Should -BeLike "Error*"
    }
}

Describe "Target scopes" {
    BeforeAll {
        $hiveRoot = "$testRoot\Hive"
        Mock Get-DefaultHiveRoot -ModuleName RegistryProvider { "HKCU:\Software\NHWinDebloater_Test_UndoTweaks\Hive" }
    }

    BeforeEach {
        Remove-Item -Path $testRoot -Recurse -Force -ErrorAction SilentlyContinue
        New-Item -Path $hiveRoot -Force | Out-Null
        $sessions = Join-Path $TestDrive ([guid]::NewGuid().ToString("N"))
        $userPath = "$testRoot\User"
        $defaultPath = "$hiveRoot\Software\NHWinDebloater_Test_UndoTweaks\User"
    }

    AfterEach { Stop-ChangeRecording }

    It "DefaultUser writes only the mounted profile, never the current user" {
        $env:NH_DEBLOAT_TARGET_SCOPE = "DefaultUser"
        $env:NH_DEFAULT_HIVE_MOUNTED = "1"
        (Set-RecordedRegistryValue -Path $userPath -Name "V" -Value 1).Status | Should -Be "Success"
        (Test-Path $userPath) | Should -BeFalse
        (Get-TestValue $defaultPath "V").Value | Should -Be 1
        (Set-RecordedRegistryValue -Path "HKCU:\Software\Classes\NHWinDebloater_Test" -Name "V" -Value 1).Status | Should -BeLike "Skipped*"
    }

    It "DefaultUser fails without writing when the profile is not loaded" {
        $env:NH_DEBLOAT_TARGET_SCOPE = "DefaultUser"
        $env:NH_DEFAULT_HIVE_MOUNTED = $null
        (Set-RecordedRegistryValue -Path $userPath -Name "V" -Value 1).Status | Should -BeLike "Error*"
        (Test-Path $userPath) | Should -BeFalse
        (Test-Path $defaultPath) | Should -BeFalse
    }

    It "AllUsers writes both and undo mounts and unmounts the profile" {
        $env:NH_DEBLOAT_TARGET_SCOPE = "AllUsers"
        $env:NH_DEFAULT_HIVE_MOUNTED = "1"
        Start-ChangeRecording -SessionPath (Join-Path $sessions "s1")
        $result = Set-RecordedRegistryValue -Path $userPath -Name "V" -Value 1
        $result.Status | Should -Be "Success"
        ($result.Targets.Hive -join ",") | Should -Be "User,DefaultUser"
        Stop-ChangeRecording

        $env:NH_DEFAULT_HIVE_MOUNTED = $null
        Mock Mount-DefaultUserHive -ModuleName RollbackEngine { $true }
        Mock Dismount-DefaultUserHive -ModuleName RollbackEngine { $true }
        $rows = @(Undo-DebloatSession -SessionId "s1" -SessionsDirectory $sessions)
        @($rows | Where-Object { $_.Status -ne "Restored" }).Count | Should -Be 0
        (Test-Path $userPath) | Should -BeFalse
        (Test-Path $defaultPath) | Should -BeFalse
        Should -Invoke Mount-DefaultUserHive -ModuleName RollbackEngine -Times 1 -Exactly
        Should -Invoke Dismount-DefaultUserHive -ModuleName RollbackEngine -Times 1 -Exactly
    }

    It "Does not call a session undone when the profile cannot be loaded or unloaded" {
        $env:NH_DEBLOAT_TARGET_SCOPE = "AllUsers"
        $env:NH_DEFAULT_HIVE_MOUNTED = "1"
        Start-ChangeRecording -SessionPath (Join-Path $sessions "s1")
        $null = Set-RecordedRegistryValue -Path $userPath -Name "V" -Value 1
        Stop-ChangeRecording
        $env:NH_DEFAULT_HIVE_MOUNTED = $null
        Mock Mount-DefaultUserHive -ModuleName RollbackEngine { $false }
        $rows = @(Undo-DebloatSession -SessionId "s1" -SessionsDirectory $sessions)
        @($rows | Where-Object { $_.Status -like "Error*" }).Count | Should -Be 1
        (Test-Path $userPath) | Should -BeFalse
        @(Get-DebloatSession -SessionsDirectory $sessions)[0].Reverted | Should -BeFalse

        Mock Mount-DefaultUserHive -ModuleName RollbackEngine { $true }
        Mock Dismount-DefaultUserHive -ModuleName RollbackEngine { $false }
        $rows = @(Undo-DebloatSession -SessionId "s1" -SessionsDirectory $sessions)
        @($rows | Where-Object { $_.Status -like "Error*still loaded*" }).Count | Should -Be 1
    }

    It "Skips machine-wide values for the current user only" {
        $env:NH_DEBLOAT_TARGET_SCOPE = "CurrentUser"
        (Set-RecordedRegistryValue -Path "HKLM:\SOFTWARE\NHWinDebloater_Test" -Name "V" -Value 1).Status | Should -Be "Skipped (CurrentUser scope)"
    }
}

Describe "Modules and recording state" {
    It "Finds the writer whichever module is loaded first and shares one recording" -ForEach @("SystemTweaks", "PrivacySearch", "ShellCustomization", "RollbackEngine", "TaskProvider", "ServiceProvider") {
        $script = @"
`$ErrorActionPreference = 'Stop'
Import-Module '$corePath\$_.psm1' -Force
Start-ChangeRecording -SessionPath '$TestDrive\shared_$_'
Import-Module '$corePath\RegistryProvider.psm1' -Force
Add-ChangeRecord -Kind Registry -Path 'HKCU:\x' -Name 'y'
if (Test-Path '$TestDrive\shared_$_\changes.jsonl') { 'shared' }
"@
        $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($script))
        (powershell -NoProfile -ExecutionPolicy Bypass -EncodedCommand $encoded 2>$null) -join "" | Should -Be "shared"
    }
}

Describe "Tasks and services" {
    BeforeEach {
        $env:NH_DEBLOAT_TARGET_SCOPE = "AllUsers"
        $sessions = Join-Path $TestDrive ([guid]::NewGuid().ToString("N"))
        Mock Disable-ScheduledTask -ModuleName TaskProvider { $global:NHTestTaskState = "Disabled" }
        Mock Enable-ScheduledTask -ModuleName TaskProvider { $global:NHTestTaskState = "Ready" }
        Mock Get-ScheduledTask -ModuleName TaskProvider { [PSCustomObject]@{ TaskName = $TaskName; State = $global:NHTestTaskState } }
    }

    AfterEach {
        Stop-ChangeRecording
        Remove-Variable -Name NHTestTaskState, NHTestStart -Scope Global -ErrorAction SilentlyContinue
    }

    It "Disables a task, records it and enables it again on undo" {
        $global:NHTestTaskState = "Ready"
        Start-ChangeRecording -SessionPath (Join-Path $sessions "s1")
        (Set-ScheduledTaskEnabledState -TaskPath "\Microsoft\Windows\Feedback\Siuf\" -TaskName "Sample" -Enabled $false).Status | Should -Be "Success"
        $global:NHTestTaskState | Should -Be "Disabled"
        Stop-ChangeRecording
        @(Undo-DebloatSession -SessionId "s1" -SessionsDirectory $sessions)[0].Status | Should -Be "Restored"
        $global:NHTestTaskState | Should -Be "Ready"
    }

    It "Reports a task that Windows did not disable" {
        $global:NHTestTaskState = "Ready"
        Mock Disable-ScheduledTask -ModuleName TaskProvider { }
        (Set-ScheduledTaskEnabledState -TaskPath "\Microsoft\Windows\Feedback\Siuf\" -TaskName "Sample" -Enabled $false).Status | Should -BeLike "Error*"
    }

    It "Matches the renamed Compatibility Appraiser and skips tasks for the current user only" {
        Mock Get-ScheduledTask -ModuleName SystemTweaks { if ($TaskName -like "*Appraiser*") { [PSCustomObject]@{ TaskName = "Microsoft Compatibility Appraiser Exp"; State = "Ready" } } }
        Mock Disable-TelemetryScheduledTask -ModuleName SystemTweaks { [PSCustomObject]@{ Status = "Success" } }
        $rows = @(Set-TelemetryScheduledTasksTweak)
        @($rows | Where-Object { $_.Name -eq "Microsoft Compatibility Appraiser Exp" })[0].Status | Should -Be "Success"
        $env:NH_DEBLOAT_TARGET_SCOPE = "CurrentUser"
        @(Set-TelemetryScheduledTasksTweak | Where-Object { $_.Status -ne "Skipped (CurrentUser scope)" }).Count | Should -Be 0
        Should -Invoke Disable-TelemetryScheduledTask -ModuleName SystemTweaks -Times 1 -Exactly
    }

    It "Records a service change, restores it, and leaves a later manual change alone" {
        $global:NHTestStart = "Automatic"
        Mock Get-ExactServiceState -ModuleName ServiceProvider { [PSCustomObject]@{ Name = $ServiceName; Exists = $true; StartType = $global:NHTestStart; Status = "Stopped" } }
        Mock Get-ExactServiceState -ModuleName RollbackEngine { [PSCustomObject]@{ Name = $ServiceName; Exists = $true; StartType = $global:NHTestStart; Status = "Stopped" } }
        Mock Set-Service -ModuleName ServiceProvider { $global:NHTestStart = [string]$StartupType }
        Mock New-ItemProperty -ModuleName ServiceProvider { }
        Mock Start-Service -ModuleName ServiceProvider { }
        Mock Stop-Service -ModuleName ServiceProvider { }
        Start-ChangeRecording -SessionPath (Join-Path $sessions "s1")
        (Set-SafeServiceState -ServiceName "NHTestService" -TargetStartType Disabled).Status | Should -Be "Success"
        Stop-ChangeRecording
        $global:NHTestStart = "Manual"
        @(Undo-DebloatSession -SessionId "s1" -SessionsDirectory $sessions)[0].Status | Should -Be "Conflict"
        Remove-Item (Join-Path $sessions "s1\undo.json")
        $global:NHTestStart = "Disabled"
        @(Undo-DebloatSession -SessionId "s1" -SessionsDirectory $sessions)[0].Status | Should -Be "Restored"
        $global:NHTestStart | Should -Be "Automatic"
    }

    It "Changes no service when no snapshot exists" {
        $rows = @(Restore-ServiceOptimization -SnapshotPath (Join-Path $TestDrive "missing.json") -WhatIf)
        $rows.Count | Should -Be 1
        $rows[0].Status | Should -Be "Skipped (no service changes recorded)"
    }
}

Describe "Tweak locations" {
    BeforeEach {
        $env:NH_DEBLOAT_TARGET_SCOPE = "AllUsers"
        $env:NH_DEFAULT_HIVE_MOUNTED = $null
    }

    It "Uses the documented Paint and Notepad policies" {
        $rows = @(Set-ApplicationAITweak -DisableEdgeAI $false -DisablePaintAI $true -DisableNotepadAI $true -WhatIf)
        @($rows | Where-Object { $_.Path -eq "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint" }).Count | Should -Be 3
        $rows[3].Path | Should -Be "HKLM:\SOFTWARE\Policies\WindowsNotepad"
        $rows[3].Name | Should -Be "DisableAIFeatures"
    }

    It "Uses the documented Click to Do policy" {
        $rows = @(Set-RecallAITweak -WhatIf)
        @($rows | Where-Object { $_.Name -eq "DisableClickToDo" -and $_.Path -like "*\WindowsAI" }).Count | Should -Be 2
        @($rows | Where-Object { $_.Name -in @("AllowSnapshotStore", "ClickToDoAllowed") }).Count | Should -Be 0
    }

    It "Hides Gallery for the user and writes the search box value where Windows reads it" {
        (Set-ShellSetting -SettingId "HideGalleryNav" -WhatIf)[0].Name | Should -Be "System.IsPinnedToNameSpaceTree"
        (Set-ShellSetting -SettingId "HideSearch" -WhatIf)[0].Path | Should -Be "HKCU:\Software\Microsoft\Windows\CurrentVersion\Search"
    }

    It "Leaves the snap layout popup and unknown Settings values alone" {
        @(Set-MultitaskingTweak -WhatIf).Name | Should -Not -Contain "EnableSnapAssistFlyout"
        @(Set-SettingsHomeTweak -WhatIf).Name | Should -Not -Contain "ShowSettingsHome"
        @(Set-ConsumerFeatureTweak -WhatIf).Name | Should -Not -Contain "ContentDeliveryAllowed"
    }

    It "Keeps the Copilot policy when only the app is removed, and passes the scope on" {
        Mock Remove-DebloatApp -ModuleName SystemTweaks { [PSCustomObject]@{ AppId = "Microsoft.Copilot"; Status = "Failed"; Message = "in use" } }
        $rows = @(Set-CopilotAITweak -DisableCopilot $false -RemoveAppxPackage $true)
        $rows.Count | Should -Be 1
        $rows[0].Status | Should -Be "Error: in use"
        Should -Invoke Remove-DebloatApp -ModuleName SystemTweaks -Times 1 -Exactly -ParameterFilter { $TargetScope -eq "AllUsers" }
        $env:NH_DEBLOAT_TARGET_SCOPE = $null
        @(Set-CopilotAITweak -DisableCopilot $false -RemoveAppxPackage $true)[0].Status | Should -BeLike "Skipped*"
        Should -Invoke Remove-DebloatApp -ModuleName SystemTweaks -Times 1 -Exactly
    }

    It "Sets the lowest diagnostic level the edition supports" -ForEach @(
        @{ Edition = "Professional"; Level = 1 }, @{ Edition = "Core"; Level = 1 }, @{ Edition = "ProfessionalEducation"; Level = 1 }
        @{ Edition = "Enterprise"; Level = 0 }, @{ Edition = "Education"; Level = 0 }, @{ Edition = "ServerStandard"; Level = 0 }, @{ Edition = "IoTEnterprise"; Level = 0 }
    ) {
        $global:NHTestEdition = $Edition
        try {
            Mock Get-ItemProperty -ModuleName RegistryProvider { [PSCustomObject]@{ EditionID = $global:NHTestEdition } }
            Mock Get-ItemProperty -ModuleName PrivacySearch { [PSCustomObject]@{ EditionID = $global:NHTestEdition } }
            (Get-EditionTelemetrySupport).RecommendedMinLevel | Should -Be $Level
        }
        finally { Remove-Variable -Name NHTestEdition -Scope Global }
    }

    It "Says so when Windows protects the Widgets value" {
        Mock Set-RegistryPropertyHelper -ModuleName ShellCustomization { [PSCustomObject]@{ Path = $Path; Name = $Name; Status = $(if ($Name -eq "TaskbarDa") { "Error: denied" } else { "Success" }) } }
        $rows = @(Set-ShellSetting -SettingId "HideWidgets")
        $rows.Count | Should -Be 2
        $rows[1].Status | Should -BeLike "Skipped (Windows protects*"
        $env:NH_DEBLOAT_TARGET_SCOPE = "CurrentUser"
        $rows = @(Set-ShellSetting -SettingId "HideWidgets")
        $rows.Count | Should -Be 1
        $rows[0].Status | Should -BeLike "Error*"
        $rows[0].Message | Should -Match "Settings"
    }

    It "Rates selected apps by their recommendation" {
        (Get-DebloatSafetyImpact -AppCount 1 -SelectedAppTier @("safe")).Level | Should -Be "Safe"
        (Get-DebloatSafetyImpact -AppCount 2 -SelectedAppTier @("safe", "Optional")).Level | Should -Be "Moderate"
        (Get-DebloatSafetyImpact -AppCount 2 -SelectedAppTier @("Unsafe")).Level | Should -Be "High"
    }
}

Describe "Old snapshots" {
    It "Restores known values only and counts the others" {
        $file = Join-Path $TestDrive "RegistrySnapshot_old.json"
        ConvertTo-Json @(
            @{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"; Name = "HideFileExt"; Value = 1; PropertyType = "DWord" }
            @{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"; Name = "SomethingOfTheUser"; Value = 1; PropertyType = "DWord" }
            @{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI"; Name = "DisableAIDataAnalysis"; Value = 0 }
        ) | Set-Content $file
        $rows = @(Restore-RegistrySnapshot -SnapshotPath $file -WhatIf)
        ($rows.Status -join ";") | Should -BeLike "Preview;Preview;Skipped (1 values*"
        $rows = @(Restore-RegistrySnapshot -SnapshotPath $file -Categories "AI" -WhatIf)
        $rows.Count | Should -Be 1
        $rows[0].Category | Should -Be "AI"
    }
}

Describe "Start menu pins" {
    BeforeEach {
        $env:NH_DEBLOAT_TARGET_SCOPE = "CurrentUser"
        $folder = Join-Path $TestDrive ([guid]::NewGuid().ToString("N"))
        $state = Join-Path $folder "State"
        $backup = Join-Path $folder "Backup"
        New-Item $state, $backup -ItemType Directory | Out-Null
        $global:NHTestFolder = $folder
        "mine" | Set-Content (Join-Path $state "start2.bin")
        Mock Get-StartMenuStateFolder -ModuleName SystemTweaks { Join-Path $global:NHTestFolder "State" }
        Mock Get-StartMenuBackupFolder -ModuleName SystemTweaks { Join-Path $global:NHTestFolder "Backup" }
        Mock Stop-Process -ModuleName SystemTweaks { }
        Mock Set-RecordedRegistryValue -ModuleName SystemTweaks { [PSCustomObject]@{ Path = $Path; Name = $Name; Status = "Success" } }
    }

    AfterEach {
        Stop-ChangeRecording
        Remove-Variable -Name NHTestFolder -Scope Global -ErrorAction SilentlyContinue
    }

    It "Resets the pins after a backup and undo brings them back" {
        Start-ChangeRecording -SessionPath (Join-Path $folder "Sessions\s1")
        @(Clear-StartMenuCloudStubs)[-1].Status | Should -Be "Success"
        Stop-ChangeRecording
        (Test-Path (Join-Path $state "start2.bin")) | Should -BeFalse
        @(Undo-DebloatSession -SessionId "s1" -SessionsDirectory (Join-Path $folder "Sessions"))[0].Status | Should -Be "Restored"
        Get-Content (Join-Path $state "start2.bin") | Should -Be "mine"
    }

    It "Keeps the pins when no backup can be made" {
        Mock Copy-Item -ModuleName SystemTweaks { throw "disk full" }
        @(Clear-StartMenuCloudStubs)[-1].Status | Should -BeLike "Error*disk full*"
        Get-Content (Join-Path $state "start2.bin") | Should -Be "mine"
    }

    It "Does not touch the signed-in account for new accounts only" {
        $env:NH_DEBLOAT_TARGET_SCOPE = "DefaultUser"
        @(Clear-StartMenuCloudStubs)[-1].Status | Should -BeLike "Skipped*"
        Get-Content (Join-Path $state "start2.bin") | Should -Be "mine"
    }

    It "Restores the first backup by default" {
        "first" | Set-Content (Join-Path $backup "start2_20250101_100000.bin")
        "later" | Set-Content (Join-Path $backup "start2_20260101_100000.bin")
        @(Restore-StartMenuLayout)[0].Status | Should -Be "Restored"
        Get-Content (Join-Path $state "start2.bin") | Should -Be "first"
    }
}

Describe "Default profile hive" {
    BeforeEach {
        $env:NH_DEFAULT_HIVE_MOUNTED = $null
        $global:NHTestLoaded = $false
        $hiveFile = Join-Path $TestDrive "NTUSER.DAT"
        "x" | Set-Content $hiveFile
        Mock Test-LoadedHive -ModuleName SystemTweaks { $global:NHTestLoaded }
        Mock Start-Sleep -ModuleName SystemTweaks { }
    }

    AfterEach {
        $env:NH_DEFAULT_HIVE_MOUNTED = $null
        Remove-Variable -Name NHTestLoaded -Scope Global -ErrorAction SilentlyContinue
    }

    It "Sets the flag only when loading worked and retries the unload" {
        Mock Invoke-RegTool -ModuleName SystemTweaks { $global:NHTestLoaded = $true; [PSCustomObject]@{ ExitCode = 0; Output = "" } }
        Mount-DefaultUserHive -HivePath $hiveFile | Should -BeTrue
        $env:NH_DEFAULT_HIVE_MOUNTED | Should -Be "1"

        Mock Invoke-RegTool -ModuleName SystemTweaks { [PSCustomObject]@{ ExitCode = 1; Output = "Access is denied." } }
        Dismount-DefaultUserHive -WarningAction SilentlyContinue | Should -BeFalse
        Should -Invoke Invoke-RegTool -ModuleName SystemTweaks -Times 6 -Exactly -ParameterFilter { $Arguments[0] -eq "unload" }

        Mock Invoke-RegTool -ModuleName SystemTweaks { $global:NHTestLoaded = $false; [PSCustomObject]@{ ExitCode = 0; Output = "" } }
        Dismount-DefaultUserHive | Should -BeTrue
        $env:NH_DEFAULT_HIVE_MOUNTED | Should -BeNullOrEmpty
    }

    It "Returns false when loading is refused" {
        Mock Invoke-RegTool -ModuleName SystemTweaks { [PSCustomObject]@{ ExitCode = 1; Output = "denied" } }
        Mount-DefaultUserHive -HivePath $hiveFile -WarningAction SilentlyContinue | Should -BeFalse
        $env:NH_DEFAULT_HIVE_MOUNTED | Should -BeNullOrEmpty
    }
}

Describe "Restore point" {
    BeforeEach {
        $global:NHTestPoints = @([PSCustomObject]@{ SequenceNumber = 5; Time = (Get-Date).AddDays(-3) })
        Mock Get-LatestRestorePoint -ModuleName SystemTweaks { $global:NHTestPoints[-1] }
        Mock Start-Job -ModuleName SystemTweaks { [PSCustomObject]@{ State = "Completed" } }
        Mock Receive-Job -ModuleName SystemTweaks { } -RemoveParameterType Job
        Mock Stop-Job -ModuleName SystemTweaks { } -RemoveParameterType Job
        Mock Remove-Job -ModuleName SystemTweaks { } -RemoveParameterType Job
    }

    AfterEach { Remove-Variable -Name NHTestPoints -Scope Global -ErrorAction SilentlyContinue }

    It "Is Success only when a new point appeared" {
        Mock Start-Job -ModuleName SystemTweaks {
            $global:NHTestPoints += [PSCustomObject]@{ SequenceNumber = 6; Time = Get-Date }
            [PSCustomObject]@{ State = "Completed" }
        }
        (New-DebloatRestorePoint).Status | Should -Be "Success"
    }

    It "Is Error when Windows silently made none" {
        (New-DebloatRestorePoint).Status | Should -Be "Error"
    }

    It "Is Existing when there is one from today" {
        $global:NHTestPoints = @([PSCustomObject]@{ SequenceNumber = 5; Time = (Get-Date).AddHours(-2) })
        (New-DebloatRestorePoint).Status | Should -Be "Existing"
    }

    It "Runs OnWait and gives up after the time limit" {
        Mock Start-Job -ModuleName SystemTweaks { [PSCustomObject]@{ State = "Running" } }
        $global:NHTestTicks = 0
        try {
            $result = New-DebloatRestorePoint -TimeoutSeconds 1 -OnWait { $global:NHTestTicks++ }
            $result.Message | Should -Match "within 1 seconds"
            $global:NHTestTicks | Should -BeGreaterThan 1
        }
        finally { Remove-Variable -Name NHTestTicks -Scope Global }
    }
}

Describe "Journal, log and preflight" {
    It "Keeps a damaged journal and counts partial results" {
        $session = New-TransactionSession -BaseDirectory $TestDrive
        "{broken" | Set-Content $session.JournalPath
        $null = Add-TransactionRecord -Session $session -OperationId "a" -Category "Apps" -Target "x" -Result "Partial" -WarningAction SilentlyContinue
        @(Get-ChildItem $session.SessionDir -Filter "*.bad").Count | Should -Be 1
        $report = Get-TransactionReport -Session $session
        $report.Partial | Should -Be 1
        $report.OverallSuccess | Should -BeFalse
    }

    It "Records an unconfirmed change as failed" {
        $session = New-TransactionSession -BaseDirectory $TestDrive
        (Invoke-TransactionalOperation -Session $session -OperationId "a" -Category "x" -Target "x" -Action { } -VerifyAction { $false }).result | Should -Be "Failed"
    }

    It "Accepts an existing restore point and passes its message on" {
        $session = New-TransactionSession -BaseDirectory $TestDrive
        $gate = Save-SessionRecoveryData -Session $session -BeforeStateData @{ A = 1 } -AttemptRestorePoint $true -RestorePointAction { [PSCustomObject]@{ Status = "Existing"; Message = "from today" } }
        $gate.Success | Should -BeTrue
        $gate.RestorePointStatus | Should -Be "Existing"
        $gate.RestorePointMessage | Should -Be "from today"
    }

    It "Does not call a journal record restored without a restore action" {
        (Invoke-ItemRollback -Record ([PSCustomObject]@{ operationId = "a"; target = "t"; previousState = "x"; requestedState = "y"; rollbackAvailable = $true }) -Confirm:$false).Status | Should -Be "Skipped"
    }

    It "Deletes only old installer folders" {
        $root = Join-Path $TestDrive "temp"
        foreach ($name in @("NHWinDebloater_0123abcd", "NHWinDebloater_89abcdef", "NHWinDebloater_Notes")) {
            $item = New-Item (Join-Path $root $name) -ItemType Directory -Force
            if ($name -ne "NHWinDebloater_89abcdef") { $item.CreationTime = $item.LastWriteTime = (Get-Date).AddDays(-3) }
        }
        $removed = @(Clear-DebloatTempSession -TempRoot $root)
        $removed.Count | Should -Be 1
        $removed[0] | Should -BeLike "*NHWinDebloater_0123abcd"
        @(Get-ChildItem $root).Count | Should -Be 2
    }

    It "Reports refused rows of an action" {
        Mock Write-DebloatLog -ModuleName ExecutionLog { }
        (Invoke-DebloatAction -ActionName "t" -ScriptBlock { [PSCustomObject]@{ Status = "Success" }; [PSCustomObject]@{ Status = "Error: x" } }).Status | Should -Be "Partial"
        (Invoke-DebloatAction -ActionName "t" -ScriptBlock { [PSCustomObject]@{ Status = "Success" } }).Status | Should -Be "Success"
    }

    It "Warns when the tool runs as another account" {
        Mock Get-DesktopUserSid -ModuleName PreflightValidator { "S-1-5-21-1-2-3-1001" }
        $preflight = Invoke-SystemPreflight -Scope CurrentUser
        $preflight.RunsAsOtherAccount | Should -BeTrue
        ($preflight.Warnings -join " ") | Should -Match "different account"
    }
}
