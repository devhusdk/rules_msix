using module MsixTesting

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$needed = @('signtool.exe', 'makeappx.exe', 'mssign32.dll', 'wintrust.dll', 'appxsip.dll', 'appxpackaging.dll', 'opcservices.dll')

foreach ($toolset in @(@{ Arch = 'x64'; Paths = $env:TOOLS_X64 }, @{ Arch = 'arm64'; Paths = $env:TOOLS_ARM64 })) {
    foreach ($name in $needed) {
        $path = Find-Runfile -Paths $toolset.Paths -Suffix "/$($toolset.Arch)/$name"
        Assert-Equal -Expected $toolset.Arch -Actual (Get-Machine -Bytes ([System.IO.File]::ReadAllBytes($path))) -What "$($toolset.Arch) $name machine"
    }
}

Complete-Test
