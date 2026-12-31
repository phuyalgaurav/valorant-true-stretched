param([switch]$CheckOnly, [switch]$DeferCurrentGame)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'ValorantAccountSettings.ps1')
. (Join-Path $PSScriptRoot 'ValorantLaunchSequence.ps1')
. (Join-Path $PSScriptRoot 'ValorantGameFlow.ps1')
. (Join-Path $PSScriptRoot 'ValorantDisplayMode.ps1')
. (Join-Path $PSScriptRoot 'ValorantDesktopRecovery.ps1')

if ($CheckOnly) {
    $plan = [ValorantResolutionMode]::GetPlan()
    Write-Output "Primary display: $($plan.Device). Current mode: $($plan.Desktop)."
    if ($plan.RefreshCap -ne [uint32]::MaxValue) { Write-Output "Game refresh limit: $($plan.RefreshCap) Hz." }
    if (!$plan.Target) { Write-Output '1280x960 is unavailable. The watcher will skip switching.'; return }
    Write-Output "Game mode: $($plan.Target)."
    if ($plan.Guide) { Write-Output "Startup guide: $($plan.Guide)." }
    return
}

$dataDirectory = Join-Path $env:LOCALAPPDATA 'Codex\ValorantResolution'
New-Item -ItemType Directory -Path $dataDirectory -Force | Out-Null
$logPath = Join-Path $dataDirectory 'status.log'
if ((Test-Path -LiteralPath $logPath) -and (Get-Item -LiteralPath $logPath).Length -gt 65536) {
    Move-Item -LiteralPath $logPath -Destination ($logPath + '.previous') -Force
}
function Write-Status([string]$message) {
    Add-Content -LiteralPath $logPath -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' ' + $message)
}
$created = $false
$mutex = [Threading.Mutex]::new($true, 'Local\CodexValorantResolutionMonitor', [ref]$created)
if (!$created) { $mutex.Dispose(); return }
[IO.File]::WriteAllText((Join-Path $dataDirectory 'watcher.pid'),[string]$PID)
$stopEvent = [Threading.EventWaitHandle]::new($false, [Threading.EventResetMode]::ManualReset, 'Local\CodexValorantResolutionStop')
$stopEvent.Reset() | Out-Null
$launchState = New-ValorantLaunchState
$displayPlan = $null
$originalDesktop = $null
$configRoot = Join-Path $env:LOCALAPPDATA 'VALORANT\Saved\Config'
$accountBackups = Join-Path $dataDirectory 'AccountBackups'
$nextProfileCheck = [DateTime]::MinValue
$profileErrors = @{}
$restoreErrors = @{}
$idlePlan = $null
$nextDisplayProbe = [DateTime]::MinValue
$displayRetryAt=[DateTime]::MinValue
$lastDisplayError=$null
$exitCode=0
$flowReader=$null
$flowProcessId=0
$lastReportedFlow='Unknown'
$gameLogPath=Join-Path $env:LOCALAPPDATA 'VALORANT\Saved\Logs\ShooterGame.log'
function Sync-AccountProfiles($plan) {
    try {
        foreach ($result in @(Update-ValorantAccountSettings -ConfigRoot $configRoot -BackupDirectory $accountBackups -PreserveDisplayMode:$plan.IsDellSE2417HG -UseGuide:([bool]$plan.Guide))) {
            if ($result.Status -eq 'Applied') {
                Write-Status ('Account display settings applied: ' + $result.Path)
                $profileErrors.Remove($result.Path)
            } elseif (!$profileErrors.ContainsKey($result.Path) -or $profileErrors[$result.Path] -ne $result.Reason) {
                Write-Status ('Account display update deferred: ' + $result.Path + ': ' + $result.Reason)
                $profileErrors[$result.Path]=$result.Reason
            }
        }
    } catch {
        $reason=$_.Exception.Message
        if (!$profileErrors.ContainsKey('__scan__') -or $profileErrors['__scan__'] -ne $reason) {
            Write-Status ('Account scan deferred: ' + $reason)
            $profileErrors['__scan__']=$reason
        }
    }
}
function Set-GameDisplay($plan, $mode) {
    Save-ValorantDesktopRecord $dataDirectory $plan $originalDesktop
    return [ValorantResolutionMode]::Apply($plan.Device, $plan.Identity, $mode, $false)
}

