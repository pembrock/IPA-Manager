param([string]$SourceDirectory="$PSScriptRoot/../vendor/windows_amd64",[string]$OutputManifest="$PSScriptRoot/../docs/backend-dependencies.json")
$ErrorActionPreference = 'Stop'
$directory = (Resolve-Path $SourceDirectory).Path
$inventory = foreach ($file in Get-ChildItem -LiteralPath $directory -File -Recurse | Where-Object Extension -In '.dll','.exe') {
    $data = [IO.File]::ReadAllBytes($file.FullName)
    function U16($at) {[BitConverter]::ToUInt16($data,$at)}
    function U32($at) {[BitConverter]::ToUInt32($data,$at)}
    $pe = U32 0x3c
    $sectionCount = U16 ($pe+6)
    $optionalSize = U16 ($pe+20)
    $optional = $pe+24
    $sectionTable = $optional+$optionalSize
    function Offset([uint32]$rva) {
        for ($i=0;$i -lt $sectionCount;$i++) {
            $at=$sectionTable+40*$i
            $va=U32 ($at+12)
            $length=[Math]::Max((U32 ($at+8)),(U32 ($at+16)))
            if ($rva -ge $va -and $rva -lt $va+$length) {return [int]($rva-$va+(U32 ($at+20)))}
        }
        throw "Unmapped RVA $rva"
    }
    $importDirectory=if((U16 $optional) -eq 0x20b){$optional+120}else{$optional+104}
    $importRva = U32 $importDirectory
    function ReadImport([int]$nameAt, [string]$kind) {
        $end = $nameAt
        while ($end -lt $data.Length -and $data[$end] -ne 0) { $end++ }
        if ($end -eq $data.Length) { throw "Unterminated import name in $($file.Name)" }
        $name = [Text.Encoding]::ASCII.GetString($data, $nameAt, $end - $nameAt)
        $resolution = if ((Test-Path -LiteralPath (Join-Path $file.DirectoryName $name)) -or (Test-Path -LiteralPath (Join-Path $directory $name))) {'bundled'} elseif($name -match '^(msvcp|vcruntime|concrt|vccorlib|mfc|atl)\d+'){'EXTERNAL VC++'} elseif (Test-Path -LiteralPath (Join-Path $env:WINDIR "System32/$name")) {'Windows/system'} elseif ($name -like 'api-ms-*' -or $name -like 'ext-ms-*') {'Windows/API set'} else {'UNRESOLVED'}
        [pscustomobject]@{ Name=$name; Resolution=$resolution; Kind=$kind }
    }
    $imports = @()
    if ($importRva -ne 0) {
        $at = Offset $importRva
        while ((U32 ($at+12)) -ne 0) {
            $imports += ReadImport (Offset (U32 ($at+12))) 'normal'
            $at+=20
        }
    }
    $delayDirectory = $importDirectory + 12 * 8
    if ($delayDirectory + 8 -le $sectionTable) {
        $delayRva = U32 $delayDirectory
        $delaySize = U32 ($delayDirectory + 4)
        if ($delayRva -ne 0) {
            $start = Offset $delayRva
            for ($at = $start; $at + 32 -le $start + $delaySize; $at += 32) {
                $address = U32 ($at + 4)
                if ($address -eq 0) { break }
                if (((U32 $at) -band 1) -eq 0) {
                    $base = if ((U16 $optional) -eq 0x20b) {
                        [BitConverter]::ToUInt64($data, $optional + 24)
                    } else { U32 ($optional + 28) }
                    $address = [uint32]($address - $base)
                }
                $imports += ReadImport (Offset $address) 'delay'
            }
        }
    }
    [pscustomobject]@{Name=[IO.Path]::GetRelativePath($directory,$file.FullName);Machine=('0x{0:X4}' -f (U16 ($pe+4)));SHA256=(Get-FileHash -LiteralPath $file.FullName).Hash;Imports=$imports}
}
$inventory | ConvertTo-Json -Depth 8 | Set-Content $OutputManifest
$inventory | ForEach-Object { $_.Name; $_.Imports | Format-Table -AutoSize }
