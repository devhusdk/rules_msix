param([string]$Out)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

[ordered]@{
    architecture = [System.Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString()
    path         = [System.Environment]::ProcessPath
} | ConvertTo-Json | Set-Content -LiteralPath $Out
