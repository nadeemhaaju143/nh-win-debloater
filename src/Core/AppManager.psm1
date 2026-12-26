<#
    .SYNOPSIS
        NH Win Debloater - Application Management Engine
    .DESCRIPTION
        Finds and removes AppX, provisioned and hybrid (OneDrive, Copilot) apps by exact name,
        protects Windows components, drivers, codecs, the Store and Edge, checks after every
        removal what is really left on the PC, and offers a reinstall of removed Store apps.
    .MODULEVERSION
        1.4.0
#>

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSProvideCommentHelp', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingEmptyCatchBlock', '')]
param()

# Apps that are never removed. A rule without '*' is an exact name, a rule with '*' is a prefix
# (publisher or name start). '*.Name*' matches the part after the publisher, for driver tools that
# PC makers publish under their own name. Keep src/Presets/ProtectedApps.json the same.
$script:ProtectedSystemPackages = @(
    # Store, servicing and security
    "Microsoft.WindowsStore",
    "Microsoft.StorePurchaseApp",
    "Microsoft.Services.Store.Engagement*",
    "Microsoft.DesktopAppInstaller",
    "Microsoft.Winget.Source*",
    "Microsoft.SecHealthUI",
    "Microsoft.Windows.SecHealthUI",
    "Microsoft.ApplicationCompatibilityEnhancements",
    "Microsoft.LanguageExperiencePack*",
    # Basic tools
    "Microsoft.WindowsTerminal*",
    "Microsoft.PowerShell*",
    "Microsoft.WindowsNotepad*",
    "Microsoft.ScreenSketch",
    "Microsoft.Paint",
    "Microsoft.MSPaint",
    "Microsoft.WindowsCalculator",
    "Microsoft.WindowsCamera",
    "Microsoft.WindowsAlarms",
    "Microsoft.WindowsSoundRecorder",
    "Microsoft.MicrosoftStickyNotes*",
    "Microsoft.ZuneMusic",
    "Microsoft.WindowsMediaPlayer",
    "Microsoft.Windows.Photos*",
    "WinRAR.ShellExtension*",
    "7zip*",
    "*.7zip*",
    "*.TranslucentTB*",
    # Edge and WebView2 (names, Store id)
    "Microsoft.Edge",
    "Microsoft.MicrosoftEdge*",
    "Microsoft.EdgeWebView2Runtime",
    "Microsoft.EdgeWebView*",
    "XPFFTQ037JWMHS",
    "Microsoft.StartExperiencesApp",
    # Runtimes other apps need
    "Microsoft.VCLibs*",
    "Microsoft.NET.Native*",
    "Microsoft.UI.Xaml*",
    "Microsoft.WindowsAppRuntime*",
    "Microsoft.WinAppRuntime*",
    "MicrosoftCorporationII.WinAppRuntime*",
    "MicrosoftCorporationII.WindowsAppRuntime*",
    "Microsoft.Ink.Handwriting*",
    # Codecs
    "Microsoft.HEIFImageExtension",
    "Microsoft.HEVCVideoExtension",
    "Microsoft.WebpImageExtension",
    "Microsoft.WebMediaExtensions",
    "Microsoft.AV1VideoExtension",
    "Microsoft.VP9VideoExtensions",
    "Microsoft.RawImageExtension",
    "Microsoft.MPEG2VideoExtension",
    "Microsoft.*VideoExtension*",
    "Microsoft.*ImageExtension*",
    "Microsoft.*Codec*",
    # Graphics, sound and chipset control panels
    "NVIDIACorp.*",
    "*.NVIDIA*",
    "AppUp.*",
    "IntelCorp*",
    "*.IntelGraphics*",
    "AdvancedMicroDevicesInc*",
    "*.AMDRadeon*",
    "RealtekSemiconductorCorp.*",
    "*.Realtek*",
    "DolbyLaboratories.*",
    "*.Dolby*",
    "DTSInc.*",
    "*.DTSX*",
    "*.MediaTek*",
    "*.Qualcomm*",
    "ASUS*",
    "B9ECED6F.ASUS*",
    "B9ECED6F.MyASUS*",
    "B9ECED6F.ROG*",
    "*.ArmouryCrate*",
    # Windows shell parts
    "Microsoft.Windows.ShellExperienceHost",
    "Microsoft.Windows.StartMenuExperienceHost",
    "Microsoft.Windows.Search*",
    "Microsoft.Windows.CloudExperienceHost",
    "Microsoft.Windows.ContentDeliveryManager",
    "Microsoft.Windows.PeopleExperienceHost",
    "Microsoft.Windows.NarratorQuickStart",
    "Microsoft.Windows.OOBENetwork*",
    "Microsoft.Windows.SecureAssessmentBrowser",
    "Microsoft.Windows.AssignedAccessLockApp",
    "Microsoft.Windows.Apprep.ChxApp",
    "Microsoft.Windows.AugLoop.CBS*",
    "Microsoft.Windows.PinningConfirmationDialog",
    "Microsoft.Windows.PrintQueueActionCenter",
    "Microsoft.Windows.XGpuEjectDialog",
    "Microsoft.Win32WebViewHost",
    "MicrosoftWindows.UndockedDevKit",
    "Windows.CBSPreview",
    "Windows.PrintDialog",
    "Windows.Printing*"
)

# Windows parts that are also left out of the app list. MicrosoftWindows.Client.WebExperience
# (widgets) is an ordinary Store app and is the one exception.
$script:CoreFrameworkPatterns = @(
    "MicrosoftWindows.Client.*",
    "Microsoft.SecHealthUI",
    "Microsoft.Windows.SecHealthUI",
    "Microsoft.Windows.ShellExperienceHost",
    "Microsoft.Windows.StartMenuExperienceHost",
    "Microsoft.MicrosoftEdge*",
    "Microsoft.EdgeWebView*",
    "Microsoft.VCLibs*",
    "Microsoft.UI.Xaml*",
    "Microsoft.NET.Native*",
    "Microsoft.WindowsAppRuntime*",
    "Microsoft.WinAppRuntime*",
    "MicrosoftCorporationII.WinAppRuntime*",
    "MicrosoftCorporationII.WindowsAppRuntime*",
    "Microsoft.Ink.Handwriting*",
    "Microsoft.DesktopAppInstaller",
    "Microsoft.AAD.BrokerPlugin",
    "Microsoft.AccountsControl",
    "Microsoft.AsyncTextService",
    "Microsoft.BioEnrollment",
    "Microsoft.CredDialogHost",
    "Microsoft.LockApp",
    "Microsoft.ECApp",
    "Microsoft.ApplicationCompatibilityEnhancements",
    "Microsoft.Windows.Search*",
    "Microsoft.*VideoExtension*",
    "Microsoft.*ImageExtension*",
    "Microsoft.WebMediaExtensions",
    "*RustDesk*",
    "*PortShare*",
    "*MediaTek*",
    "*Qualcomm*",
    "*Fastboot*",
    "*WinUSB*",
    "*libusb*",
    "FTDI*",
    "*.FTDI*",
    "*SiliconLabs*",
    "1527c705-839a-4832-9118-54d4Bd6a0c89",
    "c5e2524a-ea46-4f67-841f-6a9465d9d515",
    "E2A4F912-2574-4A75-9BB0-0D023378592B",
    "F46D4000-FD22-4DB4-AC8E-4E1DDDE828FE"
)

# Basic Windows apps that 'Restore-DefaultApp -AppId All' may register again.
$script:EssentialAppNames = @(
    "Microsoft.WindowsStore",
    "Microsoft.StorePurchaseApp",
    "Microsoft.DesktopAppInstaller",
    "Microsoft.SecHealthUI",
    "Microsoft.WindowsCalculator",
    "Microsoft.WindowsNotepad",
    "Microsoft.Paint",
    "Microsoft.ScreenSketch",
    "Microsoft.Windows.Photos",
    "Microsoft.WindowsCamera",
    "Microsoft.WindowsTerminal"
)

$script:DeprovisionedRoot = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Appx\AppxAllUserStore\Deprovisioned"
$script:VerifyAttemptCount = 5
$script:OneDriveVerifyAttemptCount = 15
$script:CachedProtectedAppsByPath = @{}
$script:CachedAppDefinitionsByPath = @{}
$script:CachedWingetIds = $null

function Test-NameRule {
    <#
        .SYNOPSIS
            Tests a package name against exact names and '*' prefix rules.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [string]$Name,
        [string[]]$Rule
    )

    if ([string]::IsNullOrWhiteSpace($Name)) { return $false }
    foreach ($entry in $Rule) {
        if ($entry.Contains("*")) {
            if ($Name -like $entry) { return $true }
        }
        elseif ($Name -eq $entry) { return $true }
    }
    return $false
}

function Get-ProtectedApp {
    <#
        .SYNOPSIS
            Returns the protection rules: the built-in list plus ProtectedApps.json, cached per PresetsPath.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [string]$PresetsPath
    )

    $cacheKey = if ([string]::IsNullOrWhiteSpace($PresetsPath)) { "__DEFAULT__" } else { $PresetsPath.Trim() }
    if ($script:CachedProtectedAppsByPath.ContainsKey($cacheKey)) {
        return [string[]]$script:CachedProtectedAppsByPath[$cacheKey]
    }

    # The built-in rules always apply, so a missing or damaged file cannot expose Windows parts
    $rules = [System.Collections.Generic.List[string]]::new()
    $rules.AddRange([string[]]$script:ProtectedSystemPackages)
    if ($PresetsPath -and (Test-Path (Join-Path $PresetsPath "ProtectedApps.json"))) {
        try {
            $jsonList = Get-Content (Join-Path $PresetsPath "ProtectedApps.json") -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($entry in $jsonList) {
                if (-not [string]::IsNullOrWhiteSpace($entry) -and -not $rules.Contains([string]$entry)) { $rules.Add([string]$entry) }
            }
        }
        catch {
            Write-Verbose "Could not load ProtectedApps.json: $($_.Exception.Message)"
        }
    }

    $script:CachedProtectedAppsByPath[$cacheKey] = $rules.ToArray()
    return [string[]]$script:CachedProtectedAppsByPath[$cacheKey]
}

function Test-IsProtectedApp {
    <#
        .SYNOPSIS
            Tests whether a package name (or any name in a list) is protected against removal.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $false)]
        [object]$AppId,

        [string]$PresetsPath
    )

    $protectedList = Get-ProtectedApp -PresetsPath $PresetsPath
    foreach ($singleId in @($AppId)) {
        if (Test-NameRule -Name ([string]$singleId) -Rule $protectedList) { return $true }
    }
    return $false
}

