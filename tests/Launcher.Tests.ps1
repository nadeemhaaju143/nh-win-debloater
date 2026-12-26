# Tests for the launchers and for Entrypoint.ps1. Neither the real launcher nor Entrypoint.ps1 is ever started:
# only their functions are loaded, every command that changes Windows is mocked, and wrapper scripts run against a stub.
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '')]
param()

BeforeAll {
    $projectRoot = Split-Path -Parent $PSScriptRoot
    $powershell = Join-Path ([Environment]::SystemDirectory) "WindowsPowerShell\v1.0\powershell.exe"

    function Get-FunctionText {
        param([string]$Path)
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$null, [ref]$errors)
        if ($errors.Count -gt 0) { throw "$Path has parse errors." }
        $functions = $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)
        return (@($functions | ForEach-Object { $_.Extent.Text }) -join "`r`n")
    }
}

Describe "Launcher files" {
    It "<_> parses, has no BOM and runs as pasted text" -ForEach @("Get-NHWinDebloater.ps1", "run.ps1", "install.ps1") {
        $path = Join-Path $projectRoot $_
        { Get-FunctionText -Path $path } | Should -Not -Throw
        [System.IO.File]::ReadAllBytes($path)[0] | Should -Be ([byte][char]"<")
        { [ScriptBlock]::Create((Get-Content -Path $path -Raw)) } | Should -Not -Throw
    }

    It "Deletes nothing by wildcard and claims no verification" {
        foreach ($name in @("Get-NHWinDebloater.ps1", "run.ps1", "install.ps1", "src\Core\Entrypoint.ps1")) {
            $content = Get-Content -Path (Join-Path $projectRoot $name) -Raw
            $content | Should -Not -Match "nh-win-debloater\*|NHWinDebloater\*"
            $content | Should -Not -Match "verified release|verifies archive"
        }
    }

    It "Shows customers https commands only" {
        $files = @("Get-NHWinDebloater.ps1", "README.md") + @(Get-ChildItem (Join-Path $projectRoot "wiki") -Filter "*.md" | ForEach-Object { "wiki\$($_.Name)" })
        foreach ($name in $files) {
            ((Get-Content -Path (Join-Path $projectRoot $name) -Raw) -match "\birm\s+(?!https://)") | Should -BeFalse -Because "$name must not start over plain HTTP"
        }
    }
}

Describe "Wrappers pass switches and exit codes on" {
    BeforeAll {
        # The '&' and the space check the quoting
        $copy = Join-Path $TestDrive "NH & Co"
        New-Item -Path $copy -ItemType Directory | Out-Null
        foreach ($name in @("run.ps1", "install.ps1", "Run.bat")) { Copy-Item (Join-Path $projectRoot $name) $copy }
        @'
[CmdletBinding()]
param([switch]$DryRun, [switch]$CLI, [switch]$Silent, [string]$Branch = "main", [switch]$Elevated)
"STUB D=$DryRun C=$CLI S=$Silent B=$Branch"
$global:LASTEXITCODE = 5
if ($PSScriptRoot) { exit 5 }
'@ | Set-Content -Path (Join-Path $copy "Get-NHWinDebloater.ps1") -Encoding ASCII
    }

    It "<File> <Options>" -ForEach @(
        @{ File = "run.ps1"; Options = @(); Expected = "D=False C=False S=False B=main" }
        @{ File = "run.ps1"; Options = @("-DryRun", "-Branch", "dev"); Expected = "D=True C=False S=False B=dev" }
        @{ File = "install.ps1"; Options = @("-Silent"); Expected = "D=False C=False S=True B=main" }
    ) {
        $output = & $powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $copy $File) @Options
        $LASTEXITCODE | Should -Be 5
        ($output -join " ") | Should -BeLike "*STUB $Expected*"
    }

    It "Rejects a misspelled switch instead of starting" {
        $ErrorActionPreference = "Continue" # GitHub runs with "Stop", which turns the expected error text into a failure
        $output = & $powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $copy "run.ps1") -Silent -DryRunn 2>$null
        ($output -join " ") | Should -Not -BeLike "*STUB*"
        $LASTEXITCODE | Should -Not -Be 0
    }

    It "Run.bat passes the switch on and does not wait for a key with -Silent" {
        $output = & (Join-Path $copy "Run.bat") -Silent
        $LASTEXITCODE | Should -Be 5
        ($output -join " ") | Should -BeLike "*STUB D=False C=False S=True*"
    }
}

