#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrWhiteSpace()]
    [string] $Task,

    [ValidateSet('CONSULT', 'RESEARCH', 'AUDIT')]
    [string] $Mode = 'CONSULT',

    [ValidateSet('Copilot', 'Kilo', 'Antigravity')]
    [string[]] $Providers = @('Copilot', 'Kilo')
)

$ErrorActionPreference = 'Stop'
$Providers = @($Providers | Sort-Object -Unique)
if ($Providers.Count -lt 2) {
    throw 'Select at least two distinct providers.'
}

$bridge = Join-Path $PSScriptRoot 'Invoke-WorkstationAgent.ps1'
$logDirectory = Join-Path $PSScriptRoot '.workstation/tasks'
$null = [IO.Directory]::CreateDirectory($logDirectory)
$taskId = [guid]::NewGuid().ToString()
$logPath = Join-Path $logDirectory "$taskId.jsonl"

function Add-TaskEvent {
    param([string] $Type, [hashtable] $Data)

    $entry = [ordered]@{
        SchemaVersion = 1
        TaskId = $taskId
        Timestamp = [DateTimeOffset]::UtcNow.ToString('o')
        Type = $Type
        Data = $Data
    } | ConvertTo-Json -Depth 5 -Compress
    Add-Content -LiteralPath $logPath -Value $entry -Encoding utf8
}

Add-TaskEvent 'task_started' @{ Task = $Task; Mode = $Mode; Providers = $Providers }
$results = foreach ($providerName in $Providers) {
    try {
        $reply = & $bridge -Provider $providerName -Mode $Mode -Task $Task
        $result = @{ Provider = $providerName; Status = 'PASS'; Reply = $reply }
    } catch {
        $result = @{ Provider = $providerName; Status = 'FAIL'; Error = $_.Exception.Message }
    }
    Add-TaskEvent 'provider_completed' $result
    $result
}

$status = if ($results.Status -contains 'FAIL') { 'FAIL' } else { 'PASS' }
Add-TaskEvent 'task_completed' @{ Status = $status }
[ordered]@{
    TaskId = $taskId
    Status = $status
    LogPath = $logPath
    Results = $results
} | ConvertTo-Json -Depth 5

if ($status -eq 'FAIL') {
    exit 1
}
