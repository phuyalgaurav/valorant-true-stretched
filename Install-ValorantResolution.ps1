param(
    [string]$PriorBackupDirectory,
    [string]$ConfigPath,
    [int]$TargetWidth = 0,
    [int]$TargetHeight = 0,
    [int]$MaxRefreshHz = -1,
    [switch]$NoStartup,
    [switch]$SkipStart
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'ValorantConfig.ps1')

if (Get-Process -Name 'VALORANT-Win64-Shipping' -ErrorAction SilentlyContinue) {
    throw 'Close VALORANT before installing or updating the resolution watcher.'
}

$directory = Get-ValorantInstallDirectory
New-Item -ItemType Directory -Path $directory -Force | Out-Null
$installLog = Join-Path $directory 'installation.log'
$taskName = 'VALORANT True Stretched'
$legacyTaskName = 'Codex VALORANT Resolution'
$startupShortcut = Join-Path ([Environment]::GetFolderPath('Startup')) 'VALORANT True Stretched.lnk'
$legacyShortcut = Join-Path ([Environment]::GetFolderPath('Startup')) 'VALORANT Resolution.lnk'
$pausedTask = $false

function Stop-WatcherByHandles([string]$eventName, [string]$mutexName) {
    try {
        $ev = [Threading.EventWaitHandle]::OpenExisting($eventName)
        try { $ev.Set() | Out-Null } finally { $ev.Dispose() }
    } catch [Threading.WaitHandleCannotBeOpenedException] {}
    $deadline = [DateTime]::UtcNow.AddSeconds(15)
    do {
        try { $existing = [Threading.Mutex]::OpenExisting($mutexName) }
        catch [Threading.WaitHandleCannotBeOpenedException] { break }
        $existing.Dispose()
        if ([DateTime]::UtcNow -ge $deadline) {
            throw "An existing watcher ($mutexName) did not stop in time. Close it and try again."
        }
        Start-Sleep -Milliseconds 200
    } while ($true)
}

