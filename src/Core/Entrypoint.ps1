<#
    .SYNOPSIS
        NH Win Debloater - Main Entrypoint & Bootstrapper
    .DESCRIPTION
        Temporary, zero-install Windows debloating and optimization assistant.
        Starts the window, the text menu (-CLI), a preview (-DryRun) or an unattended run (-Silent).
        Exit codes: 0 done, 1 some changes failed, 2 stopped before any change, 5 no administrator rights.
        Built by NH Digital (https://nhdigital.shop)
    .VERSION
        0.4
#>

[CmdletBinding()]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSProvideCommentHelp', '')]
param(
    [switch]$DryRun,
    [switch]$Silent,
    [switch]$CLI
)

# Exit codes, also documented in README.md
$script:ExitDone = 0
$script:ExitSomeFailed = 1
$script:ExitStopped = 2
$script:ExitNoRights = 5

#region Changes

function Test-Administrator {
    <#
        .SYNOPSIS
            True when this process has administrator rights.
    #>
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    return ([Security.Principal.WindowsPrincipal]$identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Confirm-Choice {
    <#
        .SYNOPSIS
            Asks a yes/no question. Everything except Y means no.
    #>
    param([string]$Question)
    return ((Read-Host " $Question (Y/N)").Trim() -eq "Y")
}

function Get-TweakGroup {
    <#
        .SYNOPSIS
            The settings behind the menu options, -Silent and the preview. One list, so they cannot differ.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '', Justification = 'Used inside Where-Object')]
    param(
        [ValidateSet("Privacy", "Shell", "System", "AI")]
        [string[]]$Name
    )

    $tweaks = @(
        @{ Group = "Privacy"; Id = "Privacy.All"; Title = "Privacy, telemetry and web search settings"; Action = { param($Preview) Set-PrivacySetting -SettingId "All" -Enable $true -WhatIf:$Preview } }

        @{ Group = "Shell"; Id = "Shell.ShowFileExtensions"; Title = "Show file extensions"; Action = { param($Preview) Set-ShellSetting -SettingId "ShowFileExtensions" -WhatIf:$Preview } }
        @{ Group = "Shell"; Id = "Shell.ShowHiddenFiles"; Title = "Show hidden files"; Action = { param($Preview) Set-ShellSetting -SettingId "ShowHiddenFiles" -WhatIf:$Preview } }
        @{ Group = "Shell"; Id = "Shell.HideWidgets"; Title = "Turn off Widgets"; Action = { param($Preview) Set-ShellSetting -SettingId "HideWidgets" -WhatIf:$Preview } }
        @{ Group = "Shell"; Id = "Shell.HideChat"; Title = "Hide the Chat button"; Action = { param($Preview) Set-ShellSetting -SettingId "HideChat" -WhatIf:$Preview } }
        @{ Group = "Shell"; Id = "Shell.EnableEndTask"; Title = "End task in the taskbar menu"; Action = { param($Preview) Set-ShellSetting -SettingId "EnableEndTask" -WhatIf:$Preview } }

        @{ Group = "System"; Id = "Extras.ConsumerFeatures"; Title = "Stop suggested app installs"; Action = { param($Preview) Set-ConsumerFeatureTweak -Disable $true -WhatIf:$Preview } }
        @{ Group = "System"; Id = "Extras.LockScreen"; Title = "Turn off lock screen tips"; Action = { param($Preview) Set-LockScreenTweak -Disable $true -WhatIf:$Preview } }
        @{ Group = "System"; Id = "Gaming.GameDVR"; Title = "Turn off Game DVR recording"; Action = { param($Preview) Set-GameDVRPlaybackTweak -DisableGameDVR $true -WhatIf:$Preview } }
        @{ Group = "System"; Id = "Gaming.DeliveryOptimization"; Title = "Do not share updates with other PCs"; Action = { param($Preview) Set-DeliveryOptimizationTweak -DisableP2P $true -WhatIf:$Preview } }
        @{ Group = "System"; Id = "Gaming.EdgeBackground"; Title = "Keep Edge from running in the background"; Action = { param($Preview) Set-EdgeBackgroundTweak -DisableEdgeBackground $true -WhatIf:$Preview } }
        @{ Group = "System"; Id = "Gaming.ScheduledTasks"; Title = "Turn off telemetry tasks"; Action = { param($Preview) Set-TelemetryScheduledTasksTweak -DisableTasks $true -WhatIf:$Preview } }
        @{ Group = "System"; Id = "Shell.Multitasking"; Title = "Turn off snap suggestions, snap groups and the snap bar"; Action = { param($Preview) Set-MultitaskingTweak -DisableSnapSuggestions $true -WhatIf:$Preview } }

        @{ Group = "AI"; Id = "AI.Copilot"; Title = "Turn off the Copilot sidebar"; Action = { param($Preview) Set-CopilotAITweak -DisableCopilot $true -WhatIf:$Preview } }
        @{ Group = "AI"; Id = "AI.Recall"; Title = "Turn off Recall and Click to Do"; Action = { param($Preview) Set-RecallAITweak -DisableRecall $true -WhatIf:$Preview } }
        @{ Group = "AI"; Id = "AI.Applications"; Title = "Turn off AI in Edge, Paint and Notepad"; Action = { param($Preview) Set-ApplicationAITweak -DisableEdgeAI $true -DisablePaintAI $true -DisableNotepadAI $true -WhatIf:$Preview } }
    )
    return @($tweaks | Where-Object { $Name -contains $_.Group })
}

function Get-RowOutcome {
    <#
        .SYNOPSIS
            Sums up the result rows of one tweak as Success, Partial, Failed or Skipped.
    #>
    param([object[]]$Row)

    $rows = @($Row | Where-Object { $_ -and $_.PSObject.Properties["Status"] })
    $bad = @($rows | Where-Object { [string]$_.Status -match '^(Error|Failed|Partial)' })
    $good = @($rows | Where-Object { $_.Status -eq "Success" })
    $result = if ($bad.Count -gt 0 -and $good.Count -gt 0) { "Partial" } elseif ($bad.Count -gt 0) { "Failed" } elseif ($good.Count -gt 0) { "Success" } else { "Skipped" }
    $notes = @($rows | Where-Object { $_.PSObject.Properties["Message"] -and $_.Message } | ForEach-Object { [string]$_.Message } | Select-Object -Unique)
    return [PSCustomObject]@{
        Result = $result
        Detail = (@($bad | ForEach-Object { "$($_.Name): $($_.Status)" }) -join "; ")
        Notes  = $notes
    }
}

function Show-TweakPreview {
    <#
        .SYNOPSIS
            Shows what the given groups would change. Changes nothing.
    #>
    param([string[]]$Group)

    $savedScope = $env:NH_DEBLOAT_TARGET_SCOPE
    try {
        $env:NH_DEBLOAT_TARGET_SCOPE = "AllUsers"
        foreach ($tweak in @(Get-TweakGroup -Name $Group)) {
            Write-DebloatLog -Message "Would apply: $($tweak.Title)" -Level "PREVIEW"
            @(& $tweak.Action $true) | Format-Table Path, Name, Value, Status -AutoSize | Out-Host
        }
    }
    finally { $env:NH_DEBLOAT_TARGET_SCOPE = $savedScope }
    Write-Host "Preview finished. Nothing was changed." -ForegroundColor Green
}

function Invoke-TweakGroup {
    <#
        .SYNOPSIS
            Applies groups of settings for this account, the PC and new accounts. Returns the exit code.
        .DESCRIPTION
            The one path for the text menu and -Silent: administrator check, session, recovery data, restore point,
            recorded changes, result of every setting in the log. With -Unattended nothing is asked; a missing
            restore point is then only logged, because every change is recorded for undo anyway.
    #>
    param(
        [string[]]$Group,
        [switch]$Unattended
    )

    if (-not (Test-Administrator)) {
        Write-DebloatLog -Message "Nothing was changed: administrator rights are needed. Start the tool with Run.bat or from an administrator PowerShell window." -Level "ERROR"
        return $script:ExitNoRights
    }

    $preflight = Invoke-SystemPreflight -Scope "AllUsers"
    foreach ($warning in $preflight.Warnings) { Write-DebloatLog -Message $warning -Level "WARN" }
    if ($preflight.RunsAsOtherAccount -and -not $Unattended -and -not (Confirm-Choice "Continue with this other account?")) {
        return $script:ExitStopped
    }

    try {
        $session = New-TransactionSession
        $gate = Save-SessionRecoveryData -Session $session -BeforeStateData (Get-ReadOnlySystemInventory)
        if ($gate.Halted) { throw ($gate.MissingProtections -join " ") }
    }
    catch {
        Write-DebloatLog -Message "Nothing was changed: the undo data could not be saved. $($_.Exception.Message)" -Level "ERROR"
        return $script:ExitStopped
    }

    Write-DebloatLog -Message "Creating a Windows restore point. This can take two minutes..." -Level "INFO"
    $restorePoint = New-DebloatRestorePoint -Description "NH Win Debloater Session $($session.SessionId)"
    if ($restorePoint.Status -in @("Success", "Existing")) {
        Write-DebloatLog -Message $restorePoint.Message -Level "INFO"
    }
    else {
        Write-DebloatLog -Message "No restore point: $($restorePoint.Message)" -Level "WARN"
        if (-not $Unattended -and -not (Confirm-Choice "Continue without a restore point? Every change is still recorded for undo.")) {
            return $script:ExitStopped
        }
    }

    $counts = @{ Success = 0; Partial = 0; Failed = 0; Skipped = 0 }
    $savedScope = $env:NH_DEBLOAT_TARGET_SCOPE
    $mounted = $false
    try {
        $env:NH_DEBLOAT_TARGET_SCOPE = "AllUsers"
        $mounted = [bool](Mount-DefaultUserHive)
        if (-not $mounted) {
            $counts.Failed++
            Write-DebloatLog -Message "The profile for new accounts could not be loaded. New accounts will not get the personal settings." -Level "ERROR"
        }
        Start-ChangeRecording -SessionPath $session.SessionDir

        foreach ($tweak in @(Get-TweakGroup -Name $Group)) {
            try { $outcome = Get-RowOutcome -Row @(& $tweak.Action $false) }
            catch { $outcome = [PSCustomObject]@{ Result = "Failed"; Detail = $_.Exception.Message; Notes = @() } }
            $counts[$outcome.Result]++

            $level = switch ($outcome.Result) { "Success" { "SUCCESS" } "Skipped" { "INFO" } "Partial" { "WARN" } default { "ERROR" } }
            $detail = if ($outcome.Detail) { " - $($outcome.Detail)" } else { "" }
            Write-DebloatLog -Message "$($outcome.Result): $($tweak.Title)$detail" -Level $level
            foreach ($note in $outcome.Notes) { Write-DebloatLog -Message $note -Level "INFO" }

            try {
                $null = Add-TransactionRecord -Session $session -OperationId $tweak.Id -Category ($tweak.Id -split "\.")[0] -Target $tweak.Title -RequestedState "Applied" `
                    -Result $outcome.Result -Verified ($outcome.Result -eq "Success") -RollbackAvailable ($outcome.Result -in @("Success", "Partial")) -ErrorDetail $outcome.Detail
            }
            catch { Write-DebloatLog -Message "The session journal could not be written: $($_.Exception.Message)" -Level "WARN" }
        }
    }
    catch {
        $counts.Failed++
        Write-DebloatLog -Message "Stopped early: $($_.Exception.Message)" -Level "ERROR"
    }
    finally {
        Stop-ChangeRecording
        if ($mounted -and -not (Dismount-DefaultUserHive)) {
            $counts.Failed++
            Write-DebloatLog -Message "The profile for new accounts is still loaded. Restart Windows before adding an account." -Level "ERROR"
        }
        $env:NH_DEBLOAT_TARGET_SCOPE = $savedScope
    }

    $failed = $counts.Failed + $counts.Partial
    $summary = "Done: $($counts.Success) applied, $($counts.Partial) partly applied, $($counts.Failed) failed, $($counts.Skipped) skipped. Undo: -CLI, option 6, session $($session.SessionId)."
    Write-DebloatLog -Message $summary -Level $(if ($failed -gt 0) { "WARN" } else { "SUCCESS" })
    if ($failed -gt 0) { return $script:ExitSomeFailed }
    return $script:ExitDone
}

#endregion

#region Undo and reinstall

function ConvertTo-Selection {
    <#
        .SYNOPSIS
            Turns "1,3" or "A" into list positions from 0. Anything outside the list is ignored.
    #>
    param([string]$Text, [int]$Count)

    if ($Count -lt 1) { return @() }
    if ($Text.Trim() -eq "A") { return @(0..($Count - 1)) }
    $numbers = foreach ($part in ($Text -split "[,; ]+")) {
        $number = 0
        if ([int]::TryParse($part, [ref]$number) -and $number -ge 1 -and $number -le $Count) { $number - 1 }
    }
    return @($numbers | Select-Object -Unique)
}

function Show-UndoResult {
    <#
        .SYNOPSIS
            Shows what an undo really did and returns the exit code.
    #>
    param([object[]]$Row, [switch]$Preview)

    $rows = @($Row | Where-Object { $_ })
    $restored = @($rows | Where-Object { $_.Status -in @("Restored", "Deleted") }).Count
    $conflicts = @($rows | Where-Object { $_.Status -eq "Conflict" })
    $errors = @($rows | Where-Object { [string]$_.Status -like "Error*" })
    $skipped = @($rows | Where-Object { [string]$_.Status -like "Skipped*" })

    if ($Preview) {
        $rows | Format-Table Category, Path, Name, Status -AutoSize | Out-Host
        Write-Host "Preview finished. Nothing was changed." -ForegroundColor Green
        return $script:ExitDone
    }
    foreach ($row in $errors) { Write-DebloatLog -Message "Undo failed: $($row.Path) $($row.Name) - $($row.Status)" -Level "ERROR" }
    foreach ($row in $conflicts) { Write-DebloatLog -Message "Left alone, changed since then: $($row.Path) $($row.Name)" -Level "WARN" }
    foreach ($row in $skipped) { Write-DebloatLog -Message "Not undone: $($row.Path) $($row.Name) - $($row.Status)" -Level "INFO" }
    $level = if ($errors.Count -gt 0) { "WARN" } else { "SUCCESS" }
    Write-DebloatLog -Message "Undo: $restored restored, $($conflicts.Count) left alone because they were changed later, $($skipped.Count) skipped, $($errors.Count) failed." -Level $level
    if ($errors.Count -gt 0) { return $script:ExitSomeFailed }
    return $script:ExitDone
}

function Invoke-UndoMenu {
    <#
        .SYNOPSIS
            Lists earlier runs and undoes the chosen one. Returns the exit code.
    #>
    $sessions = @(Get-DebloatSession)
    $snapshots = @(Get-DebloatBackup)
    Write-Host "`n=== UNDO EARLIER CHANGES ===" -ForegroundColor Cyan
    if ($sessions.Count -eq 0 -and $snapshots.Count -eq 0) {
        Write-Host "This account has no recorded changes." -ForegroundColor Gray
        return $script:ExitDone
    }

    for ($i = 0; $i -lt $sessions.Count; $i++) {
        $entry = $sessions[$i]
        $state = if ($entry.Reverted) { ", already undone" } else { "" }
        Write-Host " [$($i + 1)] $($entry.Time.ToString('yyyy-MM-dd HH:mm')) - $($entry.ChangeCount) changes ($($entry.Categories -join ', ')), $($entry.RemovedAppCount) removed apps$state" -ForegroundColor Yellow
    }
    if ($sessions.Count -gt 0) { Write-Host " [A] Undo everything, newest run first" -ForegroundColor White }
    if ($snapshots.Count -gt 0) { Write-Host " [S] Snapshots made by older versions" -ForegroundColor White }
    Write-Host " Removed apps are not reinstalled here. Use option 9 for them." -ForegroundColor Gray
    $answer = (Read-Host " Number, A or S. Put P in front to only preview (P1). Enter cancels").Trim()
    if ($answer -eq "S" -and $snapshots.Count -gt 0) { return (Invoke-SnapshotMenu -Snapshot $snapshots) }

    $preview = $answer -match '^P'
    $target = $answer -replace '^P', ''
    $selection = @(ConvertTo-Selection -Text $target -Count $sessions.Count)
    if ($target -ne "A" -and $selection.Count -ne 1) {
        Write-Host "Nothing selected." -ForegroundColor Gray
        return $script:ExitStopped
    }
    if (-not $preview) {
        if (-not (Test-Administrator)) {
            Write-DebloatLog -Message "Nothing was undone: administrator rights are needed." -Level "ERROR"
            return $script:ExitNoRights
        }
        if (-not (Confirm-Choice "Undo these changes now?")) { return $script:ExitStopped }
    }

    $rows = if ($target -eq "A") { @(Undo-AllDebloatSession -WhatIf:$preview) }
    else { @(Undo-DebloatSession -SessionId $sessions[$selection[0]].SessionId -WhatIf:$preview) }
    return (Show-UndoResult -Row $rows -Preview:$preview)
}

function Invoke-SnapshotMenu {
    <#
        .SYNOPSIS
            Restores a registry snapshot file of an older version. Returns the exit code.
    #>
    param([object[]]$Snapshot)

    for ($i = 0; $i -lt $Snapshot.Count; $i++) {
        Write-Host " [$($i + 1)] $($Snapshot[$i].LastModified) - $($Snapshot[$i].FileName)" -ForegroundColor Yellow
    }
    Write-Host " A snapshot only holds values that existed then. Values that the older version added stay." -ForegroundColor Gray
    $selection = @(ConvertTo-Selection -Text (Read-Host " Number, Enter cancels") -Count $Snapshot.Count)
    if ($selection.Count -ne 1) { return $script:ExitStopped }
    if (-not (Test-Administrator)) {
        Write-DebloatLog -Message "Nothing was restored: administrator rights are needed." -Level "ERROR"
        return $script:ExitNoRights
    }
    if (-not (Confirm-Choice "Restore this snapshot now?")) { return $script:ExitStopped }
    return (Show-UndoResult -Row @(Restore-RegistrySnapshot -SnapshotPath $Snapshot[$selection[0]].FilePath))
}

function Write-AppResult {
    <#
        .SYNOPSIS
            Logs the result of one app and returns 1 if it failed, otherwise 0.
    #>
    param([string]$Name, [object]$Result)

    $level = switch ([string]$Result.Status) { "Success" { "SUCCESS" } "Preview" { "PREVIEW" } { $_ -in @("Error", "Failed") } { "ERROR" } default { "WARN" } }
    Write-DebloatLog -Message "$($Name): $($Result.Status) - $($Result.Message)" -Level $level
    if ($level -eq "ERROR") { return 1 }
    return 0
}

function Invoke-RegisterMenu {
    <#
        .SYNOPSIS
            Registers chosen basic Windows apps again that are still on this PC. Returns the exit code.
    #>
    $apps = @(
        @{ Id = "Microsoft.WindowsStore"; Name = "Microsoft Store" }
        @{ Id = "Microsoft.DesktopAppInstaller"; Name = "App Installer (winget)" }
        @{ Id = "Microsoft.SecHealthUI"; Name = "Windows Security" }
        @{ Id = "Microsoft.WindowsCalculator"; Name = "Calculator" }
        @{ Id = "Microsoft.WindowsNotepad"; Name = "Notepad" }
        @{ Id = "Microsoft.Paint"; Name = "Paint" }
        @{ Id = "Microsoft.ScreenSketch"; Name = "Snipping Tool" }
        @{ Id = "Microsoft.Windows.Photos"; Name = "Photos" }
        @{ Id = "Microsoft.WindowsCamera"; Name = "Camera" }
        @{ Id = "Microsoft.WindowsTerminal"; Name = "Windows Terminal" }
    )
    Write-Host "`nRepairs basic Windows apps whose files are still on this PC, for this account." -ForegroundColor Yellow
    for ($i = 0; $i -lt $apps.Count; $i++) { Write-Host " [$($i + 1)] $($apps[$i].Name)" -ForegroundColor White }
    $selection = @(ConvertTo-Selection -Text (Read-Host " Numbers (for example 1,4), A for the whole list, Enter cancels") -Count $apps.Count)

    $failed = 0
    foreach ($index in $selection) {
        foreach ($result in @(Restore-DefaultApp -AppId $apps[$index].Id)) { $failed += Write-AppResult -Name $apps[$index].Name -Result $result }
    }
    if ($failed -gt 0) { return $script:ExitSomeFailed }
    return $script:ExitDone
}

function Invoke-ReinstallMenu {
    <#
        .SYNOPSIS
            Installs basic Windows apps, or Store apps that this tool removed. Returns the exit code.
    #>
    $basic = @(
        @{ Id = "Store"; Name = "Microsoft Store" }
        @{ Id = "Calculator"; Name = "Windows Calculator" }
        @{ Id = "Notepad"; Name = "Windows Notepad" }
        @{ Id = "Paint"; Name = "Paint" }
        @{ Id = "Photos"; Name = "Microsoft Photos" }
        @{ Id = "Terminal"; Name = "Windows Terminal" }
    )
    $removed = @(Get-ReinstallableApp)

    Write-Host "`n=== REINSTALL WINDOWS APPS (for this account) ===" -ForegroundColor Cyan
    for ($i = 0; $i -lt $basic.Count; $i++) { Write-Host " [$($i + 1)] $($basic[$i].Name)" -ForegroundColor White }
    Write-Host " [A] All six apps above" -ForegroundColor Yellow
    if ($removed.Count -gt 0) { Write-Host " [R] Choose from $($removed.Count) apps this tool removed" -ForegroundColor Yellow }
    $answer = (Read-Host " Numbers, A or R. Enter cancels").Trim()

    $failed = 0
    if ($answer -eq "R" -and $removed.Count -gt 0) {
        for ($i = 0; $i -lt $removed.Count; $i++) { Write-Host " [$($i + 1)] $($removed[$i].DisplayName)" -ForegroundColor White }
        foreach ($index in @(ConvertTo-Selection -Text (Read-Host " Numbers, A for all, Enter cancels") -Count $removed.Count)) {
            $app = $removed[$index]
            Write-Host " -> $($app.DisplayName)..." -ForegroundColor Cyan
            $failed += Write-AppResult -Name $app.DisplayName -Result (Restore-RemovedApp -PackageFamilyName $app.PackageFamilyName -StoreId $app.StoreId)
        }
    }
    else {
        $selection = @(ConvertTo-Selection -Text $answer -Count $basic.Count)
        $preview = ($selection.Count -gt 0) -and (Confirm-Choice "Only preview?")
        foreach ($index in $selection) {
            Write-Host " -> $($basic[$index].Name)..." -ForegroundColor Cyan
            $failed += Write-AppResult -Name $basic[$index].Name -Result (Install-CommonWindowsApp -AppName $basic[$index].Id -WhatIf:$preview)
        }
    }
    if ($failed -gt 0) { return $script:ExitSomeFailed }
    return $script:ExitDone
}

#endregion

#region Screens

function Show-Header {
    <#
        .SYNOPSIS
            Prints the program name and the Windows version. Leaves earlier console text alone.
    #>
    $windows = Get-CimInstance Win32_OperatingSystem
    Write-Host ""
    Write-Host " ======================================================================" -ForegroundColor Cyan
    Write-Host "   NH WIN DEBLOATER v$($script:AppVersion)" -ForegroundColor White
    Write-Host "   Less Bloat. Better Windows." -ForegroundColor Gray
    Write-Host ("   Developed by Nadeem " + [char]0x2022 + " NH Digital " + [char]0x2122 + " | https://nhdigital.shop") -ForegroundColor DarkCyan
    Write-Host " ======================================================================" -ForegroundColor Cyan
    Write-Host ""
    Write-Host " [+] Operating System : $($windows.Caption) (Build $($windows.BuildNumber))" -ForegroundColor Green
    Write-Host " [+] PowerShell Ver   : $($PSVersionTable.PSVersion)" -ForegroundColor Green
}

function Show-SetupWindow {
    <#
        .SYNOPSIS
            Opens the window and waits until it is closed. Returns false if it ended with an error.
    #>
    try {
        if (-not (Test-Path $script:AppControllerScript)) { throw "UI controller not found at '$script:AppControllerScript'." }
        Import-Module $script:AppControllerScript -Force
        $null = Show-DebloaterWindow -ProjectRoot $script:ProjectRootDirectory
        return $true
    }
    catch {
        Write-DebloatLog -Message "The window stopped with an error: $($_.Exception.Message)" -Level "ERROR"
        return $false
    }
}

function Invoke-AppScan {
    <#
        .SYNOPSIS
            Lists installed apps that are not protected. Removes nothing.
    #>
    Write-Host "`nScanning installed apps..." -ForegroundColor Yellow
    $inventory = New-AppInventory -AllUsers
    foreach ($problem in $inventory.QueryErrors) { Write-DebloatLog -Message "The list is incomplete: $problem" -Level "WARN" }
    $installed = @(Get-InstalledDebloatApp -PresetsPath $script:PresetsDirectory -Inventory $inventory)
    $removable = @($installed | Where-Object { -not $_.IsProtected } | Sort-Object AppId)
    Write-Host "Found $($installed.Count) app packages, $($removable.Count) of them not protected:" -ForegroundColor Green
    $removable | Format-Table AppId, Version, @{ Name = "ForNewAccounts"; Expression = { $_.IsProvisioned } } -AutoSize | Out-Host
    Write-Host "To remove apps, open the window with option G." -ForegroundColor Gray
}

function Show-Menu {
    <#
        .SYNOPSIS
            Shows the text menu once, runs the chosen option and returns the exit code.
    #>
    Show-Header
    if (Test-Administrator) { Write-Host " [+] Administrator    : Yes" -ForegroundColor Green }
    else { Write-Host " [!] Administrator    : No. Options 2, 3, 4, 6 and 8 cannot change anything." -ForegroundColor Yellow }
    Write-Host ""
    Write-Host "Select an action to perform:" -ForegroundColor White
    Write-Host " [G] Open the window" -ForegroundColor Cyan
    Write-Host " [1] Preview options 2, 3, 4 and 8 (changes nothing)"
    Write-Host " [2] Apply privacy and telemetry settings"
    Write-Host " [3] Apply taskbar and File Explorer settings (restarts Explorer)"
    Write-Host " [4] Apply system and gaming settings (Game DVR, update sharing, lock screen, snap)"
    Write-Host " [5] List installed apps"
    Write-Host " [6] Undo earlier changes"
    Write-Host " [7] Repair basic Windows apps that are still on this PC"
    Write-Host " [8] Turn off AI features (Copilot sidebar, Recall, Edge, Paint, Notepad)"
    Write-Host " [9] Reinstall Windows apps and removed Store apps"
    Write-Host " [Q] Exit" -ForegroundColor Gray
    Write-Host ""

    switch ((Read-Host " Enter choice (G, 1-9, Q)").Trim()) {
        "G" { if (Show-SetupWindow) { return $script:ExitDone } else { return $script:ExitSomeFailed } }
        "1" { Show-TweakPreview -Group "Privacy", "Shell", "System", "AI"; return $script:ExitDone }
        "2" { return (Invoke-TweakGroup -Group "Privacy") }
        "3" {
            $code = Invoke-TweakGroup -Group "Shell"
            if ($code -in @($script:ExitDone, $script:ExitSomeFailed)) { Restart-ShellExplorer }
            return $code
        }
        "4" { return (Invoke-TweakGroup -Group "System") }
        "5" { Invoke-AppScan; return $script:ExitDone }
        "6" { return (Invoke-UndoMenu) }
        "7" { return (Invoke-RegisterMenu) }
        "8" {
            Write-Host " Windows deletes saved Recall snapshots when Recall is turned off. Undo cannot bring them back." -ForegroundColor Yellow
            if (-not (Confirm-Choice "Continue?")) { return $script:ExitStopped }
            return (Invoke-TweakGroup -Group "AI")
        }
        "9" { return (Invoke-ReinstallMenu) }
    }
    Write-Host "Nothing was changed." -ForegroundColor Gray
    return $script:ExitDone
}

function Wait-KeyPress {
    <#
        .SYNOPSIS
            Keeps the console open until a key is pressed, unless nobody is there to press one.
    #>
    Write-Host "`n More tools and updates: https://nhdigital.shop" -ForegroundColor DarkGray
    try {
        if ([System.Environment]::UserInteractive -and -not [System.Console]::IsInputRedirected) {
            Write-Host " Press any key to finish..." -ForegroundColor Gray
            $null = [System.Console]::ReadKey($true)
        }
    } catch {
        Write-Verbose "No interactive console: $($_.Exception.Message)"
    }
}

#endregion

# Paths, independent of the working directory
$CoreDirectory = $PSScriptRoot
$SrcDirectory = Split-Path -Parent $CoreDirectory
$script:ProjectRootDirectory = Split-Path -Parent $SrcDirectory
$script:PresetsDirectory = Join-Path $SrcDirectory "Presets"
$script:AppControllerScript = Join-Path $SrcDirectory "UI\AppController.ps1"

$versionFile = Join-Path $script:ProjectRootDirectory "VERSION.txt"
$script:AppVersion = if (Test-Path $versionFile) { (Get-Content -Path $versionFile -Raw).Trim() } else { "0.5" }

if ($Host -and $Host.UI -and $Host.UI.RawUI) {
    $Host.UI.RawUI.WindowTitle = "NH Win Debloater v$($script:AppVersion) - NH Digital"
}

foreach ($module in @("AppManager", "PrivacySearch", "ShellCustomization", "SystemTweaks", "ExecutionLog", "PreflightValidator", "TransactionJournal", "RollbackEngine", "RegistryProvider", "SettingCatalog", "ServiceProvider", "TaskProvider")) {
    Import-Module (Join-Path $CoreDirectory "$module.psm1") -Force -ErrorAction Stop
}
$null = Initialize-DebloatLogger -Version $script:AppVersion

if ($DryRun) {
    Show-Header
    $previewGroups = if ($Silent) { @("Privacy", "System") } else { @("Privacy", "Shell", "System", "AI") }
    Show-TweakPreview -Group $previewGroups
    exit $script:ExitDone
}

if ($Silent) {
    exit (Invoke-TweakGroup -Group "Privacy", "System" -Unattended)
}

if (-not $CLI) {
    # WPF needs a single-threaded apartment
    if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne [System.Threading.ApartmentState]::STA) {
        $process = Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile -ExecutionPolicy Bypass -STA -File `"$PSCommandPath`"" -NoNewWindow -PassThru
        $null = $process.Handle # without this the exit code is lost
        $process.WaitForExit()
        exit $process.ExitCode
    }
    if (Show-SetupWindow) { exit $script:ExitDone }
    Write-Host "Opening the text menu instead..." -ForegroundColor Yellow
}

$exitCode = Show-Menu
Wait-KeyPress
exit $exitCode
