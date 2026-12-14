# Run from PowerShell 7 under the DPAPI owner, with IPA Manager closed.
param(
    [Parameter(Mandatory)][string]$Exe,
    [string]$ExistingProfile,
    [ValidateRange(10,300)][int]$Seconds = 15
)
$ErrorActionPreference = 'Stop'
$path = (Resolve-Path -LiteralPath $Exe).Path
if (Get-Process 'IPA Manager' -ErrorAction SilentlyContinue) { throw 'Close IPA Manager first.' }
$root = Join-Path ([IO.Path]::GetTempPath()) ('ipa-start-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null
try {
    $acl = Get-Acl $root
    $acl.SetAccessRuleProtection($true,$false)
    $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new(
        [Security.Principal.WindowsIdentity]::GetCurrent().User,'FullControl','ContainerInherit,ObjectInherit','None','Allow'))
    Set-Acl $root $acl
    if ($ExistingProfile) {
        $state = Join-Path $ExistingProfile 'state.json'
        $id = (Get-Content -Raw -LiteralPath $state | ConvertFrom-Json -AsHashtable).Current
        if ($id -notmatch '^[a-f0-9]{32}$') { throw 'An active saved account is required.' }
        $vault = Join-Path $root "$id.vault"
        Copy-Item -LiteralPath $state -Destination $root
        Copy-Item -LiteralPath (Join-Path $ExistingProfile "$id.vault") -Destination $vault
    }
    foreach ($attempt in 1,2) {
        if ($ExistingProfile) { $before = (Get-Item $vault).LastWriteTimeUtc }
        $p = Start-Process -FilePath $path -WorkingDirectory (Split-Path $path) -PassThru -WindowStyle Hidden -Environment @{IPA_MANAGER_DATA_DIR=$root}
        try {
            if ($p.WaitForExit($Seconds * 1000)) { throw ('Early exit 0x{0:X8}' -f $p.ExitCode) }
            $p.Refresh()
            if (!$p.Responding -or !$p.MainWindowHandle -or $p.MainWindowTitle -ne 'IPA Manager') { throw 'Window not responsive' }
            if ($ExistingProfile -and ((Test-Path "$root/rollback.vault") -or (Get-Item $vault).LastWriteTimeUtc -le $before)) {
                throw 'Session verification did not commit a new snapshot'
            }
            if (!$p.CloseMainWindow() -or !$p.WaitForExit(10000) -or $p.ExitCode -ne 0) { throw 'Unclean shutdown' }
            "PASS $path attempt=$attempt restore=$([bool]$ExistingProfile) seconds=$Seconds exit=0"
        } finally {
            if (!$p.HasExited) { $p.Kill($true); $p.WaitForExit() }
            $p.Dispose()
        }
    }
} finally {
    if ((Resolve-Path -LiteralPath $root).Path -eq $root -and (Split-Path $root -Leaf) -match '^ipa-start-[a-f0-9]{32}$') {
        Remove-Item -LiteralPath $root -Recurse -Force
    }
}
