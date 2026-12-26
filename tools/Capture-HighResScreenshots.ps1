<#
    .SYNOPSIS
        Draws the pictures of the README from the real window, without showing it and without changing the PC.
    .DESCRIPTION
        All preset apps are shown as installed and the PC details are examples, so nothing about this PC gets into
        the pictures. Run it with: powershell -STA -File .\tools\Capture-HighResScreenshots.ps1
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSReviewUnusedParameter', '')]
param(
    [string]$OutputPath,
    [string]$Language = "en-US",
    [ValidateSet("dark", "light")][string]$Theme = "dark"
)

$projectRoot = Split-Path -Parent $PSScriptRoot
if (-not $OutputPath) { $OutputPath = Join-Path $projectRoot "assets\screenshots" }
$null = New-Item -Path $OutputPath -ItemType Directory -Force
$OutputPath = (Resolve-Path $OutputPath).Path

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
. (Join-Path $projectRoot "src\UI\AppController.ps1")

function Save-WindowPicture {
    <#
        .SYNOPSIS
            Saves the present page of the window as a PNG file.
    #>
    param([System.Windows.Window]$Window, [string]$Name)
    $width = 1080
    $height = 740
    $Window.Dispatcher.Invoke([Action] { }, [System.Windows.Threading.DispatcherPriority]::ContextIdle)
    $page = $Window.Content
    $page.Measure([System.Windows.Size]::new($width, $height))
    $page.Arrange([System.Windows.Rect]::new(0, 0, $width, $height))
    $page.UpdateLayout()
    $bitmap = [System.Windows.Media.Imaging.RenderTargetBitmap]::new($width, $height, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
    $bitmap.Render($page)
    $encoder = [System.Windows.Media.Imaging.PngBitmapEncoder]::new()
    $encoder.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $stream = [System.IO.File]::Create((Join-Path $OutputPath $Name))
    try { $encoder.Save($stream) } finally { $stream.Close() }
    Write-Host " [+] $Name"
}

function Sync-AppliedMark {
    <#
        .SYNOPSIS
            Marks two example settings as 'on' instead of reading this PC.
    #>
    foreach ($setting in $script:Settings) {
        $setting.Applied = ($setting.Key -in "ShowExt", "TailoredExp")
        Sync-SettingBox -Setting $setting
    }
    Sync-SettingCard
}

Show-DebloaterWindow -ProjectRoot $projectRoot -DryRun -OnWindowReady {
    param($Window)
    $script:State.Animate = $false
    $script:State.IsAdmin = $true
    $script:State.Inventory = New-AppInventory
    $script:State.Apps = @(Get-AppCatalog -Inventory $script:State.Inventory -PresetsPath $script:State.PresetsPath | Where-Object { $_.Groups.Count -gt 0 })
    foreach ($app in $script:State.Apps) {
        $app.Installed = $true
        $app.InstalledForMe = $true
    }
    $script:State.Inventory = [PSCustomObject]@{ Installed = @(); QueryErrors = @() }
    $script:Ui.TxtHardwareSpecs.Text = "AMD Ryzen 7 5800X - 32 GB RAM"
    $script:Ui.TxtOsCaption.Text = "Windows 11 Pro"
    $script:Ui.ChkDryRunStage3.IsChecked = $false
    Sync-Theme -Theme $Theme
    Sync-Language -Language $Language
    $script:Ui.RadioScopeAllUsers.IsChecked = $true

    Save-WindowPicture -Window $Window -Name "main-window.png"
    Show-Modal -Name "ModalPreferences"
    Save-WindowPicture -Window $Window -Name "preferences-modal.png"
    Hide-Modal -Name "ModalPreferences"
    Show-Stage -Stage 3
    Save-WindowPicture -Window $Window -Name "review.png"
    $script:Ui.BtnCustomTuning.IsChecked = $true
    Show-Stage -Stage 2
    Save-WindowPicture -Window $Window -Name "stage2-app-selection.png"
    $script:Ui.TabStage2Controls.SelectedIndex = 1
    Show-SettingInfo -Row $script:Ui.ChkClassicContextMenu.Content
    Save-WindowPicture -Window $Window -Name "tweak-dropdowns.png"

    # The page for undo with example data
    $script:Ui.TxtNoSessions.Visibility = "Collapsed"
    $script:Ui.TxtNoRemovedApps.Visibility = "Collapsed"
    foreach ($day in 1, 9) {
        $null = $script:Ui.LstSessions.Items.Add((ConvertTo-ListRow -Label (Get-UiText "SesActive") -Tone "Green" -Title ([datetime]"2026-12-$day 18:30").ToString("g") -Detail (Get-UiText "SesDetail" 48, 12)))
    }
    foreach ($name in @("Clipchamp Video Editor", "Microsoft To Do", "MSN Weather")) {
        $box = [System.Windows.Controls.CheckBox]::new()
        $box.Content = $name
        $null = $script:Ui.ListRemovedApps.Items.Add($box)
    }
    $script:Ui.TxtToggleSelectiveRestoreText.Text = Get-UiText "UndoScopeAll"
    $script:Ui.TxtRestoreStatus.Text = Get-UiText "RestoreHint"
    Show-Stage -Stage 6
    Save-WindowPicture -Window $Window -Name "restore-manager.png"
}
