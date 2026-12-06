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

    [string] $CancellationFile,

    [Parameter(DontShow)]
    [long] $CouncilDeadlineTimestamp,

    [Parameter(ParameterSetName = 'Task')]
    [string] $DataClassification = 'UNKNOWN'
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
    throw $failure
}
. (Join-Path $PSScriptRoot 'WorkstationProcess.ps1')
if (-not $PSBoundParameters.ContainsKey('TimeoutSeconds')) {
    $TimeoutSeconds = Get-WorkstationProviderTimeout -Provider $Provider
}
if ($CancellationFile) {
    $CancellationFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($CancellationFile)
}

if ($Provider -eq 'Copilot') {
    if (-not (Test-Path -LiteralPath $CopilotPath -PathType Leaf)) {
        throw 'Copilot CLI executable not found. Pass its full path with -CopilotPath.'
    }
    $CopilotPath = (Resolve-Path -LiteralPath $CopilotPath).ProviderPath
} elseif ($Provider -eq 'Kilo') {
    $kiloShim = Get-Command kilo.cmd -CommandType Application | Select-Object -First 1
    $kiloEntry = Join-Path (Split-Path $kiloShim.Source) 'node_modules/@kilocode/cli/bin/kilo'
    $node = Get-Command node.exe -CommandType Application | Select-Object -First 1
} else {
    if (-not (Test-Path -LiteralPath $AntigravityPath -PathType Leaf)) {
        throw 'Antigravity CLI executable not found. Pass its full path with -AntigravityPath.'
    }
    $AntigravityPath = (Resolve-Path -LiteralPath $AntigravityPath).ProviderPath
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
    "You are an advisory agent. $($roles[$Mode]) Work only with the material supplied below.`n`nTask:`n$Task"
}

$scratch = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid()))
$kiloConfig = Join-Path $scratch.FullName 'kilo.json'
try {
    if ($Provider -eq 'Kilo') {
        '{"permission":"deny","model":"kilo/kilo-auto/free","small_model":"kilo/kilo-auto/free","share":"disabled"}' |
            Set-Content -LiteralPath $kiloConfig -Encoding utf8
        $executable = $node.Source
        $nativeArguments = @($kiloEntry, 'run', '--dir', $scratch.FullName, '--pure', '--agent', 'plan', '--model', 'kilo/kilo-auto/free', '--format', 'json', '--', $prompt)
    } elseif ($Provider -eq 'Antigravity') {
        $executable = $AntigravityPath
        $nativeArguments = @('--sandbox', '--mode', 'plan', '--model', 'gemini-4-hydrogen-low', '--output-format', 'json', '-p', $prompt)
    } else {
        $executable = $CopilotPath
        $nativeArguments = @('--no-auto-update', '--no-ask-user', '--no-custom-instructions', '--disable-builtin-mcps', '--available-tools=none', '--output-format', 'json', '-p', $prompt)
    }
    try {
        $run = Invoke-WorkstationProcess -FilePath $executable -Arguments $nativeArguments -WorkingDirectory $scratch.FullName -TimeoutSeconds $TimeoutSeconds -CancellationFile $CancellationFile -CouncilDeadlineTimestamp $CouncilDeadlineTimestamp
    } catch {
        throw "$Provider could not start or complete its isolated worker."
    }
} finally {
    if (Test-Path -LiteralPath $kiloConfig) {
        Remove-Item -LiteralPath $kiloConfig -ErrorAction SilentlyContinue
    }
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
    throw "$Provider CLI exited with code $($run.ExitCode). Check CLI authentication and usage limits."
}

if ($Provider -eq 'Antigravity') {
    try { $result = $run.Stdout | ConvertFrom-Json } catch { throw "$Provider returned invalid JSON." }
    if ($result.status -ne 'SUCCESS') {
        throw 'Antigravity CLI did not complete the request successfully.'
    }
    $reply = [string] $result.response
} else {
    $messages = foreach ($line in ($run.Stdout -split '\r?\n')) {
        try { $event = $line | ConvertFrom-Json } catch { throw "$Provider returned invalid JSON." }
        if ($event.type -eq 'assistant.message' -and $event.data.content) {
            $event.data.content
        } elseif ($event.type -eq 'text' -and $event.part.text) {
            $event.part.text
        }
    }
    $reply = $messages -join "`n"
}
if (-not $PreserveReplyWhitespace) {
    $reply = $reply.Trim()
}
if ([string]::IsNullOrWhiteSpace($reply)) {
    throw "$Provider CLI returned no assistant message."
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
$reply
