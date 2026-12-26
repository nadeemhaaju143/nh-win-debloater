<#
    .SYNOPSIS
        NH Win Debloater - Session Rollback & Conflict Detection Engine
    .DESCRIPTION
        Undoes what a session changed, from the session's changes.jsonl: registry values, scheduled tasks,
        services and Start menu pins. Values the user changed later are left alone and reported.
        Also rolls back typed records of the session journal.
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
foreach ($dependency in @{ RegistryProvider = "Restore-TypedRegistryEntry"; ServiceProvider = "Restore-ExactServiceState"; TaskProvider = "Set-ScheduledTaskEnabledState"; SystemTweaks = "Mount-DefaultUserHive" }.GetEnumerator()) {
    if (-not (Test-Path -Path "function:$($dependency.Value)")) {
        Import-Module (Join-Path $PSScriptRoot "$($dependency.Key).psm1") -Global
    }
}

function Test-RollbackConflict {
    <#
        .SYNOPSIS
            Detects whether a target's current state was modified externally after the session backup.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Target,

        [Parameter(Mandatory = $false)]
        [object]$PreviousState,

        [Parameter(Mandatory = $false)]
        [object]$RequestedState,

        [Parameter(Mandatory = $false)]
        [object]$CurrentState
    )

    if ($null -eq $CurrentState) {
        return [PSCustomObject]@{
            Target        = $Target
            HasConflict   = $false
            Reason        = "No live state mismatch detected."
            CurrentState  = $CurrentState
            ExpectedState = $RequestedState
            PreviousState = $PreviousState
        }
    }

    $curStr = [string]$CurrentState
    $reqStr = if ($null -ne $RequestedState) { [string]$RequestedState } else { "" }
    $prevStr = if ($null -ne $PreviousState) { [string]$PreviousState } else { "" }

    $hasConflict = ($curStr -ne $reqStr -and $curStr -ne $prevStr)
    $reason = if ($hasConflict) {
        "Conflict: '$Target' current value '$curStr' differs from expected '$reqStr' and backup '$prevStr'."
    } else {
        "No conflict."
    }

    return [PSCustomObject]@{
        Target        = $Target
        HasConflict   = $hasConflict
        Reason        = $reason
        CurrentState  = $CurrentState
        ExpectedState = $RequestedState
        PreviousState = $PreviousState
    }
}

function Invoke-ItemRollback {
    <#
        .SYNOPSIS
            Rolls back a single journal record with conflict detection and optional ForceOverwrite.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [PSCustomObject]$Record,

        [Parameter(Mandatory = $false)]
        [object]$CurrentState = $null,

        [Parameter(Mandatory = $false)]
        [switch]$ForceOverwrite,

        [Parameter(Mandatory = $false)]
        [scriptblock]$RestoreAction
    )

    if (-not $Record.rollbackAvailable) {
        return [PSCustomObject]@{
            OperationId = $Record.operationId
            Target      = $Record.target
            Status      = "Skipped"
            Reason      = "Rollback not available for this operation."
        }
    }

    $conflict = Test-RollbackConflict -Target $Record.target -PreviousState $Record.previousState -RequestedState $Record.requestedState -CurrentState $CurrentState
    if ($conflict.HasConflict -and (-not $ForceOverwrite)) {
        Write-Warning $conflict.Reason
        return [PSCustomObject]@{
            OperationId = $Record.operationId
            Target      = $Record.target
            Status      = "Conflict"
            Reason      = $conflict.Reason
        }
    }

    if ($PSCmdlet.ShouldProcess($Record.target, "Rollback to previous state '$($Record.previousState)'")) {
        if (-not $RestoreAction) {
            return [PSCustomObject]@{
                OperationId = $Record.operationId
                Target      = $Record.target
                Status      = "Skipped"
                Reason      = "This record holds no state that can be restored."
            }
        }
        try {
            & $RestoreAction $Record | Out-Null
            return [PSCustomObject]@{
                OperationId = $Record.operationId
                Target      = $Record.target
                Status      = "Restored"
                Reason      = "Restored to '$($Record.previousState)'."
            }
        }
        catch {
            return [PSCustomObject]@{
                OperationId = $Record.operationId
                Target      = $Record.target
                Status      = "Failed"
                Reason      = $_.Exception.Message
            }
        }
    }

    return [PSCustomObject]@{
        OperationId = $Record.operationId
        Target      = $Record.target
        Status      = "Preview"
        Reason      = "WhatIf: Would restore '$($Record.target)' to '$($Record.previousState)'."
    }
}