function Test-IsCoreSystemFramework {
    <#
        .SYNOPSIS
            Tests whether a package name belongs to a core Windows shell or runtime framework.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $false)]
        [string]$AppId
    )

    if ($AppId -eq "MicrosoftWindows.Client.WebExperience") { return $false }
    return (Test-NameRule -Name $AppId -Rule $script:CoreFrameworkPatterns)
}

function Get-PackageProtection {
    <#
        .SYNOPSIS
            Returns 'Protected' (by name), 'OSProtected' (Windows marks it as a system part) or an empty string.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string]$Name,
        [object]$Package,
        [string]$PresetsPath
    )

    if ((Test-IsProtectedApp -AppId $Name -PresetsPath $PresetsPath) -or (Test-IsCoreSystemFramework -AppId $Name)) { return "Protected" }
    if ($Package -and ($Package.NonRemovable -or $Package.IsFramework -or $Package.SignatureKind -eq "System")) { return "OSProtected" }
    return ""
}

function Get-CurrentUserSid {
    <#
        .SYNOPSIS
            Returns the SID of the account this process runs as.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
}

function Test-ElevatedAsOtherUser {
    <#
        .SYNOPSIS
            Returns true when this process runs as a different account than the one signed in on the desktop.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    try {
        $sessionId = [System.Diagnostics.Process]::GetCurrentProcess().SessionId
        $explorer = Get-CimInstance -ClassName Win32_Process -Filter "Name='explorer.exe' AND SessionId=$sessionId" -ErrorAction Stop | Select-Object -First 1
        if (-not $explorer) { return $false }
        $ownerSid = (Invoke-CimMethod -InputObject $explorer -MethodName GetOwnerSid -ErrorAction Stop).Sid
        return ($ownerSid -and $ownerSid -ne (Get-CurrentUserSid))
    }
    catch {
        Write-Verbose "Could not read the signed-in user: $($_.Exception.Message)"
        return $false
    }
}

function Get-InstalledPackageQuery {
    <#
        .SYNOPSIS
            Queries installed packages (main, framework and bundle) and keeps the error if Windows refuses.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [string]$Name,
        [switch]$AllUsers
    )

    $query = @{ PackageTypeFilter = @("Main", "Framework", "Bundle"); ErrorAction = "SilentlyContinue"; ErrorVariable = "queryError" }
    if ($Name) { $query.Name = $Name }
    if ($AllUsers) { $query.AllUsers = $true }

    $raw = @()
    $message = ""
    $queryError = $null
    try {
        $raw = @(Get-AppxPackage @query | Where-Object { $_ -and $_.Name })
        if (@($queryError).Count -gt 0 -and $queryError[0]) { $message = [string]$queryError[0] }
    }
    catch {
        $message = $_.Exception.Message
    }

    $rows = @(foreach ($package in $raw) {
        $users = @(foreach ($info in @($package.PackageUserInformation)) {
            if ($info) {
                [PSCustomObject]@{
                    Sid          = [string]$info.UserSecurityId.Sid
                    UserName     = [string]$info.UserSecurityId.Username
                    InstallState = [string]$info.InstallState
                }
            }
        })
        [PSCustomObject]@{
            Name              = [string]$package.Name
            PackageFullName   = [string]$package.PackageFullName
            PackageFamilyName = [string]$package.PackageFamilyName
            NonRemovable      = [bool]$package.NonRemovable
            IsFramework       = [bool]$package.IsFramework
            SignatureKind     = [string]$package.SignatureKind
            IsBundle          = [bool]$package.IsBundle
            Users             = $users
            Version           = [string]$package.Version
        }
    })

    return [PSCustomObject]@{
        Raw      = $raw
        Packages = $rows
        Error    = ($message -replace "\s+", " ").Trim()
    }
}

function Get-ProvisionedPackageQuery {
    <#
        .SYNOPSIS
            Queries the packages Windows installs for every new account and keeps the error if Windows refuses.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param()

    $raw = @()
    $message = ""
    $queryError = $null
    try {
        $raw = @(Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue -ErrorVariable queryError | Where-Object { $_ -and $_.DisplayName })
        if (@($queryError).Count -gt 0 -and $queryError[0]) { $message = [string]$queryError[0] }
    }
    catch {
        $message = $_.Exception.Message
    }

    $rows = @(foreach ($package in $raw) {
        [PSCustomObject]@{
            DisplayName       = [string]$package.DisplayName
            PackageName       = [string]$package.PackageName
            PackageFamilyName = "{0}_{1}" -f $package.DisplayName, ([string]$package.PackageName -split "_")[-1]
        }
    })

    return [PSCustomObject]@{
        Packages = $rows
        Error    = ($message -replace "\s+", " ").Trim()
    }
}

function New-AppInventory {
    <#
        .SYNOPSIS
            Scans installed and provisioned packages once, so many calls can share the result.
        .DESCRIPTION
            QueryErrors holds every refused query. FailedQueries names them (AllUsers, CurrentUser,
            Provisioned), so a caller can tell "not installed" from "could not be checked".
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Only reads the package lists.')]
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [switch]$AllUsers
    )

    $queryErrors = [System.Collections.Generic.List[string]]::new()
    $failedQueries = [System.Collections.Generic.List[string]]::new()

    $installed = Get-InstalledPackageQuery -AllUsers:$AllUsers
    if ($installed.Error) {
        $scopeName = if ($AllUsers) { "AllUsers" } else { "CurrentUser" }
        $failedQueries.Add($scopeName)
        $queryErrors.Add("Installed apps ($scopeName): $($installed.Error)")
        if ($AllUsers -and $installed.Packages.Count -eq 0) {
            # Show at least the apps of this account
            $installed = Get-InstalledPackageQuery
            if ($installed.Error) {
                $failedQueries.Add("CurrentUser")
                $queryErrors.Add("Installed apps (CurrentUser): $($installed.Error)")
            }
        }
    }

    $provisioned = Get-ProvisionedPackageQuery
    if ($provisioned.Error) {
        $failedQueries.Add("Provisioned")
        $queryErrors.Add("Apps for new accounts: $($provisioned.Error)")
    }

    $dependencyNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($package in $installed.Raw) {
        if ($package.IsBundle -or $package.IsFramework -or -not (Test-IsProtectedApp -AppId $package.Name)) { continue }
        foreach ($dependency in @($package.Dependencies)) {
            if ($dependency) { [void]$dependencyNames.Add(([string]$dependency -split "_")[0]) }
        }
    }

    return [PSCustomObject]@{
        AllUsers                 = [bool]$AllUsers
        Installed                = $installed.Packages
        Provisioned              = $provisioned.Packages
        ProtectedDependencyNames = @($dependencyNames)
        QueryErrors              = $queryErrors.ToArray()
        FailedQueries            = $failedQueries.ToArray()
    }
}

function Get-PackageUser {
    <#
        .SYNOPSIS
            Lists the accounts that have an inventory row installed, or (Pending) where Windows finishes the removal at the next sign-in.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [object]$Package,
        [switch]$Pending
    )

    # Windows adds "(pending removal)" to the state of an account that still has to sign in
    return @($Package.Users | Where-Object { $_ -and $_.InstallState -notin @("Staged", "NotInstalled") -and ($_.InstallState -like "*pending removal*") -eq [bool]$Pending })
}

function Test-PackageInstalled {
    <#
        .SYNOPSIS
            Tests whether an inventory row is really installed for the scope, not only staged on disk.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [object]$Package,
        [string]$TargetScope
    )

    # A query for the current account returns no user list: every row is installed for that account
    if (@($Package.Users).Count -eq 0) { return $true }
    $installedFor = @(Get-PackageUser -Package $Package)
    if ($TargetScope -eq "CurrentUser") {
        $sid = Get-CurrentUserSid
        $installedFor = @($installedFor | Where-Object { $_.Sid -eq $sid })
    }
    return ($installedFor.Count -gt 0)
}

