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

    [ValidatePattern('^[0-9]+$')]
    [string] $MaxResponseWords,

    [ValidateRange(1, 86400)]
    [int] $TimeoutSeconds = 150,

    [hashtable] $ProviderTimeoutSeconds = @{},

    [string] $CancellationFile,

    [string] $DataClassification = 'UNKNOWN',

    [string] $PreflightPath,

    [System.Collections.IDictionary] $OutputConstraints,

    [string] $CopilotPath,

    [string] $AntigravityPath
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'WorkstationProcess.ps1')
. (Join-Path $PSScriptRoot 'WorkstationTaskControl.ps1')
. (Join-Path $PSScriptRoot 'WorkstationDataPolicy.ps1')
. (Join-Path $PSScriptRoot 'WorkstationOutputConstraints.ps1')
$constraints = Resolve-WorkstationOutputConstraints -Task $Task -Constraints $OutputConstraints -HasConstraints:($PSBoundParameters.ContainsKey('OutputConstraints')) -LegacyMaxWords $MaxResponseWords -HasLegacyMax:($PSBoundParameters.ContainsKey('MaxResponseWords'))
$constraintParameters = @{}
$launcherParameters = @{}
if ($PSBoundParameters.ContainsKey('CopilotPath')) { $launcherParameters.CopilotPath = $CopilotPath }
if ($PSBoundParameters.ContainsKey('AntigravityPath')) { $launcherParameters.AntigravityPath = $AntigravityPath }
if ($constraints) { $constraintParameters.OutputConstraints = $constraints }
$policy = Get-WorkstationDataDecision -Classification $DataClassification -Text $Task
$Providers = @($Providers | Sort-Object -Unique)
if ($Providers.Count -lt 2) {
    throw 'Select at least two distinct providers.'
}

$timeouts = @{}
foreach ($name in $Providers) {
    $timeouts[$name] = Get-WorkstationProviderTimeout -Provider $name
}
foreach ($name in $ProviderTimeoutSeconds.Keys) {
    $seconds = 0
    if (-not $timeouts.ContainsKey($name) -or -not [int]::TryParse([string]$ProviderTimeoutSeconds[$name], [ref]$seconds) -or $seconds -lt 1 -or $seconds -gt 86400) {
        throw 'ProviderTimeoutSeconds must map selected providers to whole seconds between 1 and 86400.'
    }
    $timeouts[$name] = $seconds
}
if ($CancellationFile) {
    $CancellationFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($CancellationFile)
}
$deadline = [Diagnostics.Stopwatch]::GetTimestamp() + ([long]$TimeoutSeconds * [Diagnostics.Stopwatch]::Frequency)
$bridge = Join-Path $PSScriptRoot 'Invoke-WorkstationAgent.ps1'
$logDirectory = Join-Path $PSScriptRoot '.workstation/tasks'
$null = [IO.Directory]::CreateDirectory($logDirectory)
$taskId = [guid]::NewGuid().ToString()
$taskData = @{ Mode = $Mode; Providers = $Providers; TimeoutSeconds = $TimeoutSeconds; ProviderTimeoutSeconds = $timeouts; Policy = $policy; ContentStored = $false }
if ($constraints) {
    $taskData.OutputConstraints = $constraints
    $taskData.MaxResponseWords = $constraints.MaxWords
}
$logPath = Join-Path $logDirectory "$taskId.jsonl"

function Add-TaskEvent {
    param([string] $Type, [hashtable] $Data)

    $metadata = $Data.Clone()
    $metadata.Remove('Reply')
    $metadata.Remove('Error')
    $metadata.Remove('Recovery')
    Write-WorkstationTaskEvent -LogPath $logPath -TaskId $taskId -Type $Type -Data $metadata
}

$gate = Enter-WorkstationTaskGate $taskId
$lease = $null
try {
    $paths = Get-WorkstationControlPaths -TaskId $taskId -Create
    $lease = [IO.File]::Open($paths.Lease, [IO.FileMode]::CreateNew,
        [IO.FileAccess]::Write, [IO.FileShare]::Read)
    $metadata = @{ TaskId = $taskId; StartedAtUtc = [datetimeoffset]::UtcNow } | ConvertTo-Json -Compress
    $lease.Write([Text.Encoding]::UTF8.GetBytes($metadata))
    $lease.Flush()
    Add-TaskEvent 'task_started' $taskData
} catch {
    if ($lease) { $lease.Dispose() }
    throw
} finally {
    $gate.ReleaseMutex()
    $gate.Dispose()
}

