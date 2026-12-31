param(
    [switch]$RestoreAccountBackups,
    [switch]$PurgeData
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'ValorantConfig.ps1')
. (Join-Path $PSScriptRoot 'ValorantAccountSettings.ps1')

$directory = Get-ValorantInstallDirectory

foreach ($name in @('VALORANT True Stretched', 'Codex VALORANT Resolution')) {
    try {
        $task = Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue
        if ($task) {
            Unregister-ScheduledTask -TaskName $name -Confirm:$false
            Write-Output "Automatic sign-in task '$name' removed."
        }
    } catch {}
}

foreach ($linkName in @('VALORANT True Stretched.lnk', 'VALORANT Resolution.lnk')) {
    $startupLink = Join-Path ([Environment]::GetFolderPath('Startup')) $linkName
    if (Test-Path -LiteralPath $startupLink) {
        Remove-Item -LiteralPath $startupLink -Force
        Write-Output "Startup shortcut '$linkName' removed."
    }
}

$stoppedAny = $false
foreach ($pair in @(
    @('Local\ValorantTrueStretchedStop', 'Local\ValorantTrueStretchedMonitor'),
    @('Local\CodexValorantResolutionStop', 'Local\CodexValorantResolutionMonitor')
)) {
    try {
        $stopEvent = [Threading.EventWaitHandle]::OpenExisting($pair[0])
        try { $stopEvent.Set() | Out-Null } finally { $stopEvent.Dispose() }
        $stoppedAny = $true
        $deadline = [DateTime]::UtcNow.AddSeconds(10)
        do {
            try { $m = [Threading.Mutex]::OpenExisting($pair[1]) }
            catch [Threading.WaitHandleCannotBeOpenedException] { break }
            $m.Dispose()
            if ([DateTime]::UtcNow -ge $deadline) { break }
            Start-Sleep -Milliseconds 200
        } while ($true)
    } catch [Threading.WaitHandleCannotBeOpenedException] {}
}

if ($stoppedAny) {
    Write-Output 'Watcher stopped; desktop resolution restored.'
} else {
    Write-Output 'Watcher is not currently running.'
}

if ($RestoreAccountBackups) {
    if (Get-Process -Name 'VALORANT-Win64-Shipping' -ErrorAction SilentlyContinue) {
        Write-Output 'Skipped restoring VALORANT account backups because VALORANT is currently running.'
    } else {
        $configRoot = Join-Path $env:LOCALAPPDATA 'VALORANT\Saved\Config'
        $backupDir = Join-Path $directory 'AccountBackups'
        $restored = @(Restore-ValorantAccountSettings -ConfigRoot $configRoot -BackupDirectory $backupDir)
        Write-Output "Restored $($restored.Count) backed-up VALORANT config file(s)."
    }
}

if ($PurgeData -and (Test-Path -LiteralPath $directory)) {
    Remove-Item -LiteralPath $directory -Recurse -Force
    Write-Output "Removed installed files at $directory."
} else {
    Write-Output "Automatic startup removed. Logs and backups remain in $directory."
}