function Get-OneDriveInstallInfo {
    <#
        .SYNOPSIS
            Detects OneDrive for this account, for the whole PC and in other user profiles, plus its AppX package.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [object]$Inventory
    )

    $registeredSetup = @{ User = $null; Machine = $null }
    $uninstallKeys = @(
        @{ Owner = "User"; Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\OneDriveSetup.exe" },
        @{ Owner = "Machine"; Path = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\OneDriveSetup.exe" },
        @{ Owner = "Machine"; Path = "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\OneDriveSetup.exe" }
    )
    foreach ($key in $uninstallKeys) {
        if ($registeredSetup[$key.Owner] -or -not (Test-Path $key.Path)) { continue }
        $props = Get-ItemProperty -Path $key.Path -ErrorAction SilentlyContinue
        if ("$($props.UninstallString)" -match '([A-Za-z]:\\[^"]*?OneDriveSetup\.exe)' -and (Test-Path $Matches[1])) {
            $registeredSetup[$key.Owner] = $Matches[1]
        }
    }

    $userSetup = $registeredSetup.User
    foreach ($candidate in @("$env:SystemRoot\System32\OneDriveSetup.exe", "$env:SystemRoot\SysWOW64\OneDriveSetup.exe")) {
        if (-not $userSetup -and (Test-Path $candidate)) { $userSetup = $candidate }
    }

    $perUser = [bool]$registeredSetup.User -or (Test-Path "$env:LOCALAPPDATA\Microsoft\OneDrive\OneDrive.exe")
    $machine = [bool]$registeredSetup.Machine
    foreach ($programDir in @($env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if ($programDir -and (Test-Path "$programDir\Microsoft OneDrive\OneDrive.exe")) { $machine = $true }
    }

    $appxPackages = if ($Inventory) {
        @($Inventory.Installed | Where-Object { $_.Name -eq "Microsoft.OneDriveSync" })
    } else {
        $query = Get-InstalledPackageQuery -Name "Microsoft.OneDriveSync" -AllUsers
        if ($query.Error -and $query.Packages.Count -eq 0) { $query = Get-InstalledPackageQuery -Name "Microsoft.OneDriveSync" }
        @($query.Packages)
    }

    return [PSCustomObject]@{
        IsInstalled      = ($perUser -or $machine -or $appxPackages.Count -gt 0)
        Win32Installed   = ($perUser -or $machine)
        AppxInstalled    = ($appxPackages.Count -gt 0)
        PerUserInstalled = $perUser
        MachineInstalled = $machine
        SetupPath        = $userSetup
        MachineSetupPath = $registeredSetup.Machine
        AppxPackages     = $appxPackages
    }
}

function Get-OneDriveOtherUser {
    <#
        .SYNOPSIS
            Lists the profile folders of other accounts that have their own copy of OneDrive.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param()

    $currentSid = Get-CurrentUserSid
    $profileRoot = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList"
    $folders = @(foreach ($key in @(Get-ChildItem -Path $profileRoot -ErrorAction SilentlyContinue)) {
        if ($key.PSChildName -notmatch '^S-1-(5-21|12-1)-' -or $key.PSChildName -eq $currentSid) { continue }
        $folder = [string]$key.GetValue("ProfileImagePath")
        if ($folder -and (Test-Path "$folder\AppData\Local\Microsoft\OneDrive\OneDrive.exe" -ErrorAction SilentlyContinue)) { $folder }
    })
    return [string[]]$folders
}

function Test-OneDriveFolderRedirect {
    <#
        .SYNOPSIS
            Tells whether Desktop, Documents or Pictures live inside OneDrive.
        .DESCRIPTION
            Returns an object. Test the IsRedirected property, not the object itself; Folders lists the paths.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param()

    $roots = [System.Collections.Generic.List[string]]::new()
    foreach ($candidate in @($env:OneDrive, $env:OneDriveConsumer, $env:OneDriveCommercial)) {
        if ($candidate) { $roots.Add($candidate.TrimEnd("\")) }
    }

    $shellFolders = Get-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders" -ErrorAction SilentlyContinue
    $redirected = @(foreach ($name in @("Desktop", "Personal", "My Pictures")) {
        $folder = [Environment]::ExpandEnvironmentVariables([string]$shellFolders.$name)
        if (-not $folder) { continue }
        $inside = $folder -match '\\OneDrive( - [^\\]+)?(\\|$)'
        foreach ($root in $roots) {
            if ("$folder\".StartsWith("$root\", [System.StringComparison]::OrdinalIgnoreCase)) { $inside = $true }
        }
        if ($inside) { $folder }
    })

    return [PSCustomObject]@{
        IsRedirected = ($redirected.Count -gt 0)
        Folders      = [string[]]$redirected
    }
}

function Invoke-HiddenProcess {
    <#
        .SYNOPSIS
            Runs a console program hidden and returns its exit code (null after a timeout) and output.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,

        [Parameter(Mandatory = $true)]
        [string]$ArgumentList,

        [int]$TimeoutSeconds = 120
    )

    $exitCode = $null
    $output = ""
    $tmpOut = [System.IO.Path]::GetTempFileName()
    $tmpErr = [System.IO.Path]::GetTempFileName()
    try {
        $proc = Start-Process -FilePath $FilePath -ArgumentList $ArgumentList -WindowStyle Hidden -RedirectStandardOutput $tmpOut -RedirectStandardError $tmpErr -PassThru -ErrorAction Stop
        # Windows PowerShell 5.1 loses the exit code unless the handle was opened before the process ends
        $null = $proc.Handle
        if ($proc.WaitForExit($TimeoutSeconds * 1000)) {
            $exitCode = $proc.ExitCode
            $output = [string](Get-Content -Path $tmpOut -Raw -Encoding UTF8 -ErrorAction SilentlyContinue)
        }
        else {
            try { $proc.Kill() } catch {}
        }
    }
    catch {
        Write-Verbose "Could not run '$FilePath': $($_.Exception.Message)"
    }
    finally {
        Remove-Item -Path $tmpOut, $tmpErr -Force -ErrorAction SilentlyContinue
    }

    return [PSCustomObject]@{ ExitCode = $exitCode; Output = $output }
}

function Get-InstalledWingetIdSet {
    <#
        .SYNOPSIS
            Runs 'winget list' once and caches the installed package ids.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.HashSet[string]])]
    param(
        [switch]$Refresh
    )

    if (-not $Refresh -and $null -ne $script:CachedWingetIds) { return $script:CachedWingetIds }

    $idSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    if (Get-Command "winget.exe" -ErrorAction SilentlyContinue) {
        $run = Invoke-HiddenProcess -FilePath "winget.exe" -ArgumentList "list --accept-source-agreements --disable-interactivity" -TimeoutSeconds 25
        foreach ($line in ($run.Output -split "`r?`n")) {
            if ($line -match '\s([A-Za-z0-9][A-Za-z0-9\._-]+\.[A-Za-z0-9\._-]+|XP[A-Z0-9]{12}|9[A-Z0-9]{11})\s') {
                [void]$idSet.Add($Matches[1])
            }
        }
    }

    $script:CachedWingetIds = $idSet
    return $script:CachedWingetIds
}

function Get-WingetPackageState {
    <#
        .SYNOPSIS
            Asks winget for one exact id. Returns Installed, NotInstalled or Unknown.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$PackageId
    )

    if (-not (Get-Command "winget.exe" -ErrorAction SilentlyContinue)) { return "NotInstalled" }
    $run = Invoke-HiddenProcess -FilePath "winget.exe" -ArgumentList "list --id $PackageId --exact --accept-source-agreements --disable-interactivity" -TimeoutSeconds 45
    if ($run.ExitCode -eq 0) { return "Installed" }
    # 0x8A150014: no installed package matches
    if ($run.ExitCode -eq -1978335212) { return "NotInstalled" }
    return "Unknown"
}

function Invoke-WingetUninstallRetry {
    <#
        .SYNOPSIS
            Runs a silent winget uninstall for one exact id in the current account.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$PackageId
    )

    if (-not (Get-Command "winget.exe" -ErrorAction SilentlyContinue)) { return $false }
    $run = Invoke-HiddenProcess -FilePath "winget.exe" -ArgumentList "uninstall --id $PackageId --exact --silent --accept-source-agreements --disable-interactivity" -TimeoutSeconds 90
    $script:CachedWingetIds = $null
    return ($run.ExitCode -eq 0)
}

function Register-DeprovisionedAppxKey {
    <#
        .SYNOPSIS
            Writes the Deprovisioned registry key, so a Windows feature update does not add the app again for new accounts.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$PackageFamilyName
    )

    if ([string]::IsNullOrWhiteSpace($PackageFamilyName)) { return $false }

    $deprovPath = Join-Path $script:DeprovisionedRoot $PackageFamilyName
    if ($PSCmdlet.ShouldProcess($deprovPath, "Mark AppX package family as Deprovisioned")) {
        try {
            if (-not (Test-Path $deprovPath)) {
                New-Item -Path $deprovPath -Force -ErrorAction Stop | Out-Null
            }
            return (Test-Path $deprovPath)
        }
        catch {
            Write-Verbose "Could not write Deprovisioned key '$deprovPath': $($_.Exception.Message)"
            return $false
        }
    }

    return $true
}

function Get-DebloatPreset {
    <#
        .SYNOPSIS
            Loads an app preset. Aliases are exact package names, Patterns are optional '*' name rules.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet("Default", "Minimal", "Deep")]
        [string]$PresetName,

        [Parameter(Mandatory = $true)]
        [string]$PresetsPath
    )

    $fileName = switch ($PresetName) {
        "Default" { "DefaultApps.json" }
        "Minimal" { "MinimalApps.json" }
        "Deep"    { "DeepDebloatApps.json" }
    }

    $filePath = Join-Path $PresetsPath $fileName
    if (-not (Test-Path $filePath)) {
        Write-Error "Preset file not found at path: $filePath"
        return @()
    }

    try {
        $data = Get-Content -Path $filePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $resultList = [System.Collections.Generic.List[PSCustomObject]]::new()
        foreach ($item in $data) {
            if (-not $item) { continue }
            $names = @((@($item.AppId) + @($item.Aliases)) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
            $primaryId = [string](@($item.AppId)[0])
            if ([string]::IsNullOrWhiteSpace($primaryId)) { continue }

            $resultList.Add([PSCustomObject]@{
                AppId          = $primaryId
                Aliases        = [string[]]$names
                Patterns       = [string[]]@($item.Patterns | Where-Object { $_ })
                DisplayName    = if ($item.DisplayName -is [string]) { $item.DisplayName } else { $primaryId }
                Description    = [string]$item.Description
                Recommendation = $item.Recommendation
                RemovalMethod  = $item.RemovalMethod
                StoreId        = [string]$item.StoreId
            })
        }
        return @($resultList)
    }
    catch {
        Write-Error "Failed to parse preset file '$fileName': $($_.Exception.Message)"
        return @()
    }
}

function Get-AppDefinition {
    <#
        .SYNOPSIS
            Looks up names, patterns and Store id of an app in the presets. Unknown ids stand for exactly that package name.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$AppId,

        [string]$PresetsPath
    )

    if ([string]::IsNullOrWhiteSpace($PresetsPath)) { $PresetsPath = Join-Path (Split-Path -Parent $PSScriptRoot) "Presets" }
    if (-not $script:CachedAppDefinitionsByPath.ContainsKey($PresetsPath)) {
        $entries = @(foreach ($presetName in @("Default", "Minimal", "Deep")) {
            Get-DebloatPreset -PresetName $presetName -PresetsPath $PresetsPath -ErrorAction SilentlyContinue
        })
        $index = @{}
        foreach ($entry in $entries) {
            if (-not $index.ContainsKey($entry.AppId)) { $index[$entry.AppId] = $entry }
        }
        foreach ($entry in $entries) {
            foreach ($alias in $entry.Aliases) {
                if (-not $index.ContainsKey($alias)) { $index[$alias] = $entry }
            }
        }
        $script:CachedAppDefinitionsByPath[$PresetsPath] = $index
    }

    $definition = $script:CachedAppDefinitionsByPath[$PresetsPath][$AppId]
    if ($definition) { return $definition }

    return [PSCustomObject]@{
        AppId          = $AppId
        Aliases        = [string[]]@($AppId)
        Patterns       = [string[]]@()
        DisplayName    = Format-AppDisplayName -PackageName $AppId
        Description    = ""
        Recommendation = "Optional"
        RemovalMethod  = "Appx"
        StoreId        = ""
    }
}

function Test-AppNameMatch {
    <#
        .SYNOPSIS
            Tests whether a real package name belongs to an app definition: exact name, or one of its patterns.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [object]$Definition,
        [string]$Name
    )

    if ($Definition.Aliases -contains $Name) { return $true }
    foreach ($pattern in $Definition.Patterns) {
        if ($Name -like $pattern) { return $true }
    }
    return $false
}

