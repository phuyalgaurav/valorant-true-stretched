param([string]$PriorBackupDirectory)
$ErrorActionPreference='Stop'
if(Get-Process -Name 'VALORANT-Win64-Shipping' -ErrorAction SilentlyContinue) { throw 'Close VALORANT before installing or repairing the resolution watcher.' }
$directory=Join-Path $env:LOCALAPPDATA 'Codex\ValorantResolution'
New-Item -ItemType Directory -Path $directory -Force | Out-Null
$installLog=Join-Path $directory 'installation.log'
$taskName='Codex VALORANT Resolution'
$pausedTask=$false
try {
 $files=@('ValorantResolution.ps1','ValorantDisplayMode.ps1','ValorantDesktopRecovery.ps1','ValorantAccountSettings.ps1','ValorantLaunchSequence.ps1','ValorantGameFlow.ps1','Remove-ValorantResolution.ps1')
 foreach($name in $files) {
  if(!(Test-Path -LiteralPath (Join-Path $PSScriptRoot $name) -PathType Leaf)) { throw "Missing installer file: $name" }
 }
 $previousTask=Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
 $launcher=Join-Path $directory 'ValorantResolutionLauncher.exe'
 $preserveLauncher=$previousTask -and $previousTask.Actions.Count -eq 1 -and
  $previousTask.Actions[0].Execute -eq $launcher -and !$previousTask.Actions[0].Arguments -and
  (Test-Path -LiteralPath $launcher -PathType Leaf)
 if($previousTask -and $previousTask.State -ne 'Disabled') {
  Disable-ScheduledTask -TaskName $taskName | Out-Null
  $pausedTask=$true
 }
 try {
  $stopEvent=[Threading.EventWaitHandle]::OpenExisting('Local\CodexValorantResolutionStop')
  try { $stopEvent.Set() | Out-Null } finally { $stopEvent.Dispose() }
 } catch [Threading.WaitHandleCannotBeOpenedException] {}
 $deadline=[DateTime]::UtcNow.AddSeconds(15)
 do {
  try { $existingWatcher=[Threading.Mutex]::OpenExisting('Local\CodexValorantResolutionMonitor') }
  catch [Threading.WaitHandleCannotBeOpenedException] { break }
  $existingWatcher.Dispose()
  if([DateTime]::UtcNow -ge $deadline) { throw 'The existing watcher did not stop. Try again after it exits.' }
  Start-Sleep -Milliseconds 200
 } while($true)
 foreach($name in $files) {
  Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination (Join-Path $directory $name) -Force
 }
 if($PriorBackupDirectory -and (Test-Path -LiteralPath $PriorBackupDirectory) -and !(Test-Path -LiteralPath (Join-Path $directory 'AccountBackups'))) {
  Copy-Item -LiteralPath $PriorBackupDirectory -Destination (Join-Path $directory 'AccountBackups') -Recurse
 }
 if($preserveLauncher) {
  Enable-ScheduledTask -TaskName $taskName | Out-Null
 } else {
  $powershell=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
  $script=Join-Path $directory 'ValorantResolution.ps1'
  $arguments='-NoLogo -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File "'+$script+'"'
  $action=New-ScheduledTaskAction -Execute $powershell -Argument $arguments
  $sid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
  $trigger=New-ScheduledTaskTrigger -AtLogOn -User $sid
  # Console termination is not always retried by RestartOnFailure. Repeating
  # this trigger starts a missing instance; IgnoreNew prevents duplicate work.
  $recovery=New-ScheduledTaskTrigger -Once -At ((Get-Date).AddSeconds(20)) -RepetitionInterval (New-TimeSpan -Minutes 1)
  $principal=New-ScheduledTaskPrincipal -UserId $sid -LogonType Interactive -RunLevel Limited
  $settings=New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 10 -RestartInterval (New-TimeSpan -Minutes 1)
  $task=New-ScheduledTask -Action $action -Trigger @($trigger,$recovery) -Principal $principal -Settings $settings -Description 'Per-user VALORANT display switching and desktop restoration. Sign-in startup plus recovery every minute; duplicate instances ignored.'
  Register-ScheduledTask -TaskName $taskName -InputObject $task -Force | Out-Null
 }
 $pausedTask=$false
 $shortcut=Join-Path ([Environment]::GetFolderPath('Startup')) 'VALORANT Resolution.lnk'
 if(Test-Path -LiteralPath $shortcut) { Remove-Item -LiteralPath $shortcut }
 Add-Content -LiteralPath $installLog -Value ((Get-Date -Format o)+' Native runtime installed and sign-in task registered.')
 Start-ScheduledTask -TaskName $taskName
 Write-Output "Installed and started the '$taskName' task."
} catch {
 if($pausedTask) { Enable-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue | Out-Null }
 Add-Content -LiteralPath $installLog -Value ((Get-Date -Format o)+' Installation error: '+$_.Exception.Message)
 throw
}
