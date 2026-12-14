param([string]$Account, [string]$Support, [string]$Binary, [switch]$Full)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'DownloaderCore.psm1') -Force -DisableNameChecking
$module = Get-Module DownloaderCore
& $module {
    param($Account, $Support, $Binary, $Full)
    $script:CurrentAppleAccount = $Account
    $script:FilesFolderPath = $Support
    $script:LastFetchSucceeded = $false
    # GUI adaptation: preserve all ordinary Unicode, including RTL names.
    function ConvertTo-Account-AppName { param([string]$Name) return ($Name -replace '[\r\n]+',' ').Trim() }
    function Separator { }
    function Show-Error { param([string]$Key) Write-Host $Key }
    function Get-Lang { param([string]$Key) return $Key }
    function Invoke-ipatool {
        $out = & $Binary @args
        $script:LastFetchSucceeded = $LASTEXITCODE -eq 0
        return $out
    }
    if ($Full) {
        $cachePath = Get-Account-List-Path
        $cached = @(Read-AppsListFile -FilePath $cachePath | Where-Object { $_.Kind -notin $script:AccountExcludedKinds })
        $result = Get-Purchased-Apps -ListArgs @('--all')
        if ($result.Success) {
            $apps = @(Sort-Apps-By-Date -Apps @(Remove-Duplicate-IDs -Items (@($result.Apps) + $cached)))
            Save-Account-List -FilePath $cachePath -Apps $apps
            $result = [pscustomobject]@{Success=$true; Apps=$apps}
        } else { $result = [pscustomobject]@{Success=($cached.Count -gt 0); Apps=$cached} }
    } else { $result = Get-Account-Apps }
    $envelope = [pscustomobject]@{Success=$result.Success; Fresh=$script:LastFetchSucceeded; Apps=@($result.Apps)}
    Write-Output ('IPA_MANAGER_RESULT=' + ($envelope | ConvertTo-Json -Depth 8 -Compress))
} $Account $Support $Binary $Full.IsPresent
