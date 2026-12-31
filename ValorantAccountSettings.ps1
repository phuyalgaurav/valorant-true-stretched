function ConvertTo-ValorantDisplaySettings {
    param([AllowEmptyString()][string]$Text,[switch]$PreserveDisplayMode,[switch]$UseGuide)
    $startupHeight=if ($UseGuide) { '882' } else { '960' }
    $desired = [ordered]@{
        FullscreenMode='1'; LastConfirmedFullscreenMode='1'; PreferredFullscreenMode='1'
        bShouldLetterbox='False'; bLastConfirmedShouldLetterbox='False'
        WindowPosX='0'; WindowPosY='0'
        # Use the same resolution the watcher applies at launch.
        ResolutionSizeX='1280'; ResolutionSizeY=$startupHeight
        LastUserConfirmedResolutionSizeX='1280'; LastUserConfirmedResolutionSizeY=$startupHeight
        DesiredScreenWidth='1280'; DesiredScreenHeight=$startupHeight
        LastUserConfirmedDesiredScreenWidth='1280'; LastUserConfirmedDesiredScreenHeight=$startupHeight
    }
    if ($PreserveDisplayMode -and !$UseGuide) {
        foreach ($key in @('FullscreenMode','LastConfirmedFullscreenMode','PreferredFullscreenMode')) {
            $desired.Remove($key)
        }
    }
    $section = '[/Script/ShooterGame.ShooterGameUserSettings]'
    $lines = [Collections.Generic.List[string]]::new()
    $seen = @{}
    $inside = $false
    $foundSection = $false
    $changed = $false
    foreach ($line in ($Text -split '\r?\n')) {
        if ($line -match '^\s*\[.*\]\s*$') {
            if ($inside) {
                foreach ($key in $desired.Keys) {
                    if (!$seen.ContainsKey($key)) { $lines.Add("$key=$($desired[$key])"); $seen[$key]=$true; $changed=$true }
                }
            }
            $inside = $line.Trim() -eq $section
            if ($inside) { $foundSection=$true }
        }
        if ($inside -and $line -match '^([^=]+)=(.*)$') {
            $key=$Matches[1].Trim(); $value=$Matches[2].Trim()
            if ($desired.Contains($key)) {
                if (!$seen.ContainsKey($key)) {
                    if ($value -ceq $desired[$key]) { $lines.Add($line) }
                    else { $lines.Add("$key=$($desired[$key])"); $changed=$true }
                } else { $changed=$true }
                $seen[$key]=$true
                continue
            }
        }
        $lines.Add($line)
    }
    if (!$foundSection) { $lines.Add($section); $inside=$true; $changed=$true }
    if ($inside) {
        foreach ($key in $desired.Keys) {
            if (!$seen.ContainsKey($key)) { $lines.Add("$key=$($desired[$key])"); $changed=$true }
        }
    }
    if (!$changed) { return $Text }
    return ($lines -join "`r`n")
}

