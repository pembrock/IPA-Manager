# Extracted from IPA Downloader 4.4.3 83246aeb8a790548eef7ece1bb8d2bc808a3c1bf. MIT; see LICENSE.
function Read-AppsListFile {
	param ([string]$FilePath)
	
	$Result = New-Object System.Collections.Generic.List[object]
	
	try {
		if (!(Test-Path -LiteralPath $FilePath)) { return $Result }
		
		$Raw = Get-Content -LiteralPath $FilePath -Raw -Encoding UTF8 -ErrorAction Stop
		
		if ([string]::IsNullOrWhiteSpace($Raw)) { return $Result }
		
		foreach ($Line in ($Raw -split "`r?`n")) {
			# Разбор строки в формате: Название: ID Вид Дата покупки:
			$LineMatch = [regex]::Match($Line, '^(.*):\s*(\d+)(?:[ \t]+([^\d\s][^\r\n]*?))?(?:[ \t]+(\d{1,2}\.\d{1,2}\.\d{4}))?\s*$')
			
			# Разбор строк с произвольным текстом после ID:
			if (!$LineMatch.Success) {
				$LineMatch = [regex]::Match($Line, '^(.*?):\s*(\d+)')
			}
			
			if ($LineMatch.Success) {
				$Result.Add([PSCustomObject]@{
					Name = $LineMatch.Groups[1].Value.Trim()
					ID = $LineMatch.Groups[2].Value.Trim()
					Kind = $LineMatch.Groups[3].Value.Trim()
					PurchaseDate = $LineMatch.Groups[4].Value
				})
			}
		}
	} catch { }
	
	return $Result
}

function Remove-Duplicate-IDs {
	param ([array]$Items)
	
	$SeenIDs = @{}
	$Result = New-Object System.Collections.Generic.List[object]
	
	foreach ($Item in $Items) {
		$Key = "$($Item.ID)"
		if (-not $SeenIDs.ContainsKey($Key)) {
			$SeenIDs[$Key] = $true
			$Result.Add($Item)
		}
	}
	
	return $Result
}

function Get-Account-List-Path {
	$SafeAccountName = $script:CurrentAppleAccount -replace '[\\/:*?"<>|]', '_'
	return Join-Path -Path $FilesFolderPath -ChildPath "AppsListAccount_${SafeAccountName}.txt"
}

function Convert-DateText {
	param ([string]$DateText)
	
	# Формат даты ISO 8601:
	if ($DateText -match '^(\d{4})-(\d{2})-(\d{2})') {
		return ("{0}.{1}.{2}" -f $Matches[3], $Matches[2], $Matches[1])
	}
	
	$MonthNumbers = @{ Jan = 1; Feb = 2; Mar = 3; Apr = 4; May = 5; Jun = 6; Jul = 7; Aug = 8; Sep = 9; Oct = 10; Nov = 11; Dec = 12 }
	
	$DateDay = $null
	$DateMonthName = $null
	$DateYear = $null
	
	if ($DateText -match '([A-Za-z]{3})[A-Za-z]*\.?\s+(\d{1,2})\D+?(\d{4})') {
		# Формат даты в аккаунтах США:
		$DateMonthName = $Matches[1]
		$DateDay = [int]$Matches[2]
		$DateYear = $Matches[3]
	} elseif ($DateText -match '(\d{1,2})\D+?([A-Za-z]{3})[A-Za-z]*\D*?(\d{4})') {
		# Формат даты в других аккаунтах:
		$DateDay = [int]$Matches[1]
		$DateMonthName = $Matches[2]
		$DateYear = $Matches[3]
	}
	
	if ($null -ne $DateMonthName -and $MonthNumbers.ContainsKey($DateMonthName)) {
		return ("{0:D2}.{1:D2}.{2}" -f $DateDay, [int]$MonthNumbers[$DateMonthName], $DateYear)
	}
	
	return $DateText
}

function Get-PurchaseDateKey {
	param ([string]$DateText)
	
	if ($DateText -match '^(\d{1,2})\.(\d{1,2})\.(\d{4})$') {
		return (([int]$Matches[3] * 10000) + ([int]$Matches[2] * 100) + [int]$Matches[1])
	}
	
	return 0
}

function Get-Purchased-Apps {
	param ([string[]]$ListArgs)
	
	$CommandOutput = Invoke-ipatool list-purchases @ListArgs | Out-String
	$AppsMatch = [System.Text.RegularExpressions.Regex]::Match($CommandOutput, '(?m)\bapps=(\[.*\])')
	if (!$AppsMatch.Success) {
		return [PSCustomObject]@{ Success = $false; Output = $CommandOutput; Apps = @() }
	}
	
	try {
		$Apps = @($AppsMatch.Groups[1].Value | ConvertFrom-Json -ErrorAction Stop | ForEach-Object { $_ })
	} catch { return [PSCustomObject]@{ Success = $false; Output = ""; Apps = @() } }
	
	# Отбор покупок с видом iOS App и Mac App:
	$Apps = @(
		$Apps |
			Where-Object { ![string]::IsNullOrWhiteSpace([string]$_.id) -and ([string]$_.kind).Trim() -in $script:AccountAppKinds }
	)
	
	# Порядок вывода списка приложений из истории покупок аккаунта Apple:
	[array]::Reverse($Apps)
	
	$Result = New-Object System.Collections.Generic.List[object]
	foreach ($App in $Apps) {
		$Result.Add([PSCustomObject]@{
			Name = ConvertTo-Account-AppName -Name ([string]$App.name)
			ID = [string]$App.id
			Kind = ([string]$App.kind).Trim()
			PurchaseDate = Convert-DateText -DateText ([string]$App.purchaseDate)
		})
	}
	
	return [PSCustomObject]@{ Success = $true; Output = $CommandOutput; Apps = $Result.ToArray() }
}

