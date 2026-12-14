$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Import-Module (Join-Path $root 'Resources/DownloaderCore.psm1') -Force -DisableNameChecking
& (Get-Module DownloaderCore) {
    $script:FilesFolderPath = Join-Path '/tmp/ipa-manager-tests' ([guid]::NewGuid().ToString())
    New-Item $script:FilesFolderPath -ItemType Directory -Force | Out-Null
    $script:CurrentAppleAccount = 'fixture@example.invalid'
    function ConvertTo-Account-AppName { param([string]$Name) return ($Name -replace '[\r\n]+',' ').Trim() }
    function Separator { }
    function Get-Lang { param($Key) return $Key }
    function Show-Error { param($Key) }
    if ((Convert-DateText '2026-11-15T12:30:00Z') -ne '15.11.2026') { throw 'ISO purchase date failed' }
    $script:Calls = @()
    function Invoke-ipatool {
        $script:Calls += ,@($args)
        if ($script:Fail) { return 'HTTP 500' }
        return 'apps=[{"id":10,"kind":"Movie (HD)"},{"id":11,"kind":"Movie"},{"id":12,"kind":"Video"},{"id":1234567,"name":"Тест 🎵 العربية","kind":"iOS App","purchaseDate":"Jan 2, 2024"}]'
    }
    $r = Get-Account-Apps
    if (!$r.Success -or $r.Apps.Count -ne 1 -or $r.Apps[0].Name -cne 'Тест 🎵 العربية') { throw 'Unicode/full history failed' }
    if ($script:Calls[0] -notcontains '--all') { throw 'Full history must be default' }
    $script:Calls = @()
    $r = Get-Account-Apps
    if ($script:Calls[0] -notcontains '--since-year') { throw 'Incremental history not used' }
    Add-Content -LiteralPath (Get-Account-List-Path) -Value 'Film: 998877 Movie (HD) 09.09.2025'
    $script:Fail = $true
    $r = Get-Account-Apps
    if (!$r.Success -or $r.Apps.Count -ne 1) { throw 'Stale cache was lost on HTTP error' }
    Write-Output 'PASS: original Get-Account-Apps/Get-Purchased-Apps/Save-Account-List, full default, incremental refresh, Unicode, stale cache'
}
