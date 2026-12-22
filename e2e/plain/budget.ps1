Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true

$budget = [ordered]@{
    'modules in bazel mod graph'    = 38
    'bytes in MODULE.bazel.lock'    = 52142
    'repositories fetched by tests' = 81
}
$forbiddenModules = @('devhus_rules_dx', 'rules_dx', 'rules_rust')

function Get-ModuleKey {
    param($Module)
    $Module.key
    foreach ($dependency in $Module['dependencies']) {
        Get-ModuleKey -Module $dependency
    }
}

Set-Location -LiteralPath $PSScriptRoot
$external = Join-Path (bazel info output_base) 'external'
$repositories = @(Get-ChildItem -LiteralPath $external -Directory -Force | ForEach-Object Name | Where-Object { $_ -cne '_main' })
$modules = @(Get-ModuleKey -Module (bazel mod graph --output=json | ConvertFrom-Json -Depth 100 -AsHashtable) | Sort-Object -Unique)
$measured = @{
    'modules in bazel mod graph'    = $modules.Count
    'bytes in MODULE.bazel.lock'    = (Get-Item -LiteralPath 'MODULE.bazel.lock').Length
    'repositories fetched by tests' = $repositories.Count
}

$failures = @(
    foreach ($name in $budget.Keys) {
        Write-Output "${name}: $($measured[$name]) of $($budget[$name])" | Out-Host
        if ($measured[$name] -gt $budget[$name]) {
            "${name}: $($measured[$name]) is more than $($budget[$name])"
        }
    }
    foreach ($module in $modules) {
        if ($module.Split('@')[0] -cin $forbiddenModules) {
            "$module is in the module graph"
        }
    }
    foreach ($repository in $repositories) {
        if ($repository.EndsWith('msix_tools_archive')) {
            "$repository was fetched on a machine that cannot run it"
        }
    }
)
if ($failures.Count -gt 0) {
    $failures | ForEach-Object { [Console]::Error.WriteLine($_) }
    exit 1
}
