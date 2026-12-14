param(
    [string]$Package = 'artifacts/IPA-Manager-0.2.0-R1-win-x64.msi',
    [string]$PublishDirectory = 'artifacts/publish'
)
$ErrorActionPreference = 'Stop'
$packagePath = (Resolve-Path -LiteralPath $Package).Path
$publishedExe = Join-Path (Resolve-Path -LiteralPath $PublishDirectory).Path 'IPA Manager.exe'
$installer = New-Object -ComObject WindowsInstaller.Installer
$database = $installer.OpenDatabase($packagePath, 0)
$view = $database.OpenView("SELECT Value FROM Property WHERE Property='ProductCode'")
$view.Execute()
$productCode = $view.Fetch().StringData(1)
$view.Close()

$uninstallKeys = @(
    'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
    'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
)
if (Get-ItemProperty $uninstallKeys -ErrorAction SilentlyContinue | Where-Object DisplayName -EQ 'IPA Manager') {
    throw 'IPA Manager already installed. Use a clean test user or VM.'
}
if (Get-Process -Name 'IPA Manager' -ErrorAction SilentlyContinue) {
    throw 'Close running IPA Manager windows before testing the installer.'
}
$qa = Join-Path (Resolve-Path artifacts).Path ('msi-qa-' + [guid]::NewGuid().ToString('N'))
$target = Join-Path $qa 'custom install'
$data = Join-Path $qa 'data'
New-Item -ItemType Directory -Path $data | Out-Null
$marker = Join-Path $data 'preserve.txt'
Set-Content -LiteralPath $marker -Value 'installer smoke fixture'
$exe = Join-Path $target 'IPA Manager.exe'

function Invoke-Msi([string]$arguments, [string]$log) {
    $logPath = Join-Path $qa $log
    $process = Start-Process msiexec.exe -ArgumentList "$arguments /qn /norestart /l*v `"$logPath`"" -WindowStyle Hidden -PassThru -Wait
    if ($process.ExitCode -ne 0) { throw "MSI exit $($process.ExitCode). See $logPath" }
}

$installed = $false
try {
    Invoke-Msi "/i `"$packagePath`" INSTALLFOLDER=`"$target`"" 'install.log'
    $installed = $true
    if ((Get-FileHash -LiteralPath $exe).Hash -ne (Get-FileHash -LiteralPath $publishedExe).Hash) {
        throw 'Installed executable differs from the published executable.'
    }
    $startInfo = [Diagnostics.ProcessStartInfo]::new($exe)
    $startInfo.UseShellExecute = $false
    $startInfo.Environment['IPA_MANAGER_DATA_DIR'] = $data
    $app = [Diagnostics.Process]::Start($startInfo)
    try {
        for ($attempt = 0; $attempt -lt 40; $attempt++) {
            Start-Sleep -Milliseconds 250
            $app.Refresh()
            if ($app.HasExited) { throw "App exited with code $($app.ExitCode)." }
            if ($app.MainWindowHandle -ne 0) { break }
        }
        if ($app.MainWindowHandle -eq 0) { throw 'Application window did not open.' }
        Write-Output "Installed window: $($app.MainWindowTitle)"
    } finally {
        if (!$app.HasExited) {
            [void]$app.CloseMainWindow()
            if (!$app.WaitForExit(5000)) { throw 'Application window did not close.' }
        }
        $app.Dispose()
    }
    Invoke-Msi "/x $productCode" 'uninstall.log'
    $installed = $false
    if (Test-Path -LiteralPath $exe) { throw 'Executable remains in the custom install directory.' }
    if ((Get-Content -LiteralPath $marker) -ne 'installer smoke fixture') { throw 'Uninstall changed the QA data directory.' }
    Write-Output "PASS: custom install, launch, uninstall, preserved data. Logs: $qa"
} finally {
    if ($installed) { Invoke-Msi "/x $productCode" 'cleanup.log' }
}