function Get-InstalledDebloatApp {
    <#
        .SYNOPSIS
            Lists installed and provisioned apps, OneDrive and Copilot included, one row per app name.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject[]])]
    param(
        [string]$PresetsPath,

        [switch]$ExcludeCoreFrameworks,

        [object]$Inventory
    )

    if (-not $Inventory) { $Inventory = New-AppInventory -AllUsers }
    $results = [System.Collections.Generic.Dictionary[string, PSCustomObject]]::new([System.StringComparer]::OrdinalIgnoreCase)

    foreach ($package in $Inventory.Installed) {
        $isCore = Test-IsCoreSystemFramework -AppId $package.Name
        if (($ExcludeCoreFrameworks -and $isCore) -or -not (Test-PackageInstalled -Package $package -TargetScope "AllUsers")) { continue }
        if ($results.ContainsKey($package.Name)) { continue }
        $results[$package.Name] = [PSCustomObject]@{
            AppId             = $package.Name
            PackageFullName   = $package.PackageFullName
            PackageFamilyName = $package.PackageFamilyName
            Publisher         = ($package.PackageFamilyName -split "_")[-1]
            IsProvisioned     = $false
            IsProtected       = [bool](Get-PackageProtection -Name $package.Name -Package $package -PresetsPath $PresetsPath)
            IsCoreFramework   = $isCore
            Version           = $package.Version
        }
    }

    foreach ($package in $Inventory.Provisioned) {
        $isCore = Test-IsCoreSystemFramework -AppId $package.DisplayName
        if ($ExcludeCoreFrameworks -and $isCore) { continue }
        if ($results.ContainsKey($package.DisplayName)) {
            $results[$package.DisplayName].IsProvisioned = $true
            continue
        }
        $results[$package.DisplayName] = [PSCustomObject]@{
            AppId             = $package.DisplayName
            PackageFullName   = $package.PackageName
            PackageFamilyName = $package.PackageFamilyName
            Publisher         = ($package.PackageFamilyName -split "_")[-1]
            IsProvisioned     = $true
            IsProtected       = [bool](Get-PackageProtection -Name $package.DisplayName -PresetsPath $PresetsPath)
            IsCoreFramework   = $isCore
            Version           = ([string]$package.PackageName -split "_")[1]
        }
    }

    # OneDrive and Copilot can exist under another name than the one the presets use
    $hybridApps = @(
        @{ Id = "Microsoft.OneDrive"; Present = (Get-OneDriveInstallInfo -Inventory $Inventory).IsInstalled },
        @{ Id = "Microsoft.Copilot"; Present = (@((Get-AppDefinition -AppId "Microsoft.Copilot" -PresetsPath $PresetsPath).Aliases | Where-Object { $results.ContainsKey($_) }).Count -gt 0) }
    )
    foreach ($app in $hybridApps) {
        if ($app.Present -and -not $results.ContainsKey($app.Id)) {
            $results[$app.Id] = [PSCustomObject]@{
                AppId             = $app.Id
                PackageFullName   = $app.Id
                PackageFamilyName = ""
                Publisher         = "Microsoft"
                IsProvisioned     = $false
                IsProtected       = $false
                IsCoreFramework   = $false
                Version           = ""
            }
        }
    }

    return [PSCustomObject[]]@($results.Values)
}

function Resolve-PresetApp {
    <#
        .SYNOPSIS
            Compares a preset with the PC: one row per preset app that says whether it is really there.
        .DESCRIPTION
            PackageNames holds the real package names behind the row, so a live list can leave them out.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$PresetsPath,

        [Parameter(Mandatory = $true)]
        [ValidateSet("Default", "Minimal", "Deep")]
        [string]$Preset,

        [object]$Inventory
    )

    if (-not $Inventory) { $Inventory = New-AppInventory -AllUsers }
    $oneDrive = $null

    # Look names up instead of comparing every preset entry with every package
    $userState = @{}
    foreach ($package in $Inventory.Installed) {
        if (-not (Test-PackageInstalled -Package $package -TargetScope "AllUsers")) { continue }
        if (-not $userState[$package.Name]) { $userState[$package.Name] = Test-PackageInstalled -Package $package -TargetScope "CurrentUser" }
    }
    $provisionedNames = @($Inventory.Provisioned.DisplayName | Where-Object { $_ })
    $allNames = @(@($userState.Keys) + $provisionedNames | Select-Object -Unique)

    foreach ($app in (Get-DebloatPreset -PresetName $Preset -PresetsPath $PresetsPath)) {
        $names = @($allNames | Where-Object { $app.Aliases -contains $_ -or ($app.Patterns.Count -gt 0 -and (Test-AppNameMatch -Definition $app -Name $_)) })
        $isInstalled = @($names | Where-Object { $userState.ContainsKey($_) }).Count -gt 0
        $forCurrentUser = @($names | Where-Object { $userState[$_] }).Count -gt 0
        if ($app.AppId -eq "Microsoft.OneDrive") {
            if (-not $oneDrive) { $oneDrive = Get-OneDriveInstallInfo -Inventory $Inventory }
            $isInstalled = $isInstalled -or $oneDrive.Win32Installed
            $forCurrentUser = $forCurrentUser -or $oneDrive.Win32Installed
        }

        $category = switch -Regex ($app.AppId) {
            'Xbox|Gaming'                           { "Xbox"; break }
            'Bing|Zune|Clipchamp|Media|Photo'       { "Media"; break }
            '^(Microsoft|MSTeams)'                  { "Microsoft"; break }
            '^(AD2F1837|Acer|B9ECED6F|SAMSUNG|9426MICRO|E0469640|E046963F|LGElectronics|Lenovo|DellInc)' { "OEM"; break }
            default                                 { "ThirdParty" }
        }

        [PSCustomObject]@{
            AppId                   = $app.AppId
            DisplayName             = $app.DisplayName
            Description             = $app.Description
            Recommendation          = $app.Recommendation
            Category                = $category
            IsInstalled             = $isInstalled
            InstalledForCurrentUser = $forCurrentUser
            IsProvisioned           = (@($names | Where-Object { $provisionedNames -contains $_ }).Count -gt 0)
            PackageNames            = [string[]]$names
            Aliases                 = $app.Aliases
            StoreId                 = $app.StoreId
        }
    }
}

function Get-AppPackageClassification {
    <#
        .SYNOPSIS
            Classifies a package name as Protected, NotRecommended, Optional or Safe.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$AppId,

        [Parameter(Mandatory = $false)]
        [string]$PresetsPath
    )

    if (Test-IsProtectedApp -AppId $AppId -PresetsPath $PresetsPath) { return "Protected" }
    if (Test-IsCoreSystemFramework -AppId $AppId) { return "NotRecommended" }
    if ($AppId -match "OneDrive|Copilot|OutlookForWindows|Teams|YourPhone|QuickAssist|Xbox|Gaming") { return "Optional" }
    if ($PresetsPath -and (Test-Path (Join-Path $PresetsPath "DefaultApps.json"))) {
        foreach ($entry in (Get-DebloatPreset -PresetName "Default" -PresetsPath $PresetsPath)) {
            if ($entry.Aliases -contains $AppId) { return "Safe" }
        }
    }
    return "Optional"
}

function Test-HasProtectedDependent {
    <#
        .SYNOPSIS
            Checks whether an installed protected app needs the given package.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$AppId,

        [object]$Inventory
    )

    if (-not $Inventory) { $Inventory = New-AppInventory }
    return ($Inventory.ProtectedDependencyNames -contains $AppId)
}

function Get-AppPresence {
    <#
        .SYNOPSIS
            Asks Windows again which of the given packages are still there for the scope.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [string[]]$Name,
        [string]$TargetScope
    )

    $installed = @()
    $provisioned = @()
    $pending = @()
    $errorText = ""

    if ($TargetScope -ne "DefaultUser") {
        $installed = @(foreach ($packageName in $Name) {
            $query = Get-InstalledPackageQuery -Name $packageName -AllUsers:($TargetScope -eq "AllUsers")
            if ($query.Error) { $errorText = $query.Error }
            $rows = @($query.Packages | Where-Object { $_.Name -eq $packageName })
            $pending += @($rows | ForEach-Object { Get-PackageUser -Package $_ -Pending })
            $rows | Where-Object { Test-PackageInstalled -Package $_ -TargetScope $TargetScope }
        })
    }
    if ($TargetScope -ne "CurrentUser") {
        $query = Get-ProvisionedPackageQuery
        if ($query.Error) { $errorText = $query.Error }
        $provisioned = @($query.Packages | Where-Object { $Name -contains $_.DisplayName })
    }

    return [PSCustomObject]@{
        Installed   = $installed
        Provisioned = $provisioned
        FullNames   = [string[]]@((@($installed.PackageFullName) + @($provisioned.PackageName)) | Where-Object { $_ } | Select-Object -Unique)
        Pending     = [string[]]@($pending | ForEach-Object { if ($_.UserName) { $_.UserName } else { $_.Sid } } | Select-Object -Unique)
        Error       = $errorText
    }
}

function Wait-AppAbsence {
    <#
        .SYNOPSIS
            Checks for a few seconds whether the packages are gone, because Windows can finish late.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [string[]]$Name,
        [string]$TargetScope
    )

    for ($attempt = 1; $attempt -le $script:VerifyAttemptCount; $attempt++) {
        $state = Get-AppPresence -Name $Name -TargetScope $TargetScope
        if (-not $state.Error -and $state.Installed.Count -eq 0 -and $state.Provisioned.Count -eq 0) { break }
        if ($attempt -lt $script:VerifyAttemptCount) { Start-Sleep -Seconds 1 }
    }
    return $state
}

function Invoke-PackageRemoval {
    <#
        .SYNOPSIS
            Removes one package and returns the error text, or an empty string. Never throws.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string]$PackageFullName,
        [string]$TargetScope,
        [string]$UserSid
    )

    try {
        if ($UserSid) { Remove-AppxPackage -Package $PackageFullName -User $UserSid -ErrorAction Stop | Out-Null }
        elseif ($TargetScope -eq "AllUsers") { Remove-AppxPackage -Package $PackageFullName -AllUsers -ErrorAction Stop | Out-Null }
        else { Remove-AppxPackage -Package $PackageFullName -ErrorAction Stop | Out-Null }
        return ""
    }
    catch {
        return ("{0}: {1}" -f $PackageFullName, ($_.Exception.Message -replace "\s+", " ").Trim())
    }
}

