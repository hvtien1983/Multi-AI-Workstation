#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrWhiteSpace()]
    [string] $Task,

    [ValidateSet('CONSULT', 'RESEARCH', 'AUDIT')]
    [string] $Mode = 'CONSULT',

    [ValidateSet('Copilot', 'Kilo', 'Antigravity')]
    [string[]] $Providers = @('Copilot', 'Kilo'),

    [ValidateRange(1, [int]::MaxValue)]
    [int] $MaxResponseWords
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
$validateLength = $PSBoundParameters.ContainsKey('MaxResponseWords')
$providerTask = $Task
$taskData = @{ Task = $Task; Mode = $Mode; Providers = $Providers }
if ($validateLength) {
    $providerTask += "`n`nKeep the response to at most $MaxResponseWords words."
    $taskData.MaxResponseWords = $MaxResponseWords
}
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
    Add-Content -LiteralPath $logPath -Value $entry -Encoding utf8NoBOM
}

Add-TaskEvent 'task_started' $taskData
$results = foreach ($providerName in $Providers) {
    try {
        $reply = & $bridge -Provider $providerName -Mode $Mode -Task $providerTask -PreserveReplyWhitespace
        $result = @{ Provider = $providerName; Status = 'PASS'; Reply = $reply }
    } catch {
        $result = @{ Provider = $providerName; Status = 'FAIL'; Error = $_.Exception.Message }
    }
    $result.ValidationStatus = 'NOT TESTED'
    if ($validateLength -and $result.Status -eq 'PASS') {
        # Count whitespace-delimited tokens containing a Unicode letter or number.
        $result.WordCount = [regex]::Matches($result.Reply, '\S+').Where({ $_.Value -match '[\p{L}\p{N}]' }).Count
        $result.ValidationStatus = 'PASS'
        if ($result.WordCount -gt $MaxResponseWords) {
            $result.ValidationStatus = 'FAIL'
            $result.ValidationError = "Response has $($result.WordCount) words, exceeding the limit of $MaxResponseWords."
        }
    }
    $result.AcceptanceStatus = if ($result.Status -eq 'FAIL') { 'FAIL' } else { $result.ValidationStatus }
    Add-TaskEvent 'provider_completed' $result
    $result
}

$status = if ($results.Status -contains 'FAIL') { 'FAIL' } else { 'PASS' }
$validationStatus = if ($results.ValidationStatus -contains 'FAIL') {
    'FAIL'
} elseif ($results.ValidationStatus -contains 'NOT TESTED') {
    'NOT TESTED'
} else {
    'PASS'
}
$acceptanceStatus = if ($status -eq 'FAIL') { 'FAIL' } else { $validationStatus }
Add-TaskEvent 'task_completed' @{ Status = $status; ValidationStatus = $validationStatus; AcceptanceStatus = $acceptanceStatus }
[ordered]@{
    TaskId = $taskId
    Status = $status
    ValidationStatus = $validationStatus
    AcceptanceStatus = $acceptanceStatus
    LogPath = $logPath
    Results = $results
} | ConvertTo-Json -Depth 5

if ($status -eq 'FAIL') {
    exit 1
}