function Invoke-CategoryRollback {
    <#
        .SYNOPSIS
            Rolls back all rollback-available operations for a specific category within a session.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$SessionId,

        [Parameter(Mandatory = $true)]
        [string]$Category,

        [Parameter(Mandatory = $false)]
        [string]$SessionsDirectory,

        [Parameter(Mandatory = $false)]
        [switch]$ForceOverwrite
    )

    return (Invoke-SessionRollback -SessionId $SessionId -SessionsDirectory $SessionsDirectory -CategoryFilter $Category -ForceOverwrite:$ForceOverwrite -WhatIf:$WhatIfPreference)
}

function Invoke-SessionRollback {
    <#
        .SYNOPSIS
            Rolls back an entire session by sessionId (or filtered by category) while preserving backup records.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$SessionId,

        [Parameter(Mandatory = $false)]
        [string]$SessionsDirectory,

        [Parameter(Mandatory = $false)]
        [string]$CategoryFilter,

        [Parameter(Mandatory = $false)]
        [switch]$ForceOverwrite,

        [Parameter(Mandatory = $false)]
        [scriptblock]$RestoreAction
    )

    if ([string]::IsNullOrWhiteSpace($SessionsDirectory)) {
        $SessionsDirectory = Join-Path $env:LOCALAPPDATA "NHWinDebloater\Sessions"
    }

    $sessionDir = Join-Path $SessionsDirectory $SessionId
    $journalPath = Join-Path $sessionDir "journal.json"
    if (-not (Test-Path $journalPath)) {
        throw "Session journal not found for '$SessionId' at '$journalPath'."
    }

    $raw = Get-Content -Path $journalPath -Raw -Encoding UTF8
    $records = if ([string]::IsNullOrWhiteSpace($raw)) { @() } else { @(($raw | ConvertFrom-Json) | ForEach-Object { $_ }) }
    if (-not [string]::IsNullOrWhiteSpace($CategoryFilter)) {
        $records = @($records | Where-Object { $_.category -eq $CategoryFilter })
    }

    if ($records.Count -gt 1) {
        $records = @($records[($records.Count - 1)..0])
    }
    $itemResults = [System.Collections.Generic.List[PSCustomObject]]::new()
    foreach ($rec in $records) {
        $actionToUse = $RestoreAction
        if (-not $actionToUse -and $rec.previousState -and
            $rec.previousState.PSObject.Properties["Path"] -and $rec.previousState.PSObject.Properties["Name"]) {
            $actionToUse = {
                param($record)
                $rb = Restore-TypedRegistryEntry -PreviousState $record.previousState -ExpectedAppliedValue $record.requestedState -ForceOverwrite:$ForceOverwrite -Confirm:$false
                if ($rb.Status -like "Error:*") {
                    throw $rb.Status
                }
                if ($rb.Status -eq "Conflict") {
                    throw "Conflict detected restoring '$($record.target)'."
                }
                return $rb
            }
        }
        $res = Invoke-ItemRollback -Record $rec -ForceOverwrite:$ForceOverwrite -RestoreAction $actionToUse -WhatIf:$WhatIfPreference
        $itemResults.Add($res)
    }

    return [PSCustomObject]@{
        SessionId       = $SessionId
        CategoryFilter  = $CategoryFilter
        TotalProcessed  = $itemResults.Count
        Restored        = @($itemResults | Where-Object { $_.Status -eq "Restored" }).Count
        Conflicts       = @($itemResults | Where-Object { $_.Status -eq "Conflict" }).Count
        Skipped         = @($itemResults | Where-Object { $_.Status -eq "Skipped" }).Count
        Failed          = @($itemResults | Where-Object { $_.Status -eq "Failed" }).Count
        BackupPreserved = (Test-Path $journalPath)
        Items           = $itemResults.ToArray()
    }
}

function Get-SessionsRoot {
    param([string]$SessionsDirectory)
    if ($SessionsDirectory) { return $SessionsDirectory }
    return (Join-Path $env:LOCALAPPDATA "NHWinDebloater\Sessions")
}

