$root = Split-Path $PSScriptRoot -Parent
$source = Join-Path $root 'Vendor/IPA_Downloader.ps1'
$ast = [System.Management.Automation.Language.Parser]::ParseFile($source, [ref]$null, [ref]$null)
$names = @('Read-AppsListFile','Remove-Duplicate-IDs','Get-Account-List-Path','Convert-DateText','Get-PurchaseDateKey','Get-Purchased-Apps','Sort-Apps-By-Date','Save-Account-List','Get-Account-Apps')
$functions = $ast.FindAll({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -in $names}, $false)
if ($functions.Count -ne $names.Count) { throw 'Unexpected upstream function inventory' }
$lock = Get-Content (Join-Path $root 'UPSTREAM.lock.json') -Raw | ConvertFrom-Json
$kinds = $ast.FindAll({param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$script:AccountExcludedKinds'}, $false)
if ($kinds.Count -ne 1) { throw 'Missing history exclusions' }
$header = "# Extracted from IPA Downloader $($lock.downloader.release) $($lock.downloader.commit). MIT; see LICENSE."
[IO.File]::WriteAllText((Join-Path $root 'Resources/DownloaderCore.psm1'), $header + "`n" + $kinds[0].Extent.Text + "`n" + (($functions | ForEach-Object {$_.Extent.Text}) -join "`n`n"), [Text.UTF8Encoding]::new($false))
