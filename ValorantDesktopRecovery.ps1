function Get-ValorantDesktopRecordPath([string]$directory, [string]$identity) {
    $sha=[Security.Cryptography.SHA256]::Create()
    try {
        $bytes=[Text.Encoding]::UTF8.GetBytes($identity.ToUpperInvariant())
        $key=[BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','')
        Join-Path $directory "pending-desktop-$key.json"
    } finally { $sha.Dispose() }
}

function Save-ValorantDesktopRecord([string]$directory, $plan, $desktop) {
    $path=Get-ValorantDesktopRecordPath $directory $plan.Identity
    if (Test-Path -LiteralPath $path) { return }
    $legacyPath=Join-Path $directory 'pending-desktop.json'
    if (Test-Path -LiteralPath $legacyPath) {
        # Leave older records in place if the display has moved or the record cannot be read.
        $legacy=$null
        try { $legacy=Get-Content -LiteralPath $legacyPath -Raw | ConvertFrom-Json -ErrorAction Stop } catch {}
        if ($legacy -and $legacy.Identity -eq $plan.Identity -and $legacy.Device -eq $plan.Device) {
            [IO.File]::Move($legacyPath, $path)
            return
        }
    }
    $snapshot=@{ Device=$plan.Device; Identity=$plan.Identity; Mode=$desktop.Encode() }
    $temporaryPath=$path+'.tmp'
    [IO.File]::WriteAllText($temporaryPath, ($snapshot | ConvertTo-Json -Compress))
    [IO.File]::Move($temporaryPath, $path)
}

function Restore-ValorantDesktopRecords([string]$directory) {
    if (!(Test-Path -LiteralPath $directory -PathType Container)) { return }
    $records=Get-ChildItem -LiteralPath $directory -Filter 'pending-desktop*.json' -File -ErrorAction SilentlyContinue
    foreach ($record in $records) {
        $device='unknown display'
        try {
            $pending=Get-Content -LiteralPath $record.FullName -Raw | ConvertFrom-Json
            $device=$pending.Device
            $desktop=[ValorantResolutionMode]::Decode($pending.Mode)
            [ValorantResolutionMode]::Apply($device, $pending.Identity, $desktop, $true) | Out-Null
            Remove-Item -LiteralPath $record.FullName
            [pscustomobject]@{ Path=$record.FullName; Device=$device; Desktop=$desktop; Error=$null }
        } catch {
            [pscustomobject]@{ Path=$record.FullName; Device=$device; Desktop=$null; Error=$_.Exception.Message }
        }
    }
}