function Build-HiddenLauncher([string]$installDir) {
    $source = Join-Path $installDir 'ValorantResolutionLauncher.cs'
    $exe = Join-Path $installDir 'ValorantResolutionLauncher.exe'
    if (!(Test-Path -LiteralPath $source -PathType Leaf)) { return $null }
    $cscCandidates = @(
        (Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'),
        (Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe')
    )
    $csc = $cscCandidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    if (!$csc) { return $null }
    try {
        $psi = [Diagnostics.ProcessStartInfo]::new()
        $psi.FileName = $csc
        $psi.Arguments = "/nologo /target:winexe /optimize /out:`"$exe`" `"$source`""
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $proc = [Diagnostics.Process]::Start($psi)
        $proc.WaitForExit(15000) | Out-Null
        if ($proc.ExitCode -eq 0 -and (Test-Path -LiteralPath $exe -PathType Leaf)) {
            return $exe
        }
    } catch {}
    return $null
}

function New-StartupShortcut([string]$shortcutPath, [string]$targetPath, [string]$arguments, [string]$workingDirectory) {
    $shell = New-Object -ComObject WScript.Shell
    $lnk = $shell.CreateShortcut($shortcutPath)
    $lnk.TargetPath = $targetPath
    $lnk.Arguments = $arguments
    $lnk.WorkingDirectory = $workingDirectory
    $lnk.WindowStyle = 7
    $lnk.Description = 'VALORANT True Stretched automatic display switcher'
    $lnk.Save()
}

try {
    $files = @(
        'ValorantConfig.ps1',
        'ValorantResolution.ps1',
        'ValorantDisplayMode.ps1',
        'ValorantDesktopRecovery.ps1',
        'ValorantAccountSettings.ps1',
        'ValorantLaunchSequence.ps1',
        'ValorantGameFlow.ps1',
        'Remove-ValorantResolution.ps1',
        'ValorantResolutionLauncher.cs',
        'Launch-Hidden.vbs'
    )
    foreach ($name in $files) {
        if (!(Test-Path -LiteralPath (Join-Path $PSScriptRoot $name) -PathType Leaf)) {
            throw "Missing required file: $name"
        }
    }

    # Pause current task and remove any legacy task before replacing files.
    $previousTask = $null
    try { $previousTask = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue } catch {}
    if ($previousTask -and $previousTask.State -ne 'Disabled') {
        try { Disable-ScheduledTask -TaskName $taskName | Out-Null; $pausedTask = $true } catch {}
    }
    try {
        if (Get-ScheduledTask -TaskName $legacyTaskName -ErrorAction SilentlyContinue) {
            Unregister-ScheduledTask -TaskName $legacyTaskName -Confirm:$false -ErrorAction SilentlyContinue
        }
    } catch {}

    Stop-WatcherByHandles 'Local\ValorantTrueStretchedStop' 'Local\ValorantTrueStretchedMonitor'
    Stop-WatcherByHandles 'Local\CodexValorantResolutionStop' 'Local\CodexValorantResolutionMonitor'

    foreach ($name in $files) {
        $dst = Join-Path $directory $name
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination $dst -Force
        try { Unblock-File -LiteralPath $dst -ErrorAction SilentlyContinue } catch {}
    }

    # Build and persist config.json cleanly.
    $cfg = Get-ValorantConfig -ConfigPath $ConfigPath
    if ($TargetWidth -ge 320 -and $TargetHeight -ge 240) {
        $cfg.TargetWidth = $TargetWidth
        $cfg.TargetHeight = $TargetHeight
    }
    if ($MaxRefreshHz -ge 0) {
        $cfg.MaxRefreshHz = $MaxRefreshHz
    }
    if ($NoStartup) {
        $cfg.RunAtStartup = $false
    }
    Save-ValorantConfig -Config $cfg -Path (Join-Path $directory 'config.json')

    if ($PriorBackupDirectory -and (Test-Path -LiteralPath $PriorBackupDirectory) -and !(Test-Path -LiteralPath (Join-Path $directory 'AccountBackups'))) {
        Copy-Item -LiteralPath $PriorBackupDirectory -Destination (Join-Path $directory 'AccountBackups') -Recurse
    }

    # Prefer compiled winexe launcher (zero console flash); fall back to wscript + Launch-Hidden.vbs.
    $launcherExe = Build-HiddenLauncher $directory
    $wscriptExe = Join-Path $env:WINDIR 'System32\wscript.exe'
    $vbsPath = Join-Path $directory 'Launch-Hidden.vbs'

    if ($launcherExe) {
        $execPath = $launcherExe
        $execArgs = ''
    } else {
        $execPath = $wscriptExe
        $execArgs = "//B //Nologo `"$vbsPath`""
    }

    if (Test-Path -LiteralPath $legacyShortcut) { Remove-Item -LiteralPath $legacyShortcut -Force -ErrorAction SilentlyContinue }
    if (Test-Path -LiteralPath $startupShortcut) { Remove-Item -LiteralPath $startupShortcut -Force -ErrorAction SilentlyContinue }

    $startupMode = 'Disabled'
    if ($cfg.RunAtStartup) {
        $taskRegistered = $false
        try {
            $action = if ($execArgs) {
                New-ScheduledTaskAction -Execute $execPath -Argument $execArgs -WorkingDirectory $directory
            } else {
                New-ScheduledTaskAction -Execute $execPath -WorkingDirectory $directory
            }
            $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
            $trigger = New-ScheduledTaskTrigger -AtLogOn -User $sid
            # Repeating watchdog restarts a crashed/killed instance; IgnoreNew prevents duplicates.
            $recovery = New-ScheduledTaskTrigger -Once -At ((Get-Date).AddSeconds(20)) -RepetitionInterval (New-TimeSpan -Minutes 1)
            $principal = New-ScheduledTaskPrincipal -UserId $sid -LogonType Interactive -RunLevel Limited
            $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 10 -RestartInterval (New-TimeSpan -Minutes 1)
            $task = New-ScheduledTask -Action $action -Trigger @($trigger, $recovery) -Principal $principal -Settings $settings -Description 'Per-user VALORANT true stretched display switching and desktop restoration. Starts at sign-in with 1-minute watchdog recovery.'
            Register-ScheduledTask -TaskName $taskName -InputObject $task -Force | Out-Null
            $taskRegistered = $true
            $startupMode = 'Task Scheduler'
        } catch {
            # Fallback for restricted Windows policies where ScheduledTasks is unavailable.
            New-StartupShortcut -shortcutPath $startupShortcut -targetPath $execPath -arguments $execArgs -workingDirectory $directory
            $startupMode = 'Startup Folder'
        }
        $pausedTask = $false
    } else {
        try {
            if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
                Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
            }
        } catch {}
        $pausedTask = $false
    }

    Add-Content -LiteralPath $installLog -Value ((Get-Date -Format o) + " Installed ($($cfg.TargetWidth)x$($cfg.TargetHeight)). Startup: $startupMode. Launcher: $execPath")

    if (!$SkipStart) {
        if ($startupMode -eq 'Task Scheduler') {
            Start-ScheduledTask -TaskName $taskName
        } elseif ($execArgs) {
            Start-Process -FilePath $execPath -ArgumentList $execArgs -WorkingDirectory $directory -WindowStyle Hidden
        } else {
            Start-Process -FilePath $execPath -WorkingDirectory $directory -WindowStyle Hidden
        }
        Write-Output "Installed and started VALORANT True Stretched ($($cfg.TargetWidth)x$($cfg.TargetHeight)). Startup: $startupMode."
    } else {
        Write-Output "Installed VALORANT True Stretched ($($cfg.TargetWidth)x$($cfg.TargetHeight)). Startup: $startupMode."
    }
} catch {
    if ($pausedTask) {
        try { Enable-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue | Out-Null } catch {}
    }
    Add-Content -LiteralPath $installLog -Value ((Get-Date -Format o) + ' Installation error: ' + $_.Exception.Message)
    throw
}
