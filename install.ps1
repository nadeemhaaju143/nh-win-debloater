<#
    .SYNOPSIS
        NH Win Debloater - same as run.ps1, kept for existing links
    .DESCRIPTION
        Passes its parameters to Get-NHWinDebloater.ps1 in the same folder, or to the current one from GitHub if
        that file is missing. Exit codes: 0 done, 1 some changes failed, 2 stopped, 5 no administrator rights.
        Developed by Nadeem - NH Digital (https://nhdigital.shop).
    .EXAMPLE
        .\install.ps1
    .EXAMPLE
        .\install.ps1 -CLI
    .EXAMPLE
        .\install.ps1 -DryRun
#>
[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$CLI,
    [switch]$Silent,
    [string]$Branch = "main"
)

$options = @{ DryRun = $DryRun; CLI = $CLI; Silent = $Silent; Branch = $Branch }
$launcher = if ($PSScriptRoot) { Join-Path $PSScriptRoot "Get-NHWinDebloater.ps1" } else { "" }
if (-not $launcher -or -not (Test-Path -LiteralPath $launcher)) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $launcher = [ScriptBlock]::Create((Invoke-RestMethod -Uri "https://raw.githubusercontent.com/nadeemhaaju143/nh-win-debloater/$Branch/Get-NHWinDebloater.ps1" -UseBasicParsing -ErrorAction Stop))
}
$global:LASTEXITCODE = 2
& $launcher @options

if ($PSScriptRoot) { exit $global:LASTEXITCODE }
