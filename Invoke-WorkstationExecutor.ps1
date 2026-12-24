#Requires -Version 7.0
[CmdletBinding(DefaultParameterSetName = 'InlineTask')]
param(
    [Parameter(Mandatory, ParameterSetName = 'InlineTask')]
    [ValidateNotNullOrEmpty()]
    [string] $Task,

    [Parameter(Mandatory, ParameterSetName = 'BriefFile')]
    [ValidateNotNullOrEmpty()]
    [string] $TaskBriefPath,

    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string] $TargetDirectory,

    [ValidateSet('read-only', 'workspace-write')]
    [string] $Sandbox = 'read-only',

    [switch] $Worktree,

    [string[]] $AddDirectory,

    [switch] $SkipGitRepoCheck,

    [string] $Model,

    [ValidateSet('low', 'medium', 'high')]
    [string] $ReasoningEffort,

    [switch] $Ephemeral,

    [string] $CodexPath,

    [ValidateRange(1, 86400)]
    [int] $TimeoutSeconds = 300,

    [string[]] $CancellationFile,

    [ValidateRange(256, 28000)]
    [int] $MaxBriefChars = 24000,

    [switch] $AllowApiKey
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'WorkstationDataPolicy.ps1')
. (Join-Path $PSScriptRoot 'WorkstationProcess.ps1')
. (Join-Path $PSScriptRoot 'WorkstationTaskControl.ps1')

function Resolve-WorkstationCodexPath {
    param([string] $ExplicitPath)

    if ($ExplicitPath) {
        $resolved = Resolve-Path -LiteralPath $ExplicitPath -ErrorAction Stop
        return $resolved.ProviderPath
    }

    foreach ($name in 'codex.exe', 'codex') {
        $cmd = Get-Command -Name $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) { return $cmd.Source }
    }

    if (Get-Command -Name 'Get-AppxPackage' -ErrorAction SilentlyContinue) {
        $pkg = Get-AppxPackage -Name 'OpenAI.Codex' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($pkg -and $pkg.InstallLocation) {
            $candidate = Join-Path $pkg.InstallLocation 'app\resources\codex.exe'
            if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
        }
    }

    $storeDirs = Get-ChildItem -Path (Join-Path $env:ProgramFiles 'WindowsApps') -Filter 'OpenAI.Codex_*' -Directory -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending
    foreach ($dir in $storeDirs) {
        $candidate = Join-Path $dir.FullName 'app\resources\codex.exe'
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
    }

    $extDirs = Get-ChildItem -Path (Join-Path $env:USERPROFILE '.vscode\extensions') -Filter 'openai.chatgpt-*' -Directory -ErrorAction SilentlyContinue |
        Sort-Object Name -Descending
    foreach ($dir in $extDirs) {
        $candidate = Join-Path $dir.FullName 'bin\windows-x86_64\codex.exe'
        if (Test-Path -LiteralPath $candidate -PathType Leaf) { return $candidate }
    }

    $sandboxCandidate = Join-Path $env:USERPROFILE '.codex\.sandbox-bin\codex.exe'
    if (Test-Path -LiteralPath $sandboxCandidate -PathType Leaf) { return $sandboxCandidate }

    throw 'Codex CLI was not found. Pass -CodexPath or install Codex Desktop / CLI.'
}

if (-not (Test-Path -LiteralPath $TargetDirectory -PathType Container)) {
    throw "TargetDirectory does not exist: $TargetDirectory"
}
$resolvedTarget = (Resolve-Path -LiteralPath $TargetDirectory).ProviderPath
if ($Worktree -and $SkipGitRepoCheck) {
    throw 'Cannot combine -Worktree with -SkipGitRepoCheck.'
}
if ($Worktree -and -not (Test-Path -LiteralPath (Join-Path $resolvedTarget '.git'))) {
    throw "Worktree mode requires a Git repository at TargetDirectory: $resolvedTarget"
}

$resolvedAddDirs = @()
if ($AddDirectory) {
    $resolvedAddDirs = foreach ($dir in $AddDirectory) {
        if (-not (Test-Path -LiteralPath $dir -PathType Container)) {
            throw "AddDirectory does not exist: $dir"
        }
        (Resolve-Path -LiteralPath $dir).ProviderPath
    }
}