Describe "Bootstrap" {
    BeforeAll {
        $loaded = Join-Path $TestDrive "launcher.ps1"
        Get-FunctionText -Path (Join-Path $projectRoot "Get-NHWinDebloater.ps1") | Set-Content -Path $loaded -Encoding ASCII
        . $loaded
        Mock Write-Host {}
        Mock Read-Host { "" }
        Mock Clear-NHStatusLine {}
        Mock Start-Process { throw "must not be reached" }
        Mock Invoke-NHPowerShell { 0 }
        Mock Invoke-WebRequest {
            $source = Join-Path $TestDrive "zip_$([guid]::NewGuid().ToString('N'))"
            New-Item -Path (Join-Path $source "nh-win-debloater-main\src\Core") -ItemType Directory -Force | Out-Null
            "exit 0" | Set-Content -Path (Join-Path $source "nh-win-debloater-main\src\Core\Entrypoint.ps1")
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            [System.IO.Compression.ZipFile]::CreateFromDirectory($source, $OutFile)
        }
    }

    BeforeEach {
        $ownFolder = Join-Path $TestDrive "work_$([guid]::NewGuid().ToString('N'))"
        Mock Initialize-NHWorkFolder { New-Item -Path $ownFolder -ItemType Directory | Out-Null; $ownFolder }
        Mock Test-NHAdministrator { $false }
        $global:LASTEXITCODE = 99
    }

    It "Asks once for administrator rights and downloads nothing before that" {
        Mock Invoke-NHPowerShell { 1 } -ParameterFilter { $AsAdministrator }
        Invoke-NHWinDebloaterBootstrap -CLI
        Should -Invoke Invoke-NHPowerShell -Times 1 -Exactly -ParameterFilter { $AsAdministrator -and $ArgumentList -like "* -Elevated -Branch 'main' -CLI; exit*" }
        Should -Invoke Invoke-WebRequest -Times 0 -Exactly
        $LASTEXITCODE | Should -Be 1
    }

    It "Ends with a message and code 5 when the prompt is refused" {
        Mock Invoke-NHPowerShell { throw "The operation was canceled by the user." }
        { Invoke-NHWinDebloaterBootstrap } | Should -Not -Throw
        $LASTEXITCODE | Should -Be 5
        Should -Invoke Write-Host -ParameterFilter { "$Object" -like "Nothing was changed: administrator rights were not given*" }
        Should -Invoke Invoke-WebRequest -Times 0 -Exactly
    }

    It "Never asks with -<Name>, and ends with code 5" -ForEach @(@{ Name = "Silent"; Options = @{ Silent = $true } }, @{ Name = "Elevated"; Options = @{ Elevated = $true } }) {
        Invoke-NHWinDebloaterBootstrap @Options
        $LASTEXITCODE | Should -Be 5
        Should -Invoke Invoke-NHPowerShell -Times 0 -Exactly
    }

    It "Runs a preview without administrator rights" {
        Invoke-NHWinDebloaterBootstrap -DryRun
        $LASTEXITCODE | Should -Be 0
        Should -Invoke Invoke-NHPowerShell -Times 1 -Exactly -ParameterFilter { -not $AsAdministrator -and $ArgumentList -like "*Entrypoint.ps1`" -DryRun" }
        Should -Invoke Initialize-NHWorkFolder -Times 1 -Exactly -ParameterFilter { -not $Protected }
    }

    It "Uses the protected folder as administrator, returns the exit code and deletes only its own folder" {
        Mock Test-NHAdministrator { $true }
        Mock Invoke-NHPowerShell { 1 }
        $other = Join-Path $TestDrive "NHWinDebloater_0123abcd"
        New-Item -Path $other -ItemType Directory -Force | Out-Null
        Invoke-NHWinDebloaterBootstrap -Silent
        $LASTEXITCODE | Should -Be 1
        Should -Invoke Initialize-NHWorkFolder -Times 1 -Exactly -ParameterFilter { $Protected }
        Test-Path $ownFolder | Should -BeFalse
        Test-Path $other | Should -BeTrue
    }

    It "Reports a failed download, starts nothing and cleans up" {
        Mock Test-NHAdministrator { $true }
        Mock Invoke-WebRequest { throw "offline" }
        $global:LASTEXITCODE = 2
        Invoke-NHWinDebloaterBootstrap
        $LASTEXITCODE | Should -Be 2
        Should -Invoke Write-Host -ParameterFilter { "$Object" -like "*nothing was changed: offline" }
        Should -Invoke Invoke-NHPowerShell -Times 0 -Exactly
        Test-Path $ownFolder | Should -BeFalse
    }

    It "Refuses a branch name that could add commands" {
        { Invoke-NHWinDebloaterBootstrap -Branch "main'; calc; '" -ErrorAction Stop } | Should -Throw
        Should -Invoke Invoke-NHPowerShell -Times 0 -Exactly
    }

    It "Builds an elevated command that is valid and downloads over https" {
        $argument = Get-NHElevatedArgument -Branch "main" -CLI
        $argument | Should -Match '-Command "([^"]+)"$'
        $command = [regex]::Match($argument, '-Command "([^"]+)"$').Groups[1].Value
        $errors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseInput($command, [ref]$null, [ref]$errors)
        $errors.Count | Should -Be 0
        $command | Should -Match "'https://raw\.githubusercontent\.com/"
        Get-NHElevatedArgument -LocalEntrypoint "C:\NH & Co\Entrypoint.ps1" -Branch "main" | Should -BeLike '*-File "C:\NH & Co\Entrypoint.ps1"'
    }
}

Describe "Folder for the elevated copy" {
    BeforeAll {
        $loaded = Join-Path $TestDrive "launcher.ps1"
        Get-FunctionText -Path (Join-Path $projectRoot "Get-NHWinDebloater.ps1") | Set-Content -Path $loaded -Encoding ASCII
        . $loaded
    }

    It "Is open to administrators and SYSTEM only, or is not created at all" {
        if (-not (Test-NHAdministrator)) {
            # Without rights Windows refuses the owner, so no weaker folder can appear
            { Initialize-NHWorkFolder -Protected } | Should -Throw
            return
        }
        $folder = Initialize-NHWorkFolder -Protected
        try {
            $acl = Get-Acl -Path $folder
            $acl.AreAccessRulesProtected | Should -BeTrue
            $full = @($acl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier]) | Where-Object { $_.FileSystemRights -eq "FullControl" } | ForEach-Object { $_.IdentityReference.Value } | Sort-Object)
            ($full -join ",") | Should -Be "S-1-5-18,S-1-5-32-544"
            $acl.GetOwner([Security.Principal.SecurityIdentifier]).Value | Should -Be "S-1-5-32-544"
        }
        finally { Remove-Item -LiteralPath $folder -Recurse -Force }
    }
}