function Sort-Apps-By-Date {
	param ([array]$Apps)
	
	if ($Apps.Count -eq 0) { return @() }
	
	$Keyed = New-Object System.Collections.Generic.List[object]
	for ($i = 0; $i -lt $Apps.Count; $i++) {
		$Keyed.Add([PSCustomObject]@{
			Key = (Get-PurchaseDateKey -DateText ([string]$Apps[$i].PurchaseDate))
			Index = $i
			App = $Apps[$i]
		})
	}
	
	return @($Keyed | Sort-Object -Property Key, Index | ForEach-Object { $_.App })
}

function Save-Account-List {
	param (
		[string]$FilePath,
		[array]$Apps
	)
	
	if ($Apps.Count -eq 0) { return }
	
	$Lines = New-Object System.Collections.Generic.List[string]
	foreach ($App in $Apps) {
		$AppName = [string]$App.Name
		$LineParts = @($App.ID, $App.Kind, $App.PurchaseDate) | Where-Object { ![string]::IsNullOrWhiteSpace([string]$_) }
		$Lines.Add("${AppName}: $($LineParts -join ' ')")
	}
	
	# Запись во временный файл и замена основного файла после успешной записи:
	$TempPath = "${FilePath}.tmp"
	try {
		[System.IO.File]::WriteAllLines($TempPath, $Lines.ToArray(), (New-Object System.Text.UTF8Encoding($false)))
		Move-Item -LiteralPath $TempPath -Destination $FilePath -Force -ErrorAction Stop
	} catch {
		if (Test-Path -LiteralPath $TempPath) {
			Remove-Item -LiteralPath $TempPath -Force -ErrorAction SilentlyContinue
		}
	}
}

function Get-Account-Apps {
	$CachePath = Get-Account-List-Path
	$CachedApps = @(Read-AppsListFile -FilePath $CachePath)
	
	# Удаление из списка приложений из истории покупок аккаунта Apple иных видов покупок:
	$FilteredCachedApps = @($CachedApps | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.Kind) -or ([string]$_.Kind) -in $script:AccountAppKinds })
	if ($FilteredCachedApps.Count -ne $CachedApps.Count) {
		$CachedApps = $FilteredCachedApps
		Save-Account-List -FilePath $CachePath -Apps $CachedApps
	}
	
	# Определение устаревшего формата сохраненного списка:
	$LegacyCache = @($CachedApps | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.Kind) }).Count -gt 0
	
	# Определение года и ID последней покупки в сохраненном списке приложений:
	$LastKey = 0
	$LastID = ""
	foreach ($CachedApp in $CachedApps) {
		$DateKey = Get-PurchaseDateKey -DateText ([string]$CachedApp.PurchaseDate)
		if ($DateKey -gt 0 -and $DateKey -ge $LastKey) {
			$LastKey = $DateKey
			$LastID = [string]$CachedApp.ID
		}
	}
	$LastYear = [int][Math]::Floor($LastKey / 10000)
	
	# Повторная загрузка списка приложений, начиная с года последней покупки:
	if (!$LegacyCache -and $LastYear -gt 0 -and $LastYear -le (Get-Date).Year) {
		Separator
		Write-Host ((Get-Lang "AccountAppsListUpdate") -f $LastYear)
		
		$UpdateResult = Get-Purchased-Apps -ListArgs @("--since-year", "$LastYear")
		
		# Проверка наличия последнего сохраненного приложения в ответе:
		if ($UpdateResult.Success -and (@($UpdateResult.Apps | Where-Object { $_.ID -eq $LastID }).Count -gt 0)) {
			$KnownIDs = @{}
			foreach ($CachedApp in $CachedApps) {
				$KnownIDs[[string]$CachedApp.ID] = $true
			}
			
			# Добавление отсутствующих приложений в список:
			$NewApps = @()
			foreach ($UpdateApp in $UpdateResult.Apps) {
				if (!$KnownIDs.ContainsKey($UpdateApp.ID)) {
					$KnownIDs[$UpdateApp.ID] = $true
					$NewApps += $UpdateApp
				}
			}
			
			if ($NewApps.Count -eq 0) {
				return [PSCustomObject]@{ Success = $true; Apps = $CachedApps }
			}
			
			$MergedApps = @(Sort-Apps-By-Date -Apps (@($CachedApps) + $NewApps))
			Save-Account-List -FilePath $CachePath -Apps $MergedApps
			return [PSCustomObject]@{ Success = $true; Apps = $MergedApps }
		}
	}
	
	# Загрузка полного списка приложений из истории покупок аккаунта Apple при первой загрузке, устаревшем формате списка, ошибке повторной загрузки:
	Separator
	Write-Host (Get-Lang "AccountAppsListLoad")
	$FullResult = Get-Purchased-Apps -ListArgs @("--all")
	
	if ($FullResult.Success) {
		$FullApps = @(Sort-Apps-By-Date -Apps @(Remove-Duplicate-IDs -Items $FullResult.Apps))
		Save-Account-List -FilePath $CachePath -Apps $FullApps
		return [PSCustomObject]@{ Success = $true; Apps = $FullApps }
	}
	
	if (![string]::IsNullOrWhiteSpace($FullResult.Output)) {
		Write-Host $FullResult.Output.Trim()
	}
	
	# Вывод ранее сохраненного списка приложений при ошибке загрузки полного списка приложений:
	if ($CachedApps.Count -gt 0) {
		Show-Error "ErrorAppsListAccountUpdate"
		return [PSCustomObject]@{ Success = $true; Apps = $CachedApps }
	}
	
	Show-Error "ErrorAppsListAccountLoad"
	return [PSCustomObject]@{ Success = $false; Apps = @() }
}