$promptText = if ($PSCmdlet.ParameterSetName -eq 'BriefFile') {
    if (-not (Test-Path -LiteralPath $TaskBriefPath -PathType Leaf)) {
        throw "TaskBriefPath does not exist: $TaskBriefPath"
    }
    [IO.File]::ReadAllText((Resolve-Path -LiteralPath $TaskBriefPath).ProviderPath, [Text.UTF8Encoding]::new($false, $true))
} else {
    $Task
}
if ([string]::IsNullOrWhiteSpace($promptText)) {
    throw 'Task prompt cannot be empty.'
}
if ($promptText.Length -gt $MaxBriefChars) {
    throw "Task brief length ($($promptText.Length) chars) exceeds MaxBriefChars ($MaxBriefChars). Narrow the brief before calling Codex."
}

if ($CancellationFile) {
    $CancellationFile = foreach ($signal in $CancellationFile) {
        $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($signal)
    }
}

$logDirectory = Join-Path $PSScriptRoot '.workstation/tasks'
$null = [IO.Directory]::CreateDirectory($logDirectory)
$taskId = [guid]::NewGuid().ToString()
$logPath = Join-Path $logDirectory "$taskId.jsonl"
$targetSha = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($resolvedTarget.ToLowerInvariant()))).ToLowerInvariant()

function Add-ExecutorEvent {
    param([string] $Type, [hashtable] $Data)

    $metadata = $Data.Clone()
    foreach ($forbidden in 'Task', 'Prompt', 'Reply', 'Error', 'Stdout', 'Stderr') {
        $metadata.Remove($forbidden)
    }
    Write-WorkstationTaskEvent -LogPath $logPath -TaskId $taskId -Type $Type -Data $metadata
}

$apiKeyOverride = Get-ChildItem Env: | Where-Object { $_.Name -in 'OPENAI_API_KEY', 'CODEX_API_KEY' -and $_.Value } | Select-Object -First 1
if ($apiKeyOverride -or $AllowApiKey) {
    $reason = if ($apiKeyOverride) { 'API_KEY_OVERRIDE_BLOCKED' } else { 'ALLOW_API_KEY_UNSUPPORTED' }
    $errorMessage = if ($apiKeyOverride) {
        "Unset $($apiKeyOverride.Name) and omit -AllowApiKey to use the signed-in ChatGPT account."
    } else {
        'The -AllowApiKey switch is no longer supported. Omit it to use the signed-in ChatGPT account.'
    }
    $blockedData = @{
        Channel = 'INTERNAL_EXECUTOR'
        Executor = 'Codex'
        TargetSha256 = $targetSha
        Sandbox = $Sandbox
        Started = $false
        Status = 'FAIL'
        ExecutionStatus = 'BLOCKED'
        Reason = $reason
        ContentStored = $false
    }
    Add-ExecutorEvent 'task_completed' $blockedData
    [ordered]@{
        TaskId = $taskId
        Status = 'FAIL'
        ExecutionStatus = 'BLOCKED'
        Reason = $reason
        Started = $false
        LogPath = $logPath
        Error = $errorMessage
    } | ConvertTo-Json -Depth 5
    exit 1
}

$resolvedCodex = Resolve-WorkstationCodexPath -ExplicitPath $CodexPath
$taskData = @{
    Channel = 'INTERNAL_EXECUTOR'
    Executor = 'Codex'
    TargetSha256 = $targetSha
    Sandbox = $Sandbox
    Worktree = [bool]$Worktree
    Ephemeral = [bool]$Ephemeral
    TimeoutSeconds = $TimeoutSeconds
    BriefChars = $promptText.Length
    ContentStored = $false
}
if ($Model) { $taskData.Model = $Model }
if ($ReasoningEffort) { $taskData.ReasoningEffort = $ReasoningEffort }

$gate = Enter-WorkstationTaskGate $taskId
$lease = $null
try {
    $paths = Get-WorkstationControlPaths -TaskId $taskId -Create
    $lease = [IO.File]::Open($paths.Lease, [IO.FileMode]::CreateNew,
        [IO.FileAccess]::Write, [IO.FileShare]::Read)
    $leasePayload = @{ TaskId = $taskId; StartedAtUtc = [datetimeoffset]::UtcNow; Channel = 'INTERNAL_EXECUTOR' } | ConvertTo-Json -Compress
    $lease.Write([Text.Encoding]::UTF8.GetBytes($leasePayload))
    $lease.Flush()
    Add-ExecutorEvent 'task_started' $taskData
} catch {
    if ($lease) { $lease.Dispose() }
    throw
} finally {
    $gate.ReleaseMutex()
    $gate.Dispose()
}

