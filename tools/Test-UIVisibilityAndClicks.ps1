<#
    .SYNOPSIS
        Checks the window: texts, selection, run order, result, undo and profiles. Nothing on the PC is changed.
    .DESCRIPTION
        The checks are Pester tests in tests\Window.Tests.ps1. This script runs only that file.
#>
param()

$testFile = Join-Path (Split-Path -Parent $PSScriptRoot) "tests\Window.Tests.ps1"
$result = Invoke-Pester -Path $testFile -PassThru -Output Detailed
if ($result.FailedCount -gt 0 -or $result.FailedContainersCount -gt 0) { exit 1 }
exit 0