function Restore-DesktopDisplay {
    foreach ($result in Restore-ValorantDesktopRecords $dataDirectory) {
        if (!$result.Error) {
            $restoreErrors.Remove($result.Path)
            Write-Status "Desktop restored on $($result.Device) to $($result.Desktop)."
        } elseif ($restoreErrors[$result.Path] -ne $result.Error) {
            $restoreErrors[$result.Path]=$result.Error
            Write-Status "Desktop restoration deferred for $($result.Device): $($result.Error)"
        }
    }
}
try {
    Write-Status 'Started. Selecting the highest supported 1280x960 refresh rate on the primary display at each game launch.'
    $alreadyRunning=[Diagnostics.Process]::GetProcessesByName('VALORANT-Win64-Shipping')
    if ($DeferCurrentGame -and $alreadyRunning.Length -gt 0) {
        $launchState.PreviousRunning=$true
        $launchState.DeferUntilExit=$true
        Write-Status 'Existing game left unchanged; automatic switching resumes after it closes.'
    }
    foreach ($existingProcess in $alreadyRunning) { $existingProcess.Dispose() }
    while (!$stopEvent.WaitOne(1000)) {
        $gameProcesses = [Diagnostics.Process]::GetProcessesByName('VALORANT-Win64-Shipping')
        $running = $gameProcesses.Length -gt 0
        $windowReady=$false
        $gameFlow='Unknown'
        foreach ($gameProcess in $gameProcesses) {
            try {
                if ($gameProcess.MainWindowHandle -ne [IntPtr]::Zero) { $windowReady=$true }
                if ($flowProcessId -ne $gameProcess.Id) {
                    $flowProcessId=$gameProcess.Id
                    $flowReader=New-ValorantGameFlowReader -StartedUtc ($gameProcess.StartTime.ToUniversalTime())
                    $lastReportedFlow='Unknown'
                }
            } catch {}
            $gameProcess.Dispose()
        }
        if ($running -and $flowReader) {
            $gameFlow=Read-ValorantGameFlow -State $flowReader -Path $gameLogPath
            if ($gameFlow -ne $lastReportedFlow) {
                Write-Status ('Game content state: '+$gameFlow)
                $lastReportedFlow=$gameFlow
            }
        } elseif (!$running) { $flowReader=$null; $flowProcessId=0 }
        if ([DateTime]::UtcNow -lt $displayRetryAt) { continue }
        try {
            $action=Get-ValorantLaunchAction -State $launchState -Running $running -WindowReady $windowReady -Now ([DateTime]::UtcNow) -GameFlow $gameFlow
            switch ($action) {
                'Launch' {
                    if (!$displayPlan) {
                        $displayPlan = [ValorantResolutionMode]::GetPlan()
                        if (!$displayPlan.Target) {
                            Write-Status "1280x960 is unavailable on $($displayPlan.Device). Skipping this launch."
                            $launchState.DeferUntilExit = $true
                            break
                        }
                        Write-Status "Selected $($displayPlan.Target) on $($displayPlan.Device)."
                        $originalDesktop = if ($idlePlan -and $idlePlan.Identity -eq $displayPlan.Identity) { $idlePlan.Desktop } else { $displayPlan.Desktop }
                    }
                    if ($displayPlan.Guide) {
                        try {
                            Set-GameDisplay $displayPlan $displayPlan.Guide | Out-Null
                            $launchState.GuideDeadline=[DateTime]::UtcNow.AddSeconds(90)
                            Write-Status "Startup guide applied: $($displayPlan.Guide). Waiting for VALORANT to load."
                            break
                        } catch {
                            Write-Status ('Startup guide failed. Trying the final game mode directly. '+$_.Exception.Message)
                        }
                    }
                    Set-GameDisplay $displayPlan $displayPlan.Target | Out-Null
                    Write-Status "Game mode applied: $($displayPlan.Target)."
                }
                'Desktop' {
                    Restore-DesktopDisplay
                    $displayPlan = $null
                    $originalDesktop = $null
                    $nextDisplayProbe = [DateTime]::MinValue
                }
                'TargetCheck' {
                    if ($displayPlan) {
                        $finishedGuide=[bool]$launchState.GuideDeadline
                        $launchState.GuideDeadline=$null
                        $changed=Set-GameDisplay $displayPlan $displayPlan.Target
                        if ($finishedGuide) {
                            Write-Status "Startup guide complete. Game mode: $($displayPlan.Target)."
                        } elseif ($changed) {
                            Write-Status "Game initialization settled. Reapplied $($displayPlan.Target)."
                        }
                    }
                }
            }
            # Avoid live config writes and wait for the two-poll exit confirmation.
            if (!$running -and $launchState.PreviousRunning -eq $false -and [DateTime]::UtcNow -ge $nextProfileCheck) {
                if ([DateTime]::UtcNow -ge $nextDisplayProbe) {
                    Restore-DesktopDisplay
                    $idlePlan = [ValorantResolutionMode]::GetPlan()
                    $nextDisplayProbe = [DateTime]::UtcNow.AddSeconds(10)
                }
                if ($idlePlan.Target) {
                    Sync-AccountProfiles $idlePlan
                }
                $nextProfileCheck = [DateTime]::UtcNow.AddSeconds(2)
            }
            $lastDisplayError = $null
        } catch {
            # Monitor disconnects and primary-display changes can temporarily
            # remove a supported mode. Keep monitoring instead of exiting.
            $reason=$_.Exception.Message
            if ($lastDisplayError -ne $reason) { Write-Status ('Display change deferred; retrying: '+$reason) }
            $lastDisplayError=$reason
            $displayRetryAt=[DateTime]::UtcNow.AddSeconds(3)
            if (!$running) {
                $launchState=New-ValorantLaunchState
                $displayPlan=$null
            }
        }
    }
} catch {
    Write-Status ('Stopped on error: ' + $_.Exception.Message)
    $exitCode=1
} finally {
    try { Restore-DesktopDisplay }
    catch { Write-Status ('Desktop restoration deferred: ' + $_.Exception.Message) }
    $stopEvent.Dispose()
    $mutex.ReleaseMutex()
    $mutex.Dispose()
}
exit $exitCode

