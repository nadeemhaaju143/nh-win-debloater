[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '')]
param()

BeforeAll {
    $projectRoot = Split-Path -Parent $PSScriptRoot
    $corePath = Join-Path $projectRoot "src\Core"
    $presetsPath = Join-Path $projectRoot "src\Presets"

    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

    Import-Module (Join-Path $corePath "AppManager.psm1") -Force
    Import-Module (Join-Path $corePath "PrivacySearch.psm1") -Force
    Import-Module (Join-Path $corePath "ShellCustomization.psm1") -Force
    Import-Module (Join-Path $corePath "SystemTweaks.psm1") -Force
    Import-Module (Join-Path $corePath "ExecutionLog.psm1") -Force
    Import-Module (Join-Path $corePath "PreflightValidator.psm1") -Force
    Import-Module (Join-Path $corePath "TransactionJournal.psm1") -Force
    Import-Module (Join-Path $corePath "RollbackEngine.psm1") -Force
    Import-Module (Join-Path $corePath "RegistryProvider.psm1") -Force
    Import-Module (Join-Path $corePath "ServiceProvider.psm1") -Force
    Import-Module (Join-Path $corePath "TaskProvider.psm1") -Force
}

Describe "AppManager Module" {
    It "Loads protected system apps list" {
        $protected = Get-ProtectedApp -PresetsPath $presetsPath
        $protected.Count | Should -BeGreaterThan 0
        $protected | Should -Contain "Microsoft.WindowsStore"
    }

    It "Correctly identifies protected vs non-protected apps" {
        (Test-IsProtectedApp -AppId "Microsoft.WindowsStore" -PresetsPath $presetsPath) | Should -BeTrue
        (Test-IsProtectedApp -AppId "Microsoft.SecHealthUI" -PresetsPath $presetsPath) | Should -BeTrue
        (Test-IsProtectedApp -AppId "Clipchamp.Clipchamp" -PresetsPath $presetsPath) | Should -BeFalse
    }

    It "Loads presets cleanly" {
        $defaultPreset = Get-DebloatPreset -PresetName "Default" -PresetsPath $presetsPath
        $defaultPreset.Count | Should -BeGreaterThan 85

        $minimalPreset = Get-DebloatPreset -PresetName "Minimal" -PresetsPath $presetsPath
        $minimalPreset.Count | Should -BeGreaterThan 0

        $deepPreset = Get-DebloatPreset -PresetName "Deep" -PresetsPath $presetsPath
        $deepPreset.Count | Should -BeGreaterThan 100

        # Category Slices for Power-User Selection
        $oemApps = @($deepPreset | Where-Object { -not ($_.AppId -like "Microsoft.*") })
        $oemApps.Count | Should -BeGreaterThan 0

        $xboxApps = @($deepPreset | Where-Object { $_.AppId -like "*Xbox*" -or $_.AppId -like "*Gaming*" })
        $xboxApps.Count | Should -BeGreaterThan 0

        $mediaApps = @($deepPreset | Where-Object { $_.AppId -like "*BingNews*" -or $_.AppId -like "*Clipchamp*" -or $_.AppId -like "*Photos*" })
        $mediaApps.Count | Should -BeGreaterThan 0
    }

    It "Combines multi-select categories into deduplicated AppId collection" {
        $recPreset = Get-DebloatPreset -PresetName "Default" -PresetsPath $presetsPath
        $minPreset = Get-DebloatPreset -PresetName "Minimal" -PresetsPath $presetsPath
        $deepPreset = Get-DebloatPreset -PresetName "Deep" -PresetsPath $presetsPath

        $combinedMap = @{}
        foreach ($app in $recPreset) { $combinedMap[$app.AppId] = $app }
        foreach ($app in $minPreset) { $combinedMap[$app.AppId] = $app }
        foreach ($app in $deepPreset) { $combinedMap[$app.AppId] = $app }

        $combinedMap.Keys.Count | Should -BeGreaterOrEqual $recPreset.Count
        $combinedMap.ContainsKey("Microsoft.BingNews") | Should -BeTrue
    }

    It "Skips protected packages during removal" {
        $result = Remove-DebloatApp -AppIdList @("Microsoft.WindowsStore") -PresetsPath $presetsPath
        $result.Status | Should -Be "SkippedProtected"
    }
}

Describe "PrivacySearch Module" {
    It "Retrieves privacy status correctly" {
        $settings = Get-PrivacySetting
        $settings.Count | Should -Be 6
        $settings.Id | Should -Contain "DisableTelemetry"
        $settings.Id | Should -Contain "DisableCopilot"
    }

    It "Executes WhatIf preview safely" {
        $res = Set-PrivacySetting -SettingId "DisableTelemetry" -WhatIf
        $res.Count | Should -BeGreaterThan 0
        $res[0].Status | Should -Be "Preview"
    }
}

Describe "ShellCustomization Module" {
    It "Retrieves shell settings accurately" {
        $shell = Get-ShellSetting
        $shell.Count | Should -BeGreaterThan 5
        $shell.Id | Should -Contain "TaskbarAlignment"
        $shell.Id | Should -Contain "ShowFileExtensions"
    }

    It "Executes shell setting WhatIf preview safely" {
        $res = Set-ShellSetting -SettingId "ShowFileExtensions" -WhatIf
        $res[0].Status | Should -Be "Preview"

        $resHighlights = Set-ShellSetting -SettingId "HideSearchHighlights" -WhatIf
        $resHighlights[0].Status | Should -Be "Preview"

        $resCompact = Set-ShellSetting -SettingId "ShowCompactExplorer" -WhatIf
        $resCompact[0].Status | Should -Be "Preview"

        $resSnap = Set-ShellSetting -SettingId "DisableSnapFlyout" -WhatIf
        $resSnap[0].Status | Should -Be "Preview"

        $resGallery = Set-ShellSetting -SettingId "HideGalleryNav" -WhatIf
        $resGallery[0].Status | Should -Be "Preview"
    }
}

Describe "SystemTweaks Module" {
    It "Executes consumer features WhatIf safely" {
        $res = Set-ConsumerFeatureTweak -Disable $true -WhatIf
        $res[0].Status | Should -Be "Preview"
    }

    It "Executes classic context menu WhatIf safely" {
        $res = Set-ClassicContextMenuTweak -EnableClassic $true -WhatIf
        $res.Status | Should -Be "Preview"
    }

    It "Executes mouse precision WhatIf safely" {
        $res = Set-MousePrecisionTweak -DisableAcceleration $true -WhatIf
        $res[0].Status | Should -Be "Preview"
    }

    It "Executes sticky keys WhatIf safely" {
        $res = Set-StickyKeysTweak -DisableShortcut $true -WhatIf
        $res.Status | Should -Be "Preview"
    }

    It "Executes fast startup WhatIf safely" {
        $res = Set-FastStartupTweak -DisableFastStartup $true -WhatIf
        $res.Status | Should -Be "Preview"
    }

    It "Executes storage sense WhatIf safely" {
        $res = Set-StorageSenseTweak -DisableStorageSense $true -WhatIf
        $res.Status | Should -Be "Preview"
    }

    It "Executes optional feature WhatIf safely" {
        $resSandbox = Set-OptionalFeatureState -FeatureId "WindowsSandbox" -Enable $true -WhatIf
        $resSandbox.Status | Should -Be "Preview"

        $resWSL = Set-OptionalFeatureState -FeatureId "WSL" -Enable $true -WhatIf
        $resWSL.Status | Should -Be "Preview"
    }

    It "Executes GameDVR WhatIf safely" {
        $res = Set-GameDVRPlaybackTweak -DisableGameDVR $true -WhatIf
        $res[0].Status | Should -Be "Preview"
    }

    It "Executes DeliveryOptimization WhatIf safely" {
        $res = Set-DeliveryOptimizationTweak -DisableP2P $true -WhatIf
        $res[0].Status | Should -Be "Preview"
    }

    It "Executes TelemetryService WhatIf safely" {
        $res = Set-TelemetryServiceTweak -DisableServices $true -WhatIf
        $res[0].Status | Should -Be "Preview"
    }

    It "Executes StartMenuRecommended WhatIf safely" {
        $res = Set-StartMenuRecommendedTweak -HideRecommended $true -WhatIf
        $res[0].Status | Should -Be "Preview"
    }

    It "Executes EdgeBackground WhatIf safely" {
        $res = Set-EdgeBackgroundTweak -DisableEdgeBackground $true -WhatIf
        $res[0].Status | Should -Be "Preview"
    }

    It "Executes TelemetryScheduledTasks WhatIf safely" {
        $res = Set-TelemetryScheduledTasksTweak -DisableTasks $true -WhatIf
        $res[0].Status | Should -Be "Preview"
    }

    It "Executes HibernationStorage WhatIf safely" {
        $res = Set-HibernationStorageTweak -DisableHibernation $true -WhatIf
        $res.Status | Should -Be "Preview"
    }

    It "Executes Multitasking WhatIf safely" {
        $res = Set-MultitaskingTweak -DisableSnapSuggestions $true -WhatIf
        $res[0].Status | Should -Be "Preview"
    }

    It "Executes Copilot AI WhatIf safely" {
        $res = Set-CopilotAITweak -DisableCopilot $true -WhatIf
        $res.Count | Should -BeGreaterThan 0
        $res[0].Status | Should -Be "Preview"
    }

    It "Executes Windows Recall & Snapshots WhatIf safely" {
        $res = Set-RecallAITweak -DisableRecall $true -WhatIf
        $res.Count | Should -BeGreaterThan 0
        $res[0].Status | Should -Be "Preview"
    }

    It "Executes App AI (Edge, Paint, Notepad) WhatIf safely" {
        $res = Set-ApplicationAITweak -DisableEdgeAI $true -DisablePaintAI $true -DisableNotepadAI $true -WhatIf
        $res.Count | Should -BeGreaterThan 0
        $res[0].Status | Should -Be "Preview"
    }

    It "Executes SettingsHome WhatIf safely" {
        $res = Set-SettingsHomeTweak -DisableHomeRecommendations $true -WhatIf
        $res.Count | Should -Be 4
        ($res | Where-Object { $_.Status -eq "Preview" }).Count | Should -Be 4
    }

    It "Evaluates LOW / SAFE impact when only safe tweaks are selected" {
        $impact = Get-DebloatSafetyImpact -AppCount 84 -TweakFlags @{ Telemetry = $true; ClassicContextMenu = $true; GameDVR = $true }
        $impact.Rating | Should -Be "LOW / SAFE"
        $impact.Level | Should -Be "Safe"
        $impact.TotalCount | Should -Be 87
    }

    It "Evaluates MODERATE / CAUTION impact when caution tweaks are selected" {
        $impact = Get-DebloatSafetyImpact -AppCount 84 -TweakFlags @{ Telemetry = $true; Hibernation = $true }
        $impact.Rating | Should -Be "MODERATE / CAUTION"
        $impact.Level | Should -Be "Moderate"
    }

    It "Evaluates HIGH IMPACT when system virtualization tweaks are selected" {
        $impact = Get-DebloatSafetyImpact -AppCount 84 -TweakFlags @{ Telemetry = $true; WindowsSandbox = $true }
        $impact.Rating | Should -Be "HIGH IMPACT"
        $impact.Level | Should -Be "High"
    }

    It "Executes Mount-DefaultUserHive and Dismount-DefaultUserHive in WhatIf preview safely" {
        $mountRes = Mount-DefaultUserHive -WhatIf
        $mountRes | Should -BeTrue

        $dismountRes = Dismount-DefaultUserHive -WhatIf
        $dismountRes | Should -BeTrue
    }
}