function Invoke-AppxRemoval {
    <#
        .SYNOPSIS
            Runs the removal steps for one app: new accounts, Deprovisioned key, bundles, main packages, single users.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [string[]]$Name,
        [string]$TargetScope,
        [object]$Before
    )

    $errorList = [System.Collections.Generic.List[string]]::new()
    $keyErrors = [System.Collections.Generic.List[string]]::new()
    $restart = @{ Needed = $false }

    $removeProvisioned = {
        param($Packages)
        foreach ($package in $Packages) {
            try {
                $result = Remove-AppxProvisionedPackage -Online -PackageName $package.PackageName -ErrorAction Stop
                if (@($result | Where-Object { $_.RestartNeeded }).Count -gt 0) { $restart.Needed = $true }
            }
            catch {
                $errorList.Add("$($package.PackageName) (new accounts): $(($_.Exception.Message -replace '\s+', ' ').Trim())")
            }
        }
    }

    if ($TargetScope -ne "CurrentUser") {
        & $removeProvisioned $Before.Provisioned
        foreach ($family in @((@($Before.Provisioned.PackageFamilyName) + @($Before.Installed.PackageFamilyName)) | Where-Object { $_ } | Select-Object -Unique)) {
            if (-not (Register-DeprovisionedAppxKey -PackageFamilyName $family -Confirm:$false)) {
                $keyErrors.Add("The block against a return after Windows updates could not be written for $family.")
            }
        }
    }

    if ($TargetScope -ne "DefaultUser") {
        # Bundles first: Windows removes the inner package together with its bundle
        foreach ($package in @($Before.Installed | Where-Object { $_.IsBundle })) {
            $message = Invoke-PackageRemoval -PackageFullName $package.PackageFullName -TargetScope $TargetScope
            if ($message) { $errorList.Add($message) }
        }

        $now = Get-AppPresence -Name $Name -TargetScope $TargetScope
        $left = if ($now.Error) { $Before.Installed } else { $now.Installed }
        foreach ($package in @($left | Where-Object { -not $_.IsBundle })) {
            $message = Invoke-PackageRemoval -PackageFullName $package.PackageFullName -TargetScope $TargetScope
            if ($message) { $errorList.Add($message) }
        }

        if ($TargetScope -eq "AllUsers") {
            $now = Get-AppPresence -Name $Name -TargetScope $TargetScope
            foreach ($package in @($now.Installed | Where-Object { -not $_.IsBundle })) {
                foreach ($user in @(Get-PackageUser -Package $package | Where-Object { $_.Sid })) {
                    $message = Invoke-PackageRemoval -PackageFullName $package.PackageFullName -TargetScope $TargetScope -UserSid $user.Sid
                    if ($message) { $errorList.Add($message) }
                }
            }
            # The first try can fail while an account still used the package
            & $removeProvisioned $now.Provisioned
        }
    }

    return [PSCustomObject]@{
        Errors         = $errorList.ToArray()
        KeyErrors      = $keyErrors.ToArray()
        RebootRequired = $restart.Needed
    }
}

function Invoke-RecordedRegistryChange {
    <#
        .SYNOPSIS
            Changes a registry value through the shared recorder, so undo knows about it. Returns an error text or an empty string.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Name,

        [object]$Value,

        [string]$PropertyType = "DWord",

        [switch]$Remove
    )

    $commandName = if ($Remove) { "Remove-RecordedRegistryValue" } else { "Set-RecordedRegistryValue" }
    if (-not (Get-Command $commandName -ErrorAction SilentlyContinue)) { return "$Name was not changed: the registry recorder is not loaded." }

    try {
        $result = if ($Remove) {
            Remove-RecordedRegistryValue -Path $Path -Name $Name -Category "Apps"
        } else {
            Set-RecordedRegistryValue -Path $Path -Name $Name -Value $Value -PropertyType $PropertyType -Category "Apps"
        }
        $failed = @($result | Where-Object { [string]$_.Status -like "Error*" })
        if ($failed.Count -gt 0) { return "${Name}: $($failed[0].Status)" }
        return ""
    }
    catch {
        return "${Name}: $($_.Exception.Message)"
    }
}

function Remove-DefaultProfileOneDrive {
    <#
        .SYNOPSIS
            Removes the OneDrive sign-in entries from the mounted Default profile, so new accounts do not install it.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [string]$HiveRoot = "HKLM:\NHDefaultUser"
    )

    $runPath = "$($HiveRoot.TrimEnd('\'))\Software\Microsoft\Windows\CurrentVersion\Run"
    $status = "Success"
    $message = "New accounts no longer install OneDrive at their first sign-in."
    $removed = @()

    if (-not (Test-Path $HiveRoot)) {
        $status = "Error: The profile for new accounts is not loaded."
        $message = "New accounts may still get OneDrive, because their profile template could not be opened."
    }
    else {
        $getEntry = {
            $run = Get-ItemProperty -Path $runPath -ErrorAction SilentlyContinue
            @("OneDriveSetup", "OneDrive" | Where-Object { $run -and $run.PSObject.Properties[$_] })
        }
        $found = @(& $getEntry)
        if ($found.Count -eq 0) {
            $status = "Skipped (not present)"
            $message = "New accounts do not start OneDrive setup."
        }
        elseif ($PSCmdlet.ShouldProcess($runPath, "Remove $($found -join ', ')")) {
            $failures = @(foreach ($name in $found) {
                $failure = Invoke-RecordedRegistryChange -Path $runPath -Name $name -Remove
                if ($failure) { $failure }
            })
            $left = @(& $getEntry)
            $removed = @($found | Where-Object { $left -notcontains $_ })
            if ($left.Count -gt 0) {
                $status = "Error: $((@($failures) + "Still present: $($left -join ', ')") -join ' ')"
                $message = "New accounts may still get OneDrive."
            }
        }
        else {
            $status = "Preview"
            $message = "The OneDrive setup entry for new accounts would be removed."
        }
    }

    return [PSCustomObject]@{
        Path    = $runPath
        Status  = $status
        Message = $message
        Removed = [string[]]$removed
    }
}

function Invoke-OneDriveRemoval {
    <#
        .SYNOPSIS
            Removes the desktop version of OneDrive within the scope and reports what is left.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [string]$TargetScope
    )

    $removed = [System.Collections.Generic.List[string]]::new()
    $remaining = [System.Collections.Generic.List[string]]::new()
    $notes = [System.Collections.Generic.List[string]]::new()

    if ($TargetScope -ne "DefaultUser") {
        $before = Get-OneDriveInstallInfo
        $removeMachine = ($before.MachineInstalled -and $TargetScope -eq "AllUsers")

        if ($before.PerUserInstalled -or $removeMachine) {
            $redirect = Test-OneDriveFolderRedirect
            if ($redirect.IsRedirected) {
                $notes.Add("Folders inside OneDrive: $($redirect.Folders -join ', '). Files that exist only online stay in the OneDrive cloud.")
            }
            $sessionId = [System.Diagnostics.Process]::GetCurrentProcess().SessionId
            foreach ($process in @(Get-Process -Name "OneDrive" -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sessionId })) {
                Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
            }
            if ($before.PerUserInstalled -and $before.SetupPath) {
                $null = Invoke-HiddenProcess -FilePath $before.SetupPath -ArgumentList "/uninstall" -TimeoutSeconds 180
            }
            if ($removeMachine -and $before.MachineSetupPath) {
                $null = Invoke-HiddenProcess -FilePath $before.MachineSetupPath -ArgumentList "/uninstall /allusers" -TimeoutSeconds 180
            }

            # The uninstaller returns before it has finished, so look at the result instead
            $waitForRemoval = {
                for ($attempt = 1; $attempt -le $script:OneDriveVerifyAttemptCount; $attempt++) {
                    $state = Get-OneDriveInstallInfo
                    if (-not $state.PerUserInstalled -and -not ($removeMachine -and $state.MachineInstalled)) { break }
                    if ($attempt -lt $script:OneDriveVerifyAttemptCount) { Start-Sleep -Seconds 1 }
                }
                $state
            }
            $after = & $waitForRemoval
            if ($after.PerUserInstalled -or ($removeMachine -and $after.MachineInstalled)) {
                $null = Invoke-WingetUninstallRetry -PackageId "Microsoft.OneDrive"
                $after = & $waitForRemoval
            }

            if ($before.PerUserInstalled) {
                if ($after.PerUserInstalled) { $remaining.Add("OneDrive (this account)") } else { $removed.Add("OneDrive (this account)") }
            }
            if ($removeMachine) {
                if ($after.MachineInstalled) { $remaining.Add("OneDrive (whole PC)") } else { $removed.Add("OneDrive (whole PC)") }
            }

            $runPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run"
            if (-not $after.PerUserInstalled -and (Get-ItemProperty -Path $runPath -Name "OneDrive" -ErrorAction SilentlyContinue)) {
                $failure = Invoke-RecordedRegistryChange -Path $runPath -Name "OneDrive" -Remove
                if ($failure) { $notes.Add($failure) }
            }
        }

        if ($before.MachineInstalled -and -not $removeMachine) {
            $remaining.Add("OneDrive (whole PC)")
            $notes.Add("OneDrive is installed for the whole PC. Choose All Users to remove it.")
        }
        if ($TargetScope -eq "AllUsers") {
            foreach ($folder in @(Get-OneDriveOtherUser | Where-Object { $_ })) {
                $remaining.Add("OneDrive ($(Split-Path -Leaf $folder))")
                $notes.Add("$(Split-Path -Leaf $folder) has an own copy of OneDrive that can only be removed while that person is signed in.")
            }
        }
    }

    if ($TargetScope -ne "CurrentUser") {
        $template = Remove-DefaultProfileOneDrive -Confirm:$false
        if ($template.Status -like "Error*") {
            $remaining.Add("OneDrive setup for new accounts")
            $notes.Add($template.Message)
        }
        elseif ($template.Status -eq "Success") { $removed.Add("OneDrive setup for new accounts") }
    }

    return [PSCustomObject]@{
        Removed   = $removed.ToArray()
        Remaining = $remaining.ToArray()
        Notes     = $notes.ToArray()
    }
}

function Get-WindowsBuildNumber {
    <#
        .SYNOPSIS
            Returns the Windows build number.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param()

    return [int](Get-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -ErrorAction SilentlyContinue).CurrentBuildNumber
}

