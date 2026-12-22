using module MsixTesting

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Test-Package {
    param([string]$Label, [string]$Paths, [string]$Arch)
    $identity = Read-Identity -Paths $Paths
    Assert-Equal -Expected $Arch -Actual $identity.arch -What "$Label identity arch"
    Assert-Equal -Expected "$($identity.name)_$($identity.version)_$($Arch)__$($identity.publisher_id)" -Actual $identity.package_full_name -What "$Label package full name"
    $package = [System.IO.File]::ReadAllBytes((Find-Runfile -Paths $Paths -Suffix '.msix'))
    Assert-Equal -Expected (Get-Sha -Bytes $package) -Actual $identity.package_sha256 -What "$Label package sha256"

    $entries = Read-Zip -Bytes $package
    $expected = @($identity.files.Keys) + @('AppxBlockMap.xml', '[Content_Types].xml') | Sort-Object
    Assert-Equal -Expected ($expected -join ',') -Actual (@($entries.Keys | Sort-Object) -join ',') -What "$Label entries"
    foreach ($name in $identity.files.Keys) {
        if ($entries.Contains($name)) {
            Assert-Equal -Expected $identity.files[$name] -Actual (Get-Sha -Bytes $entries[$name]) -What "$Label $name sha256"
        }
    }
    Assert-Equal -Expected "$($identity.executable) greet.dll" -Actual (@($identity.machines.Keys) -join ' ') -What "$Label PE files"
    foreach ($name in $identity.machines.Keys) {
        Assert-Equal -Expected $Arch -Actual $identity.machines[$name] -What "$Label identity machine of $name"
        Assert-Equal -Expected $Arch -Actual (Get-Machine -Bytes $entries[$name]) -What "$Label PE machine of $name"
    }

    [xml]$manifest = [System.Text.Encoding]::UTF8.GetString($entries['AppxManifest.xml'])
    $ns = [System.Xml.XmlNamespaceManager]::new($manifest.NameTable)
    $ns.AddNamespace('m', 'http://schemas.microsoft.com/appx/manifest/foundation/windows10')
    $ns.AddNamespace('b', 'http://schemas.microsoft.com/appx/2010/blockmap')
    $node = $manifest.SelectSingleNode('/m:Package/m:Identity', $ns)
    Assert-Equal -Expected $identity.name -Actual $node.GetAttribute('Name') -What "$Label manifest name"
    Assert-Equal -Expected $identity.publisher -Actual $node.GetAttribute('Publisher') -What "$Label manifest publisher"
    Assert-Equal -Expected $identity.version -Actual $node.GetAttribute('Version') -What "$Label manifest version"
    Assert-Equal -Expected $Arch -Actual $node.GetAttribute('ProcessorArchitecture') -What "$Label manifest arch"
    $application = $manifest.SelectSingleNode('/m:Package/m:Applications/m:Application', $ns)
    Assert-Equal -Expected $identity.executable -Actual $application.GetAttribute('Executable') -What "$Label manifest executable"
    Assert-Equal -Expected $identity.application_id -Actual $application.GetAttribute('Id') -What "$Label manifest application id"

    [xml]$blockmap = [System.Text.Encoding]::UTF8.GetString($entries['AppxBlockMap.xml'])
    Assert-Equal -Expected 'http://www.w3.org/2001/04/xmlenc#sha256' -Actual $blockmap.DocumentElement.GetAttribute('HashMethod') -What "$Label block map hash method"
    $mapped = @()
    foreach ($file in $blockmap.SelectNodes('/b:BlockMap/b:File', $ns)) {
        $name = $file.GetAttribute('Name') -replace '\\', '/'
        $mapped += $name
        $bytes = $entries[$name]
        Assert-Equal -Expected $bytes.Length -Actual $file.GetAttribute('Size') -What "$Label block map size of $name"
        $blocks = @($file.SelectNodes('b:Block', $ns))
        Assert-Equal -Expected ([Math]::Max(1, [Math]::Ceiling($bytes.Length / 65536))) -Actual $blocks.Count -What "$Label block count of $name"
        for ($i = 0; $i -lt $blocks.Count; $i++) {
            $block = [System.IO.MemoryStream]::new($bytes, $i * 65536, [Math]::Min(65536, $bytes.Length - $i * 65536))
            $hash = [System.Security.Cryptography.SHA256]::HashData($block)
            Assert-Equal -Expected ([System.Convert]::ToBase64String($hash)) -Actual $blocks[$i].GetAttribute('Hash') -What "$Label block $i hash of $name"
        }
    }
    Assert-Equal -Expected (@($identity.files.Keys | Sort-Object) -join ',') -Actual (@($mapped | Sort-Object) -join ',') -What "$Label block map files"
    return $entries
}

function Assert-Probe {
    param([string]$Label, [byte[]]$Bytes, [string]$Printed, [string]$Absent)
    $text = [System.Text.Encoding]::Latin1.GetString($Bytes)
    Assert-That -Condition ($text.Contains($Printed)) -What "$Label executable does not print $Printed"
    Assert-That -Condition (-not $text.Contains($Absent)) -What "$Label executable prints $Absent"
}

$native = Test-Package -Label 'native' -Paths $env:APP -Arch $env:NATIVE_ARCH
$probe = Test-Package -Label 'probe' -Paths $env:APP_PROBE -Arch $env:NATIVE_ARCH
Test-Package -Label 'arm64' -Paths $env:APP_ARM64 -Arch 'arm64' | Out-Null

Assert-Probe -Label 'native' -Bytes $native['example.exe'] -Printed 'probe=off' -Absent 'probe=on'
Assert-Probe -Label 'probe' -Bytes $probe['example.exe'] -Printed 'probe=on' -Absent 'probe=off'

Complete-Test