$signals = @($paths.Signal)
if ($CancellationFile) { $signals += $CancellationFile }
$lastMessagePath = Join-Path ([IO.Path]::GetTempPath()) ("workstation-codex-$taskId.txt")

$cliArgs = [Collections.Generic.List[string]]::new()
$cliArgs.Add('exec')
$cliArgs.Add('--cd')
$cliArgs.Add($resolvedTarget)
$cliArgs.Add('--sandbox')
$cliArgs.Add($Sandbox)
$cliArgs.Add('--color')
$cliArgs.Add('never')
$cliArgs.Add('--json')
$cliArgs.Add('--output-last-message')
$cliArgs.Add($lastMessagePath)
if ($Worktree) { $cliArgs.Add('--worktree') }
if ($SkipGitRepoCheck) { $cliArgs.Add('--skip-git-repo-check') }
if ($Ephemeral) { $cliArgs.Add('--ephemeral') }
if ($Model) {
    $cliArgs.Add('-m')
    $cliArgs.Add($Model)
}
if ($ReasoningEffort) {
    $cliArgs.Add('-c')
    $cliArgs.Add("model_reasoning_effort=$ReasoningEffort")
}
foreach ($extraDir in $resolvedAddDirs) {
    $cliArgs.Add('--add-dir')
    $cliArgs.Add($extraDir)
}
$cliArgs.Add('-')

$run = $null
$reply = ''
$threadId = $null
$usage = $null
$errorSummary = $null
$failureReason = $null
$commandsRun = 0
$commandsBlocked = 0

