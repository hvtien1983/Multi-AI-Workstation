#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $Path
)

$ErrorActionPreference = 'Stop'
$file = (Resolve-Path -LiteralPath $Path).ProviderPath
$bytes = [IO.File]::ReadAllBytes($file)
$utf8 = [Text.UTF8Encoding]::new($false, $true)
$events = [Collections.Generic.List[object]]::new()
$hasTruncatedTail = $false
$start = 0
$line = 0

if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
    $start = 3
}

while ($start -lt $bytes.Length) {
    $line++
    $newline = [Array]::IndexOf($bytes, [byte] 10, $start)
    $end = if ($newline -ge 0) { $newline } else { $bytes.Length }
    try {
        $text = $utf8.GetString($bytes, $start, $end - $start)
        $event = ConvertFrom-Json -InputObject $text -AsHashtable -NoEnumerate
        if ($event -isnot [Collections.IDictionary] -or -not $event.Type) {
            throw [FormatException]::new('Expected a JSON object with an event type.')
        }
        $events.Add($event)
    } catch {
        if ($newline -ge 0) {
            throw "Invalid JSONL record at line $($line): $($_.Exception.Message)"
        }
        $hasTruncatedTail = $true
    }
    $start = $end + 1
}

[pscustomobject] @{
    Path = $file
    Events = $events.ToArray()
    HasTruncatedTail = $hasTruncatedTail
    IsComplete = -not $hasTruncatedTail -and $events.Count -gt 0 -and $events[$events.Count - 1].Type -eq 'task_completed'
}