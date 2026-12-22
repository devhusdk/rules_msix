using module Runfiles

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$runfiles = [Runfiles]::Create()
$failures = [System.Collections.Generic.List[string]]::new()

function New-PeFile {
    param([string]$Name, [int]$Machine)
    $bytes = [byte[]]::new(134)
    $bytes[0] = 0x4d
    $bytes[1] = 0x5a
    $bytes[0x3c] = 128
    $bytes[128] = 0x50
    $bytes[129] = 0x45
    [System.BitConverter]::GetBytes([uint16]$Machine).CopyTo($bytes, 132)
    $path = Join-Path $env:TEST_TMPDIR $Name
    [System.IO.File]::WriteAllBytes($path, $bytes)
    return $path
}

function Assert-That {
    param([bool]$Condition, [string]$What)
    if (-not $Condition) {
        $failures.Add($What)
    }
}

function Assert-Equal {
    param($Expected, $Actual, [string]$What)
    if ("$Expected" -cne "$Actual") {
        $failures.Add("${What}: expected '$Expected', got '$Actual'")
    }
}

function Get-Sha {
    param([string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}

$pack = $runfiles.Rlocation($env:PACK)
$fake = $runfiles.Rlocation($env:FAKE_MAKEAPPX)
$exeX64 = New-PeFile -Name 'x64.exe' -Machine 0x8664
$dllX64 = New-PeFile -Name 'x64.dll' -Machine 0x8664
$exeArm64 = New-PeFile -Name 'arm64.exe' -Machine 0xaa64
$dllArm64 = New-PeFile -Name 'arm64.dll' -Machine 0xaa64
$dllRiscv = New-PeFile -Name 'riscv64.dll' -Machine 0x5064
$greeting = $runfiles.Rlocation($env:GREETING)
$notice = $runfiles.Rlocation($env:NOTICE)
$logo = $runfiles.Rlocation($env:LOGO)
$pwsh = (Get-Process -Id $PID).Path
$microsoft = 'CN=Microsoft Corporation, O=Microsoft Corporation, L=Redmond, S=Washington, C=US'

function Build-Spec {
    param([string]$Arch, [string]$Exe, [string]$Dll, [string]$Alias)
    return [ordered]@{
        alias                  = $Alias
        application_id         = 'App'
        arch                   = $Arch
        description            = 'Packs <everything> & more'
        display_name           = 'Example & "Pack" <Test>'
        executable             = 'app.exe'
        files                  = @(
            [ordered]@{ dest = 'app.exe'; kind = 'exe'; src = $Exe },
            [ordered]@{ dest = 'Assets/logo.png'; kind = 'logo'; src = $logo },
            [ordered]@{ dest = 'library.dll'; kind = 'lib'; src = $Dll },
            [ordered]@{ dest = 'share/greeting.txt'; kind = 'data'; src = $greeting },
            [ordered]@{ dest = 'licenses/NOTICE.txt'; kind = 'notice'; src = $notice }
        )
        logo                   = 'Assets/logo.png'
        makeappx               = $fake
        makeappx_version       = '0.0.0.0'
        max_version_tested     = '10.0.26100.0'
        min_version            = '10.0.17763.0'
        name                   = 'Example.Pack'
        publisher              = $microsoft
        publisher_display_name = 'Microsoft Corporation'
        version                = '1.2.3.0'
    }
}

function Invoke-Pack {
    param([string]$Name, $Spec, [bool]$Fail = $false)
    $dir = Join-Path $env:TEST_TMPDIR $Name
    $capture = Join-Path $dir 'capture'
    New-Item -ItemType Directory -Path $capture -Force | Out-Null
    $Spec.package = Join-Path $dir 'out.msix'
    $Spec.identity = Join-Path $dir 'out.msix.identity.json'
    $request = Join-Path $dir 'request.json'
    Set-Content -LiteralPath $request -Value ($Spec | ConvertTo-Json -Depth 5) -Encoding utf8NoBOM
    $env:FAKE_MAKEAPPX_CAPTURE = $capture
    $env:FAKE_MAKEAPPX_FAIL = if ($Fail) { '1' } else { $null }
    $start = [System.Diagnostics.ProcessStartInfo]::new($pwsh)
    foreach ($argument in @('-NoLogo', '-NoProfile', '-NonInteractive', '-File', $pack, $request)) {
        $start.ArgumentList.Add($argument)
    }
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = [System.Diagnostics.Process]::Start($start)
    $errors = $process.StandardError.ReadToEndAsync()
    $output = $process.StandardOutput.ReadToEnd()
    $process.WaitForExit()
    return [pscustomobject]@{
        Capture  = $capture
        Exit     = $process.ExitCode
        Identity = $Spec.identity
        Output   = $output
        Package  = $Spec.package
        Stderr   = $errors.Result
    }
}

$x64 = Build-Spec -Arch 'x64' -Exe $exeX64 -Dll $dllX64 -Alias 'app.exe'
$result = Invoke-Pack -Name 'x64' -Spec $x64
Assert-Equal -Expected 0 -Actual $result.Exit -What "x64 exit ($($result.Stderr))"
Assert-Equal -Expected '' -Actual $result.Stderr.Trim() -What 'x64 stderr'
if ($result.Exit -eq 0) {
    $identity = Get-Content -LiteralPath $result.Identity -Raw | ConvertFrom-Json -AsHashtable
    Assert-Equal -Expected '8wekyb3d8bbwe' -Actual $identity.publisher_id -What 'publisher id'
    Assert-Equal -Expected 'Example.Pack_1.2.3.0_x64__8wekyb3d8bbwe' -Actual $identity.package_full_name -What 'package full name'
    Assert-Equal -Expected 'Example.Pack_8wekyb3d8bbwe' -Actual $identity.package_family_name -What 'package family name'
    Assert-Equal -Expected $microsoft -Actual $identity.publisher -What 'identity publisher'
    Assert-Equal -Expected 'x64' -Actual $identity.arch -What 'identity arch'
    Assert-Equal -Expected 'False' -Actual $identity.signed -What 'identity signed'
    Assert-Equal -Expected 'app.exe=x64 library.dll=x64' -Actual (($identity.machines.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ' ') -What 'machines'
    Assert-Equal -Expected (Get-Sha -Path $result.Package) -Actual $identity.package_sha256 -What 'package sha256'
    Assert-Equal -Expected (Get-Sha -Path (Join-Path $result.Capture 'AppxManifest.xml')) -Actual $identity.files['AppxManifest.xml'] -What 'manifest sha256'
    foreach ($entry in $x64.files) {
        Assert-Equal -Expected (Get-Sha -Path $entry.src) -Actual $identity.files[$entry.dest] -What "$($entry.dest) sha256"
    }
    Assert-Equal -Expected 6 -Actual $identity.files.Count -What 'identity file count'
    Assert-That -Condition (-not (Test-Path -LiteralPath "$($result.Package).work")) -What 'work directory is left behind'
    Assert-That -Condition (-not (Test-Path -LiteralPath "$($result.Identity).tmp")) -What 'temporary identity is left behind'

    $arguments = @(Get-Content -LiteralPath (Join-Path $result.Capture 'args.txt'))
    Assert-Equal -Expected 'pack /o /h SHA256 /f' -Actual ($arguments[0..4] -join ' ') -What 'makeappx arguments'
    Assert-Equal -Expected "/p $($result.Package)" -Actual ($arguments[6..7] -join ' ') -What 'makeappx output'
    $mapping = @(Get-Content -LiteralPath (Join-Path $result.Capture 'mapping.txt'))
    Assert-Equal -Expected '[Files]' -Actual $mapping[0] -What 'mapping header'
    Assert-That -Condition ($mapping[1].EndsWith('AppxManifest.xml" "AppxManifest.xml"')) -What "mapping manifest line: $($mapping[1])"
    Assert-That -Condition (@($mapping | Where-Object { $_.EndsWith('" "share\greeting.txt"') -and $_.Contains('greeting.txt') }).Count -eq 1) -What 'mapping has no share\greeting.txt line'
    Assert-That -Condition (@($mapping | Where-Object { $_.EndsWith('" "Assets\logo.png"') -and $_.Contains('logo.png') }).Count -eq 1) -What 'mapping has no Assets\logo.png line'
    Assert-Equal -Expected 7 -Actual $mapping.Count -What 'mapping line count'

    [xml]$manifest = Get-Content -LiteralPath (Join-Path $result.Capture 'AppxManifest.xml') -Raw
    $ns = [System.Xml.XmlNamespaceManager]::new($manifest.NameTable)
    $ns.AddNamespace('m', 'http://schemas.microsoft.com/appx/manifest/foundation/windows10')
    $ns.AddNamespace('uap5', 'http://schemas.microsoft.com/appx/manifest/uap/windows10/5')
    $ns.AddNamespace('desktop4', 'http://schemas.microsoft.com/appx/manifest/desktop/windows10/4')
    $node = $manifest.SelectSingleNode('/m:Package/m:Identity', $ns)
    Assert-Equal -Expected 'Example.Pack' -Actual $node.GetAttribute('Name') -What 'manifest name'
    Assert-Equal -Expected $microsoft -Actual $node.GetAttribute('Publisher') -What 'manifest publisher'
    Assert-Equal -Expected '1.2.3.0' -Actual $node.GetAttribute('Version') -What 'manifest version'
    Assert-Equal -Expected 'x64' -Actual $node.GetAttribute('ProcessorArchitecture') -What 'manifest arch'
    Assert-Equal -Expected $x64.display_name -Actual $manifest.SelectSingleNode('/m:Package/m:Properties/m:DisplayName', $ns).InnerText -What 'manifest display name'
    Assert-Equal -Expected 'Assets\logo.png' -Actual $manifest.SelectSingleNode('/m:Package/m:Properties/m:Logo', $ns).InnerText -What 'manifest logo'
    $application = $manifest.SelectSingleNode('/m:Package/m:Applications/m:Application', $ns)
    Assert-Equal -Expected 'app.exe' -Actual $application.GetAttribute('Executable') -What 'manifest executable'
    Assert-Equal -Expected 'console' -Actual $application.GetAttribute('Subsystem', 'http://schemas.microsoft.com/appx/manifest/desktop/windows10/4') -What 'manifest subsystem'
    Assert-Equal -Expected 'app.exe' -Actual $manifest.SelectSingleNode('//uap5:ExecutionAlias', $ns).GetAttribute('Alias') -What 'manifest alias'
    $device = $manifest.SelectSingleNode('/m:Package/m:Dependencies/m:TargetDeviceFamily', $ns)
    Assert-Equal -Expected '10.0.17763.0' -Actual $device.GetAttribute('MinVersion') -What 'manifest min version'
}

$arm64 = Build-Spec -Arch 'arm64' -Exe $exeArm64 -Dll $dllArm64 -Alias ''
$result = Invoke-Pack -Name 'arm64' -Spec $arm64
Assert-Equal -Expected 0 -Actual $result.Exit -What "arm64 exit ($($result.Stderr))"
if ($result.Exit -eq 0) {
    $identity = Get-Content -LiteralPath $result.Identity -Raw | ConvertFrom-Json -AsHashtable
    Assert-Equal -Expected 'Example.Pack_1.2.3.0_arm64__8wekyb3d8bbwe' -Actual $identity.package_full_name -What 'arm64 package full name'
    Assert-Equal -Expected 'app.exe=arm64 library.dll=arm64' -Actual (($identity.machines.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ' ') -What 'arm64 machines'
    $text = Get-Content -LiteralPath (Join-Path $result.Capture 'AppxManifest.xml') -Raw
    Assert-That -Condition ($text.Contains('ProcessorArchitecture="arm64"')) -What 'arm64 manifest arch'
    Assert-That -Condition (-not $text.Contains('ExecutionAlias')) -What 'manifest without alias declares one'
    Assert-That -Condition (-not $text.Contains('desktop4:Subsystem')) -What 'manifest without alias declares a console subsystem'
}

$result = Invoke-Pack -Name 'mismatch' -Spec (Build-Spec -Arch 'x64' -Exe $exeX64 -Dll $dllArm64 -Alias 'app.exe')
Assert-Equal -Expected 1 -Actual $result.Exit -What 'mismatch exit'
Assert-That -Condition ($result.Stderr.Contains('msix_package: library.dll is built for arm64, but the package targets x64')) -What "mismatch stderr: $($result.Stderr)"
Assert-That -Condition (-not (Test-Path -LiteralPath $result.Identity)) -What 'mismatch wrote an identity'
Assert-That -Condition (-not (Test-Path -LiteralPath (Join-Path $result.Capture 'args.txt'))) -What 'mismatch ran makeappx'

$result = Invoke-Pack -Name 'notpe' -Spec (Build-Spec -Arch 'x64' -Exe $exeX64 -Dll $greeting -Alias 'app.exe')
Assert-Equal -Expected 1 -Actual $result.Exit -What 'non-PE exit'
Assert-That -Condition ($result.Stderr.Contains('greeting.txt is not a PE file')) -What "non-PE stderr: $($result.Stderr)"

$result = Invoke-Pack -Name 'unknown_machine' -Spec (Build-Spec -Arch 'x64' -Exe $exeX64 -Dll $dllRiscv -Alias 'app.exe')
Assert-Equal -Expected 1 -Actual $result.Exit -What 'unknown machine exit'
Assert-That -Condition ($result.Stderr.Contains('library.dll is built for 0x5064')) -What "unknown machine stderr: $($result.Stderr)"

$result = Invoke-Pack -Name 'makeappx_fails' -Spec (Build-Spec -Arch 'x64' -Exe $exeX64 -Dll $dllX64 -Alias 'app.exe') -Fail $true
Assert-Equal -Expected 1 -Actual $result.Exit -What 'makeappx failure exit'
Assert-That -Condition ($result.Stderr.Contains('msix_package: makeappx failed with exit code 3')) -What "makeappx failure stderr: $($result.Stderr)"
Assert-That -Condition ($result.Stderr.Contains('fake failure')) -What "makeappx output is not reported: $($result.Stderr)"
Assert-That -Condition (-not (Test-Path -LiteralPath $result.Identity)) -What 'makeappx failure wrote an identity'
Assert-That -Condition (-not (Test-Path -LiteralPath "$($result.Package).work")) -What 'makeappx failure left the work directory'

if ($failures.Count -gt 0) {
    $failures | ForEach-Object { [Console]::Error.WriteLine("FAIL: $_") }
    exit 1
}
Write-Output 'pack_test: all checks passed'