# The Codex sandbox cannot start Microsoft Store (MSIX) executables, including Store pwsh.exe.
# Hide those folders so Codex selects a shell the sandbox can launch.
$storeRoots = @((Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps'), (Join-Path $env:ProgramFiles 'WindowsApps'))
$codexPathEntries = foreach ($entry in ($env:PATH -split ';')) {
    $candidate = $entry.Trim().Trim('"').TrimEnd('\')
    if ($candidate -and -not @($storeRoots | Where-Object { "$candidate\".StartsWith("$_\", [StringComparison]::OrdinalIgnoreCase) }).Count) { $entry }
}
$codexEnvironment = @{ PATH = ($codexPathEntries -join ';') }

try {
    [Console]::Error.WriteLine("Workstation Executor TaskId: $taskId")
    try {
        $run = Invoke-WorkstationProcess -FilePath $resolvedCodex -Arguments $cliArgs.ToArray() -WorkingDirectory $resolvedTarget -TimeoutSeconds $TimeoutSeconds -CancellationFile $signals -Environment $codexEnvironment -StdinText $promptText
    } catch {
        $errorSummary = $_.Exception.Message
        $run = @{ Started = $false; ExecutionStatus = 'FAIL'; ExitCode = $null; Stdout = ''; Stderr = '' }
    }

    $agentMessages = [Collections.Generic.List[string]]::new()
    if ($run.Stdout) {
        foreach ($line in ($run.Stdout -split '\r?\n')) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            try {
                $event = $line | ConvertFrom-Json -AsHashtable
                if ($event -isnot [Collections.IDictionary]) { continue }
                if ($event.type -eq 'thread.started' -and $event.thread_id) {
                    $threadId = [string]$event.thread_id
                } elseif ($event.type -eq 'turn.completed' -and $event.usage) {
                    $usage = $event.usage
                } elseif ($event.type -eq 'item.completed' -and $event.item -is [Collections.IDictionary]) {
                    if ($event.item.type -in 'agent_message', 'assistant_message' -and $event.item.text) {
                        $agentMessages.Add([string]$event.item.text)
                    } elseif ($event.item.type -eq 'command_execution') {
                        if ($event.item.status -eq 'failed' -and $event.item.exit_code -eq -1 -and
                            $event.item.aggregated_output -match 'Failed to create .*process|CreateProcess\w* failed') {
                            $commandsBlocked++
                        } else {
                            $commandsRun++
                        }
                    }
                } elseif ($event.type -in 'error', 'turn.failed' -and -not $errorSummary) {
                    if ($event.message) { $errorSummary = [string]$event.message }
                    elseif ($event.error -and $event.error.message) { $errorSummary = [string]$event.error.message }
                }
            } catch {
                # Ignore non-JSON diagnostic lines when capturing CLI output.
            }
        }
    }

    if (Test-Path -LiteralPath $lastMessagePath -PathType Leaf) {
        $fileReply = [IO.File]::ReadAllText($lastMessagePath, [Text.UTF8Encoding]::new($false, $true))
        if (-not [string]::IsNullOrWhiteSpace($fileReply)) {
            $reply = $fileReply.Trim()
        }
    }
    if ([string]::IsNullOrWhiteSpace($reply) -and $agentMessages.Count -gt 0) {
        $reply = ($agentMessages -join "`n").Trim()
    }

    $gate = Enter-WorkstationTaskGate $taskId
    try {
        $stop = Get-WorkstationStopReason -CancellationFile $signals
        $executionStatus = if ($stop) {
            $stop.ExecutionStatus
        } elseif ($run.ExecutionStatus -in 'CANCELLED', 'TIMEOUT') {
            $run.ExecutionStatus
        } elseif (-not $run.Started -or $run.ExitCode -ne 0) {
            'FAIL'
        } else {
            'PASS'
        }
        $timeoutScope = if ($executionStatus -eq 'TIMEOUT') {
            if ($run.TimeoutScope) { $run.TimeoutScope } else { 'PROVIDER' }
        } else {
            $null
        }
        if ($executionStatus -eq 'PASS' -and $commandsBlocked -gt 0 -and $commandsRun -eq 0) {
            $executionStatus = 'FAIL'
            $failureReason = 'SANDBOX_SHELL_BLOCKED'
            $errorSummary = 'The Codex sandbox could not start any shell command, so the reply is not based on the target repository. Check that Codex can use a shell outside WindowsApps.'
        }
        if ($executionStatus -eq 'PASS' -and [string]::IsNullOrWhiteSpace($reply)) {
            $executionStatus = 'FAIL'
            if (-not $errorSummary) { $errorSummary = 'Codex CLI completed without returning a final message.' }
        }
        $status = if ($executionStatus -eq 'PASS') { 'PASS' } else { 'FAIL' }

        $finalData = @{
            Channel = 'INTERNAL_EXECUTOR'
            Executor = 'Codex'
            Started = [bool]$run.Started
            Status = $status
            ExecutionStatus = $executionStatus
            ReplyChars = $reply.Length
            CommandsRun = $commandsRun
            CommandsBlocked = $commandsBlocked
            ContentStored = $false
        }
        if ($failureReason) { $finalData.Reason = $failureReason }
        if ($null -ne $run.ExitCode) { $finalData.ExitCode = [int]$run.ExitCode }
        if ($timeoutScope) { $finalData.TimeoutScope = $timeoutScope }
        if ($threadId) { $finalData.ThreadId = $threadId }
        if ($usage) { $finalData.Usage = $usage }
        Add-ExecutorEvent 'task_completed' $finalData
    } finally {
        $lease.Dispose()
        $gate.ReleaseMutex()
        $gate.Dispose()
    }
} finally {
    if ($lease) { $lease.Dispose() }
    Remove-Item -LiteralPath $lastMessagePath -ErrorAction SilentlyContinue
}

$output = [ordered]@{
    TaskId = $taskId
    Channel = 'INTERNAL_EXECUTOR'
    Executor = 'Codex'
    Status = $status
    ExecutionStatus = $executionStatus
    TimeoutScope = $timeoutScope
    Started = [bool]$run.Started
    ExitCode = $run.ExitCode
    Sandbox = $Sandbox
    Worktree = [bool]$Worktree
    ThreadId = $threadId
    Usage = $usage
    CommandsRun = $commandsRun
    CommandsBlocked = $commandsBlocked
    LogPath = $logPath
    Reply = $reply
}
if ($failureReason) { $output.Reason = $failureReason }
if ($errorSummary -and $status -eq 'FAIL') {
    $output.Error = $errorSummary
}

$output | ConvertTo-Json -Depth 6
if ($status -eq 'FAIL') {
    exit 1
}
exit 0