Describe "Entrypoint" {
    BeforeAll {
        $corePath = Join-Path $projectRoot "src\Core"
        foreach ($module in @("AppManager", "PrivacySearch", "ShellCustomization", "SystemTweaks", "ExecutionLog", "PreflightValidator", "TransactionJournal", "RollbackEngine", "RegistryProvider", "ServiceProvider", "TaskProvider")) {
            Import-Module (Join-Path $corePath "$module.psm1") -Force
        }
        $loaded = Join-Path $TestDrive "entrypoint.ps1"
        @("`$script:ExitDone = 0; `$script:ExitSomeFailed = 1; `$script:ExitStopped = 2; `$script:ExitNoRights = 5; `$script:PresetsDirectory = 'x'"
            Get-FunctionText -Path (Join-Path $corePath "Entrypoint.ps1")) | Set-Content -Path $loaded -Encoding ASCII
        . $loaded

        $tweakCommands = @("Set-PrivacySetting", "Set-ShellSetting", "Set-ConsumerFeatureTweak", "Set-LockScreenTweak", "Set-GameDVRPlaybackTweak", "Set-DeliveryOptimizationTweak",
            "Set-EdgeBackgroundTweak", "Set-CopilotAITweak", "Set-RecallAITweak", "Set-ApplicationAITweak")
        $savedScope = $env:NH_DEBLOAT_TARGET_SCOPE
        $savedHive = $env:NH_DEFAULT_HIVE_MOUNTED
    }

    AfterAll {
        $env:NH_DEBLOAT_TARGET_SCOPE = $savedScope
        $env:NH_DEFAULT_HIVE_MOUNTED = $savedHive
    }

    BeforeEach {
        $env:NH_DEBLOAT_TARGET_SCOPE = $null
        $env:NH_DEFAULT_HIVE_MOUNTED = $null
        $answers = [System.Collections.Generic.Queue[string]]::new()
        $order = [System.Collections.Generic.List[string]]::new()
        Mock Write-Host {}
        Mock Out-Host {}
        Mock Write-DebloatLog {}
        Mock Read-Host { if ($answers.Count -gt 0) { $answers.Dequeue() } else { "" } }
        Mock Test-Administrator { $true }
        Mock Invoke-SystemPreflight { [PSCustomObject]@{ Warnings = @(); RunsAsOtherAccount = $false } }
        Mock New-TransactionSession { [PSCustomObject]@{ SessionId = "s1"; SessionDir = "x:\s1" } }
        Mock Get-ReadOnlySystemInventory { [PSCustomObject]@{} }
        Mock Save-SessionRecoveryData { [PSCustomObject]@{ Halted = $false; MissingProtections = @() } }
        Mock New-DebloatRestorePoint { [PSCustomObject]@{ Status = "Success"; Message = "ok" } }
        Mock Mount-DefaultUserHive { $order.Add("mount"); $true }
        Mock Dismount-DefaultUserHive { $order.Add("dismount"); $true }
        Mock Start-ChangeRecording { $order.Add("record") }
        Mock Stop-ChangeRecording { $order.Add("stop") }
        Mock Add-TransactionRecord {}
        Mock Restart-ShellExplorer {}
        Mock Remove-DebloatApp { throw "must not be reached" }
        foreach ($command in $tweakCommands) {
            Mock $command { $order.Add("tweak:$env:NH_DEBLOAT_TARGET_SCOPE"); [PSCustomObject]@{ Path = "p"; Name = "n"; Value = 1; Status = "Success" } }
        }
    }

    Context "Applying settings" {
        It "Records before the first change, cleans up after the last one and restores the scope" {
            Invoke-TweakGroup -Group "Privacy", "System" -Unattended | Should -Be 0
            $order[0..1] | Should -Be @("mount", "record")
            $order[2] | Should -Be "tweak:AllUsers"
            $order[-2..-1] | Should -Be @("stop", "dismount")
            Should -Invoke Add-TransactionRecord -Times 6 -Exactly
            Should -Invoke Read-Host -Times 0 -Exactly
            $env:NH_DEBLOAT_TARGET_SCOPE | Should -BeNullOrEmpty
        }

        It "Leaves snap suggestions and diagnostic tasks alone, they are chosen in the window only" {
            Mock Set-MultitaskingTweak { throw "must not be reached" }
            Mock Set-TelemetryScheduledTasksTweak { throw "must not be reached" }
            Invoke-TweakGroup -Group "Privacy", "Shell", "System", "AI" -Unattended | Should -Be 0
            Show-TweakPreview -Group "Privacy", "Shell", "System", "AI"
            Should -Invoke Set-MultitaskingTweak -Times 0 -Exactly
            Should -Invoke Set-TelemetryScheduledTasksTweak -Times 0 -Exactly
        }

        It "Ends with 5 and touches nothing without administrator rights" {
            Mock Test-Administrator { $false }
            Invoke-TweakGroup -Group "Privacy" -Unattended | Should -Be 5
            Should -Invoke New-TransactionSession -Times 0 -Exactly
            $order.Count | Should -Be 0
        }

        It "Ends with 2 when the undo data cannot be saved" {
            Mock Save-SessionRecoveryData { [PSCustomObject]@{ Halted = $true; MissingProtections = @("disk full") } }
            Invoke-TweakGroup -Group "Privacy" -Unattended | Should -Be 2
            $order.Count | Should -Be 0
        }

        It "Goes on unattended without a restore point, but asks a person first" {
            Mock New-DebloatRestorePoint { [PSCustomObject]@{ Status = "Error"; Message = "off" } }
            Invoke-TweakGroup -Group "Privacy" -Unattended | Should -Be 0
            $order.Clear()
            $answers.Enqueue("N")
            Invoke-TweakGroup -Group "Privacy" | Should -Be 2
            $order.Count | Should -Be 0
        }

        It "Ends with 1 for <Case>" -ForEach @(
            @{ Case = "a partly failed setting"; Rows = @("Success", "Error: denied"); Expected = "Partial" }
            @{ Case = "a refused setting"; Rows = @("Error: denied"); Expected = "Failed" }
        ) {
            $rowList = $Rows
            Mock Set-PrivacySetting { foreach ($status in $rowList) { [PSCustomObject]@{ Path = "p"; Name = "n"; Status = $status } } }
            Invoke-TweakGroup -Group "Privacy" -Unattended | Should -Be 1
            Should -Invoke Add-TransactionRecord -Times 1 -Exactly -ParameterFilter { $Result -eq $Expected -and -not $Verified -and $ErrorDetail -like "*denied*" }
        }

        It "Continues after an exception and ends with 1" {
            Mock Set-ConsumerFeatureTweak { throw "broken" }
            Invoke-TweakGroup -Group "System" -Unattended | Should -Be 1
            Should -Invoke Set-EdgeBackgroundTweak -Times 1 -Exactly
        }

        It "Ends with 1 when the profile for new accounts cannot be loaded or stays loaded" {
            Mock Mount-DefaultUserHive { $false }
            Invoke-TweakGroup -Group "Privacy" -Unattended | Should -Be 1
            Mock Mount-DefaultUserHive { $true }
            Mock Dismount-DefaultUserHive { $false }
            Invoke-TweakGroup -Group "Privacy" -Unattended | Should -Be 1
        }

        It "Previews every setting with WhatIf and creates no session" {
            foreach ($command in $tweakCommands) { Mock $command { throw "a preview must use WhatIf" } -ParameterFilter { -not $WhatIf } }
            Show-TweakPreview -Group "Privacy", "Shell", "System", "AI"
            foreach ($command in $tweakCommands) { Should -Invoke $command }
            Should -Invoke New-TransactionSession -Times 0 -Exactly
            Should -Invoke Mount-DefaultUserHive -Times 0 -Exactly
        }
    }

    Context "Undo" {
        BeforeEach {
            Mock Get-DebloatBackup { @() }
            Mock Get-DebloatSession { [PSCustomObject]@{ SessionId = "only"; Time = (Get-Date); ChangeCount = 3; Categories = @("Privacy"); Reverted = $false; RemovedAppCount = 0 } }
            Mock Undo-DebloatSession { [PSCustomObject]@{ Path = "p"; Name = "n"; Category = "Privacy"; Status = "Restored" } }
            Mock Undo-AllDebloatSession { [PSCustomObject]@{ Path = "p"; Name = "n"; Category = "Privacy"; Status = "Error: denied" } }
        }

        It "Works with exactly one session" {
            $answers.Enqueue("1"); $answers.Enqueue("Y")
            Invoke-UndoMenu | Should -Be 0
            Should -Invoke Undo-DebloatSession -Times 1 -Exactly -ParameterFilter { $SessionId -eq "only" -and -not $WhatIf }
        }

        It "Previews without rights and without a question" {
            Mock Test-Administrator { $false }
            $answers.Enqueue("p1")
            Invoke-UndoMenu | Should -Be 0
            Should -Invoke Undo-DebloatSession -Times 1 -Exactly -ParameterFilter { $WhatIf }
        }

        It "Undoes nothing without a yes" {
            $answers.Enqueue("1"); $answers.Enqueue("N")
            Invoke-UndoMenu | Should -Be 2
            Should -Invoke Undo-DebloatSession -Times 0 -Exactly
        }

        It "Counts errors as errors" {
            $answers.Enqueue("A"); $answers.Enqueue("Y")
            Invoke-UndoMenu | Should -Be 1
            Should -Invoke Write-DebloatLog -ParameterFilter { $Message -like "Undo: 0 restored*1 failed." }
        }

        It "Restores one old snapshot" {
            Mock Get-DebloatSession { @() }
            Mock Get-DebloatBackup { [PSCustomObject]@{ FileName = "a.json"; FilePath = "x:\a.json"; LastModified = "today" } }
            Mock Restore-RegistrySnapshot { [PSCustomObject]@{ Path = "p"; Name = "n"; Status = "Restored" } }
            foreach ($answer in @("S", "1", "Y")) { $answers.Enqueue($answer) }
            Invoke-UndoMenu | Should -Be 0
            Should -Invoke Restore-RegistrySnapshot -Times 1 -Exactly -ParameterFilter { $SnapshotPath -eq "x:\a.json" }
        }
    }

    Context "Apps" {
        It "Reads list numbers safely" {
            @(ConvertTo-Selection -Text "1, 3;3 9 x" -Count 3) | Should -Be @(0, 2)
            @(ConvertTo-Selection -Text "a" -Count 2) | Should -Be @(0, 1)
            @(ConvertTo-Selection -Text "" -Count 2).Count | Should -Be 0
        }

        It "Option 7 registers the chosen app only" {
            Mock Restore-DefaultApp { [PSCustomObject]@{ AppId = $AppId; Status = "Error"; Message = "m" } }
            $answers.Enqueue("4")
            Invoke-RegisterMenu | Should -Be 1
            Should -Invoke Restore-DefaultApp -Times 1 -Exactly
            Should -Invoke Restore-DefaultApp -Times 1 -Exactly -ParameterFilter { $AppId -eq "Microsoft.WindowsCalculator" }
        }

        It "Option 9 offers a single removed app" {
            Mock Install-CommonWindowsApp { throw "must not be reached" }
            Mock Get-ReinstallableApp { [PSCustomObject]@{ DisplayName = "To Do"; PackageFamilyName = "Microsoft.Todos_8wekyb3d8bbwe"; StoreId = "9NBLGGH5R558" } }
            Mock Restore-RemovedApp { [PSCustomObject]@{ Status = "Success"; Message = "m" } }
            $answers.Enqueue("R"); $answers.Enqueue("1")
            Invoke-ReinstallMenu | Should -Be 0
            Should -Invoke Restore-RemovedApp -Times 1 -Exactly
        }
    }

    Context "Menu" {
        BeforeEach { Mock Show-Header {} }

        It "Returns one exit code for <Choice>" -ForEach @(
            @{ Choice = "Q"; Expected = 0 }
            @{ Choice = "2"; Expected = 0 }
            @{ Choice = "3"; Expected = 0 }
            @{ Choice = "8"; Expected = 2 }
        ) {
            $answers.Enqueue($Choice)
            @(Show-Menu) | Should -Be @($Expected)
            Should -Invoke Restart-ShellExplorer -Times $(if ($Choice -eq "3") { 1 } else { 0 }) -Exactly
        }

        It "Does not restart Explorer when nothing was changed" {
            Mock Test-Administrator { $false }
            $answers.Enqueue("3")
            Show-Menu | Should -Be 5
            Should -Invoke Restart-ShellExplorer -Times 0 -Exactly
        }
    }
}
