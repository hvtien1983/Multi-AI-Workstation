#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
Add-Type -Path (Join-Path $PSScriptRoot '../Dashboard/Services/TaskJournalReader.cs')

function Assert-Equal($Expected, $Actual, [string] $Name) {
    if ("$Expected" -cne "$Actual") { throw "$($Name): expected '$Expected', got '$Actual'." }
}

$root = Join-Path ([IO.Path]::GetTempPath()) "maiw-dashboard-$([guid]::NewGuid())"
$tasks = Join-Path $root '.workstation/tasks'
$reader = [Workstation.Dashboard.Services.TaskJournalReader]::new($root)
$lease = $null
$writer = $null

function New-Event([string] $Id, [string] $Type, [hashtable] $Data) {
    @{ SchemaVersion = 1; TaskId = $Id; Timestamp = [DateTimeOffset]::UtcNow.ToString('o'); Type = $Type; Data = $Data } |
        ConvertTo-Json -Depth 5 -Compress
}
function Add-Journal([string[]] $Lines, [string] $Id = [guid]::NewGuid(), [string] $Tail = "`n") {
    [IO.File]::WriteAllText((Join-Path $tasks "$Id.jsonl"), ($Lines -join "`n") + $Tail)
    $Id
}
function Get-Task([string] $Id) { $reader.Read().Tasks | Where-Object TaskId -EQ $Id }

try {
    Assert-Equal $false $reader.Read().JournalFound 'Missing folder'
    $null = [IO.Directory]::CreateDirectory($tasks)
    Assert-Equal 0 $reader.Read().Total 'Empty folder'

    $executor = @{ Channel = 'INTERNAL_EXECUTOR'; Executor = 'Codex' }
    foreach ($state in 'PASS', 'FAIL', 'TIMEOUT', 'CANCELLED', 'BLOCKED') {
        $id = [string][guid]::NewGuid()
        $null = Add-Journal -Id $id @((New-Event $id 'task_started' $executor),
            (New-Event $id 'task_completed' ($executor + @{ ExecutionStatus = $state; Reason = 'SOME_REASON' })))
        $task = Get-Task $id
        Assert-Equal $state $task.State "State $state"
        Assert-Equal 'Executor/Codex/SOME_REASON' "$($task.Kind)/$($task.Agents)/$($task.Reason)" "Fields $state"
    }

    # Council, plus private content in fields that old or damaged journals can carry.
    $id = [string][guid]::NewGuid()
    $null = Add-Journal -Id $id @(
        (New-Event $id 'task_started' @{ Providers = @('Antigravity', 'Kilo', 'PRIVATE: a/b'); Task = 'PRIVATE' }),
        (New-Event $id 'provider_completed' @{ Provider = 'Kilo'; Status = 'PASS'; Reply = 'PRIVATE' }),
        (New-Event $id 'task_completed' @{ ExecutionStatus = 'PASS'; AcceptanceStatus = 'NOT TESTED'; Reason = 'PRIVATE: D:\x'; Error = 'PRIVATE' }))
    $task = Get-Task $id
    Assert-Equal 'Council/Antigravity, Kilo/PASS/NOT TESTED' "$($task.Kind)/$($task.Agents)/$($task.State)/$($task.Acceptance)" 'Council'
    if (($reader.Read() | ConvertTo-Json -Depth 5) -match 'PRIVATE') { throw 'Journal content reached the snapshot.' }

    # Incomplete tasks: only an open lease means running, and a journal alone never means success.
    $id = [string][guid]::NewGuid()
    $null = Add-Journal -Id $id @(New-Event $id 'task_started' $executor)
    Assert-Equal 'UNKNOWN' (Get-Task $id).State 'No lease'
    $control = Join-Path $root ".workstation/control/$id"
    $null = [IO.Directory]::CreateDirectory($control)
    $lease = [IO.File]::Open((Join-Path $control 'active.json'), 'CreateNew', 'Write', 'Read')
    Assert-Equal 'RUNNING' (Get-Task $id).State 'Open lease'
    $lease.Dispose()
    Assert-Equal 'UNKNOWN' (Get-Task $id).State 'Leftover lease'

    # Reading works while the journal is open for writing.
    $writer = [IO.File]::Open((Join-Path $tasks "$id.jsonl"), 'Append', 'Write', 'Read')
    Assert-Equal 'UNKNOWN' (Get-Task $id).State 'Journal open for writing'
    $writer.Dispose()

    $id = [string][guid]::NewGuid()
    $null = Add-Journal -Id $id -Tail '' @((New-Event $id 'task_started' $executor), '{"Type":"task_comp')
    Assert-Equal 'UNKNOWN' (Get-Task $id).State 'Cut-off tail'
    $id = [string][guid]::NewGuid()
    $null = Add-Journal -Id $id @('not json', (New-Event $id 'task_completed' @{ ExecutionStatus = 'PASS' }))
    Assert-Equal 'UNREADABLE' (Get-Task $id).State 'Damaged line'
    $id = [string][guid]::NewGuid()
    $null = Add-Journal -Id $id @(New-Event ([guid]::NewGuid()) 'task_completed' @{ ExecutionStatus = 'PASS' })
    Assert-Equal 'UNREADABLE' (Get-Task $id).State 'Foreign TaskId'
    $id = [string][guid]::NewGuid()
    $null = Add-Journal -Id $id @(New-Event $id 'task_completed' @{ ExecutionStatus = 'SOMETHING' })
    Assert-Equal 'UNKNOWN' (Get-Task $id).State 'Unrecognized status'

    [IO.File]::WriteAllText((Join-Path $tasks 'notes.jsonl'), 'x')
    Assert-Equal 11 $reader.Read().Total 'Only TaskId journals are counted'
    'Dashboard journal tests passed.'
} finally {
    if ($lease) { $lease.Dispose() }
    if ($writer) { $writer.Dispose() }
    if ([IO.Directory]::Exists($root)) { [IO.Directory]::Delete($root, $true) }
}