function Update-ValorantAccountSettings {
    param(
        [Parameter(Mandatory)][string]$ConfigRoot,
        [Parameter(Mandatory)][string]$BackupDirectory,
        [switch]$PreserveDisplayMode,
        [switch]$UseGuide
    )
    if (!(Test-Path -LiteralPath $ConfigRoot)) { return }
    $root=[IO.Path]::GetFullPath($ConfigRoot).TrimEnd('\')
    $accountPattern='^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}-[a-z0-9_-]{2,12}$'
    # Some client versions expose the next account's complete folder name here.
    foreach ($platform in @('WindowsClient','Windows')) {
        $metadata=Join-Path $root ($platform+'\RiotLocalMachine.ini')
        if (Test-Path -LiteralPath $metadata) {
            foreach ($line in [IO.File]::ReadAllLines($metadata)) {
                if ($line -match '^\s*LastKnownUser\s*=\s*"?([^"\r\n]+?)"?\s*$') {
                    $account=$Matches[1].Trim()
                    if ($account -match $accountPattern) {
                        New-Item -ItemType Directory -Path (Join-Path $root $account) -Force | Out-Null
                    }
                }
            }
        }
    }
    $targets=[Collections.Generic.List[string]]::new()
    $targets.Add((Join-Path $root 'WindowsClient\GameUserSettings.ini'))
    $oldGlobalDirectory=Join-Path $root 'Windows'
    if (Test-Path -LiteralPath $oldGlobalDirectory) { $targets.Add((Join-Path $oldGlobalDirectory 'GameUserSettings.ini')) }
    foreach ($accountFolder in (Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue)) {
        if ($accountFolder.Name -in @('WindowsClient','Windows','CrashReportClient')) { continue }
        if ($accountFolder.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
        $clientDirectory=Join-Path $accountFolder.FullName 'WindowsClient'
        $legacyDirectory=Join-Path $accountFolder.FullName 'Windows'
        $hasClient=Test-Path -LiteralPath $clientDirectory -PathType Container
        $hasLegacy=Test-Path -LiteralPath $legacyDirectory -PathType Container
        # Existing platform folders are valid even when an account's folder
        # name uses a machine-based or older format rather than UUID-region.
        if ($accountFolder.Name -notmatch $accountPattern -and !$hasClient -and !$hasLegacy) { continue }
        if ($hasClient -or $accountFolder.Name -match $accountPattern) {
            if (!$hasClient -or !((Get-Item -LiteralPath $clientDirectory).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                $targets.Add((Join-Path $clientDirectory 'GameUserSettings.ini'))
            }
        }
        if ($hasLegacy -and !((Get-Item -LiteralPath $legacyDirectory).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            $targets.Add((Join-Path $legacyDirectory 'GameUserSettings.ini'))
        }
    }
    foreach ($path in $targets) {
        $temporary=$null
        $clearedReadOnly=$false
        try {
            $exists=Test-Path -LiteralPath $path
            $before=''; $beforeStamp=$null; $beforeLength=0
            if ($exists) {
                $beforeFile=Get-Item -LiteralPath $path
                $beforeStamp=$beforeFile.LastWriteTimeUtc.Ticks; $beforeLength=$beforeFile.Length
                $before=[IO.File]::ReadAllText($path)
            }
            $after=ConvertTo-ValorantDisplaySettings -Text $before -PreserveDisplayMode:$PreserveDisplayMode -UseGuide:$UseGuide
            if ($after -ceq $before) { continue }
            $relative=$path.Substring($root.Length).TrimStart('\')
            $backup=Join-Path $BackupDirectory $relative
            New-Item -ItemType Directory -Path (Split-Path $backup -Parent) -Force | Out-Null
            if (!(Test-Path -LiteralPath $backup) -and !(Test-Path -LiteralPath ($backup+'.was-missing'))) {
                if ($exists) {
                    Copy-Item -LiteralPath $path -Destination $backup
                    [IO.File]::WriteAllText($backup+'.attributes', [string][int]$beforeFile.Attributes)
                } else { [IO.File]::WriteAllText($backup+'.was-missing','Created by VALORANT display-profile watcher.') }
            }
            New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force | Out-Null
            $temporary=Join-Path (Split-Path $path -Parent) ('.codex-display-'+[Guid]::NewGuid().ToString('N')+'.tmp')
            [IO.File]::WriteAllText($temporary,$after,[Text.UTF8Encoding]::new($false))
            # Do not replace a config that changed while it was being read.
            if ($exists) {
                $now=Get-Item -LiteralPath $path
                if ($now.LastWriteTimeUtc.Ticks -ne $beforeStamp -or $now.Length -ne $beforeLength) { continue }
                if ($now.IsReadOnly) { $now.IsReadOnly=$false; $clearedReadOnly=$true }
                [IO.File]::Replace($temporary,$path,[NullString]::Value)
            } else { [IO.File]::Move($temporary,$path) }
            $temporary=$null
            [pscustomobject]@{Path=$path;Status='Applied'}
        } catch {
            if ($clearedReadOnly -and (Test-Path -LiteralPath $path)) {
                try { (Get-Item -LiteralPath $path).IsReadOnly=$true } catch {}
            }
            [pscustomobject]@{Path=$path;Status='Deferred';Reason=$_.Exception.Message}
        } finally {
            if ($temporary -and (Test-Path -LiteralPath $temporary)) { Remove-Item -LiteralPath $temporary -ErrorAction SilentlyContinue }
        }
    }
}

