using module Runfiles

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$runfiles = [Runfiles]::Create()
$failures = [System.Collections.Generic.List[string]]::new()

function Assert-Equal {
    param($Expected, $Actual, [string]$What)
    if ("$Expected" -cne "$Actual") {
        $failures.Add("${What}: expected '$Expected', got '$Actual'")
    }
}

function Assert-BazelPowerShell {
    param([string]$Architecture, [string]$Path, [string]$What)
    $native = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture
    Assert-Equal -Expected $native -Actual $Architecture -What "$What architecture"
    if (-not $Path.Contains('rules_powershell')) {
        $failures.Add("$What runs $Path, which is not from the toolchain")
    }
}

Assert-BazelPowerShell -Architecture ([System.Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture) -Path ([System.Environment]::ProcessPath) -What 'the test'

$action = Get-Content -LiteralPath $runfiles.Rlocation($env:DESCRIPTION) -Raw | ConvertFrom-Json
Assert-BazelPowerShell -Architecture $action.architecture -Path $action.path -What 'the action'

$external = $runfiles.Rlocation($env:EXTERNAL_FILE)
if (-not $external -or -not (Test-Path -LiteralPath $external -PathType Leaf)) {
    $failures.Add("$env:EXTERNAL_FILE resolves to '$external', which is not a file")
}

$output = & $runfiles.Rlocation($env:ECHO_ARGUMENTS) -Pfx 'my certificate.pfx' -Out 'signed copy.msix'
Assert-Equal -Expected 0 -Actual $LASTEXITCODE -What 'pwsh_binary exit'
Assert-Equal -Expected '{"out":"signed copy.msix","pfx":"my certificate.pfx","rest":[]}' -Actual $output -What 'pwsh_binary arguments'

if ($failures.Count -gt 0) {
    $failures | ForEach-Object { [Console]::Error.WriteLine("FAIL: $_") }
    exit 1
}