function Invoke-OutlookReturnBlock {
    <#
        .SYNOPSIS
            On Windows 10, stops Windows Update from installing the new Outlook again (Microsoft's documented setting).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    if ((Get-WindowsBuildNumber) -ge 22000) { return "" }
    $path = "HKLM:\SOFTWARE\Microsoft\WindowsUpdate\Orchestrator\UScheduler_Oobe"
    $current = [string](Get-ItemProperty -Path $path -ErrorAction SilentlyContinue).BlockedOobeUpdaters
    $blocked = @()
    if ($current) {
        try { $blocked = @($current | ConvertFrom-Json | ForEach-Object { $_ }) }
        catch { return "BlockedOobeUpdaters has unexpected content and was left alone." }
    }
    if ($blocked -contains "MS_Outlook") { return "" }
    $newValue = ConvertTo-Json -InputObject @($blocked + "MS_Outlook") -Compress
    return (Invoke-RecordedRegistryChange -Path $path -Name "BlockedOobeUpdaters" -Value $newValue -PropertyType "String")
}

function Get-RemovalResult {
    <#
        .SYNOPSIS
            Builds the result object every path of Remove-DebloatApp returns.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [string]$AppId,
        [object]$Definition,
        [string]$Status,
        [string]$Message,
        [bool]$Verified = $false,
        [string[]]$RemovedPackage = @(),
        [string[]]$RemainingPackage = @(),
        [string[]]$PackageFamilyName = @(),
        [bool]$RebootRequired = $false
    )

    return [PSCustomObject]@{
        AppId              = $AppId
        DisplayName        = $Definition.DisplayName
        Status             = $Status
        Message            = $Message
        Verified           = $Verified
        RemovedPackages    = [string[]]@($RemovedPackage)
        RemainingPackages  = [string[]]@($RemainingPackage)
        PackageFamilyNames = [string[]]@($PackageFamilyName)
        StoreId            = $Definition.StoreId
        RebootRequired     = $RebootRequired
    }
}