function Read-ChangeRecord {
    # Records of one session in the order they were made. A damaged line is counted, except a half-written last one:
    # the change itself is only made after its record is complete.
    param([string]$SessionPath)
    $records = [System.Collections.Generic.List[PSCustomObject]]::new()
    $damaged = 0
    $file = Join-Path $SessionPath "changes.jsonl"
    if (Test-Path -LiteralPath $file) {
        $lines = @([System.IO.File]::ReadAllLines($file) | Where-Object { $_.Trim() })
        for ($i = 0; $i -lt $lines.Count; $i++) {
            try { $records.Add(($lines[$i] | ConvertFrom-Json -ErrorAction Stop)) }
            catch { if ($i -lt $lines.Count - 1) { $damaged++ } }
        }
    }
    return [PSCustomObject]@{ Records = $records.ToArray(); Damaged = $damaged }
}

function Read-UndoState {
    param([string]$SessionPath)
    $file = Join-Path $SessionPath "undo.json"
    if (Test-Path -LiteralPath $file) {
        try { return @((Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json).RevertedCategories) }
        catch { Write-Verbose "Unreadable undo state '$file': $($_.Exception.Message)" }
    }
    return @()
}

function Get-DebloatSession {
    <#
        .SYNOPSIS
            Lists earlier runs that really changed something, newest first.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [string]$SessionsDirectory
    )

    $root = Get-SessionsRoot -SessionsDirectory $SessionsDirectory
    if (-not (Test-Path -LiteralPath $root)) { return @() }

    $sessions = foreach ($folder in @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue)) {
        $changes = Read-ChangeRecord -SessionPath $folder.FullName
        $removedApps = 0
        $journal = Join-Path $folder.FullName "journal.json"
        if (Test-Path -LiteralPath $journal) {
            try {
                $entries = Get-Content -LiteralPath $journal -Raw -Encoding UTF8 | ConvertFrom-Json
                $removedApps = @($entries | Where-Object { $_.category -eq "Apps" -and $_.result -in @("Success", "Partial") }).Count
            }
            catch { Write-Verbose "Unreadable journal '$journal': $($_.Exception.Message)" }
        }
        if ($changes.Records.Count -eq 0 -and $changes.Damaged -eq 0 -and $removedApps -eq 0) { continue }

        $time = $folder.CreationTime
        if ($changes.Records.Count -gt 0) {
            $culture = [System.Globalization.CultureInfo]::InvariantCulture
            $time = [datetime]::Parse($changes.Records[0].Time, $culture, [System.Globalization.DateTimeStyles]::RoundtripKind)
        }
        $categories = @($changes.Records | ForEach-Object { $_.Category } | Sort-Object -Unique)
        $reverted = @(Read-UndoState -SessionPath $folder.FullName)
        [PSCustomObject]@{
            SessionId          = $folder.Name
            Path               = $folder.FullName
            Time               = $time
            ChangeCount        = $changes.Records.Count
            Categories         = $categories
            RevertedCategories = $reverted
            Reverted           = ($categories.Count -gt 0 -and @($categories | Where-Object { $reverted -notcontains $_ }).Count -eq 0)
            RemovedAppCount    = $removedApps
        }
    }
    return @($sessions | Sort-Object -Property Time -Descending)
}

function Test-UndoAllowed {
    # Session files can be edited by any program of the user, while undo may run as administrator.
    # So machine-wide and new-account values are only written back when this tool is known to set them.
    param([PSCustomObject]$Record)
    if ($Record.Path -like "HKCU:\*") { return $true }
    if (-not (Test-KnownTweakValue -Path $Record.Path -Name $Record.Name)) { return $false }
    if ($Record.Path -like "*\CurrentVersion\Run" -and $Record.Existed) {
        return ([string]$Record.OldValue -match '^"?(%SystemRoot%|%windir%|[A-Z]:\\Windows|%LocalAppData%\\Microsoft|[A-Z]:\\Program Files( \(x86\))?\\Microsoft)[^"&|;]*\\OneDrive(Setup)?\.exe' -and [string]$Record.OldValue -notmatch '\.\.')
    }
    return $true
}

