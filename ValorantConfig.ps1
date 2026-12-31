function Get-ValorantInstallDirectory {
    return (Join-Path $env:LOCALAPPDATA 'ValorantTrueStretched')
}

function Get-ValorantDefaultConfig {
    return [ordered]@{
        TargetWidth         = 1280
        TargetHeight        = 960
        GuideWidth          = 1280
        GuideHeight         = 882
        UseStartupGuide     = $true
        MaxRefreshHz        = 0
        SyncAccountSettings = $true
        RunAtStartup        = $true
    }
}

function Get-ValorantConfig {
    param([string]$ConfigPath)
    $defaults = Get-ValorantDefaultConfig
    $candidates = [Collections.Generic.List[string]]::new()
    if ($ConfigPath) { $candidates.Add($ConfigPath) }
    $installConfig = Join-Path (Get-ValorantInstallDirectory) 'config.json'
    $localConfig = Join-Path $PSScriptRoot 'config.json'
    if ($candidates -notcontains $localConfig) { $candidates.Add($localConfig) }
    if ($candidates -notcontains $installConfig) { $candidates.Add($installConfig) }

    $loaded = $null
    foreach ($path in $candidates) {
        if ($path -and (Test-Path -LiteralPath $path -PathType Leaf)) {
            try {
                $raw = Get-Content -LiteralPath $path -Raw -ErrorAction Stop
                if ($raw -and $raw.Trim().Length -gt 0) {
                    $loaded = $raw | ConvertFrom-Json -ErrorAction Stop
                    break
                }
            } catch {
                # Fall back to next candidate or defaults if config JSON is malformed.
            }
        }
    }

    if ($loaded) {
        foreach ($intKey in @('TargetWidth', 'TargetHeight', 'GuideWidth', 'GuideHeight', 'MaxRefreshHz')) {
            $prop = $loaded.PSObject.Properties[$intKey]
            if ($prop -and $null -ne $prop.Value) {
                $parsed = 0
                if ([int]::TryParse([string]$prop.Value, [ref]$parsed)) {
                    if ($intKey -eq 'MaxRefreshHz') {
                        if ($parsed -ge 0 -and $parsed -le 1000) { $defaults[$intKey] = $parsed }
                    } elseif ($parsed -ge 320 -and $parsed -le 7680) {
                        $defaults[$intKey] = $parsed
                    }
                }
            }
        }
        foreach ($boolKey in @('UseStartupGuide', 'SyncAccountSettings', 'RunAtStartup')) {
            $prop = $loaded.PSObject.Properties[$boolKey]
            if ($prop -and $null -ne $prop.Value) {
                $defaults[$boolKey] = [bool]$prop.Value
            }
        }
    }

    return [pscustomobject]$defaults
}

function Save-ValorantConfig {
    param(
        [Parameter(Mandatory)][psobject]$Config,
        [Parameter(Mandatory)][string]$Path
    )
    $parent = Split-Path -Path $Path -Parent
    if ($parent) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $clean = [ordered]@{
        TargetWidth         = [int]$Config.TargetWidth
        TargetHeight        = [int]$Config.TargetHeight
        GuideWidth          = [int]$Config.GuideWidth
        GuideHeight         = [int]$Config.GuideHeight
        UseStartupGuide     = [bool]$Config.UseStartupGuide
        MaxRefreshHz        = [int]$Config.MaxRefreshHz
        SyncAccountSettings = [bool]$Config.SyncAccountSettings
        RunAtStartup        = [bool]$Config.RunAtStartup
    }
    $json = $clean | ConvertTo-Json -Depth 3
    $tmp = $Path + '.' + [Guid]::NewGuid().ToString('N') + '.tmp'
    try {
        [IO.File]::WriteAllText($tmp, $json, [Text.UTF8Encoding]::new($false))
        if (Test-Path -LiteralPath $Path) {
            [IO.File]::Replace($tmp, $Path, [NullString]::Value)
        } else {
            [IO.File]::Move($tmp, $Path)
        }
        $tmp = $null
    } finally {
        if ($tmp -and (Test-Path -LiteralPath $tmp)) {
            Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue
        }
    }
}
