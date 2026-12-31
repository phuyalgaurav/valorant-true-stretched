$ErrorActionPreference = 'Stop'
$task=Get-ScheduledTask -TaskName 'Codex VALORANT Resolution' -ErrorAction SilentlyContinue
if ($task) {
    Unregister-ScheduledTask -TaskName 'Codex VALORANT Resolution' -Confirm:$false
    Write-Output 'Automatic sign-in task removed.'
}
$startupLink = Join-Path ([Environment]::GetFolderPath('Startup')) 'VALORANT Resolution.lnk'
if (Test-Path -LiteralPath $startupLink) { Remove-Item -LiteralPath $startupLink }
try {
    $stopEvent = [Threading.EventWaitHandle]::OpenExisting('Local\CodexValorantResolutionStop')
    $stopEvent.Set() | Out-Null
    $stopEvent.Dispose()
    Write-Output 'Watcher stop requested; desktop will be restored.'
} catch [Threading.WaitHandleCannotBeOpenedException] {
    Write-Output 'Watcher is not running.'
}
Write-Output 'Automatic startup removed. Installed files remain under LocalAppData\Codex\ValorantResolution.'
