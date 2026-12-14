#requires -Version 7.4
param([string]$Archive)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$target = Join-Path $root 'vendor/windows_amd64'
$files = Get-Content -Raw (Join-Path $root 'docs/backend-hashes.json') | ConvertFrom-Json
$expected = '4f61caad3af6392c5f3dc68483c99837d086be67ea3ff54d95a6693f300f585e'
if (!$Archive) {
    $cache = Join-Path $root 'artifacts'
    New-Item -ItemType Directory -Force $cache | Out-Null
    $Archive = Join-Path $cache 'IPA_Downloader_4.6.5.zip'
    if (!(Test-Path -LiteralPath $Archive)) {
        Invoke-WebRequest 'https://github.com/kda2495/IPA_Downloader/releases/download/4.6.5/IPA_Downloader_4.6.5.zip' -OutFile $Archive
    }
}
$Archive = (Resolve-Path -LiteralPath $Archive).Path
if ((Get-FileHash -LiteralPath $Archive).Hash -ne $expected) { throw 'Unexpected archive SHA-256' }
$zip = [IO.Compression.ZipFile]::OpenRead($Archive)
try {
    $payload = @{}
    foreach ($file in $files) {
        $name = [IO.Path]::GetFileName($file.Path)
        $source = $name.Replace('ipatool-cpp-windows-', 'ipatool-cpp-1.3.8-windows-')
        $entry = $zip.GetEntry("IPA_Downloader_4.6.5/MainApp/windows_amd64/$source")
        if (!$entry) { throw "Missing $source" }
        $stream = $entry.Open()
        $buffer = [IO.MemoryStream]::new()
        try {
            $stream.CopyTo($buffer)
            $bytes = $buffer.ToArray()
            if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) -ne $file.Hash) {
                throw "Unexpected SHA-256 for $source"
            }
            $payload[$name] = $bytes
        } finally { $buffer.Dispose(); $stream.Dispose() }
    }
    if ($payload.Count -ne 6) { throw 'Incomplete Windows backend' }
    New-Item -ItemType Directory -Force $target | Out-Null
    foreach ($name in $payload.Keys) {
        [IO.File]::WriteAllBytes((Join-Path $target $name), $payload[$name])
    }
    'Verified IPA Downloader 4.6.5, Windows x64 (6 files)'
} finally { $zip.Dispose() }
