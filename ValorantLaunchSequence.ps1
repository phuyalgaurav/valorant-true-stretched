function New-ValorantLaunchState {
    return @{PreviousRunning=$null; ExitMisses=0; CheckAt=$null; LastReadyFlow=$null; DeferUntilExit=$false; GuideDeadline=$null}
}

function Get-ValorantLaunchAction {
    param([hashtable]$State,[bool]$Running,[bool]$WindowReady,[DateTime]$Now,[string]$GameFlow='Unknown')
    if (!$Running) {
        $State.ExitMisses++
        if ($State.PreviousRunning -eq $true -and $State.ExitMisses -lt 2) { return 'None' }
        if ($null -eq $State.PreviousRunning -or $State.PreviousRunning -eq $true) {
            $State.PreviousRunning=$false; $State.CheckAt=$null
            $State.LastReadyFlow=$null; $State.DeferUntilExit=$false; $State.GuideDeadline=$null
            return 'Desktop'
        }
        return 'None'
    }
    $State.ExitMisses=0
    if ($State.DeferUntilExit) { return 'None' }
    if ($State.PreviousRunning -ne $true) {
        $State.PreviousRunning=$true
        return 'Launch'
    }
    if ($State.GuideDeadline -and $Now -ge $State.GuideDeadline) {
        $State.CheckAt=$null
        return 'TargetCheck'
    }
    if ($GameFlow -notin @('MainMenu','InGame')) {
        $State.LastReadyFlow=$null
        $State.CheckAt=$null
    } elseif ($WindowReady -and $State.LastReadyFlow -ne $GameFlow) {
        $State.LastReadyFlow=$GameFlow
        $delay=if ($State.GuideDeadline) { 5 } else { 2 }
        $State.CheckAt=$Now.AddSeconds($delay)
    } elseif ($WindowReady -and $State.CheckAt -and $Now -ge $State.CheckAt) {
        $State.CheckAt=$null
        return 'TargetCheck'
    }
    return 'None'
}
