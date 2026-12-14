#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory, ParameterSetName = 'Task')]
    [ValidateNotNullOrEmpty()]
    [string] $Task,

    [Parameter(ParameterSetName = 'Task')]
    [ValidateSet('CONSULT', 'RESEARCH', 'AUDIT')]
    [string] $Mode = 'CONSULT',

    [Parameter(Mandatory, ParameterSetName = 'SmokeTest')]
    [switch] $SmokeTest,

    [ValidateSet('Copilot', 'Kilo', 'Antigravity')]
    [string] $Provider = 'Copilot',

    [string] $CopilotPath = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'GitHubCopilotCLI/copilot.exe'),

    [string] $AntigravityPath = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'agy/bin/agy.exe'),

    [Parameter(ParameterSetName = 'Task')]
    [switch] $PreserveReplyWhitespace,

    [ValidateRange(1, 86400)]
    [int] $TimeoutSeconds,

    [string[]] $CancellationFile,

    [Parameter(DontShow)]
    [long] $CouncilDeadlineTimestamp,

    [Parameter(ParameterSetName = 'Task')]
    [string] $DataClassification = 'UNKNOWN',

    [string] $PreflightPath,

    [Parameter(DontShow)]
    [ref] $PreflightResult,

    [Parameter(ParameterSetName = 'Task')]
    [System.Collections.IDictionary] $OutputConstraints,

    [Parameter(ParameterSetName = 'Task')]
    [switch] $AsResult
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'WorkstationDataPolicy.ps1')
$classification = if ($SmokeTest) { 'SYNTHETIC' } else { $DataClassification }
$policy = Get-WorkstationDataDecision -Classification $classification -Text $Task
if ($policy.Decision -ne 'ALLOW') {
    $id = [guid]::NewGuid().ToString()
    $directory = Join-Path $PSScriptRoot '.workstation/tasks'
    $null = [IO.Directory]::CreateDirectory($directory)
    Write-WorkstationTaskEvent -LogPath (Join-Path $directory "$id.jsonl") -TaskId $id -Type 'task_completed' -Data @{
        Provider = $Provider; Started = $false; Status = 'FAIL'; ExecutionStatus = 'BLOCKED'; Policy = $policy; ContentStored = $false
    }
    $failure = [InvalidOperationException]::new("Data policy denied the request ($($policy.Reason)). TaskId: $id.")
    $failure.Data['ExecutionStatus'] = 'BLOCKED'
    $failure.Data['Started'] = $false
    $failure.Data['PolicyReason'] = $policy.Reason
    throw $failure
}
. (Join-Path $PSScriptRoot 'WorkstationOutputConstraints.ps1')
$constraints = Resolve-WorkstationOutputConstraints -Task $Task -Constraints $OutputConstraints -HasConstraints:($PSBoundParameters.ContainsKey('OutputConstraints'))
. (Join-Path $PSScriptRoot 'WorkstationProcess.ps1')
. (Join-Path $PSScriptRoot 'WorkstationProviderPreflight.ps1')
$route = Get-WorkstationProviderRoute -Provider $Provider
if (-not $PSBoundParameters.ContainsKey('TimeoutSeconds')) {
    $TimeoutSeconds = Get-WorkstationProviderTimeout -Provider $Provider
}
if ($CancellationFile) {
    $CancellationFile = foreach ($signal in $CancellationFile) {
        $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($signal)
    }
}

$launcher = switch ($Provider) {
    Copilot { (Resolve-Path -LiteralPath $CopilotPath -ErrorAction SilentlyContinue).ProviderPath }
    Antigravity { (Resolve-Path -LiteralPath $AntigravityPath -ErrorAction SilentlyContinue).ProviderPath }
    Kilo {
        $kiloShim = Get-Command kilo.cmd -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        $node = Get-Command node.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($kiloShim -and $node) {
            Join-Path (Split-Path $kiloShim.Source) 'node_modules/@kilocode/cli/bin/kilo'
        }
    }
}

$roles = @{
    CONSULT = 'Compare options and explain trade-offs. Recommend a next step.'
    RESEARCH = 'Summarize what you know and identify claims that need independent verification. Cite only sources supplied in the task.'
    AUDIT = 'Review the supplied material for concrete problems. Prioritize findings and explain how to verify them.'
}

$expected = @{
    Copilot = 'WORKSTATION_BRIDGE_OK'
    Kilo = 'KILO_BRIDGE_OK'
    Antigravity = 'ANTIGRAVITY_BRIDGE_OK'
}[$Provider]
$prompt = if ($SmokeTest) {
    "Reply with exactly this text: $expected"
} else {
    $outputInstruction = Get-WorkstationOutputInstruction -Constraints $constraints
    "You are an advisory agent. $($roles[$Mode]) Work only with the material supplied below.`n`n${outputInstruction}Task:`n$Task"
}

function Stop-ProviderExecution {
    param([string] $Code, [string] $Message, [string] $Recovery, $Started)

    $failure = [InvalidOperationException]::new("$Message $Recovery")
    $failure.Data['ErrorCode'] = $Code
    $failure.Data['Recovery'] = $Recovery
    if ($null -ne $Started) { $failure.Data['Started'] = [bool]$Started }
    throw $failure
}