Describe "ExecutionLog Module" {
    It "Initializes log file without error" {
        $logPath = Initialize-DebloatLogger
        (Test-Path $logPath) | Should -BeTrue
    }

    It "Initializes log file with dynamic version header" {
        $testLogDir = Join-Path $env:TEMP "NHWinDebloater_LogTest"
        if (Test-Path $testLogDir) { Remove-Item -Path $testLogDir -Recurse -Force }
        $logPath = Initialize-DebloatLogger -LogDirectory $testLogDir -Version "0.5.3"
        (Test-Path $logPath) | Should -BeTrue
        $content = Get-Content -Path $logPath -Raw
        $content | Should -Match "=== NH Win Debloater v0.5.3 Session Initialized:"
        Remove-Item -Path $testLogDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    It "Suppresses duplicate Session Initialized lines within 10 seconds" {
        $testLogDir = Join-Path $env:TEMP "NHWinDebloater_LogDedupTest"
        if (Test-Path $testLogDir) { Remove-Item -Path $testLogDir -Recurse -Force }
        $logPath = Initialize-DebloatLogger -LogDirectory $testLogDir -Version "0.5.3"
        $null = Initialize-DebloatLogger -LogDirectory $testLogDir -Version "0.5.3"
        $lines = Get-Content -Path $logPath | Where-Object { $_ -match "=== NH Win Debloater" }
        @($lines).Count | Should -Be 1
        Remove-Item -Path $testLogDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    It "Persists structured log entries to file via Write-DebloatLog" {
        $testLogDir = Join-Path $env:TEMP "NHWinDebloater_WriteLogTest"
        if (Test-Path $testLogDir) { Remove-Item -Path $testLogDir -Recurse -Force }
        $null = Initialize-DebloatLogger -LogDirectory $testLogDir -Version "0.5.3"
        Write-DebloatLog -Message "Test Information Event" -Level "INFO" -NoConsole
        Write-DebloatLog -Message "Test Success Event" -Level "SUCCESS" -NoConsole
        Write-DebloatLog -Message "Test Warning Event" -Level "WARN" -NoConsole
        Write-DebloatLog -Message "Test Error Event" -Level "ERROR" -NoConsole
        Write-DebloatLog -Message "Test Preview Event" -Level "PREVIEW" -NoConsole

        $logPath = Join-Path $testLogDir "NHWinDebloater.log"
        $content = Get-Content -Path $logPath -Raw
        $content | Should -Match "\[INFO\] Test Information Event"
        $content | Should -Match "\[SUCCESS\] Test Success Event"
        $content | Should -Match "\[WARN\] Test Warning Event"
        $content | Should -Match "\[ERROR\] Test Error Event"
        $content | Should -Match "\[PREVIEW\] Test Preview Event"
        Remove-Item -Path $testLogDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    It "Executes DryRun without running script block" {
        $res = Invoke-DebloatAction -ActionName "Test Action" -DryRun -ScriptBlock { throw "Should not run" }
        $res.Status | Should -Be "Preview"
    }
}

Describe "Entrypoint Bootstrapper & Path Resolution" {
    It "Resolves AppController path to src\UI without path doubling" {
        $coreDir = Join-Path $projectRoot "src\Core"
        $srcDir = Split-Path -Parent $coreDir
        $resolvedProjectRoot = Split-Path -Parent $srcDir
        $uiDir = Join-Path $srcDir "UI"
        $appController = Join-Path $uiDir "AppController.ps1"

        $appController | Should -Not -Match "\\src\\src\\UI"
        $resolvedProjectRoot | Should -Be $projectRoot
        (Test-Path $appController) | Should -BeTrue
    }

    It "Ensures Run.bat contains -STA flag for WPF compatibility" {
        $runBatPath = Join-Path $projectRoot "Run.bat"
        (Test-Path $runBatPath) | Should -BeTrue
        $batContent = Get-Content $runBatPath -Raw
        $batContent | Should -Match "-STA"
    }

    It "Executes Entrypoint in -DryRun mode cleanly" {
        $entrypointPath = Join-Path $projectRoot "src\Core\Entrypoint.ps1"
        (Test-Path $entrypointPath) | Should -BeTrue
        $res = powershell -NoProfile -ExecutionPolicy Bypass -File $entrypointPath -DryRun
        $LASTEXITCODE | Should -Be 0
    }

    It "Executes Entrypoint in -CLI mode cleanly" {
        $entrypointPath = Join-Path $projectRoot "src\Core\Entrypoint.ps1"
        (Test-Path $entrypointPath) | Should -BeTrue
        "Q" | powershell -NoProfile -ExecutionPolicy Bypass -File $entrypointPath -CLI
        $LASTEXITCODE | Should -Be 0
    }

    It "Dot-sources AppController.ps1 cleanly without InvalidOperationException" {
        $appController = Join-Path $projectRoot "src\UI\AppController.ps1"
        (Test-Path $appController) | Should -BeTrue
        $res = powershell -NoProfile -Command ". '$appController'; if (Get-Command Show-DebloaterWindow -ErrorAction SilentlyContinue) { 'Loaded' }"
        $res | Should -Match "Loaded"
        $LASTEXITCODE | Should -Be 0
    }

    It "Validates Get-NHWinDebloater.ps1 syntax, parameters, and function-wrapped bootstrap" {
        $bootstrapperPath = Join-Path $projectRoot "Get-NHWinDebloater.ps1"
        (Test-Path $bootstrapperPath) | Should -BeTrue
        $content = Get-Content $bootstrapperPath -Raw
        $content | Should -Match 'function\s+Invoke-NHWinDebloaterBootstrap'
        $content | Should -Match '\[switch\]\$DryRun'
        $content | Should -Match '\[switch\]\$CLI'
        $content | Should -Match '\[switch\]\$Silent'
        $content | Should -Match '-STA'
        $content | Should -Match 'Invoke-NHWinDebloaterBootstrap\s+@args'
    }

    It "Verifies Get-NHWinDebloater.ps1 compiles via [ScriptBlock]::Create and AST parser with 0 errors" {
        $bootstrapperPath = Join-Path $projectRoot "Get-NHWinDebloater.ps1"
        $content = Get-Content $bootstrapperPath -Raw

        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($content, [ref]$tokens, [ref]$errors)
        $errors.Count | Should -Be 0
        $ast | Should -Not -BeNullOrEmpty

        $sb = [ScriptBlock]::Create($content)
        $sb | Should -Not -BeNullOrEmpty
    }

    It "Verifies Get-NHWinDebloater.ps1 has no top-level param block to prevent Invoke-Expression parse errors" {
        $bootstrapperPath = Join-Path $projectRoot "Get-NHWinDebloater.ps1"
        $content = Get-Content $bootstrapperPath -Raw

        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($content, [ref]$tokens, [ref]$errors)
        $ast.ParamBlock | Should -BeNullOrEmpty
    }

    It "Validates install.ps1 wrapper syntax and parameters" {
        $installPath = Join-Path $projectRoot "install.ps1"
        (Test-Path $installPath) | Should -BeTrue
        $content = Get-Content $installPath -Raw
        $content | Should -Match "Get-NHWinDebloater\.ps1"
        $content | Should -Match "finally"
    }

    It "Verifies install.ps1 compiles via [ScriptBlock]::Create and AST parser with 0 errors" {
        $installPath = Join-Path $projectRoot "install.ps1"
        $content = Get-Content $installPath -Raw

        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($content, [ref]$tokens, [ref]$errors)
        $errors.Count | Should -Be 0

        $sb = [ScriptBlock]::Create($content)
        $sb | Should -Not -BeNullOrEmpty
    }

    It "Validates run.ps1 root launcher syntax and parameter forwarding" {
        $runPath = Join-Path $projectRoot "run.ps1"
        (Test-Path $runPath) | Should -BeTrue
        $content = Get-Content $runPath -Raw
        $content | Should -Match '\[switch\]\$DryRun'
        $content | Should -Match '\[switch\]\$CLI'
        $content | Should -Match '\[switch\]\$Silent'
        $content | Should -Match "Get-NHWinDebloater\.ps1"
        $content | Should -Match "finally"
    }

    It "Verifies run.ps1 compiles via [ScriptBlock]::Create and AST parser with 0 errors" {
        $runPath = Join-Path $projectRoot "run.ps1"
        $content = Get-Content $runPath -Raw

        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($content, [ref]$tokens, [ref]$errors)
        $errors.Count | Should -Be 0

        $sb = [ScriptBlock]::Create($content)
        $sb | Should -Not -BeNullOrEmpty
    }

    It "Verifies Get-NHWinDebloater.ps1, run.ps1, and install.ps1 have NO UTF-8 BOM" {
        $entrypointFiles = @("Get-NHWinDebloater.ps1", "run.ps1", "install.ps1")
        foreach ($file in $entrypointFiles) {
            $filePath = Join-Path $projectRoot $file
            (Test-Path $filePath) | Should -BeTrue
            $bytes = [System.IO.File]::ReadAllBytes($filePath)
            $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
            $hasBom | Should -BeFalse -Because "$file must be UTF-8 without BOM so Invoke-Expression and Invoke-RestMethod do not parse the leading comment block as commands"
        }
    }
}

Describe "UI Motion & Vector Icon Architecture" {
    It "Loads MainWindow.xaml with all crisp vector icon geometries" {
        $xamlPath = Join-Path $projectRoot "src\UI\MainWindow.xaml"
        (Test-Path $xamlPath) | Should -BeTrue
        $xamlContent = Get-Content $xamlPath -Raw
        $reader = [System.Xml.XmlReader]::Create([System.IO.StringReader]::new($xamlContent))
        $win = $null
        try {
            $win = [System.Windows.Markup.XamlReader]::Load($reader)
        } finally {
            $reader.Close()
        }
        $win | Should -Not -BeNullOrEmpty
        $win.Resources.Contains("IconAppGrid") | Should -BeTrue
        $win.Resources.Contains("IconShieldLock") | Should -BeTrue
        $win.Resources.Contains("IconDesktopExplorer") | Should -BeTrue
        $win.Resources.Contains("IconGamepadGaming") | Should -BeTrue
        $win.Resources.Contains("IconSettingsExtras") | Should -BeTrue
        $win.Resources.Contains("IconSparklesAI") | Should -BeTrue
        $win.Resources.Contains("IconLayersFeatures") | Should -BeTrue
        $win.Resources.Contains("IconCheckCircle") | Should -BeTrue
        $win.Resources.Contains("IconAlertTriangle") | Should -BeTrue
        $win.Resources.Contains("IconAlertOctagon") | Should -BeTrue
    }

    It "Verifies presence of dynamic counter and live impact badge elements in XAML" {
        $xamlPath = Join-Path $projectRoot "src\UI\MainWindow.xaml"
        $xamlContent = Get-Content $xamlPath -Raw
        $reader = [System.Xml.XmlReader]::Create([System.IO.StringReader]::new($xamlContent))
        $win = $null
        try {
            $win = [System.Windows.Markup.XamlReader]::Load($reader)
        } finally {
            $reader.Close()
        }
        $win.FindName("TxtGlobalSelectionSummary") | Should -Not -BeNullOrEmpty
        $win.FindName("BadgeLiveImpact") | Should -Not -BeNullOrEmpty
        $win.FindName("TxtStage3Summary") | Should -Not -BeNullOrEmpty
        $win.FindName("BadgeStage3Impact") | Should -Not -BeNullOrEmpty
        $win.FindName("TxtTabAppsCount") | Should -Not -BeNullOrEmpty
        $win.FindName("TxtTabPrivacyCount") | Should -Not -BeNullOrEmpty
        $win.FindName("TxtTabShellCount") | Should -Not -BeNullOrEmpty
        $win.FindName("TxtTabGamingCount") | Should -Not -BeNullOrEmpty
        $win.FindName("TxtTabExtrasCount") | Should -Not -BeNullOrEmpty
        $win.FindName("TxtTabAICount") | Should -Not -BeNullOrEmpty
    }

    It "Verifies presence of profile export/import, snapshot rollback, and reinstall modal controls" {
        $xamlPath = Join-Path $projectRoot "src\UI\MainWindow.xaml"
        $xamlContent = Get-Content $xamlPath -Raw
        $reader = [System.Xml.XmlReader]::Create([System.IO.StringReader]::new($xamlContent))
        $win = $null
        try {
            $win = [System.Windows.Markup.XamlReader]::Load($reader)
        } finally {
            $reader.Close()
        }
        $win.FindName("BtnActionLoadProfile") | Should -Not -BeNullOrEmpty
        $win.FindName("BtnActionSaveProfile") | Should -Not -BeNullOrEmpty
        $win.FindName("BtnActionReinstallApps") | Should -Not -BeNullOrEmpty
        $win.FindName("BtnStage5ReinstallApps") | Should -Not -BeNullOrEmpty
        $win.FindName("CboRegistrySnapshots") | Should -Not -BeNullOrEmpty
        $win.FindName("BtnPreviewSnapshot") | Should -Not -BeNullOrEmpty
        $win.FindName("BtnRestoreSnapshot") | Should -Not -BeNullOrEmpty
        $win.FindName("TxtRestoreStatus") | Should -Not -BeNullOrEmpty
        $win.FindName("ModalReinstallApps") | Should -Not -BeNullOrEmpty
        $win.FindName("BtnExecuteReinstallApps") | Should -Not -BeNullOrEmpty
        $win.FindName("TxtReinstallLog") | Should -Not -BeNullOrEmpty
    }

    It "Verifies presence of multi-select CheckBox dropdowns and advanced parity tweaks across all tabs in XAML" {
        $xamlPath = Join-Path $projectRoot "src\UI\MainWindow.xaml"
        $xamlContent = Get-Content $xamlPath -Raw
        $reader = [System.Xml.XmlReader]::Create([System.IO.StringReader]::new($xamlContent))
        $win = $null
        try {
            $win = [System.Windows.Markup.XamlReader]::Load($reader)
        } finally {
            $reader.Close()
        }
        # Dropdown ToggleButtons
        $win.FindName("ToggleAppCategories") | Should -Not -BeNullOrEmpty
        $win.FindName("TogglePrivacyPresets") | Should -Not -BeNullOrEmpty
        $win.FindName("ToggleShellPresets") | Should -Not -BeNullOrEmpty
        $win.FindName("ToggleGamingPresets") | Should -Not -BeNullOrEmpty
        $win.FindName("ToggleExtrasPresets") | Should -Not -BeNullOrEmpty
        $win.FindName("ToggleAIPresets") | Should -Not -BeNullOrEmpty

        # Dropdown Preset CheckBoxes
        $win.FindName("ChkPrivTelemetry") | Should -Not -BeNullOrEmpty
        $win.FindName("ChkShellClean") | Should -Not -BeNullOrEmpty
        $win.FindName("ChkGamingDVR") | Should -Not -BeNullOrEmpty
        $win.FindName("ChkExtrasPromos") | Should -Not -BeNullOrEmpty
        $win.FindName("ChkAISystem") | Should -Not -BeNullOrEmpty

        # Advanced System Parity Tweaks
        $win.FindName("ChkLaunchToThisPC") | Should -Not -BeNullOrEmpty
        $win.FindName("ChkHideGalleryNav") | Should -Not -BeNullOrEmpty
        $win.FindName("ChkSnapFlyout") | Should -Not -BeNullOrEmpty
        $win.FindName("ChkSettingsHome") | Should -Not -BeNullOrEmpty

        # Pre-declared RenderTransform on Stages and TabStage2Controls
        $win.FindName("ViewStage1").RenderTransform | Should -Not -BeNullOrEmpty
        $win.FindName("ViewStage2").RenderTransform | Should -Not -BeNullOrEmpty
        $win.FindName("ViewStage3").RenderTransform | Should -Not -BeNullOrEmpty
        $win.FindName("ViewStage4").RenderTransform | Should -Not -BeNullOrEmpty
        $win.FindName("ViewStage5").RenderTransform | Should -Not -BeNullOrEmpty
        $win.FindName("TabStage2Controls").RenderTransform | Should -Not -BeNullOrEmpty
    }

    It "Verifies presence of top bar hardware specs, quick actions, and Selective Restore controls in XAML" {
        $xamlPath = Join-Path $projectRoot "src\UI\MainWindow.xaml"
        $xamlContent = Get-Content $xamlPath -Raw
        $reader = [System.Xml.XmlReader]::Create([System.IO.StringReader]::new($xamlContent))
        $win = $null
        try {
            $win = [System.Windows.Markup.XamlReader]::Load($reader)
        } finally {
            $reader.Close()
        }

        # Hardware specs and Quick Actions recovery shortcut
        $win.FindName("TxtHardwareSpecs") | Should -Not -BeNullOrEmpty
        $win.FindName("BtnActionRecoveryRollback") | Should -Not -BeNullOrEmpty
        $win.FindName("CmbLanguage") | Should -Not -BeNullOrEmpty
        $win.FindName("RadioScopeDefaultUser") | Should -Not -BeNullOrEmpty

        # Selective restore dropdown and controls
        $win.FindName("ToggleSelectiveRestore") | Should -Not -BeNullOrEmpty
        $win.FindName("TxtToggleSelectiveRestoreText") | Should -Not -BeNullOrEmpty
        $win.FindName("PopupSelectiveRestore") | Should -Not -BeNullOrEmpty
        $win.FindName("ChkRestoreScopeApps") | Should -Not -BeNullOrEmpty
        $win.FindName("ChkRestoreScopePrivacy") | Should -Not -BeNullOrEmpty
        $win.FindName("ChkRestoreScopeShell") | Should -Not -BeNullOrEmpty
        $win.FindName("ChkRestoreScopeGaming") | Should -Not -BeNullOrEmpty
        $win.FindName("ChkRestoreScopeAI") | Should -Not -BeNullOrEmpty
        $win.FindName("ChkRestoreScopeExtras") | Should -Not -BeNullOrEmpty
        $win.FindName("BtnRestoreScopeTweaksOnly") | Should -Not -BeNullOrEmpty
        $win.FindName("BtnRestoreScopeAppsOnly") | Should -Not -BeNullOrEmpty
        $win.FindName("BtnRestoreScopeAll") | Should -Not -BeNullOrEmpty
        $win.FindName("BtnRestoreScopeClear") | Should -Not -BeNullOrEmpty
        $win.FindName("BtnRestoreSelective") | Should -Not -BeNullOrEmpty
        $win.FindName("BtnRestoreSnapshot") | Should -Not -BeNullOrEmpty
    }
}

Describe "Custom Preset Profiles Export/Import" {
    BeforeAll {
        $tempProfilePath = Join-Path $env:TEMP "TestDebloatProfile.json"
    }

    AfterAll {
        if ($tempProfilePath -and (Test-Path $tempProfilePath)) {
            Remove-Item -Path $tempProfilePath -Force -ErrorAction SilentlyContinue
        }
    }

    It "Exports custom preset profile to JSON cleanly" {
        $apps = @("Microsoft.BingNews", "Microsoft.GetHelp", "Microsoft.ZuneVideo")
        $tweaks = @{
            Telemetry          = $true
            ClassicContextMenu = $true
            DisableCopilot     = $true
        }
        $res = Export-DebloatProfile -FilePath $tempProfilePath -ProfileName "Gaming Profile" -SelectedApps $apps -SelectedTweaks $tweaks -AppVersion "0.5"
        (Test-Path $res) | Should -BeTrue

        $jsonContent = Get-Content -Path $res -Raw | ConvertFrom-Json
        $jsonContent.ProfileName | Should -Be "Gaming Profile"
        $jsonContent.AppVersion | Should -Be "0.5"
        $jsonContent.SelectedApps.Count | Should -Be 3
        $jsonContent.SelectedTweaks.Telemetry | Should -BeTrue
    }

    It "Imports and validates custom preset profile safely" {
        $imported = Import-DebloatProfile -FilePath $tempProfilePath
        $imported.ProfileName | Should -Be "Gaming Profile"
        $imported.AppVersion | Should -Be "0.5"
        $imported.SelectedApps | Should -Contain "Microsoft.BingNews"
        $imported.SelectedTweaks["ClassicContextMenu"] | Should -BeTrue
    }

    It "Throws expected error on non-existent profile file" {
        { Import-DebloatProfile -FilePath "C:\NonExistent\Profile.json" } | Should -Throw
    }
}

Describe "Registry Snapshot & Rollback Engine" {
    BeforeAll {
        $tempBackupDir = Join-Path $env:TEMP "NHWinDebloaterTestBackups"
        if (-not (Test-Path $tempBackupDir)) {
            New-Item -Path $tempBackupDir -ItemType Directory -Force | Out-Null
        }
        $tempSnapshotPath = Join-Path $tempBackupDir "RegistrySnapshot_20261121_120000.json"
        $sampleSnapshot = @(
            @{ Path = "HKCU:\Software\NHWinDebloaterTest"; Name = "TestTweak"; Value = 1 }
        )
        $sampleSnapshot | ConvertTo-Json | Set-Content -Path $tempSnapshotPath -Encoding UTF8
    }

    AfterAll {
        if ($tempBackupDir -and (Test-Path $tempBackupDir)) {
            Remove-Item -Path $tempBackupDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "Discovers existing registry backup snapshots" {
        $backups = @(Get-DebloatBackup -BackupDirectory $tempBackupDir)
        $backups | Should -Not -BeNullOrEmpty
        $backups.Count | Should -BeGreaterOrEqual 1
    }

    It "Executes Restore-RegistrySnapshot in WhatIf preview mode safely" {
        $results = @(Restore-RegistrySnapshot -SnapshotPath $tempSnapshotPath -WhatIf)
        $results.Count | Should -Be 1
        $results[0].Status | Should -Be "Preview"
    }

    It "Verifies Stage 5 ComboBox item formatting with date, filename, and size" {
        $backups = @(Get-DebloatBackup -BackupDirectory $tempBackupDir)
        $backups.Count | Should -BeGreaterOrEqual 1
        $b = $backups[0]
        $formatted = "$($b.LastModified) - $($b.FileName) ($($b.SizeKb) KB)"
        $formatted | Should -Match "RegistrySnapshot_.*\.json"
        $formatted | Should -Match "KB\)"

        $cboItem = [System.Windows.Controls.ComboBoxItem]::new()
        $cboItem.Content = $formatted
        $cboItem.Tag = $b
        $cboItem.Content | Should -Be $formatted
        $cboItem.Tag.FileName | Should -Be $b.FileName
    }

    It "Filters snapshot restoration accurately by category" {
        $multiCatSnapshotPath = Join-Path $tempBackupDir "MultiCatSnapshot.json"
        $multiData = @(
            @{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection"; Name = "AllowTelemetry"; Value = 1 }
            @{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"; Name = "HideFileExt"; Value = 1 }
            @{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR"; Name = "AppCaptureEnabled"; Value = 1 }
            @{ Path = "HKCU:\Software\Policies\Microsoft\Windows\WindowsAI"; Name = "DisableAIDataAnalysis"; Value = 0 }
            @{ Path = "HKCU:\Control Panel\Accessibility\StickyKeys"; Name = "Flags"; Value = "510" }
        )
        $multiData | ConvertTo-Json | Set-Content -Path $multiCatSnapshotPath -Encoding UTF8

        # Test Privacy only
        $privResults = @(Restore-RegistrySnapshot -SnapshotPath $multiCatSnapshotPath -Categories @("Privacy") -WhatIf)
        $privResults.Count | Should -Be 1
        $privResults[0].Category | Should -Be "Privacy"

        # Test Shell and Gaming
        $shellGamingResults = @(Restore-RegistrySnapshot -SnapshotPath $multiCatSnapshotPath -Categories @("Shell", "Gaming") -WhatIf)
        $shellGamingResults.Count | Should -Be 2
        ($shellGamingResults.Category) | Should -Contain "Shell"
        ($shellGamingResults.Category) | Should -Contain "Gaming"

        # Test AI only
        $aiResults = @(Restore-RegistrySnapshot -SnapshotPath $multiCatSnapshotPath -Categories @("AI") -WhatIf)
        $aiResults.Count | Should -Be 1
        $aiResults[0].Category | Should -Be "AI"

        # Test All or Omitted categories
        $allResults = @(Restore-RegistrySnapshot -SnapshotPath $multiCatSnapshotPath -WhatIf)
        $allResults.Count | Should -Be 5
    }
}

Describe "App Reinstall Helper Engine" {
    It "Generates WhatIf preview for Microsoft Store" {
        $res = Install-CommonWindowsApp -AppName "Store" -WhatIf
        $res.AppName | Should -Be "Store"
        $res.Status | Should -Be "Preview"
    }

    It "Generates WhatIf preview for Calculator, Notepad, Paint, Photos, Terminal" {
        $apps = @("Calculator", "Notepad", "Paint", "Photos", "Terminal")
        foreach ($app in $apps) {
            $res = Install-CommonWindowsApp -AppName $app -WhatIf
            $res.AppName | Should -Be $app
            $res.Status | Should -Be "Preview"
        }
    }
}

Describe "Post-Exit Temp & Session Cleanup" {
    BeforeAll {
        $testTempSandbox = Join-Path $env:TEMP "NHWinDebloater_UnitTest_Sandbox"
        if (-not (Test-Path $testTempSandbox)) {
            New-Item -Path $testTempSandbox -ItemType Directory -Force | Out-Null
        }
        $dummyFile = Join-Path $testTempSandbox "dummy_payload.tmp"
        Set-Content -Path $dummyFile -Value "Test temporary artifact" -Encoding UTF8

        # Create simulated protected backup directory
        $testProtectedBackups = Join-Path $env:LOCALAPPDATA "NHWinDebloater\Backups"
        if (-not (Test-Path $testProtectedBackups)) {
            New-Item -Path $testProtectedBackups -ItemType Directory -Force | Out-Null
        }
        $testSnapshotFile = Join-Path $testProtectedBackups "RegistrySnapshot_KeepMe.json"
        Set-Content -Path $testSnapshotFile -Value "{}" -Encoding UTF8
    }

    AfterAll {
        $testTempSandbox = Join-Path $env:TEMP "NHWinDebloater_UnitTest_Sandbox"
        if ($testTempSandbox -and (Test-Path $testTempSandbox)) {
            Remove-Item -Path $testTempSandbox -Recurse -Force -ErrorAction SilentlyContinue
        }
        $testProtectedBackups = Join-Path $env:LOCALAPPDATA "NHWinDebloater\Backups"
        $testSnapshotFile = Join-Path $testProtectedBackups "RegistrySnapshot_KeepMe.json"
        if (Test-Path $testSnapshotFile) {
            Remove-Item -Path $testSnapshotFile -Force -ErrorAction SilentlyContinue
        }
    }

    It "Cleans up transient sandbox folder in temporary directory" {
        $testTempSandbox = Join-Path $env:TEMP "NHWinDebloater_UnitTest_Sandbox"
        (Test-Path $testTempSandbox) | Should -BeTrue
        $removed = Clear-DebloatTempSession -TempRoot $env:TEMP
        (Test-Path $testTempSandbox) | Should -BeFalse
    }

    It "Strictly preserves %LOCALAPPDATA%\NHWinDebloater\Backups during cleanup" {
        $testProtectedBackups = Join-Path $env:LOCALAPPDATA "NHWinDebloater\Backups"
        $testSnapshotFile = Join-Path $testProtectedBackups "RegistrySnapshot_KeepMe.json"
        (Test-Path $testProtectedBackups) | Should -BeTrue
        (Test-Path $testSnapshotFile) | Should -BeTrue

        # Run cleanup again
        $null = Clear-DebloatTempSession -TempRoot $env:TEMP

        # Ensure backup folder and snapshot file are 100% untouched
        (Test-Path $testProtectedBackups) | Should -BeTrue
        (Test-Path $testSnapshotFile) | Should -BeTrue
    }
}

Describe "Deep Debloat, Service Optimization & Start Menu Recovery" {
    It "Executes Remove-OneDriveDeep in preview mode without error" {
        $ops = Remove-OneDriveDeep -WhatIf
        $ops | Should -Not -BeNullOrEmpty
    }

    It "Executes Clear-StartMenuCloudStubs in preview mode without error" {
        $ops = Clear-StartMenuCloudStubs -WhatIf
        $ops | Should -Not -BeNullOrEmpty
    }

    It "Backs up and restores Start Menu layout in test sandbox" {
        $testDir = Join-Path $env:TEMP "NHWinDebloater_StartMenu_Test"
        if (-not (Test-Path $testDir)) { New-Item -Path $testDir -ItemType Directory -Force | Out-Null }
        $backupDir = Join-Path $testDir "Backups"
        $testFile = Join-Path $testDir "start_test.bin"
        Set-Content -Path $testFile -Value "MockStartMenuData" -Encoding UTF8

        $backed = Backup-StartMenuLayout -BackupDirectory $backupDir
        $backed | Should -Not -BeNullOrEmpty

        $restoreOps = Restore-StartMenuLayout -BackupFile $testFile -WhatIf
        $restoreOps | Should -Not -BeNullOrEmpty

        Remove-Item -Path $testDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    It "Optimizes and restores background services in preview mode" {
        $ops = Set-SafeServiceOptimization -WhatIf
        $ops | Should -Not -BeNullOrEmpty

        $restoreOps = Restore-ServiceOptimization -WhatIf
        $restoreOps | Should -Not -BeNullOrEmpty
    }
}

Describe "v1.3.2 Hybrid App Discovery, Safe Registry, Services & Power Options" {
    It "Detects OneDrive Win32 and AppX status via Get-OneDriveInstallInfo" {
        $info = Get-OneDriveInstallInfo
        $info | Should -Not -BeNullOrEmpty
        $info.PSObject.Properties.Name | Should -Contain "IsInstalled"
        $info.PSObject.Properties.Name | Should -Contain "Win32Installed"
        $info.PSObject.Properties.Name | Should -Contain "AppxInstalled"
    }

    It "Maps Copilot variants via Aliases in DefaultApps.json" {
        $defaultPreset = Get-DebloatPreset -PresetName "Default" -PresetsPath $presetsPath
        $copilot = $defaultPreset | Where-Object { $_.AppId -eq "Microsoft.Copilot" } | Select-Object -First 1
        $copilot | Should -Not -BeNullOrEmpty
        $copilot.Aliases | Should -Contain "XP9CXNGPPJ97XX"
        $copilot.Aliases | Should -Contain "Microsoft.Windows.Ai.Copilot.Provider"
    }

    It "Filters core shell/runtime frameworks while keeping bloatware apps" {
        (Test-IsCoreSystemFramework -AppId "MicrosoftWindows.Client.CBS") | Should -BeTrue
        (Test-IsCoreSystemFramework -AppId "Microsoft.VCLibs.140.00") | Should -BeTrue
        (Test-IsCoreSystemFramework -AppId "Microsoft.MicrosoftEdge.Stable") | Should -BeTrue
        (Test-IsCoreSystemFramework -AppId "Microsoft.MicrosoftSolitaireCollection") | Should -BeFalse
    }

    It "Supports Solitaire deprovisioning and Copilot WhatIf preview" {
        (Register-DeprovisionedAppxKey -PackageFamilyName "Microsoft.MicrosoftSolitaireCollection_8wekyb3d8bbwe" -WhatIf) | Should -BeTrue
        $remRes = Remove-DebloatApp -AppIdList @("Microsoft.MicrosoftSolitaireCollection", "Microsoft.Copilot") -PresetsPath $presetsPath -WhatIf
        $remRes.Count | Should -Be 2
        ($remRes | Where-Object { $_.Status -eq "Preview" }).Count | Should -Be 2
    }

    It "Executes BitLocker auto-encryption prevention and Windows Spotlight WhatIf safely" {
        $bl = Set-BitLockerAutoEncryptTweak -Prevent $true -WhatIf
        $bl.Status | Should -Be "Preview"
        $bl.Name | Should -Be "PreventDeviceEncryption"
        $bl.Value | Should -Be 1

        $sp = Set-WindowsSpotlightTweak -Disable $true -WhatIf
        $sp.Count | Should -Be 5
        ($sp | Where-Object { $_.Status -eq "Preview" }).Count | Should -Be 5
    }

    It "Optimizes Recommended and Optional Safe Services in WhatIf without touching protected services" {
        $recOps = Set-SafeServiceOptimization -IncludeRecommended $true -IncludeOptional $false -WhatIf
        $recOps | Should -Not -BeNullOrEmpty
        $protectedNames = @("WinDefend", "wuauserv", "Spooler", "WSearch", "SysMain", "DoSvc", "BITS", "bthserv")
        foreach ($pName in $protectedNames) {
            ($recOps | Where-Object { $_.Path -eq "Service:\$pName" }).Count | Should -Be 0
        }

        $optOps = Set-SafeServiceOptimization -IncludeRecommended $false -IncludeOptional $true -WhatIf
        $optOps | Should -Not -BeNullOrEmpty
    }

    It "Configures and restores Advanced Power Options in WhatIf preview safely" {
        $powOps = Set-PowerOptionTweak -UnlockUltimatePerformance $true -UnhideClassicPlans $true -UnhidePowerAttributes $true -DisableHibernation $true -WhatIf
        $powOps.Count | Should -Be 6
        ($powOps | Where-Object { $_.Status -eq "Preview" }).Count | Should -Be 6

        $restOps = Restore-PowerOptions -WhatIf
        $restOps.Count | Should -BeGreaterOrEqual 4
        ($restOps | Where-Object { $_.Status -eq "Preview" }).Count | Should -Be $restOps.Count
    }
}

Describe "v1.3.3 Friendly App Name Formatting Regression" {
    It "Formats package IDs cleanly without splitting single letters apart" {
        (Format-AppDisplayName -PackageName "PicsArt-PhotoStudio") | Should -Be "Pics Art - Photo Studio"
        (Format-AppDisplayName -PackageName "Windows.CBSPreview") | Should -Be "Windows CBS Preview"
        (Format-AppDisplayName -PackageName "Microsoft.HEIFImageExtension") | Should -Be "HEIF Image Extension"
        (Format-AppDisplayName -PackageName "king.com.CandyCrushSodaSaga") | Should -Be "Candy Crush Soda Saga"
    }
}

Describe "v1.3.4 Media Codec Protection & OneDrive/Copilot Multi-Method Retry" {
    It "Protects all 8 Windows image and video media extension/codec packages" {
        $mediaCodecs = @(
            "Microsoft.HEIFImageExtension",
            "Microsoft.HEVCVideoExtension",
            "Microsoft.WebpImageExtension",
            "Microsoft.WebMediaExtensions",
            "Microsoft.AV1VideoExtension",
            "Microsoft.VP9VideoExtensions",
            "Microsoft.RawImageExtension",
            "Microsoft.MPEG2VideoExtension"
        )
        foreach ($codec in $mediaCodecs) {
            (Test-IsProtectedApp -AppId $codec -PresetsPath $presetsPath) | Should -BeTrue
            (Test-IsCoreSystemFramework -AppId $codec) | Should -BeTrue
        }

        $remResults = Remove-DebloatApp -AppIdList $mediaCodecs -PresetsPath $presetsPath
        $remResults.Count | Should -Be 8
        ($remResults | Where-Object { $_.Status -eq "SkippedProtected" }).Count | Should -Be 8
    }

    It "Invokes secondary winget retry fallback when OneDrive remains installed after primary uninstall" {
        Mock -ModuleName AppManager Get-Process { return $null }
        Mock -ModuleName AppManager Get-OneDriveInstallInfo {
            return [PSCustomObject]@{
                IsInstalled    = $true
                Win32Installed = $false
                AppxInstalled  = $true
                SetupPath      = $null
                SetupPaths     = @()
                AppxPackages   = @()
            }
        }
        Mock -ModuleName AppManager Get-AppxProvisionedPackage { return @() }
        Mock -ModuleName AppManager Get-AppxPackage { return @() }
        Mock -ModuleName AppManager Invoke-WingetUninstallRetry { return $true }

        $res = Remove-DebloatApp -AppIdList @("Microsoft.OneDrive") -PresetsPath $presetsPath -Confirm:$false
        $res.Status | Should -Be "Success"
        Should -Invoke -ModuleName AppManager -CommandName Invoke-WingetUninstallRetry -Times 2
    }

    It "Invokes secondary winget retry fallback when Copilot remains installed after primary uninstall" {
        Mock -ModuleName AppManager Get-Process { return $null }
        Mock -ModuleName AppManager Get-AppxProvisionedPackage { return @() }
        Mock -ModuleName AppManager Get-AppxPackage { return @() }
        Mock -ModuleName AppManager Invoke-WingetUninstallRetry { return $true }
        Mock -ModuleName AppManager New-Item { return $null }
        Mock -ModuleName AppManager New-ItemProperty { return $null }

        $res = Remove-DebloatApp -AppIdList @("Microsoft.Copilot") -PresetsPath $presetsPath -Confirm:$false
        $res.Status | Should -Be "Success"
        Should -Invoke -ModuleName AppManager -CommandName Invoke-WingetUninstallRetry -Times 2
    }
}

Describe "v1.4.0 Phase 1: Safety Foundation & Transactional Pipeline" {
    BeforeAll {
        $script:TestSessionsRoot = Join-Path $env:TEMP "NHWinDebloater_Phase1_Sessions_Test"
        if (Test-Path $script:TestSessionsRoot) { Remove-Item -Path $script:TestSessionsRoot -Recurse -Force -ErrorAction SilentlyContinue }
        New-Item -Path $script:TestSessionsRoot -ItemType Directory -Force | Out-Null
    }

    AfterAll {
        if (Test-Path $script:TestSessionsRoot) { Remove-Item -Path $script:TestSessionsRoot -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It "(a) Halts execution when Restore Point or recovery fails unless explicitly overridden" {
        $sess = New-TransactionSession -BaseDirectory $script:TestSessionsRoot
        $failRp = { return [PSCustomObject]@{ Status = "Error"; Message = "System Restore disabled by policy" } }

        $gateHalted = Save-SessionRecoveryData -Session $sess -BeforeStateData @{ Test = 1 } -AttemptRestorePoint $true -RestorePointAction $failRp
        $gateHalted.Halted | Should -BeTrue
        $gateHalted.Success | Should -BeFalse
        $gateHalted.RequiresOverride | Should -BeTrue

        $gateOverridden = Save-SessionRecoveryData -Session $sess -BeforeStateData @{ Test = 1 } -AttemptRestorePoint $true -RestorePointAction $failRp -ForceOverride
        $gateOverridden.Halted | Should -BeFalse
        $gateOverridden.Success | Should -BeTrue
        $gateOverridden.Overridden | Should -BeTrue
    }

    It "(b) Writes structured JSON transaction records per operation and never reports overall success on failure" {
        $sess = New-TransactionSession -BaseDirectory $script:TestSessionsRoot

        $recOk = Invoke-TransactionalOperation -Session $sess -OperationId "OP_TEST_1" -Category "Privacy" `
            -Target "HKCU:\Test\Telemetry" -PreviousState 3 -RequestedState 0 `
            -Action { return "ok" } -VerifyAction { return $true }
        $recOk.result | Should -Be "Success"
        $recOk.verified | Should -BeTrue
        $recOk.sessionId | Should -Be $sess.SessionId

        $recFail = Invoke-TransactionalOperation -Session $sess -OperationId "OP_TEST_2" -Category "Extras" `
            -Target "HKLM:\Test\Denied" -PreviousState 0 -RequestedState 1 `
            -Action { throw "Access denied" }
        $recFail.result | Should -Be "Failed"
        $recFail.verified | Should -BeFalse
        $recFail.exitCode | Should -Be 1

        $report = Get-TransactionReport -Session $sess
        $report.Total | Should -Be 2
        $report.Success | Should -Be 1
        $report.Failed | Should -Be 1
        $report.OverallSuccess | Should -BeFalse
    }

    It "(c) Detects rollback conflict when target value changed externally post-backup and preserves backup records" {
        $sess = New-TransactionSession -BaseDirectory $script:TestSessionsRoot
        $rec = Add-TransactionRecord -Session $sess -OperationId "OP_CONFLICT" -Category "Shell" `
            -Target "HKCU:\Test\TaskbarAl" -PreviousState 1 -RequestedState 0 -Result "Success" -Verified $true -RollbackAvailable $true

        $conflict = Test-RollbackConflict -Target $rec.target -PreviousState $rec.previousState -RequestedState $rec.requestedState -CurrentState 2
        $conflict.HasConflict | Should -BeTrue

        $rbConflict = Invoke-ItemRollback -Record $rec -CurrentState 2 -WarningAction SilentlyContinue
        $rbConflict.Status | Should -Be "Conflict"

        $rbSess = Invoke-SessionRollback -SessionId $sess.SessionId -SessionsDirectory $script:TestSessionsRoot -WhatIf
        $rbSess.BackupPreserved | Should -BeTrue
    }

    It "(d) Preserves session backups and logs during temporary cleanup" {
        $fakeTemp = Join-Path $env:TEMP "NHWinDebloater_Phase1_TempClean"
        $protectedSessions = Join-Path $fakeTemp "NHWinDebloater_Sessions"
        $protectedFile = Join-Path $protectedSessions "journal.json"
        if (-not (Test-Path $protectedSessions)) { New-Item -Path $protectedSessions -ItemType Directory -Force | Out-Null }
        Set-Content -Path $protectedFile -Value "[]" -Encoding UTF8

        $null = Clear-DebloatTempSession -TempRoot $fakeTemp
        (Test-Path $protectedFile) | Should -BeTrue

        Remove-Item -Path $fakeTemp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Describe "v1.4.0 Phase 2: Typed Registry, Protected Services & XML Scheduled Tasks" {
    BeforeAll {
        $script:TestRegRoot = "HKCU:\Software\NHWinDebloater_Phase2_Test"
        if (Test-Path $script:TestRegRoot) { Remove-Item -Path $script:TestRegRoot -Recurse -Force -ErrorAction SilentlyContinue }
        New-Item -Path $script:TestRegRoot -Force | Out-Null

        $script:TestTaskBackupDir = Join-Path $env:TEMP "NHWinDebloater_Phase2_TaskBackups"
        if (Test-Path $script:TestTaskBackupDir) { Remove-Item -Path $script:TestTaskBackupDir -Recurse -Force -ErrorAction SilentlyContinue }
        New-Item -Path $script:TestTaskBackupDir -ItemType Directory -Force | Out-Null
    }

    AfterAll {
        if (Test-Path $script:TestRegRoot) { Remove-Item -Path $script:TestRegRoot -Recurse -Force -ErrorAction SilentlyContinue }
        if (Test-Path $script:TestTaskBackupDir) { Remove-Item -Path $script:TestTaskBackupDir -Recurse -Force -ErrorAction SilentlyContinue }
    }

    It "Creates missing registry value and deletes it on rollback when Existed was false" {
        $res = Set-TypedRegistryValue -Path $script:TestRegRoot -Name "NewTestDWord" -Value 1 -PropertyType "DWord" -Confirm:$false
        $res.Status | Should -Be "Success"
        $res.Verified | Should -BeTrue
        $res.PreviousState.Existed | Should -BeFalse

        $rb = Restore-TypedRegistryEntry -PreviousState $res.PreviousState -ExpectedAppliedValue 1 -Confirm:$false
        $rb.Status | Should -Be "Deleted"
        $rb.Verified | Should -BeTrue
    }

    It "Preserves exact registry types (DWord, String, Binary) on write and rollback" {
        New-ItemProperty -Path $script:TestRegRoot -Name "TypedStr" -Value "orig" -PropertyType String -Force | Out-Null
        New-ItemProperty -Path $script:TestRegRoot -Name "TypedBin" -Value ([byte[]](1, 2, 3)) -PropertyType Binary -Force | Out-Null

        $wStr = Set-TypedRegistryValue -Path $script:TestRegRoot -Name "TypedStr" -Value "changed" -PropertyType "String" -Confirm:$false
        $wBin = Set-TypedRegistryValue -Path $script:TestRegRoot -Name "TypedBin" -Value ([byte[]](9, 8, 7)) -PropertyType "Binary" -Confirm:$false
        $wStr.Verified | Should -BeTrue
        $wBin.Verified | Should -BeTrue

        $rStr = Restore-TypedRegistryEntry -PreviousState $wStr.PreviousState -ExpectedAppliedValue "changed" -Confirm:$false
        $rBin = Restore-TypedRegistryEntry -PreviousState $wBin.PreviousState -ExpectedAppliedValue ([byte[]](9, 8, 7)) -Confirm:$false
        $rStr.Status | Should -Be "Restored"
        $rStr.Verified | Should -BeTrue
        $rBin.Status | Should -Be "Restored"
        $rBin.Verified | Should -BeTrue
    }

    It "Refuses modification of hard-protected NVIDIA, audio, network, and Store services" {
        $protectedList = @("NVDisplay.ContainerLocalSystem", "NvContainerLocalSystem", "AudioSrv", "Dhcp", "WlanSvc", "AppXSvc", "msiserver", "WinDefend")
        foreach ($svc in $protectedList) {
            (Get-ServiceClassification -ServiceName $svc) | Should -Be "Protected"
            $res = Set-SafeServiceState -ServiceName $svc -TargetStartType "Disabled" -WarningAction SilentlyContinue
            $res.Status | Should -Be "SkippedProtected"
        }
    }

    It "Captures and restores service DelayedAutoStart and StartType accurately" {
        Mock -ModuleName ServiceProvider Get-Service { return [PSCustomObject]@{ Name = "MapsBroker"; Status = "Running" } }
        Mock -ModuleName ServiceProvider Test-Path { return $true }
        Mock -ModuleName ServiceProvider Get-ItemProperty { return [PSCustomObject]@{ Start = 2; DelayedAutostart = 1 } }
        Mock -ModuleName ServiceProvider Set-Service { return $null }
        Mock -ModuleName ServiceProvider Start-Service { return $null }
        Mock -ModuleName ServiceProvider New-ItemProperty { return $null }

        $state = Get-ExactServiceState -ServiceName "MapsBroker"
        $state.StartType | Should -Be "DelayedAutoStart"
        $state.Status | Should -Be "Running"

        $rest = Restore-ExactServiceState -PreviousState $state -Confirm:$false
        $rest.Status | Should -Be "Restored"
        $rest.Verified | Should -BeTrue
    }

    It "Protects Windows Maintenance/Update/Defender tasks and backs up + restores task XML" {
        (Test-IsProtectedScheduledTask -TaskPath "\Microsoft\Windows\WindowsUpdate\" -TaskName "Scheduled Start") | Should -BeTrue
        (Test-IsProtectedScheduledTask -TaskPath "\Microsoft\Windows\Windows Defender\" -TaskName "Windows Defender Scheduled Scan") | Should -BeTrue
        (Test-IsProtectedScheduledTask -TaskPath "\Microsoft\Windows\Customer Experience Improvement Program\" -TaskName "Consolidator") | Should -BeFalse

        $protDisable = Disable-TelemetryScheduledTask -TaskPath "\Microsoft\Windows\WindowsUpdate\" -TaskName "Scheduled Start"
        $protDisable.Status | Should -Be "SkippedProtected"

        Mock -ModuleName TaskProvider Get-ScheduledTask { return [PSCustomObject]@{ TaskName = "Consolidator"; State = "Ready" } }
        Mock -ModuleName TaskProvider Export-ScheduledTask { return "<Task><Settings><Enabled>true</Enabled></Settings></Task>" }
        Mock -ModuleName TaskProvider Disable-ScheduledTask { return $null }
        Mock -ModuleName TaskProvider Enable-ScheduledTask { return $null }

        $bak = Backup-ScheduledTaskXml -TaskPath "\Microsoft\Windows\Customer Experience Improvement Program\" -TaskName "Consolidator" -BackupDirectory $script:TestTaskBackupDir
        $bak.Exists | Should -BeTrue
        (Test-Path $bak.BackupFile) | Should -BeTrue

        $rest = Restore-ScheduledTaskFromBackup -BackupFile $bak.BackupFile -Confirm:$false
        $rest.Status | Should -Be "Restored"
        $rest.Verified | Should -BeTrue
    }
}

Describe "v1.4.0 Phase 3: Hardware Control Panels, Scope Separation & Compatibility Matrix" {
    It "Protects GPU, Chipset, Audio, and Edge WebView2 packages and checks dependency guard" {
        $hwApps = @(
            "NVIDIACorp.NVIDIAControlPanel",
            "AppUp.IntelGraphicsExperience",
            "AppUp.ThunderboltControlCenter",
            "RealtekSemiconductorCorp.RealtekAudioControl",
            "Microsoft.EdgeWebView2Runtime"
        )
        foreach ($app in $hwApps) {
            (Test-IsProtectedApp -AppId $app -PresetsPath $presetsPath) | Should -BeTrue
            (Get-AppPackageClassification -AppId $app -PresetsPath $presetsPath) | Should -Be "Protected"
        }

        $remRes = Remove-DebloatApp -AppIdList $hwApps -PresetsPath $presetsPath
        ($remRes | Where-Object { $_.Status -eq "SkippedProtected" }).Count | Should -Be 5

        Mock -ModuleName AppManager Get-AppxPackage {
            return @([PSCustomObject]@{ Name = "Microsoft.WindowsStore"; Dependencies = @("Microsoft.VCLibs.140.00") })
        }
        (Test-HasProtectedDependent -AppId "Microsoft.VCLibs.140.00" -PresetsPath $presetsPath) | Should -BeTrue
    }

    It "Reports 'Skipped - Not Installed' honestly when package is absent and supports separated scopes" {
        Mock -ModuleName AppManager Test-HasProtectedDependent { return $false }
        Mock -ModuleName AppManager Get-AppxPackage { return @() }
        Mock -ModuleName AppManager Get-AppxProvisionedPackage { return @() }

        $res = Remove-DebloatApp -AppIdList @("NonExistent.SampleApp") -TargetScope "CurrentUser" -PresetsPath $presetsPath -Confirm:$false
        $res.Status | Should -Be "Skipped - Not Installed"
    }

    It "Detects edition-aware telemetry support and approval gates for AllUsers scope" {
        $ed = Get-EditionTelemetrySupport
        $ed | Should -Not -BeNullOrEmpty
        $ed.PSObject.Properties.Name | Should -Contain "SupportsSecurityZero"

        $appCurrent = Test-ApprovalRequirement -Scope "CurrentUser" -HasHighImpact $false
        $appCurrent.RequiresElevatedScopeConfirmation | Should -BeFalse

        $appAll = Test-ApprovalRequirement -Scope "AllUsers" -HasHighImpact $true
        $appAll.RequiresElevatedScopeConfirmation | Should -BeTrue
        $appAll.RequiresHighImpactConfirmation | Should -BeTrue
    }

    It "Passes Windows 11 26H2 + RTX 3050 Ti + 16 GB RAM compatibility matrix (idempotent & non-mutating dry-run)" {
        $preflight = Invoke-SystemPreflight -Scope "CurrentUser"
        $preflight.Build | Should -BeGreaterThan 0

        $inv = Get-ReadOnlySystemInventory -RegistryPaths @("HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced")
        $inv.CapturedAt | Should -Not -BeNullOrEmpty

        $preview = @(New-DryRunOperationPreview -Operations @(
            [PSCustomObject]@{ OperationId = "OP1"; Category = "Privacy"; Target = "AdvertisingId"; CurrentValue = 1; RequestedValue = 0 }
        ))
        $preview.Count | Should -Be 1
        $preview[0].RecoveryMethod | Should -Be "Session JSON Rollback"

        # Repeated execution idempotency check in WhatIf
        $p1 = Set-PrivacySetting -SettingId "DisableAdvertisingId" -Enable $true -WhatIf
        $p2 = Set-PrivacySetting -SettingId "DisableAdvertisingId" -Enable $true -WhatIf
        $p1[0].Status | Should -Be "Preview"
        $p2[0].Status | Should -Be "Preview"
    }
}

Describe "Core Bugfix Verification" {
    It "Skips HideGalleryNav when NH_DEBLOAT_TARGET_SCOPE is CurrentUser" {
        $prevScope = $env:NH_DEBLOAT_TARGET_SCOPE
        try {
            $env:NH_DEBLOAT_TARGET_SCOPE = "CurrentUser"
            $res = Set-ShellSetting -SettingId "HideGalleryNav" -WhatIf
            $res[0].Status | Should -Be "Skipped (CurrentUser scope)"
        } finally {
            $env:NH_DEBLOAT_TARGET_SCOPE = $prevScope
        }
    }

    It "Loops over all matched Copilot packages in Set-CopilotAITweak -RemoveAppxPackage" {
        Mock -ModuleName SystemTweaks Get-AppxPackage {
            return @(
                [PSCustomObject]@{ Name = "Microsoft.Copilot"; PackageFullName = "Microsoft.Copilot_1.0_x64__8wekyb3d8bbwe" }
                [PSCustomObject]@{ Name = "Microsoft.Copilot.Extra"; PackageFullName = "Microsoft.Copilot.Extra_1.0_x64__8wekyb3d8bbwe" }
            )
        } -ParameterFilter { $Name -eq "*Microsoft.Copilot*" }
        Mock -ModuleName SystemTweaks Get-AppxPackage { return @() } -ParameterFilter { $Name -eq "*Microsoft.Windows.Copilot*" }
        Mock -ModuleName SystemTweaks Remove-AppxPackage { return $null }

        $res = Set-CopilotAITweak -DisableCopilot $true -RemoveAppxPackage $true -Confirm:$false -WhatIf:$false
        $removed = @($res | Where-Object { $_.Path -eq "AppX" -and $_.Status -eq "Success" })
        $removed.Count | Should -Be 2
        Should -Invoke -ModuleName SystemTweaks Remove-AppxPackage -Times 2
    }

    It "Does not write Start Menu backup files when Clear-StartMenuCloudStubs -WhatIf is active" {
        Mock -ModuleName SystemTweaks Copy-Item { throw "Copy-Item should not be called during WhatIf" }
        $ops = Clear-StartMenuCloudStubs -WhatIf
        $ops | Should -Not -BeNullOrEmpty
        Should -Invoke -ModuleName SystemTweaks Copy-Item -Times 0
    }

    It "Restores both start.bin and start2.bin in Restore-StartMenuLayout when both backups exist" {
        $bakDir = Join-Path $env:LOCALAPPDATA "NHWinDebloater\Backups\StartMenu"
        $createdDir = $false
        $f1 = Join-Path $bakDir "start_20990101_000000.bin"
        $f2 = Join-Path $bakDir "start2_20990101_000000.bin"
        try {
            if (-not (Test-Path $bakDir)) {
                New-Item -Path $bakDir -ItemType Directory -Force | Out-Null
                $createdDir = $true
            }
            Set-Content -Path $f1 -Value "b1" -Encoding ASCII
            Set-Content -Path $f2 -Value "b2" -Encoding ASCII

            $ops = @(Restore-StartMenuLayout -WhatIf)
            $ops.Count | Should -Be 2
            @($ops | Where-Object { $_.Name -eq "start.bin" }).Count | Should -Be 1
            @($ops | Where-Object { $_.Name -eq "start2.bin" }).Count | Should -Be 1
        } finally {
            Remove-Item -Path $f1, $f2 -Force -ErrorAction SilentlyContinue
            if ($createdDir) { Remove-Item -Path $bakDir -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    It "Saves and restores exact PropertyType in Export-RegistrySnapshot and Restore-RegistrySnapshot" {
        $regTestPath = "HKCU:\Software\NHWinDebloater_SnapshotType_Test"
        $bakDir = Join-Path $env:TEMP "NHWinDebloater_SnapshotType_Backups"
        try {
            if (Test-Path $regTestPath) { Remove-Item -Path $regTestPath -Recurse -Force }
            New-Item -Path $regTestPath -Force | Out-Null
            New-ItemProperty -Path $regTestPath -Name "TestDWord" -Value 42 -PropertyType "DWord" -Force | Out-Null
            New-ItemProperty -Path $regTestPath -Name "TestStr" -Value "hello" -PropertyType "String" -Force | Out-Null

            $snapFile = Export-RegistrySnapshot -RegistryPaths @($regTestPath) -BackupDirectory $bakDir
            (Test-Path $snapFile) | Should -BeTrue
            $snapJson = Get-Content -Path $snapFile -Raw | ConvertFrom-Json
            ($snapJson | Where-Object { $_.Name -eq "TestDWord" }).PropertyType | Should -Be "DWord"
            ($snapJson | Where-Object { $_.Name -eq "TestStr" }).PropertyType | Should -Be "String"

            Remove-ItemProperty -Path $regTestPath -Name "TestDWord" -Force
            Remove-ItemProperty -Path $regTestPath -Name "TestStr" -Force

            $rest = @(Restore-RegistrySnapshot -SnapshotPath $snapFile -Confirm:$false)
            @($rest | Where-Object { $_.Status -eq "Restored" }).Count | Should -Be 2

            $key = Get-Item -Path $regTestPath
            [string]$key.GetValueKind("TestDWord") | Should -Be "DWord"
            [string]$key.GetValueKind("TestStr") | Should -Be "String"
        } finally {
            if (Test-Path $regTestPath) { Remove-Item -Path $regTestPath -Recurse -Force -ErrorAction SilentlyContinue }
            if (Test-Path $bakDir) { Remove-Item -Path $bakDir -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    It "Does not write task XML backup when Disable-TelemetryScheduledTask -WhatIf is active" {
        $taskBakDir = Join-Path $env:TEMP "NHWinDebloater_TaskWhatIf_Test"
        try {
            Mock -ModuleName TaskProvider Get-ScheduledTask { return [PSCustomObject]@{ TaskName = "Consolidator"; State = "Ready" } }
            Mock -ModuleName TaskProvider Export-ScheduledTask { throw "Export-ScheduledTask should not be called during WhatIf" }

            $res = Disable-TelemetryScheduledTask -TaskPath "\Microsoft\Windows\Customer Experience Improvement Program\" -TaskName "Consolidator" -BackupDirectory $taskBakDir -WhatIf
            $res.Status | Should -Be "Preview"
            $res.BackupFile | Should -BeNullOrEmpty
            (Test-Path $taskBakDir) | Should -BeFalse
        } finally {
            if (Test-Path $taskBakDir) { Remove-Item -Path $taskBakDir -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    It "Caches Get-ProtectedApp per PresetsPath without poisoning later PresetsPath calls" {
        $defaultList = Get-ProtectedApp
        $defaultList | Should -Not -BeNullOrEmpty
        $jsonList = Get-ProtectedApp -PresetsPath $presetsPath
        $jsonList | Should -Not -BeNullOrEmpty
        ($jsonList -contains "Microsoft.EdgeWebView2Runtime") | Should -BeTrue
    }

    It "Passes --source msstore to winget when WingetId starts with 9 in Install-CommonWindowsApp" {
        Mock -ModuleName AppManager Get-ChildItem { return $null }
        Mock -ModuleName AppManager Get-Command { return [PSCustomObject]@{ Name = "winget.exe" } }
        Mock -ModuleName AppManager Start-Process { return [PSCustomObject]@{ ExitCode = 0 } }

        $res = Install-CommonWindowsApp -AppName "Calculator" -Confirm:$false
        $res.Status | Should -Be "Success"
        $res.Method | Should -Be "winget"
        Should -Invoke -ModuleName AppManager Start-Process -Times 1 -ParameterFilter {
            $ArgumentList -match "--source msstore" -and $ArgumentList -match "9WZDNCRFHVN5"
        }
    }

    It "Restores typed registry entries automatically in Invoke-SessionRollback when previousState has Path and Name" {
        $regTestPath = "HKCU:\Software\NHWinDebloater_SessionRollback_Test"
        $sessRoot = Join-Path $env:TEMP "NHWinDebloater_SessionRollback_Tests"
        try {
            if (Test-Path $regTestPath) { Remove-Item -Path $regTestPath -Recurse -Force }
            New-Item -Path $regTestPath -Force | Out-Null
            New-ItemProperty -Path $regTestPath -Name "Val1" -Value 1 -PropertyType "DWord" -Force | Out-Null

            $before = Get-TypedRegistryState -Path $regTestPath -Name "Val1"
            $null = Set-TypedRegistryValue -Path $regTestPath -Name "Val1" -Value 0 -PropertyType "DWord" -Confirm:$false

            $sess = New-TransactionSession -BaseDirectory $sessRoot
            $null = Add-TransactionRecord -Session $sess -OperationId "OP_RB_1" -Category "Privacy" `
                -Target "$regTestPath\Val1" -PreviousState $before -RequestedState 0 -Result "Success" -Verified $true -RollbackAvailable $true

            $rb = Invoke-SessionRollback -SessionId $sess.SessionId -SessionsDirectory $sessRoot -Confirm:$false
            $rb.Restored | Should -Be 1
            (Get-ItemProperty -Path $regTestPath -Name "Val1").Val1 | Should -Be 1
        } finally {
            if (Test-Path $regTestPath) { Remove-Item -Path $regTestPath -Recurse -Force -ErrorAction SilentlyContinue }
            if (Test-Path $sessRoot) { Remove-Item -Path $sessRoot -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    It "Checks local src\Core\Entrypoint.ps1 in Get-NHWinDebloater.ps1 before downloading from GitHub" {
        $bootstrapperPath = Join-Path $projectRoot "Get-NHWinDebloater.ps1"
        $content = Get-Content $bootstrapperPath -Raw
        $content | Should -Match 'src\\Core\\Entrypoint\.ps1'
        $content | Should -Match '\$PSScriptRoot'
    }
}
