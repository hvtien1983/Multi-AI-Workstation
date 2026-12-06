#Requires -Version 7.0
[CmdletBinding()]
param(
    [string] $Path = (Join-Path $PSScriptRoot '.workstation/tasks'),
    [DateTimeOffset] $AsOf = [DateTimeOffset]::UtcNow
)

$ErrorActionPreference = 'Stop'
$reader = Join-Path $PSScriptRoot 'Read-WorkstationJournal.ps1'
$cutoff = $AsOf.ToUniversalTime().AddDays(-30)
if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return }
foreach ($file in (Get-ChildItem -LiteralPath $Path -File -Filter '*.jsonl' | Sort-Object Name)) {
    if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
    try {
        $journal = & $reader -Path $file.FullName
    } catch {
        continue
    }
    if (-not $journal.IsComplete -or $journal.HasTruncatedTail) { continue }
    $events = @($journal.Events)
    $last = $events[-1]
    $id = [guid]::Empty
    if ($last.Data.ContentStored -isnot [bool] -or $last.Data.ContentStored -or
        -not [guid]::TryParseExact($file.BaseName, 'D', [ref]$id)) { continue }

    $unexpected = $events | Where-Object {
        $_.TaskId -ne $file.BaseName -or $_.SchemaVersion -ne 1 -or
        $_.Type -notin 'task_started','provider_completed','task_completed' -or
        $_.Data -isnot [Collections.IDictionary] -or
        @($_.Data.Keys | Where-Object { $_ -in 'Task','Prompt','Reply','Error','Stdout','Stderr' }).Count
    }
    if ($unexpected -or @($events | Where-Object Type -eq task_completed).Count -ne 1) { continue }
    if ($last.Timestamp -isnot [datetime] -and $last.Timestamp -isnot [DateTimeOffset] -and
        $last.Timestamp -notmatch '^\d{4}-\d{2}-\d{2}T.*(?:Z|[+-]\d{2}:\d{2})$') { continue }
    try { $completed = ([DateTimeOffset] $last.Timestamp).ToUniversalTime() } catch { continue }
    if ($completed -le $cutoff) {
        [pscustomobject]@{ TaskId = $file.BaseName; Path = $file.FullName; CompletedUtc = $completed; RetentionDays = 30 }
    }
}