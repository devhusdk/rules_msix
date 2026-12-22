using module Runfiles

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$runfiles = [Runfiles]::Create()
$failures = [System.Collections.Generic.List[string]]::new()
$codeSigning = '1.3.6.1.5.5.7.3.3'
$machines = @{ 0x8664 = 'x64'; 0xaa64 = 'arm64' }

function Find-Runfile {
    param([string]$Paths, [string]$Suffix)
    foreach ($path in ($Paths -split ' ')) {
        if ($path.EndsWith($Suffix)) {
            return $runfiles.Rlocation($path)
        }
    }
    throw "no $Suffix among $Paths"
}

function Read-Identity {
    param([string]$Paths)
    return Get-Content -LiteralPath (Find-Runfile -Paths $Paths -Suffix '.msix.identity.json') -Raw | ConvertFrom-Json -AsHashtable
}

function Add-Failure {
    param([string]$What)
    $failures.Add($What)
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

function Complete-Test {
    if ($failures.Count -gt 0) {
        $failures | ForEach-Object { [Console]::Error.WriteLine("FAIL: $_") }
        exit 1
    }
}

function Get-Sha {
    param([byte[]]$Bytes)
    return [System.Convert]::ToHexString([System.Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant()
}

function Get-Machine {
    param([byte[]]$Bytes)
    if ($Bytes.Length -lt 64 -or $Bytes[0] -ne 0x4d -or $Bytes[1] -ne 0x5a) {
        return 'not a PE file'
    }
    $offset = [System.BitConverter]::ToInt32($Bytes, 0x3c)
    $machine = [int][System.BitConverter]::ToUInt16($Bytes, $offset + 4)
    if ($machines.ContainsKey($machine)) {
        return $machines[$machine]
    }
    return '0x{0:x4}' -f $machine
}

function Read-Zip {
    param([byte[]]$Bytes)
    $zip = [System.IO.Compression.ZipArchive]::new([System.IO.MemoryStream]::new($Bytes))
    $entries = [ordered]@{}
    try {
        foreach ($entry in $zip.Entries) {
            $stream = $entry.Open()
            $buffer = [System.IO.MemoryStream]::new()
            try {
                $stream.CopyTo($buffer)
            }
            finally {
                $stream.Dispose()
            }
            $entries[$entry.FullName] = $buffer.ToArray()
        }
    }
    finally {
        $zip.Dispose()
    }
    return $entries
}

function Invoke-Process {
    param([string]$File, [string[]]$Arguments = @(), [hashtable]$Environment = @{})
    $start = [System.Diagnostics.ProcessStartInfo]::new($File)
    foreach ($argument in $Arguments) {
        $start.ArgumentList.Add($argument)
    }
    foreach ($name in $Environment.Keys) {
        $start.Environment[$name] = $Environment[$name]
    }
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $process = [System.Diagnostics.Process]::Start($start)
    $errors = $process.StandardError.ReadToEndAsync()
    $output = $process.StandardOutput.ReadToEnd()
    $process.WaitForExit()
    return [pscustomobject]@{ Exit = $process.ExitCode; Output = $output; Stderr = $errors.Result }
}

function Use-CertificateStore {
    param([string]$Name, [string]$Location, [scriptblock]$Action)
    $store = [System.Security.Cryptography.X509Certificates.X509Store]::new($Name, $Location)
    $store.Open([System.Security.Cryptography.X509Certificates.OpenFlags]::ReadWrite)
    try {
        & $Action $store
    }
    finally {
        $store.Close()
    }
}

function Get-StoreCertificate {
    param([string]$Thumbprint)
    return , @(Use-CertificateStore -Name 'My' -Location 'CurrentUser' -Action {
            param($Store)
            $Store.Certificates | Where-Object { $_.Thumbprint -ceq $Thumbprint }
        })
}

function Assert-NoStoreCertificate {
    param([string]$Thumbprint, [string]$Label)
    Assert-Equal -Expected 0 -Actual (Get-StoreCertificate -Thumbprint $Thumbprint).Count -What "$Label left the certificate in CurrentUser\My"
}

function New-TestCertificate {
    param([string]$Subject, [string]$Path, [string]$Usage = $codeSigning, [int]$FromDays = -1, [int]$ToDays = 1)
    $rsa = [System.Security.Cryptography.RSA]::Create(2048)
    $request = [System.Security.Cryptography.X509Certificates.CertificateRequest]::new(
        $Subject, $rsa, [System.Security.Cryptography.HashAlgorithmName]::SHA256, [System.Security.Cryptography.RSASignaturePadding]::Pkcs1)
    $usages = [System.Security.Cryptography.OidCollection]::new()
    $usages.Add([System.Security.Cryptography.Oid]::new($Usage)) | Out-Null
    $request.CertificateExtensions.Add([System.Security.Cryptography.X509Certificates.X509EnhancedKeyUsageExtension]::new($usages, $false))
    $request.CertificateExtensions.Add([System.Security.Cryptography.X509Certificates.X509KeyUsageExtension]::new(
            [System.Security.Cryptography.X509Certificates.X509KeyUsageFlags]::DigitalSignature, $true))
    $request.CertificateExtensions.Add([System.Security.Cryptography.X509Certificates.X509BasicConstraintsExtension]::new($false, $false, 0, $true))
    $now = [System.DateTimeOffset]::UtcNow
    $certificate = $request.CreateSelfSigned($now.AddDays($FromDays), $now.AddDays($ToDays))
    [System.IO.File]::WriteAllBytes($Path, $certificate.Export([System.Security.Cryptography.X509Certificates.X509ContentType]::Pfx, $env:MSIX_PFX_PASSWORD))
    return $certificate
}

function Invoke-SignProcess {
    param([string[]]$Arguments)
    $sign = Find-Runfile -Paths $env:SIGN -Suffix '.ps1'
    return Invoke-Process -File ([System.Environment]::ProcessPath) -Arguments (@('-NoLogo', '-NoProfile', '-NonInteractive', '-File', $sign) + $Arguments)
}

function Invoke-Sign {
    param([hashtable]$Arguments, [string]$Package = $env:MSIX_PACKAGE, [hashtable]$Environment = @{})
    $sign = Find-Runfile -Paths $env:SIGN -Suffix '.ps1'
    $variables = @{ MSIX_PACKAGE = $Package } + $Environment
    $saved = @{}
    foreach ($name in $variables.Keys) {
        $saved[$name] = [Environment]::GetEnvironmentVariable($name)
        [Environment]::SetEnvironmentVariable($name, $variables[$name])
    }
    $console = [Console]::Error
    $errors = [System.IO.StringWriter]::new()
    [Console]::SetError($errors)
    try {
        $global:LASTEXITCODE = 0
        $output = & $sign @Arguments | Out-String
        $exit = $LASTEXITCODE
    }
    finally {
        [Console]::SetError($console)
        foreach ($name in $saved.Keys) {
            [Environment]::SetEnvironmentVariable($name, $saved[$name])
        }
    }
    return [pscustomobject]@{ Exit = $exit; Output = $output; Stderr = $errors.ToString() }
}

function Assert-Refused {
    param([string]$Label, $Result, [int]$Exit, [string]$Message, [string]$Out)
    Assert-Equal -Expected $Exit -Actual $Result.Exit -What "$Label exit ($($Result.Stderr))"
    Assert-That -Condition ($Result.Stderr.Contains($Message)) -What "$Label stderr: $($Result.Stderr)"
    Assert-Equal -Expected '' -Actual $Result.Output.Trim() -What "$Label stdout"
    Assert-That -Condition (-not (Test-Path -LiteralPath $Out)) -What "$Label left $Out"
}

Export-ModuleMember -Function @(
    'Add-Failure'
    'Assert-Equal'
    'Assert-NoStoreCertificate'
    'Assert-Refused'
    'Assert-That'
    'Complete-Test'
    'Find-Runfile'
    'Get-Machine'
    'Get-Sha'
    'Get-StoreCertificate'
    'Invoke-Process'
    'Invoke-Sign'
    'Invoke-SignProcess'
    'New-TestCertificate'
    'Read-Identity'
    'Read-Zip'
    'Use-CertificateStore'
)
