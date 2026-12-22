using module MsixTesting

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$system = [Environment]::GetFolderPath('System')
$windowsPowerShell = Join-Path $system 'WindowsPowerShell\v1.0\powershell.exe'
$windowsModules = Join-Path $system 'WindowsPowerShell\v1.0\Modules'
$sid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$userProfile = (Get-ItemProperty -LiteralPath "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$sid").ProfileImagePath
$work = [System.IO.Path]::GetFullPath($env:TEST_TMPDIR)
$env:MSIX_PFX_PASSWORD = 'test-only'

$identity = Read-Identity -Paths $env:MSIX_PACKAGE
$alias = Join-Path $userProfile "AppData\Local\Microsoft\WindowsApps\$($identity.alias)"
$clear = "Get-AppxPackage -Name '$($identity.name)' | Remove-AppxPackage"
$count = "@(Get-AppxPackage -Name '$($identity.name)').Count"

function Invoke-WindowsPowerShell {
    param([string]$Command)
    return Invoke-Process -File $windowsPowerShell -Arguments @('-NoLogo', '-NoProfile', '-NonInteractive', '-Command', "`$ErrorActionPreference = 'Stop'; Import-Module Appx; $Command") -Environment @{ PSModulePath = $windowsModules }
}

function Invoke-Appx {
    param([string]$Command)
    $result = Invoke-WindowsPowerShell -Command $Command
    if ($result.Exit -ne 0) {
        throw "Windows PowerShell failed ($($result.Exit)) running: $Command`n$($result.Stderr)"
    }
    return $result.Output
}

function New-SignedPackage {
    $pfx = Join-Path $work 'install.pfx'
    $signed = Join-Path $work 'install.msix'
    try {
        $certificate = New-TestCertificate -Subject $identity.publisher -Path $pfx
        $sign = Invoke-SignProcess -Arguments @('-Pfx', $pfx, '-Out', $signed)
    }
    finally {
        if (Test-Path -LiteralPath $pfx) {
            Remove-Item -LiteralPath $pfx
        }
    }
    if ($sign.Exit -ne 0) {
        throw "sign exit $($sign.Exit): $($sign.Stderr)"
    }
    return [pscustomobject]@{
        Certificate = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new($certificate.RawData)
        Path        = $signed
    }
}

function Test-Administrator {
    $principal = [System.Security.Principal.WindowsPrincipal]::new([System.Security.Principal.WindowsIdentity]::GetCurrent())
    return $principal.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-DeveloperMode {
    $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock')
    return $null -ne $key -and $key.GetValue('AllowDevelopmentWithoutDevLicense') -eq 1
}

function Clear-EarlierRun {
    if (Test-Administrator) {
        Use-CertificateStore -Name 'TrustedPeople' -Location 'LocalMachine' -Action {
            param($Store)
            foreach ($left in @($Store.Certificates | Where-Object { $_.Subject -ceq $identity.publisher })) {
                $Store.Remove($left)
            }
        }
    }
    Invoke-Appx -Command $clear | Out-Null
}

function Test-Install {
    param([scriptblock]$Check)
    $trusted = $null
    if (Test-Administrator) {
        $signed = New-SignedPackage
        $trusted = $signed.Certificate
        $add = "Add-AppxPackage -Path '$($signed.Path)'"
    }
    elseif (Test-DeveloperMode) {
        $layout = Join-Path $work 'layout'
        [System.IO.Compression.ZipFile]::ExtractToDirectory((Find-Runfile -Paths $env:MSIX_PACKAGE -Suffix '.msix'), $layout)
        $add = "Add-AppxPackage -Register '$layout\AppxManifest.xml'"
    }
    else {
        throw 'run as an administrator to trust a test certificate, or turn on Windows Developer Mode to register the unsigned package'
    }
    try {
        try {
            if ($trusted) {
                Use-CertificateStore -Name 'TrustedPeople' -Location 'LocalMachine' -Action { param($Store) $Store.Add($trusted) }
            }
            $installed = Invoke-Appx -Command "$add | Out-Null; Get-AppxPackage -Name '$($identity.name)' | Select-Object PackageFullName, PackageFamilyName, PublisherId, Publisher, Version | ConvertTo-Json" | ConvertFrom-Json
            Assert-Equal -Expected $identity.package_full_name -Actual $installed.PackageFullName -What 'installed full name'
            Assert-Equal -Expected $identity.package_family_name -Actual $installed.PackageFamilyName -What 'installed family name'
            Assert-Equal -Expected $identity.publisher_id -Actual $installed.PublisherId -What 'installed publisher id'
            Assert-Equal -Expected $identity.publisher -Actual $installed.Publisher -What 'installed publisher'
            Assert-Equal -Expected $identity.version -Actual $installed.Version -What 'installed version'
            & $Check (Invoke-Process -File $alias)
        }
        finally {
            if ($trusted) {
                Use-CertificateStore -Name 'TrustedPeople' -Location 'LocalMachine' -Action { param($Store) $Store.Remove($trusted) }
            }
        }
    }
    finally {
        $left = Invoke-Appx -Command "$clear; $count"
    }
    Assert-Equal -Expected 0 -Actual $left.Trim() -What 'packages left after removal'
    Assert-That -Condition (-not (Test-Path -LiteralPath $alias)) -What 'the alias is still present'
}

Clear-EarlierRun

switch ($env:INSTALL_CASE) {
    'native' {
        Test-Install -Check {
            param($Run)
            Assert-Equal -Expected 0 -Actual $Run.Exit -What "exit ($($Run.Stderr))"
            $expected = "resource=hello from the example package`nlibrary=greeting from greet.dll`npackage=$($identity.package_full_name)`nprobe=off"
            Assert-Equal -Expected $expected -Actual ($Run.Output.Trim() -replace "`r", '') -What 'output'
        }
    }
    'probe' {
        Test-Install -Check {
            param($Run)
            Assert-Equal -Expected 0 -Actual $Run.Exit -What "exit ($($Run.Stderr))"
            Assert-That -Condition ($Run.Output.Contains("package=$($identity.package_full_name)")) -What "output: $($Run.Output)"
            Assert-That -Condition ($Run.Output.Contains('probe=on')) -What "output: $($Run.Output)"
        }
    }
    'noresource' {
        Test-Install -Check {
            param($Run)
            Assert-Equal -Expected 3 -Actual $Run.Exit -What 'missing resource exit'
            Assert-That -Condition ($Run.Stderr.Contains('example: missing resource')) -What "missing resource stderr: $($Run.Stderr)"
        }
    }
    'untrusted' {
        $signed = New-SignedPackage
        try {
            $install = Invoke-WindowsPowerShell -Command "Add-AppxPackage -Path '$($signed.Path)'"
            Assert-That -Condition ($install.Exit -ne 0) -What 'a package signed by an untrusted certificate installed'
            Assert-That -Condition ("$($install.Output)$($install.Stderr)".Contains('0x800B0109')) -What "untrusted install error: $($install.Stderr)"
        }
        finally {
            $left = Invoke-Appx -Command "$count; $clear"
        }
        Assert-Equal -Expected 0 -Actual $left.Trim() -What 'untrusted packages installed'
    }
    default {
        throw "unknown case '$env:INSTALL_CASE'"
    }
}

Complete-Test
