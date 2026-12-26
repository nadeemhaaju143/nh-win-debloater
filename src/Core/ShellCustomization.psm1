<#
    .SYNOPSIS
        NH Win Debloater - UI & Shell Customization Engine
    .DESCRIPTION
        Configures Windows 10 and 11 Taskbar, Start, and File Explorer behaviors,
        including icon alignment, search display, task view, widgets, chat, End Task,
        file extension visibility, and navigation pane clutter.
    .MODULEVERSION
        1.3.1
#>

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSProvideCommentHelp', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSShouldProcess', '', Justification = 'WhatIf is passed on to Set-RecordedRegistryValue, which calls ShouldProcess')]
param()

# Import what is missing, so this module works whichever module is loaded first
if (-not (Test-Path -Path "function:Set-RecordedRegistryValue")) {
    Import-Module (Join-Path $PSScriptRoot "RegistryProvider.psm1") -Global
}

function Set-RegistryPropertyHelper {
    # Kept as the name this module uses; Set-RecordedRegistryValue does the work
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [object]$Value,

        [ValidateSet("DWord", "String", "Binary", "MultiString", "ExpandString", "QWord")]
        [string]$PropertyType = "DWord"
    )
    return Set-RecordedRegistryValue -Path $Path -Name $Name -Value $Value -PropertyType $PropertyType -WhatIf:$WhatIfPreference
}

function Get-ShellSetting {
    <#
        .SYNOPSIS
            Retrieves current shell and taskbar configuration.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject[]])]
    param()

    $results = [System.Collections.Generic.List[PSCustomObject]]::new()
    $advPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
    $search = Get-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Search" -ErrorAction SilentlyContinue
    $adv = if (Test-Path $advPath) { Get-ItemProperty -Path $advPath -ErrorAction SilentlyContinue } else { $null }

    # Taskbar Alignment (0 = Left, 1 = Center)
    $results.Add([PSCustomObject]@{
        Id          = "TaskbarAlignment"
        Title       = "Taskbar Icon Alignment"
        Value       = if ($adv -and $null -ne $adv.TaskbarAl) { if ($adv.TaskbarAl -eq 0) { "Left" } else { "Center" } } else { "Default" }
        Category    = "Taskbar"
    })

    # Taskbar Search Mode
    $results.Add([PSCustomObject]@{
        Id          = "TaskbarSearchMode"
        Title       = "Taskbar Search Mode"
        Value       = if ($search -and $null -ne $search.SearchboxTaskbarMode) { $search.SearchboxTaskbarMode } else { 3 }
        Category    = "Taskbar"
    })

    # Taskbar Widgets
    $results.Add([PSCustomObject]@{
        Id          = "HideTaskbarWidgets"
        Title       = "Hide Taskbar Widgets"
        Value       = if ($adv -and $null -ne $adv.TaskbarDa) { ($adv.TaskbarDa -eq 0) } else { $false }
        Category    = "Taskbar"
    })

    # Taskbar Chat
    $results.Add([PSCustomObject]@{
        Id          = "HideTaskbarChat"
        Title       = "Hide Taskbar Chat"
        Value       = if ($adv -and $null -ne $adv.TaskbarMn) { ($adv.TaskbarMn -eq 0) } else { $false }
        Category    = "Taskbar"
    })

    # Taskbar Task View
    $results.Add([PSCustomObject]@{
        Id          = "HideTaskView"
        Title       = "Hide Task View Button"
        Value       = if ($adv -and $null -ne $adv.ShowTaskViewButton) { ($adv.ShowTaskViewButton -eq 0) } else { $false }
        Category    = "Taskbar"
    })

    # Taskbar End Task
    $devPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings"
    $dev = if (Test-Path $devPath) { Get-ItemProperty -Path $devPath -ErrorAction SilentlyContinue } else { $null }
    $results.Add([PSCustomObject]@{
        Id          = "EnableTaskbarEndTask"
        Title       = "Enable 'End Task' on Taskbar"
        Value       = if ($dev -and $null -ne $dev.TaskbarEndTask) { ($dev.TaskbarEndTask -eq 1) } else { $false }
        Category    = "Taskbar"
    })

    # File Explorer Show File Extensions
    $results.Add([PSCustomObject]@{
        Id          = "ShowFileExtensions"
        Title       = "Show Known File Extensions"
        Value       = if ($adv -and $null -ne $adv.HideFileExt) { ($adv.HideFileExt -eq 0) } else { $false }
        Category    = "FileExplorer"
    })

    # File Explorer Show Hidden Files
    $results.Add([PSCustomObject]@{
        Id          = "ShowHiddenFiles"
        Title       = "Show Hidden Files and Folders"
        Value       = if ($adv -and $null -ne $adv.Hidden) { ($adv.Hidden -eq 1) } else { $false }
        Category    = "FileExplorer"
    })

    # File Explorer Launch Location (1 = This PC, 2 = Home)
    $results.Add([PSCustomObject]@{
        Id          = "ExplorerLaunchTo"
        Title       = "Open File Explorer To"
        Value       = if ($adv -and $null -ne $adv.LaunchTo) { if ($adv.LaunchTo -eq 1) { "ThisPC" } else { "Home" } } else { "Home" }
        Category    = "FileExplorer"
    })

    return $results.ToArray()
}