$signals = @($paths.Signal)
if ($CancellationFile) { $signals += $CancellationFile }
$stopParameters = @{ CancellationFile = $signals; CouncilDeadlineTimestamp = $deadline }
try {
    [Console]::Error.WriteLine("Workstation Council TaskId: $taskId")
    $results = foreach ($providerName in $Providers) {
        $stop = Get-WorkstationStopReason @stopParameters
        $result = @{ Provider = $providerName; Status = 'FAIL'; ValidationStatus = 'NOT TESTED'; Started = $false }
        if ($constraints) { $result.OutputConstraints = $constraints }
        if ($policy.Decision -ne 'ALLOW') {
            $result.ExecutionStatus = 'BLOCKED'
            $result.PolicyReason = $policy.Reason
            $result.Error = "Data policy denied the request ($($policy.Reason))."
        } elseif ($stop) {
            $result.ExecutionStatus = $stop.ExecutionStatus
            $result.TimeoutScope = $stop.TimeoutScope
            $result.Error = 'Provider skipped because Council stopped before it could start.'
        } else {
            $preflight = $null
            try {
                $result.Started = $true
                $result = & $bridge -Provider $providerName -Mode $Mode -Task $Task -AsResult -TimeoutSeconds $timeouts[$providerName] -DataClassification $policy.Classification -PreflightPath $PreflightPath -PreflightResult ([ref]$preflight) @stopParameters @constraintParameters @launcherParameters
            } catch {
                $result.Error = 'Provider execution failed. Check the execution status and provider setup.'
                $data = $_.Exception.Data
                if ($data['ErrorCode']) {
                    $result.ErrorCode = $data['ErrorCode']
                    $result.Recovery = $data['Recovery']
                }
                $result.ExecutionStatus = if ($data['ExecutionStatus']) { $data['ExecutionStatus'] } else { 'FAIL' }
                if ($data['PolicyReason']) { $result.PolicyReason = $data['PolicyReason'] }
                if ($data['TimeoutScope']) { $result.TimeoutScope = $data['TimeoutScope'] }
                if ($data.Contains('Started')) { $result.Started = [bool]$data['Started'] }
            }
            if ($preflight) { $result.Preflight = $preflight }
        }
        $result.AcceptanceStatus = if ($result.Status -eq 'FAIL') { 'FAIL' } else { $result.ValidationStatus }
        Add-TaskEvent 'provider_completed' $result
        $result
    }

    # Serialize the final stop check and terminal event with the cancellation controller.
    $gate = Enter-WorkstationTaskGate $taskId
    try {
        $stop = Get-WorkstationStopReason @stopParameters
        $executionStatus = if ($policy.Decision -ne 'ALLOW') {
            'BLOCKED'
        } elseif ($stop.ExecutionStatus -eq 'CANCELLED' -or $results.ExecutionStatus -contains 'CANCELLED') {
            'CANCELLED'
        } elseif ($stop.ExecutionStatus -eq 'TIMEOUT' -or $results.ExecutionStatus -contains 'TIMEOUT') {
            'TIMEOUT'
        } elseif ($results.ExecutionStatus -contains 'BLOCKED') {
            'BLOCKED'
        } elseif ($results.Status -contains 'FAIL') {
            'FAIL'
        } else {
            'PASS'
        }
        $status = if ($executionStatus -eq 'PASS') { 'PASS' } else { 'FAIL' }
        $final = @{ Status = $status; ExecutionStatus = $executionStatus; Policy = $policy; ContentStored = $false }
        if ($executionStatus -eq 'TIMEOUT') {
            $final.TimeoutScope = if ($stop.TimeoutScope -eq 'COUNCIL' -or $results.TimeoutScope -contains 'COUNCIL') { 'COUNCIL' } else { 'PROVIDER' }
        }
        $validationStatus = if ($results.ValidationStatus -contains 'FAIL') {
            'FAIL'
        } elseif ($results.ValidationStatus -contains 'NOT TESTED') {
            'NOT TESTED'
        } else {
            'PASS'
        }
        $acceptanceStatus = if ($status -eq 'FAIL') { 'FAIL' } else { $validationStatus }
        if ($constraints) { $final.OutputConstraints = $constraints }
        $final.ValidationStatus = $validationStatus
        $final.AcceptanceStatus = $acceptanceStatus
        Add-TaskEvent 'task_completed' $final
    } finally {
        $lease.Dispose()
        $gate.ReleaseMutex()
        $gate.Dispose()
    }
} finally {
    $lease.Dispose()
}

[ordered]@{
    TaskId = $taskId
    Status = $status
    ExecutionStatus = $executionStatus
    TimeoutScope = $final.TimeoutScope
    ValidationStatus = $validationStatus
    OutputConstraints = $constraints
    AcceptanceStatus = $acceptanceStatus
    Policy = $policy
    LogPath = $logPath
    Results = $results
} | ConvertTo-Json -Depth 5

if ($status -eq 'FAIL') {
    exit 1
}
exit 0