function Invoke-RegistryUndo {
    param([PSCustomObject]$Record, [bool]$Preview)
    if (-not (Test-UndoAllowed -Record $Record)) { return "Skipped", "This value is not one that the tool writes." }
    $previous = [PSCustomObject]@{ Path = $Record.Path; Name = $Record.Name; Existed = $Record.Existed; Value = $Record.OldValue; ValueKind = $Record.OldType }
    $result = Restore-TypedRegistryEntry -PreviousState $previous -ExpectedAppliedValue $Record.NewValue -ExpectedAppliedType $Record.NewType -Confirm:$false -WhatIf:$Preview
    if ($result.Status -eq "Conflict") { return "Conflict", "Changed after the tool ran, left as it is now." }
    if ($result.Status -eq "Deleted") { return "Restored", "Removed, it did not exist before." }
    return $result.Status, ""
}

function Invoke-TaskUndo {
    param([PSCustomObject]$Record, [bool]$Preview)
    if (Test-IsProtectedScheduledTask -TaskPath $Record.Path -TaskName $Record.Name) { return "Skipped", "Protected task." }
    $result = Set-ScheduledTaskEnabledState -TaskPath $Record.Path -TaskName $Record.Name -Enabled ($Record.OldValue -ne "Disabled") -Confirm:$false -WhatIf:$Preview
    if ($result.Status -eq "Success") { return "Restored", "" }
    if ($result.Status -like "Skipped*") { return "Skipped", "The task no longer exists." }
    return $result.Status, ""
}

function Invoke-ServiceUndo {
    param([PSCustomObject]$Record, [bool]$Preview)
    $current = Get-ExactServiceState -ServiceName $Record.Name
    if (-not $current.Exists) { return "Skipped", "The service no longer exists." }
    if ($current.StartType -ne $Record.NewValue -and $current.StartType -ne $Record.OldValue) {
        return "Conflict", "Changed after the tool ran, left as it is now."
    }
    $previous = [PSCustomObject]@{ Name = $Record.Name; StartType = $Record.OldValue; Status = $Record.OldType }
    $result = Restore-ExactServiceState -PreviousState $previous -Confirm:$false -WhatIf:$Preview
    if ($result.Status -eq "SkippedProtected") { return "Skipped", "Protected service." }
    return $result.Status, ""
}

function Invoke-FileUndo {
    # Only Start menu pins; the target is fixed by Restore-StartMenuLayout, not taken from the record
    param([PSCustomObject]$Record, [bool]$Preview)
    if (-not $Record.OldValue -or -not (Test-Path -LiteralPath $Record.OldValue)) { return "Error: the backup of the Start menu pins is missing.", "" }
    $rows = @(Restore-StartMenuLayout -BackupFile $Record.OldValue -Confirm:$false -WhatIf:$Preview)
    return $rows[0].Status, "Start menu pins as they were before the reset."
}

