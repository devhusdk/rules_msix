param([string]$Pfx, [string]$Out)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

[ordered]@{ out = $Out; pfx = $Pfx; rest = $args } | ConvertTo-Json -Compress