function Set-ShellSetting {
    <#
        .SYNOPSIS
            Applies shell, taskbar, or file explorer configurations.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet("TaskbarAlignLeft", "TaskbarAlignCenter", "HideSearch", "ShowSearchIcon", "ShowSearchBox", "HideWidgets", "HideChat", "HideTaskView", "EnableEndTask", "ShowFileExtensions", "ShowHiddenFiles", "ExplorerToThisPC", "HideOneDriveNav", "HideGalleryNav", "HideSearchHighlights", "ShowCompactExplorer", "DisableSnapFlyout", "Hide3DObjects")]
        [string]$SettingId
    )

    $ops = [System.Collections.Generic.List[PSCustomObject]]::new()
    $advPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
    $searchPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Search"
    $allUsers = ($env:NH_DEBLOAT_TARGET_SCOPE -notin @("CurrentUser", "DefaultUser"))

    switch ($SettingId) {
        "TaskbarAlignLeft" {
            $ops.Add((Set-RegistryPropertyHelper -Path $advPath -Name "TaskbarAl" -Value 0 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        }
        "TaskbarAlignCenter" {
            $ops.Add((Set-RegistryPropertyHelper -Path $advPath -Name "TaskbarAl" -Value 1 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        }
        "HideSearch" {
            $ops.Add((Set-RegistryPropertyHelper -Path $searchPath -Name "SearchboxTaskbarMode" -Value 0 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        }
        "ShowSearchIcon" {
            $ops.Add((Set-RegistryPropertyHelper -Path $searchPath -Name "SearchboxTaskbarMode" -Value 1 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        }
        "ShowSearchBox" {
            $ops.Add((Set-RegistryPropertyHelper -Path $searchPath -Name "SearchboxTaskbarMode" -Value 3 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        }
        "HideWidgets" {
            # For all users the documented policy turns the whole Widgets feature off
            $policy = $null
            if ($allUsers) {
                $policy = Set-RegistryPropertyHelper -Path "HKLM:\SOFTWARE\Policies\Microsoft\Dsh" -Name "AllowNewsAndInterests" -Value 0 -PropertyType "DWord" -WhatIf:$WhatIfPreference
                $ops.Add($policy)
            }
            $button = Set-RegistryPropertyHelper -Path $advPath -Name "TaskbarDa" -Value 0 -PropertyType "DWord" -WhatIf:$WhatIfPreference
            if ($button.Status -like "Error*") {
                # Windows can protect this value from other programs; that protection is respected
                $hint = "Windows did not allow this change. Switch Widgets off in Settings > Personalization > Taskbar."
                if ($policy -and $policy.Status -eq "Success") {
                    $button.Status = "Skipped (Windows protects the taskbar button value; the Widgets policy was set)"
                    $hint = "If the button is still there after a restart, switch it off in Settings > Personalization > Taskbar."
                }
                $button | Add-Member -MemberType NoteProperty -Name Message -Value $hint -Force
            }
            $ops.Add($button)
        }
        "HideChat" {
            $ops.Add((Set-RegistryPropertyHelper -Path $advPath -Name "TaskbarMn" -Value 0 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        }
        "HideTaskView" {
            $ops.Add((Set-RegistryPropertyHelper -Path $advPath -Name "ShowTaskViewButton" -Value 0 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        }
        "EnableEndTask" {
            $devPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings"
            $ops.Add((Set-RegistryPropertyHelper -Path $devPath -Name "TaskbarEndTask" -Value 1 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        }
        "ShowFileExtensions" {
            $ops.Add((Set-RegistryPropertyHelper -Path $advPath -Name "HideFileExt" -Value 0 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        }
        "ShowHiddenFiles" {
            $ops.Add((Set-RegistryPropertyHelper -Path $advPath -Name "Hidden" -Value 1 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        }
        "ExplorerToThisPC" {
            $ops.Add((Set-RegistryPropertyHelper -Path $advPath -Name "LaunchTo" -Value 1 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        }
        "HideOneDriveNav" {
            $oneDrivePath = "HKCU:\Software\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}"
            $ops.Add((Set-RegistryPropertyHelper -Path $oneDrivePath -Name "System.IsPinnedToNameSpaceTree" -Value 0 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        }
        "HideGalleryNav" {
            $galleryId = "{e88865ea-0e1c-4e20-9aa6-edcd0212c87c}"
            $galleryPath = "HKCU:\Software\Classes\CLSID\$galleryId"
            if (-not $WhatIfPreference -and -not (Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\$galleryId")) {
                $ops.Add([PSCustomObject]@{ Path = $galleryPath; Name = "System.IsPinnedToNameSpaceTree"; Value = 0; Status = "Skipped (this Windows version has no Gallery)" })
            } else {
                $ops.Add((Set-RegistryPropertyHelper -Path $galleryPath -Name "System.IsPinnedToNameSpaceTree" -Value 0 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
            }
        }
        "HideSearchHighlights" {
            $ops.Add((Set-RegistryPropertyHelper -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings" -Name "IsDynamicSearchBoxEnabled" -Value 0 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
            if ($allUsers) {
                $ops.Add((Set-RegistryPropertyHelper -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search" -Name "EnableDynamicContentInWSB" -Value 0 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
            }
        }
        "ShowCompactExplorer" {
            $ops.Add((Set-RegistryPropertyHelper -Path $advPath -Name "UseCompactMode" -Value 1 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        }
        "DisableSnapFlyout" {
            $ops.Add((Set-RegistryPropertyHelper -Path $advPath -Name "EnableSnapAssistFlyout" -Value 0 -PropertyType "DWord" -WhatIf:$WhatIfPreference))
        }
        "Hide3DObjects" {
            $obj3dPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\MyComputer\NameSpace\{0DB7E03F-FC29-4DC6-9020-FF41B59E513A}"
            $ops.Add((Remove-RecordedRegistryKey -Path $obj3dPath -Category "Shell" -WhatIf:$WhatIfPreference))
        }
    }

    return $ops.ToArray()
}

function Restart-ShellExplorer {
    <#
        .SYNOPSIS
            Restarts explorer.exe cleanly to apply shell modifications.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param()

    if ($PSCmdlet.ShouldProcess("Process: explorer.exe", "Restart Windows Explorer to refresh Taskbar & Shell")) {
        try {
            Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
            Start-Sleep -Milliseconds 500
            if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) {
                Start-Process explorer.exe
            }
            Write-Verbose "Windows Explorer restarted successfully."
        }
        catch {
            Write-Warning "Failed to restart Windows Explorer: $($_.Exception.Message)"
        }
    }
}

Export-ModuleMember -Function Get-ShellSetting, Set-ShellSetting, Restart-ShellExplorer