$scratch = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid()))
$childEnvironment = @{}
try {
    if ($Provider -eq 'Kilo') {
        $childEnvironment.KILO_CONFIG_CONTENT = @{
            permission = 'deny'; model = $route.Model; small_model = $route.BackgroundModel; share = 'disabled'
        } | ConvertTo-Json -Compress
        $executable = $node.Source
        $nativeArguments = @($launcher, 'run', '--dir', $scratch.FullName, '--pure', '--agent', 'plan', '--model', $route.Model, '--format', 'json', '--', $prompt)
    } elseif ($Provider -eq 'Antigravity') {
        $executable = $launcher
        $nativeArguments = @('--sandbox', '--mode', 'plan', '--model', $route.Model, '--output-format', 'json', '-p', $prompt)
    } else {
        $executable = $launcher
        $nativeArguments = @('--no-auto-update', '--no-ask-user', '--no-custom-instructions', '--disable-builtin-mcps', '--available-tools=none', '--model', $route.Model, '--output-format', 'json', '-p', $prompt)
    }
    $preflight = Get-WorkstationProviderPreflight -Provider $Provider -EvidencePath $PreflightPath -LauncherPath $launcher
    if ($PreflightResult) { $PreflightResult.Value = $preflight }
    Write-Information -MessageData $preflight -Tags 'WorkstationProviderPreflight'
    if ($preflight.Decision -ne 'ALLOW') {
        $failure = [InvalidOperationException]::new("Provider preflight $($preflight.Decision) ($($preflight.Reason)).")
        $failure.Data['ExecutionStatus'] = 'BLOCKED'
        $failure.Data['Started'] = $false
        throw $failure
    }

    try {
        $run = Invoke-WorkstationProcess -Environment $childEnvironment -FilePath $executable -Arguments $nativeArguments -WorkingDirectory $scratch.FullName -TimeoutSeconds $TimeoutSeconds -CancellationFile $CancellationFile -CouncilDeadlineTimestamp $CouncilDeadlineTimestamp
    } catch {
        Stop-ProviderExecution WORKER_FAILED "$Provider could not start or complete its isolated worker." 'Check the local CLI path and worker setup.' $null
    }
} finally {
    Remove-Item -LiteralPath $scratch.FullName -ErrorAction SilentlyContinue
}

if ($run.ExecutionStatus -in 'TIMEOUT', 'CANCELLED') {
    $reason = if ($run.TimeoutScope) { "$($run.ExecutionStatus) ($($run.TimeoutScope))" } else { $run.ExecutionStatus }
    $failure = [InvalidOperationException]::new("$Provider execution stopped: $reason.")
    $failure.Data['ExecutionStatus'] = $run.ExecutionStatus
    $failure.Data['TimeoutScope'] = $run.TimeoutScope
    $failure.Data['Started'] = $run.Started
    throw $failure
}
if ($run.ExitCode -ne 0) {
    Stop-ProviderExecution CLI_EXIT_NONZERO "$Provider CLI exited with code $($run.ExitCode)." 'Check CLI sign-in, model access and remaining quota before another call.' $run.Started
}

if ([string]::IsNullOrWhiteSpace($run.Stdout)) {
    Stop-ProviderExecution EMPTY_REPLY "$Provider CLI returned no assistant message." 'Check the selected model and whether the CLI produced an assistant reply.' $run.Started
}

if ($Provider -eq 'Antigravity') {
    try { $result = $run.Stdout | ConvertFrom-Json } catch { Stop-ProviderExecution INVALID_JSON "$Provider returned invalid JSON." 'Check the installed CLI version and machine-readable output mode.' $run.Started }
    if ($result.status -ne 'SUCCESS') {
        Stop-ProviderExecution REQUEST_UNSUCCESSFUL 'Antigravity CLI did not complete the request successfully.' 'Check the selected model and provider request status.' $run.Started
    }
    $reply = [string] $result.response
} else {
    $messages = foreach ($line in ($run.Stdout -split '\r?\n')) {
        try { $event = $line | ConvertFrom-Json } catch { Stop-ProviderExecution INVALID_JSON "$Provider returned invalid JSON." 'Check the installed CLI version and machine-readable output mode.' $run.Started }
        if ($event.type -eq 'assistant.message' -and $event.data.content) {
            $event.data.content
        } elseif ($event.type -eq 'text' -and $event.part.text) {
            $event.part.text
        }
    }
    $reply = $messages -join "`n"
}
if (-not $PreserveReplyWhitespace -and -not $constraints -and -not $AsResult) {
    $reply = $reply.Trim()
}
if ([string]::IsNullOrWhiteSpace($reply)) {
    Stop-ProviderExecution EMPTY_REPLY "$Provider CLI returned no assistant message." 'Check the selected model and whether the CLI produced an assistant reply.' $run.Started
}
if ($SmokeTest -and $reply -cne $expected) {
    throw "$Provider CLI returned an unexpected smoke-test response."
}
$outputPolicy = Get-WorkstationDataDecision -Classification $policy.Classification -Text $reply -Response
if ($outputPolicy.Decision -ne 'ALLOW') {
    $failure = [InvalidOperationException]::new("Provider output was withheld ($($outputPolicy.Reason)).")
    $failure.Data['ExecutionStatus'] = 'BLOCKED'
    $failure.Data['PolicyReason'] = $outputPolicy.Reason
    throw $failure
}
if ($constraints -or $AsResult) {
    $validation = Test-WorkstationOutputLength -Constraints $constraints -Reply $reply
    $outcome = @{
        Provider = $Provider; Status = 'PASS'; ExecutionStatus = 'PASS'; Started = $run.Started
        AcceptanceStatus = $validation.ValidationStatus
    } + $validation
    if ($constraints) { $outcome.OutputConstraints = $constraints }
    Write-Information -MessageData $outcome -Tags 'WorkstationOutputValidation'
    if ($AsResult) {
        return $outcome + @{ Reply = $reply }
    }
}
$reply