function Invoke-AppRemoval {
    <#
        .SYNOPSIS
            Removes one checked app and decides the status from what Windows reports afterwards.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [string]$AppId,
        [object]$Definition,
        [string[]]$Name,
        [string]$TargetScope,
        [string]$WingetState
    )

    $isOneDrive = $Definition.AppId -eq "Microsoft.OneDrive"
    $isCopilot = $Definition.AppId -eq "Microsoft.Copilot"
    $wingetId = @($Definition.Aliases | Where-Object { $_ -match '^XP[A-Z0-9]{12}$' })[0]
    $removed = [System.Collections.Generic.List[string]]::new()
    $remaining = [System.Collections.Generic.List[string]]::new()
    $notes = [System.Collections.Generic.List[string]]::new()
    $errorList = [System.Collections.Generic.List[string]]::new()
    $families = @()
    $rebootRequired = $false
    $unchecked = ""

    if ($isCopilot -and $TargetScope -ne "DefaultUser") {
        Get-Process -Name "Copilot" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    }

    if ($isOneDrive) {
        $oneDrive = Invoke-OneDriveRemoval -TargetScope $TargetScope
        foreach ($item in $oneDrive.Removed) { $removed.Add($item) }
        foreach ($item in $oneDrive.Remaining) { $remaining.Add($item) }
        foreach ($item in $oneDrive.Notes) { $notes.Add($item) }
    }

    if ($Name.Count -gt 0) {
        $before = Get-AppPresence -Name $Name -TargetScope $TargetScope
        if ($before.Error) { $unchecked = $before.Error }
        if ($before.FullNames.Count -gt 0) {
            $families = @((@($before.Installed.PackageFamilyName) + @($before.Provisioned.PackageFamilyName)) | Where-Object { $_ } | Select-Object -Unique)
            $steps = Invoke-AppxRemoval -Name $Name -TargetScope $TargetScope -Before $before
            $rebootRequired = $steps.RebootRequired
            $after = Wait-AppAbsence -Name $Name -TargetScope $TargetScope

            # winget works in this account only, so it is the last resort for a copy that is still here
            $leftHere = @($after.Installed | Where-Object { Test-PackageInstalled -Package $_ -TargetScope "CurrentUser" })
            if ($leftHere.Count -gt 0 -and $Definition.StoreId) {
                $null = Invoke-WingetUninstallRetry -PackageId $Definition.StoreId
                $after = Wait-AppAbsence -Name $Name -TargetScope $TargetScope
            }

            $unchecked = $after.Error
            foreach ($item in $before.FullNames) {
                if ($unchecked -or $after.FullNames -contains $item) { $remaining.Add($item) } else { $removed.Add($item) }
            }
            foreach ($item in $after.FullNames) {
                if (-not $remaining.Contains($item)) { $remaining.Add($item) }
            }
            # Errors of steps that a later step made up for are not interesting
            if ($remaining.Count -gt 0) {
                foreach ($item in $steps.Errors) { $errorList.Add($item) }
                $userNames = @($after.Installed | ForEach-Object { Get-PackageUser -Package $_ } |
                    ForEach-Object { if ($_.UserName) { $_.UserName } else { $_.Sid } } | Select-Object -Unique)
                if ($userNames.Count -gt 0) { $notes.Add("Still installed for: $($userNames -join ', ').") }
                if (@($after.Provisioned).Count -gt 0) { $notes.Add("New accounts still get this app.") }
            }
            elseif ($after.Pending.Count -gt 0) {
                $rebootRequired = $true
                $notes.Add("Windows finishes the removal for $($after.Pending -join ', ') at the next sign-in.")
            }
            foreach ($item in $steps.KeyErrors) {
                $notes.Add($item)
                $remaining.Add("Deprovisioned key")
            }
        }
    }

    if ($WingetState -eq "Unknown") { $notes.Add("winget did not answer, so a desktop version could not be checked.") }
    if ($WingetState -eq "Installed") {
        $null = Invoke-WingetUninstallRetry -PackageId $wingetId
        if ((Get-WingetPackageState -PackageId $wingetId) -eq "NotInstalled") { $removed.Add("winget:$wingetId") } else { $remaining.Add("winget:$wingetId") }
    }

    if ($isCopilot -and $removed.Count -gt 0) {
        $policyPaths = @("HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot")
        if ($TargetScope -eq "AllUsers") { $policyPaths += "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot" }
        foreach ($path in $policyPaths) {
            $failure = Invoke-RecordedRegistryChange -Path $path -Name "TurnOffWindowsCopilot" -Value 1
            if ($failure) { $notes.Add($failure) }
        }
    }
    if ($Definition.AppId -eq "Microsoft.OutlookForWindows" -and $TargetScope -eq "AllUsers" -and $removed.Count -gt 0) {
        $failure = Invoke-OutlookReturnBlock
        if ($failure) { $notes.Add($failure) }
    }

    $status = "Success"
    $verified = $false
    $texts = [System.Collections.Generic.List[string]]::new()
    if ($unchecked) {
        $status = if ($removed.Count -gt 0) { "Partial" } else { "Failed" }
        $texts.Add("Windows refused the check, so it is not known whether the app is gone: $unchecked")
    }
    elseif ($remaining.Count -gt 0 -and $removed.Count -gt 0) {
        $status = "Partial"
        $texts.Add("Only partly removed. Still there: $($remaining -join ', ').")
    }
    elseif ($remaining.Count -gt 0) {
        $osErrors = @($errorList | Where-Object { $_ -match '0x80070032|part of Windows' })
        $status = if ($errorList.Count -gt 0 -and $osErrors.Count -eq $errorList.Count) { "SkippedOSProtected" } else { "Failed" }
        $texts.Add($(if ($status -eq "Failed") { "The app is still there: $($remaining -join ', ')." } else { "Windows does not allow this app to be removed." }))
    }
    elseif ($removed.Count -eq 0) {
        # It disappeared between the scan and now, or another entry of this run removed it
        $status = "Skipped - Not Installed"
        $verified = $true
        $texts.Add("The app is not on this PC any more.")
    }
    else {
        $verified = $true
        $texts.Add($(switch ($TargetScope) {
            "CurrentUser" { "Removed for this account only. Other accounts are unchanged, and new accounts still get the app if Windows includes it." }
            "AllUsers"    { "Removed for all accounts. New accounts do not get it either." }
            default       { "New accounts will not get this app. Existing accounts keep it." }
        }))
    }
    foreach ($item in $notes) { $texts.Add($item) }
    foreach ($item in ($errorList | Select-Object -Unique)) { $texts.Add($item) }

    return (Get-RemovalResult -AppId $AppId -Definition $Definition -Status $status -Message ($texts -join " ") -Verified $verified `
        -RemovedPackage $removed.ToArray() -RemainingPackage $remaining.ToArray() -PackageFamilyName $families -RebootRequired $rebootRequired)
}

function Remove-DebloatApp {
    <#
        .SYNOPSIS
            Removes the selected apps within one scope and returns one verified result per app.
        .DESCRIPTION
            CurrentUser: this account only. AllUsers: every existing account and new accounts.
            DefaultUser: new accounts only, the signed-in account is never changed.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true, ValueFromPipeline = $true)]
        [string[]]$AppIdList,

        [Parameter(Mandatory = $false)]
        [ValidateSet("CurrentUser", "AllUsers", "DefaultUser", "Provisioned", "DefaultUserProfile")]
        [string]$TargetScope = "CurrentUser",

        [string]$PresetsPath,

        [object]$Inventory
    )

    begin {
        $scope = if ($TargetScope -in @("Provisioned", "DefaultUserProfile")) { "DefaultUser" } else { $TargetScope }
        $scan = $Inventory
        $wrongUser = $null
    }

    process {
        foreach ($appId in $AppIdList) {
            if ([string]::IsNullOrWhiteSpace($appId)) { continue }
            $definition = Get-AppDefinition -AppId $appId -PresetsPath $PresetsPath
            $result = @{ AppId = $appId; Definition = $definition }

            if (Get-PackageProtection -Name $appId -PresetsPath $PresetsPath) {
                Write-Warning "Skipped protected system package: '$appId'"
                Get-RemovalResult @result -Status "SkippedProtected" -Message "This app is protected and is never removed."
                continue
            }

            if ($scope -eq "CurrentUser") {
                if ($null -eq $wrongUser) { $wrongUser = Test-ElevatedAsOtherUser }
                if ($wrongUser) {
                    Get-RemovalResult @result -Status "Failed" -Message "The tool runs as a different account than the signed-in one, so 'Current User' would change the wrong account. Choose All Users, or start the tool from an administrator account."
                    continue
                }
            }

            if (-not $scan -or ($scope -eq "AllUsers" -and -not $scan.AllUsers)) { $scan = New-AppInventory -AllUsers:($scope -eq "AllUsers") }

            # 1. Which packages does this id really stand for, and may they be removed?
            $installed = @()
            $provisioned = @()
            if ($scope -ne "DefaultUser") {
                $installed = @($scan.Installed | Where-Object { (Test-AppNameMatch -Definition $definition -Name $_.Name) -and (Test-PackageInstalled -Package $_ -TargetScope $scope) })
            }
            if ($scope -ne "CurrentUser") {
                $provisioned = @($scan.Provisioned | Where-Object { Test-AppNameMatch -Definition $definition -Name $_.DisplayName })
            }

            $allowed = [System.Collections.Generic.List[string]]::new()
            $blocked = [System.Collections.Generic.List[string]]::new()
            foreach ($name in @((@($installed.Name) + @($provisioned.DisplayName)) | Where-Object { $_ } | Select-Object -Unique)) {
                $reasons = @($scan.Installed | Where-Object { $_.Name -eq $name } | ForEach-Object { Get-PackageProtection -Name $name -Package $_ -PresetsPath $PresetsPath })
                $reasons += Get-PackageProtection -Name $name -PresetsPath $PresetsPath
                if ($reasons -contains "Protected") { $blocked.Add("SkippedProtected") }
                elseif ($reasons -contains "OSProtected") { $blocked.Add("SkippedOSProtected") }
                elseif (Test-HasProtectedDependent -AppId $name -Inventory $scan) { $blocked.Add("SkippedProtectedDependency") }
                else { $allowed.Add($name) }
            }

            # 2. OneDrive and Copilot also exist outside the package lists
            $extraFound = $false
            $wingetState = ""
            $checkErrors = [System.Collections.Generic.List[string]]::new()
            if ($definition.AppId -eq "Microsoft.OneDrive") {
                $extraFound = if ($scope -eq "DefaultUser") { $true } else {
                    ((Get-OneDriveInstallInfo -Inventory $scan).Win32Installed -or $scope -eq "AllUsers")
                }
            }
            $wingetId = @($definition.Aliases | Where-Object { $_ -match '^XP[A-Z0-9]{12}$' })[0]
            if ($wingetId -and $scope -ne "DefaultUser") {
                if ($WhatIfPreference) { $checkErrors.Add("winget is only asked for a desktop version in a real run.") }
                else {
                    $wingetState = Get-WingetPackageState -PackageId $wingetId
                    if ($wingetState -eq "Unknown") { $checkErrors.Add("winget did not answer for $wingetId.") }
                }
            }

            # 3. Nothing to remove: say why, and never call a refused scan "not installed"
            if ($allowed.Count -eq 0 -and -not $extraFound -and $wingetState -ne "Installed") {
                if ($blocked.Count -gt 0) {
                    $status = $blocked[0]
                    $message = switch ($status) {
                        "SkippedProtected"   { "This app is protected and is never removed." }
                        "SkippedOSProtected" { "This is a part of Windows and cannot be removed." }
                        default              { "A protected Windows app needs this package." }
                    }
                    Write-Warning "Skipped '$appId': $message"
                    Get-RemovalResult @result -Status $status -Message $message
                    continue
                }

                $neededQueries = switch ($scope) {
                    "CurrentUser" { @("CurrentUser") }
                    "AllUsers"    { @("AllUsers", "Provisioned") }
                    default       { @("Provisioned") }
                }
                if (@($neededQueries | Where-Object { $scan.FailedQueries -contains $_ }).Count -gt 0) { $checkErrors.AddRange([string[]]$scan.QueryErrors) }

                if ($checkErrors.Count -eq 0) {
                    $message = if ($scope -eq "DefaultUser") { "New accounts do not get this app. Existing accounts were not changed." } else { "The app is not installed." }
                    Get-RemovalResult @result -Status "Skipped - Not Installed" -Message $message -Verified $true
                }
                elseif ($WhatIfPreference) {
                    Get-RemovalResult @result -Status "Preview" -Message "WhatIf: it could not be checked whether this app is installed. $($checkErrors -join ' ')"
                }
                else {
                    Get-RemovalResult @result -Status "Failed" -Message "It could not be checked whether this app is installed. Run the tool as administrator. $($checkErrors -join ' ')"
                }
                continue
            }

            # 4. Remove and verify
            if ($PSCmdlet.ShouldProcess("App: $appId (Scope: $scope)", "Remove")) {
                $previousScope = $env:NH_DEBLOAT_TARGET_SCOPE
                try {
                    $env:NH_DEBLOAT_TARGET_SCOPE = $scope
                    Invoke-AppRemoval -AppId $appId -Definition $definition -Name $allowed.ToArray() -TargetScope $scope -WingetState $wingetState
                }
                catch {
                    Get-RemovalResult @result -Status "Failed" -Message "Unexpected error: $($_.Exception.Message)"
                }
                finally {
                    $env:NH_DEBLOAT_TARGET_SCOPE = $previousScope
                }
            }
            else {
                Get-RemovalResult @result -Status "Preview" -Message "WhatIf: '$appId' would be removed (Scope: $scope)."
            }
        }
    }
}

function Get-ReinstallableApp {
    <#
        .SYNOPSIS
            Lists apps this tool removed that can be installed again from the Microsoft Store.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [string]$SessionsPath = (Join-Path $env:LOCALAPPDATA "NHWinDebloater\Sessions")
    )

    $present = @((Get-InstalledPackageQuery).Packages.PackageFamilyName)
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    # Session folders start with the date, so the newest removal of an app comes first
    foreach ($folder in @(Get-ChildItem -Path $SessionsPath -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending)) {
        $journal = Join-Path $folder.FullName "journal.json"
        if (-not (Test-Path $journal)) { continue }
        try { $records = @(Get-Content -Path $journal -Raw -Encoding UTF8 | ConvertFrom-Json | ForEach-Object { $_ }) }
        catch {
            Write-Verbose "Could not read '$journal': $($_.Exception.Message)"
            continue
        }

        foreach ($record in $records) {
            $state = $record.previousState
            if ($record.category -ne "Apps" -or $record.result -notin @("Success", "Partial") -or -not $state.StoreId) { continue }
            $familyNames = @($state.PackageFamilyNames | Where-Object { $_ })
            if ($familyNames.Count -eq 0 -or @($familyNames | Where-Object { $present -contains $_ }).Count -gt 0) { continue }
            if (-not $seen.Add([string]$state.StoreId)) { continue }

            $appId = [string]$record.operationId -replace '^App\.', ''
            [PSCustomObject]@{
                AppId              = $appId
                DisplayName        = if ($state.DisplayName) { [string]$state.DisplayName } else { (Get-AppDefinition -AppId $appId).DisplayName }
                PackageFamilyName  = $familyNames[0]
                PackageFamilyNames = [string[]]$familyNames
                StoreId            = [string]$state.StoreId
                RemovedAt          = $record.timestamp
                SessionId          = $folder.Name
            }
        }
    }
}

function Restore-RemovedApp {
    <#
        .SYNOPSIS
            Installs a removed app again from the Microsoft Store for this account and checks the result.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidatePattern('^[A-Za-z0-9.\-]+_[A-Za-z0-9]{13}$')]
        [string]$PackageFamilyName,

        [Parameter(Mandatory = $true)]
        [ValidatePattern('^(9[A-Za-z0-9]{11}|XP[A-Za-z0-9]{12})$')]
        [string]$StoreId
    )

    $status = "Preview"
    $message = "WhatIf: $PackageFamilyName would be installed from the Microsoft Store ($StoreId)."
    $verified = $false

    if ($PSCmdlet.ShouldProcess($PackageFamilyName, "Install again from the Microsoft Store ($StoreId)")) {
        $status = "Failed"
        if (-not (Get-Command "winget.exe" -ErrorAction SilentlyContinue)) {
            $message = "winget is not available. Open the app in the Microsoft Store: ms-windows-store://pdp/?ProductId=$StoreId"
        }
        else {
            $keyPath = Join-Path $script:DeprovisionedRoot $PackageFamilyName
            $hadKey = Test-Path $keyPath
            $keyNote = ""
            if ($hadKey) {
                try { Remove-Item -Path $keyPath -Force -ErrorAction Stop }
                catch {
                    $hadKey = $false
                    $keyNote = " New accounts stay blocked for this app: $($_.Exception.Message)"
                }
            }

            $run = Invoke-HiddenProcess -FilePath "winget.exe" -ArgumentList "install --id $StoreId --source msstore --exact --silent --accept-package-agreements --accept-source-agreements --disable-interactivity" -TimeoutSeconds 600
            $name = ($PackageFamilyName -split "_")[0]
            for ($attempt = 1; $attempt -le $script:VerifyAttemptCount; $attempt++) {
                $verified = @((Get-InstalledPackageQuery -Name $name).Packages | Where-Object { $_.PackageFamilyName -eq $PackageFamilyName }).Count -gt 0
                if ($verified) { break }
                if ($attempt -lt $script:VerifyAttemptCount) { Start-Sleep -Seconds 1 }
            }

            if ($verified) {
                $status = "Success"
                $message = "Installed again for this account. Its earlier data is not restored.$keyNote"
            }
            else {
                $code = if ($null -eq $run.ExitCode) { "timeout" } else { $run.ExitCode }
                $message = "The app is not installed (winget: $code). Try the Microsoft Store: ms-windows-store://pdp/?ProductId=$StoreId"
                # Nothing came back, so keep the app away from new accounts as before
                if ($hadKey) { $null = Register-DeprovisionedAppxKey -PackageFamilyName $PackageFamilyName -Confirm:$false }
            }
        }
    }

    return [PSCustomObject]@{
        PackageFamilyName = $PackageFamilyName
        StoreId           = $StoreId
        Status            = $status
        Message           = $message
        Verified          = $verified
    }
}

function Get-AppManifestPath {
    <#
        .SYNOPSIS
            Finds the newest manifest of one exact package on disk, without resource packages.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$PackageName
    )

    $architecture = if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") { "arm64|neutral" } elseif ($env:PROCESSOR_ARCHITECTURE -eq "x86") { "x86|neutral" } else { "x64|neutral" }
    $manifest = Get-ChildItem -Path "$env:ProgramFiles\WindowsApps\$($PackageName)_*\AppxManifest.xml" -ErrorAction SilentlyContinue |
        Where-Object { $_.Directory.Name -match "_($architecture)__[a-z0-9]{13}$" } |
        Sort-Object { [version]($_.Directory.Name -split "_")[1] } -Descending | Select-Object -First 1
    return [string]$manifest.FullName
}

function Restore-DefaultApp {
    <#
        .SYNOPSIS
            Registers basic Windows apps again that are still on disk. 'All' means the basic apps only, never removed bloatware.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $false)]
        [string]$AppId = "All"
    )

    $names = if ($AppId -eq "All") { $script:EssentialAppNames } else { @($AppId) }
    if (-not $PSCmdlet.ShouldProcess("Target: $AppId", "Register basic Windows apps again")) {
        return @([PSCustomObject]@{
            AppId   = $AppId
            Status  = "Preview"
            Message = "WhatIf: would register again if still on disk: $($names -join ', ')."
        })
    }

    return @(foreach ($name in $names) {
        $status = "Success"
        $manifest = Get-AppManifestPath -PackageName $name
        $message = "Registered from $manifest"
        if (-not $manifest) {
            $status = "Skipped - Not Installed"
            $message = "Not on disk any more. Install it from the Microsoft Store."
        }
        else {
            try { Add-AppxPackage -DisableDevelopmentMode -Register $manifest -ErrorAction Stop }
            catch {
                $status = "Error"
                $message = $_.Exception.Message
            }
        }
        [PSCustomObject]@{ AppId = $name; Status = $status; Message = $message }
    })
}

function Export-DebloatProfile {
    <#
        .SYNOPSIS
            Exports current selection of bloatware packages and system tweaks to a portable JSON profile.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath,

        [Parameter(Mandatory = $false)]
        [string]$ProfileName = "Custom Preset Profile",

        [Parameter(Mandatory = $false)]
        [string[]]$SelectedApps = @(),

        [Parameter(Mandatory = $false)]
        [hashtable]$SelectedTweaks = @{},

        [Parameter(Mandatory = $false)]
        [string]$AppVersion = "0.5"
    )

    $parentDir = Split-Path -Parent $FilePath
    if (-not [string]::IsNullOrWhiteSpace($parentDir) -and -not (Test-Path $parentDir)) {
        New-Item -Path $parentDir -ItemType Directory -Force | Out-Null
    }

    $profileData = [ordered]@{
        SchemaVersion  = "1.0"
        ProfileName    = $ProfileName
        AppVersion     = $AppVersion
        ExportedAt     = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ssZ")
        SelectedApps   = @($SelectedApps | Sort-Object -Unique)
        SelectedTweaks = $SelectedTweaks
    }

    $json = $profileData | ConvertTo-Json -Depth 5
    Set-Content -Path $FilePath -Value $json -Encoding UTF8 -Force
    return $FilePath
}

function Import-DebloatProfile {
    <#
        .SYNOPSIS
            Imports and validates a debloat preset JSON profile.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FilePath
    )

    if (-not (Test-Path $FilePath)) {
        throw "Profile file not found: '$FilePath'."
    }

    $rawContent = Get-Content -Path $FilePath -Raw -Encoding UTF8
    if ([string]::IsNullOrWhiteSpace($rawContent)) {
        throw "Profile file is empty: '$FilePath'."
    }

    try {
        $data = $rawContent | ConvertFrom-Json
    } catch {
        throw "Failed to parse JSON in profile '$FilePath': $($_.Exception.Message)"
    }

    if (-not $data) {
        throw "Invalid profile structure in '$FilePath'."
    }

    $apps = [System.Collections.Generic.List[string]]::new()
    if ($data.SelectedApps) {
        foreach ($app in $data.SelectedApps) {
            if (-not [string]::IsNullOrWhiteSpace($app)) {
                $apps.Add([string]$app)
            }
        }
    }

    $tweaks = @{}
    if ($data.SelectedTweaks) {
        foreach ($prop in $data.SelectedTweaks.PSObject.Properties) {
            if ($prop.Name -eq "OptionTargetScope") {
                # An unknown scope is left out, so the window keeps the one that is selected
                if ($prop.Value -in @("CurrentUser", "AllUsers", "DefaultUser")) { $tweaks[$prop.Name] = [string]$prop.Value }
            }
            else { $tweaks[$prop.Name] = ($prop.Value -and [string]$prop.Value -ne "false") }
        }
    }

    $name = if ($data.ProfileName) { [string]$data.ProfileName } else { "Imported Profile" }
    $ver = if ($data.AppVersion) { [string]$data.AppVersion } else { "0.5" }

    return [PSCustomObject]@{
        ProfileName    = $name
        AppVersion     = $ver
        ExportedAt     = [string]$data.ExportedAt
        SelectedApps   = $apps.ToArray()
        SelectedTweaks = $tweaks
    }
}

function Install-CommonWindowsApp {
    <#
        .SYNOPSIS
            Reinstalls commonly needed built-in Windows applications and Microsoft Store.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet("Store", "Calculator", "Notepad", "Paint", "Photos", "Terminal")]
        [string]$AppName
    )

    $appCatalog = @{
        "Store"      = @{ Name = "Microsoft Store"; Package = "Microsoft.WindowsStore"; WingetId = "9WZDNCRFJBMP"; WsReset = $true }
        "Calculator" = @{ Name = "Windows Calculator"; Package = "Microsoft.WindowsCalculator"; WingetId = "9WZDNCRFHVN5"; WsReset = $false }
        "Notepad"    = @{ Name = "Windows Notepad"; Package = "Microsoft.WindowsNotepad"; WingetId = "9MSMLRH6LZF3"; WsReset = $false }
        "Paint"      = @{ Name = "Paint"; Package = "Microsoft.Paint"; WingetId = "9PCFS5B6T72H"; WsReset = $false }
        "Photos"     = @{ Name = "Microsoft Photos"; Package = "Microsoft.Windows.Photos"; WingetId = "9WZDNCRFJBH4"; WsReset = $false }
        "Terminal"   = @{ Name = "Windows Terminal"; Package = "Microsoft.WindowsTerminal"; WingetId = "9N0DX20HK701"; WsReset = $false }
    }

    $info = $appCatalog[$AppName]

    if ($PSCmdlet.ShouldProcess("App: $($info.Name)", "Reinstall/Register package")) {
        try {
            # Method 1: Store wsreset
            if ($info.WsReset) {
                Start-Process -FilePath "wsreset.exe" -ArgumentList "-i" -NoNewWindow -Wait -ErrorAction SilentlyContinue
                # wsreset only starts the installation, so wait until the Store is really there
                $storeFound = $false
                for ($attempt = 1; $attempt -le 15 -and -not $storeFound; $attempt++) {
                    $storeFound = (Get-InstalledPackageQuery -Name $info.Package).Packages.Count -gt 0
                    if (-not $storeFound) { Start-Sleep -Seconds 2 }
                }
                return [PSCustomObject]@{
                    AppName     = $AppName
                    DisplayName = $info.Name
                    Method      = "wsreset -i"
                    Status      = if ($storeFound) { "Success" } else { "Notice" }
                    Message     = if ($storeFound) { "Microsoft Store is installed." } else { "The Store installation was started but is not finished. Check again in a few minutes." }
                }
            }

            # Method 2: Re-register from WindowsApps manifest if present on system
            $manifest = Get-AppManifestPath -PackageName $info.Package
            if ($manifest) {
                try {
                    Add-AppxPackage -DisableDevelopmentMode -Register $manifest -ErrorAction Stop
                    return [PSCustomObject]@{
                        AppName     = $AppName
                        DisplayName = $info.Name
                        Method      = "AppX Manifest"
                        Status      = "Success"
                        Message     = "Re-registered from $manifest"
                    }
                }
                catch {
                    Write-Verbose "Registering '$manifest' failed, trying winget: $($_.Exception.Message)"
                }
            }

            # Method 3: Winget install fallback
            $wingetCmd = Get-Command "winget.exe" -ErrorAction SilentlyContinue
            if ($wingetCmd) {
                $tmpOut = [System.IO.Path]::GetTempFileName()
                $tmpErr = [System.IO.Path]::GetTempFileName()
                try {
                    $sourceArg = if ($info.WingetId -match "^9") { " --source msstore" } else { "" }
                    $wingetArgs = "install --id $($info.WingetId)$sourceArg --silent --accept-package-agreements --accept-source-agreements"
                    $p = Start-Process -FilePath "winget.exe" -ArgumentList $wingetArgs -WindowStyle Hidden -RedirectStandardOutput $tmpOut -RedirectStandardError $tmpErr -PassThru -Wait
                } finally {
                    Remove-Item -Path $tmpOut, $tmpErr -Force -ErrorAction SilentlyContinue
                }
                $status = if ($p.ExitCode -eq 0) { "Success" } else { "Notice" }
                return [PSCustomObject]@{
                    AppName     = $AppName
                    DisplayName = $info.Name
                    Method      = "winget"
                    Status      = $status
                    Message     = "Winget completed with exit code $($p.ExitCode)"
                }
            }

            return [PSCustomObject]@{
                AppName     = $AppName
                DisplayName = $info.Name
                Method      = "None"
                Status      = "Error"
                Message     = "Could not locate package manifest in WindowsApps and winget is not available."
            }
        }
        catch {
            return [PSCustomObject]@{
                AppName     = $AppName
                DisplayName = $info.Name
                Method      = "Exception"
                Status      = "Error"
                Message     = $_.Exception.Message
            }
        }
    }
    else {
        return [PSCustomObject]@{
            AppName     = $AppName
            DisplayName = $info.Name
            Method      = "WhatIf"
            Status      = "Preview"
            Message     = "Would reinstall / re-register $($info.Name) using AppX Manifest or winget ($($info.WingetId))."
        }
    }
}

function Format-AppDisplayName {
    <#
        .SYNOPSIS
            Formats a raw AppX/Store package identifier into a clean human-readable display name using case-sensitive word-boundary splitting.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $false)]
        [string]$PackageName
    )

    if ([string]::IsNullOrWhiteSpace($PackageName)) { return "" }

    $name = $PackageName.Trim()
    $name = $name -replace "^Microsoft\.", ""
    $name = $name -replace "^king\.com\.", ""
    $name = $name -replace "^[0-9A-Za-z]+\.(?=WhatsApp|Instagram|LinkedIn|Netflix)", ""
    $name = $name -replace "[\._]+", " "
    $name = $name -replace "\s*-\s*", " - "
    $name = $name -creplace "([a-z0-9])([A-Z])", '$1 $2'
    $name = $name -creplace "([A-Z]+)([A-Z][a-z])", '$1 $2'
    $name = ($name -replace "\s+", " ").Trim()

    return $name
}

Export-ModuleMember -Function Get-ProtectedApp, Test-IsProtectedApp, Test-IsCoreSystemFramework, Get-AppPackageClassification, Test-HasProtectedDependent, Format-AppDisplayName, Test-ElevatedAsOtherUser, New-AppInventory, Resolve-PresetApp, Get-OneDriveInstallInfo, Test-OneDriveFolderRedirect, Remove-DefaultProfileOneDrive, Get-InstalledWingetIdSet, Invoke-WingetUninstallRetry, Register-DeprovisionedAppxKey, Get-DebloatPreset, Get-InstalledDebloatApp, Remove-DebloatApp, Get-ReinstallableApp, Restore-RemovedApp, Restore-DefaultApp, Export-DebloatProfile, Import-DebloatProfile, Install-CommonWindowsApp