function Undo-DebloatSession {
    <#
        .SYNOPSIS
            Undoes everything one session changed, or only some categories of it.
        .DESCRIPTION
            Returns one row per change: SessionId, Kind, Path, Name, Category, Status, Message.
            Status is Restored, Conflict (changed by the user since, left alone), Skipped, Preview or 'Error: ...'.
            Removed apps are not reinstalled here; use Restore-RemovedApp.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$SessionId,

        [Parameter(Mandatory = $false)]
        [string[]]$Category,

        [Parameter(Mandatory = $false)]
        [string]$SessionsDirectory
    )

    $rows = [System.Collections.Generic.List[PSCustomObject]]::new()
    $addRow = {
        param($Record, [string]$Status, [string]$Message)
        $rows.Add([PSCustomObject]@{
                SessionId = $SessionId
                Kind      = $Record.Kind
                Path      = $Record.Path
                Name      = $Record.Name
                Category  = $Record.Category
                Status    = $Status
                Message   = $Message
            })
    }

    $sessionPath = Join-Path (Get-SessionsRoot -SessionsDirectory $SessionsDirectory) $SessionId
    $sessionRow = [PSCustomObject]@{ Kind = "Session"; Path = $sessionPath; Name = $SessionId; Category = "" }
    if ([System.IO.Path]::GetFileName($SessionId) -ne $SessionId -or -not (Test-Path -LiteralPath $sessionPath)) {
        & $addRow $sessionRow "Error: the session was not found." ""
        return $rows.ToArray()
    }

    $changes = Read-ChangeRecord -SessionPath $sessionPath
    $alreadyReverted = @(Read-UndoState -SessionPath $sessionPath)
    $records = @($changes.Records | Where-Object { $alreadyReverted -notcontains $_.Category -and (-not $Category -or $Category -contains $_.Category) })
    if ($changes.Damaged -gt 0) {
        & $addRow $sessionRow "Error: $($changes.Damaged) damaged record(s) in the session file could not be read." ""
    }
    if ($records.Count -eq 0) {
        & $addRow $sessionRow "Skipped" "Nothing left to undo here."
        return $rows.ToArray()
    }

    $preview = -not $PSCmdlet.ShouldProcess("Session $SessionId", "Undo $($records.Count) change(s)")
    $needsHive = @($records | Where-Object { $_.Hive -eq "DefaultUser" }).Count -gt 0
    $hiveReady = ($env:NH_DEFAULT_HIVE_MOUNTED -eq "1")
    $mountedHere = $false
    try {
        if ($needsHive -and -not $hiveReady -and -not $preview) {
            $mountedHere = [bool](Mount-DefaultUserHive -Confirm:$false)
            $hiveReady = $mountedHere
        }

        # Newest change first, so a value written twice ends at its oldest state
        for ($i = $records.Count - 1; $i -ge 0; $i--) {
            $record = $records[$i]
            if ($record.Hive -eq "DefaultUser" -and -not $hiveReady) {
                if ($preview) { & $addRow $record "Preview" "Profile for new accounts." }
                else { & $addRow $record "Error: the profile for new accounts could not be loaded." "" }
                continue
            }
            try {
                $status, $message = switch ($record.Kind) {
                    "Registry" { Invoke-RegistryUndo -Record $record -Preview $preview }
                    "Task" { Invoke-TaskUndo -Record $record -Preview $preview }
                    "Service" { Invoke-ServiceUndo -Record $record -Preview $preview }
                    "File" { Invoke-FileUndo -Record $record -Preview $preview }
                    default { "Skipped"; "Unknown kind of change." }
                }
                & $addRow $record $status $message
            }
            catch { & $addRow $record "Error: $($_.Exception.Message)" "" }
        }

        if (-not $preview) {
            # Keys the tool created are removed again once they are empty
            foreach ($record in @($changes.Records | Where-Object { $_.Kind -eq "Registry" -and $_.CreatedKey -and ($hiveReady -or $_.Hive -ne "DefaultUser") })) {
                try { Remove-EmptyRegistryKey -Path $record.Path -CreatedKey $record.CreatedKey -Confirm:$false }
                catch { Write-Verbose "Empty key '$($record.Path)' was left: $($_.Exception.Message)" }
            }
        }
    }
    finally {
        if ($mountedHere -and -not (Dismount-DefaultUserHive -Confirm:$false)) {
            & $addRow $sessionRow "Error: the profile for new accounts is still loaded. Restart Windows before adding an account." ""
        }
    }

    if (-not $preview -and @($rows | Where-Object { $_.Status -like "Error*" }).Count -eq 0) {
        $state = [PSCustomObject]@{
            RevertedCategories = @(@($alreadyReverted) + @($records | ForEach-Object { $_.Category }) | Sort-Object -Unique)
            Time               = (Get-Date).ToString("o")
        }
        try { $state | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $sessionPath "undo.json") -Encoding UTF8 -ErrorAction Stop }
        catch { & $addRow $sessionRow "Error: everything was undone, but this could not be noted: $($_.Exception.Message)" "" }
    }
    return $rows.ToArray()
}

function Undo-AllDebloatSession {
    <#
        .SYNOPSIS
            Undoes every session that is not undone yet, from the newest to the oldest.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $false)]
        [string]$SessionsDirectory
    )
    foreach ($session in @(Get-DebloatSession -SessionsDirectory $SessionsDirectory | Where-Object { -not $_.Reverted -and $_.ChangeCount -gt 0 })) {
        Undo-DebloatSession -SessionId $session.SessionId -SessionsDirectory $SessionsDirectory -WhatIf:$WhatIfPreference
    }
}

Export-ModuleMember -Function Test-RollbackConflict, Invoke-ItemRollback, Invoke-CategoryRollback, Invoke-SessionRollback, Get-DebloatSession, Undo-DebloatSession, Undo-AllDebloatSession
