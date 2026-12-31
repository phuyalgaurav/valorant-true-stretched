function New-ValorantGameFlowReader {
    param([DateTime]$StartedUtc)
    return @{Position=0L; Creation=0L; Partial=''; Flow='Unknown'; StartedUtc=$StartedUtc}
}

function Read-ValorantGameFlow {
    param([hashtable]$State,[string]$Path)
    $stream=$null
    try {
        $file=Get-Item -LiteralPath $Path -ErrorAction Stop
        # Reject the previous launch's log until this process has written it.
        if ($file.LastWriteTimeUtc -lt $State.StartedUtc) { return $State.Flow }
        if ($State.Creation -ne $file.CreationTimeUtc.Ticks -or $file.Length -lt $State.Position) {
            $State.Position=0L; $State.Partial=''; $State.Flow='Unknown'
            $State.Creation=$file.CreationTimeUtc.Ticks
        }
        if ($file.Length -eq $State.Position) { return $State.Flow }
        $stream=[IO.File]::Open($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
        $stream.Position=$State.Position
        # Incremental and bounded; never scan the entire game log every poll.
        $bytes=[byte[]]::new(262144)
        $count=$stream.Read($bytes,0,$bytes.Length)
        $State.Position=$stream.Position
        $chunk=$State.Partial+[Text.Encoding]::UTF8.GetString($bytes,0,$count)
        $lastNewline=$chunk.LastIndexOf("`n")
        if ($lastNewline -lt 0) { $State.Partial=$chunk; return $State.Flow }
        $complete=$chunk.Substring(0,$lastNewline+1)
        $State.Partial=$chunk.Substring($lastNewline+1)
        foreach ($match in [regex]::Matches($complete,'(?m)^[^\r\n]*LogGameFlowStateManager:[^\r\n]*Current state ([A-Za-z0-9]+) entering from [A-Za-z0-9]+')) {
            $State.Flow=$match.Groups[1].Value
        }
        if ($State.Partial.Length -gt 8192) { $State.Partial=$State.Partial.Substring($State.Partial.Length-8192) }
    } catch {
        # A temporarily locked/rotating log must not interrupt display recovery.
    } finally {
        if ($stream) { $stream.Dispose() }
    }
    return $State.Flow
}
