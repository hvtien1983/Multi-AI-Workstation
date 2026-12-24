#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$node = (Get-Command node.exe -CommandType Application | Select-Object -First 1).Source
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('workstation-executor-' + [guid]::NewGuid())
$null = [IO.Directory]::CreateDirectory($fixture)
$sidecars = [Collections.Generic.List[Diagnostics.Process]]::new()
$oldOpenAi = $env:OPENAI_API_KEY
$oldCodexKey = $env:CODEX_API_KEY

function Assert-Check([bool] $Condition, [string] $Message) {
    if (-not $Condition) { throw "FAIL: $Message" }
}

function Assert-Throws([scriptblock] $Action, [string] $Pattern) {
    try {
        $null = & $Action
    } catch {
        if ($_.Exception.Message -match $Pattern) { return }
        throw
    }
    throw "Expected error matching '$Pattern' was not thrown."
}

try {
    foreach ($name in 'Invoke-WorkstationExecutor.ps1', 'WorkstationDataPolicy.ps1', 'WorkstationProcess.ps1', 'WorkstationProcessJob.cs', 'WorkstationTaskControl.ps1', 'Stop-WorkstationCouncil.ps1', 'Read-WorkstationJournal.ps1', 'Get-WorkstationJournalRetention.ps1') {
        Copy-Item -LiteralPath (Join-Path $root $name) -Destination $fixture
    }

    $executor = Join-Path $fixture 'Invoke-WorkstationExecutor.ps1'
    $reader = Join-Path $fixture 'Read-WorkstationJournal.ps1'
    $controller = Join-Path $fixture 'Stop-WorkstationCouncil.ps1'
    $retention = Join-Path $fixture 'Get-WorkstationJournalRetention.ps1'

    $stubScript = Join-Path $fixture 'stub-codex.cjs'
    $stubSource = @'
const fs = require('node:fs');
const { spawn } = require('node:child_process');

const args = process.argv.slice(2);
let outFile = null;
for (let i = 0; i < args.length - 1; i++) {
  if (args[i] === '--output-last-message') outFile = args[i + 1];
}
const prompt = args[args.length - 1] === '-' ? fs.readFileSync(0, 'utf8') : (args[args.length - 1] || '');
if (process.env.FAKE_CODEX_ARGS_OUT) {
  fs.writeFileSync(process.env.FAKE_CODEX_ARGS_OUT, JSON.stringify({ args, prompt, path: process.env.PATH }), 'utf8');
}
if (process.env.FAKE_CODEX_STARTS) {
  fs.appendFileSync(process.env.FAKE_CODEX_STARTS, 'started\n', 'utf8');
}

const mode = process.env.FAKE_CODEX_MODE || 'normal';
if (mode === 'hang') {
  const child = spawn(process.execPath, ['-e', 'setInterval(() => {}, 1000)'], {
    stdio: 'ignore', windowsHide: true
  });
  fs.writeFileSync(process.env.FAKE_CODEX_MARKER, `${process.pid},${child.pid}`, 'utf8');
  setInterval(() => {}, 1000);
} else if (mode === 'fail') {
  process.stdout.write(JSON.stringify({ type: 'error', message: 'Synthetic executor error' }) + '\n', 'utf8');
  process.exitCode = 7;
} else {
  const unicode = 'Đề xuất tiếng Việt, 日本語, 中文, 😀';
  process.stdout.write(JSON.stringify({ type: 'thread.started', thread_id: 'thread-fake-001' }) + '\n', 'utf8');
  const command = (exit_code, status, aggregated_output) => process.stdout.write(JSON.stringify({ type: 'item.completed', item: { type: 'command_execution', exit_code, status, aggregated_output } }) + '\n', 'utf8');
  if (mode.startsWith('shell-')) {
    command(-1, 'failed', 'Failed to create unified exec process: CreateProcessAsUserW failed: 5 (Access is denied.)');
  }
  if (mode === 'shell-partial') command(1, 'failed', 'ordinary command failure');
  if (mode === 'shell-silent') {
    // Blocked shell and no final message.
  } else if (mode === 'jsonl-only') {
    process.stdout.write(JSON.stringify({ type: 'item.completed', item: { type: 'agent_message', text: unicode } }) + '\n', 'utf8');
  } else {
    if (outFile) fs.writeFileSync(outFile, unicode, 'utf8');
    process.stdout.write(JSON.stringify({ type: 'item.completed', item: { type: 'agent_message', text: 'fallback-ignored' } }) + '\n', 'utf8');
  }
  process.stdout.write(JSON.stringify({ type: 'turn.completed', usage: { input_tokens: 120, cached_input_tokens: 40, output_tokens: 18 } }) + '\n', 'utf8');
}
'@
    Set-Content -LiteralPath $stubScript -Value $stubSource -Encoding utf8NoBOM
    $fakeCodex = Join-Path $fixture 'fake-codex.cmd'
    Set-Content -LiteralPath $fakeCodex -Value @('@echo off', ('"{0}" "%~dp0stub-codex.cjs" %*' -f $node)) -Encoding utf8NoBOM

    $targetRepo = Join-Path $fixture 'target-repo'
    $extraDir = Join-Path $fixture 'extra-dir'
    $null = [IO.Directory]::CreateDirectory((Join-Path $targetRepo '.git'))
    $null = [IO.Directory]::CreateDirectory($extraDir)
    $nonGitDir = Join-Path $fixture 'non-git'
    $null = [IO.Directory]::CreateDirectory($nonGitDir)

    $env:FAKE_CODEX_ARGS_OUT = Join-Path $fixture 'captured-args.txt'
    $env:FAKE_CODEX_STARTS = Join-Path $fixture 'starts.txt'
    $env:FAKE_CODEX_NODE = $node

    # 1. Validation guardrails
    Assert-Throws { & $executor -TargetDirectory (Join-Path $fixture 'missing') -Task 'Check' -CodexPath $fakeCodex } 'does not exist'
    Assert-Throws { & $executor -TargetDirectory $targetRepo -Task 'Check' -Worktree -SkipGitRepoCheck -CodexPath $fakeCodex } 'Cannot combine -Worktree'
    Assert-Throws { & $executor -TargetDirectory $nonGitDir -Task 'Check' -Worktree -CodexPath $fakeCodex } 'requires a Git repository'
    Assert-Throws { & $executor -TargetDirectory $targetRepo -Task ('x' * 300) -MaxBriefChars 256 -CodexPath $fakeCodex } 'exceeds MaxBriefChars'

    # 2. API key overrides and the retired switch block before launch.
    $env:OPENAI_API_KEY = ''
    $env:CODEX_API_KEY = ''
    $blockedCases = @(
        @{ Key = 'OPENAI_API_KEY'; LegacySwitch = $false; Reason = 'API_KEY_OVERRIDE_BLOCKED' }
        @{ Key = 'OPENAI_API_KEY'; LegacySwitch = $true; Reason = 'API_KEY_OVERRIDE_BLOCKED' }
        @{ Key = 'CODEX_API_KEY'; LegacySwitch = $false; Reason = 'API_KEY_OVERRIDE_BLOCKED' }
        @{ Key = 'CODEX_API_KEY'; LegacySwitch = $true; Reason = 'API_KEY_OVERRIDE_BLOCKED' }
        @{ Key = ''; LegacySwitch = $true; Reason = 'ALLOW_API_KEY_UNSUPPORTED' }
    )
    foreach ($case in $blockedCases) {
        if ($case.Key) { Set-Item -LiteralPath "Env:$($case.Key)" -Value 'synthetic-test-key' }
        $global:LASTEXITCODE = 0
        $blockedJson = & $executor -TargetDirectory $targetRepo -Task 'Should block' -CodexPath $fakeCodex -AllowApiKey:$case.LegacySwitch | ConvertFrom-Json
        Assert-Check ($LASTEXITCODE -eq 1 -and $blockedJson.Status -eq 'FAIL' -and $blockedJson.ExecutionStatus -eq 'BLOCKED' -and $blockedJson.Reason -eq $case.Reason -and -not $blockedJson.Started) "blocked before launch (key '$($case.Key)', legacy switch $($case.LegacySwitch))"
        Assert-Check (-not (Test-Path -LiteralPath $env:FAKE_CODEX_STARTS)) 'stub did not launch when blocked'
        $blockedJournal = & $reader -Path $blockedJson.LogPath
        Assert-Check ($blockedJournal.IsComplete -and -not $blockedJournal.Events[-1].Data.ContentStored) 'blocked task wrote metadata-only journal'
        if ($case.Key) { Clear-Item -LiteralPath "Env:$($case.Key)" }
    }

    # 3. BriefFile with multiline Unicode, Worktree, Ephemeral, Model, ReasoningEffort, AddDirectory
    $briefFile = Join-Path $fixture 'task-brief.md'
    $briefContent = "# Task Brief`nGoal: Sửa lỗi phân quyền BusinessHub — Đề xuất 😀`nFiles: src/Program.cs"
    [IO.File]::WriteAllText($briefFile, $briefContent, [Text.UTF8Encoding]::new($false))
    $env:FAKE_CODEX_MODE = 'normal'
    $global:LASTEXITCODE = 0
    $passResult = & $executor -TargetDirectory $targetRepo -TaskBriefPath $briefFile -Sandbox workspace-write -Worktree -Ephemeral -Model 'gpt-6.2-sol' -ReasoningEffort 'low' -AddDirectory $extraDir -CodexPath $fakeCodex 2>$null | ConvertFrom-Json
    Assert-Check ($LASTEXITCODE -eq 0 -and $passResult.Status -eq 'PASS' -and $passResult.ExecutionStatus -eq 'PASS') 'normal brief execution passes'
    Assert-Check (@(Get-Content -LiteralPath $env:FAKE_CODEX_STARTS).Count -eq 1) 'clean environment launched the stub exactly once'
    Write-Output 'API key guard: 6/6 offline cases passed'
    Assert-Check ($passResult.Reply -ceq 'Đề xuất tiếng Việt, 日本語, 中文, 😀') 'exact UTF-8 reply from -o file'
    Assert-Check ($passResult.ThreadId -eq 'thread-fake-001' -and $passResult.Usage.input_tokens -eq 120 -and $passResult.Usage.output_tokens -eq 18) 'thread and usage parsed'
    $captured = [IO.File]::ReadAllText($env:FAKE_CODEX_ARGS_OUT, [Text.UTF8Encoding]::new($false)) | ConvertFrom-Json
    $capturedArgs = @($captured.args)
    Assert-Check ($capturedArgs[0] -eq 'exec' -and $capturedArgs -contains '--worktree' -and $capturedArgs -contains '--ephemeral' -and $capturedArgs -contains 'workspace-write' -and $capturedArgs -contains 'model_reasoning_effort=low' -and $capturedArgs[-1] -eq '-' -and $captured.prompt -ceq $briefContent) 'codex exec arguments and multiline Unicode brief via stdin preserved'

    # Journal is metadata-only and compatible with retention dry-run
    $journal = & $reader -Path $passResult.LogPath
    $rawLog = Get-Content -LiteralPath $passResult.LogPath -Raw
    Assert-Check ($journal.IsComplete -and $journal.Events.Count -eq 2 -and $journal.Events[0].Data.Channel -eq 'INTERNAL_EXECUTOR' -and -not $journal.Events[1].Data.ContentStored) 'executor journal structure valid'
    Assert-Check ($rawLog -notmatch 'Sửa lỗi phân quyền|Đề xuất tiếng Việt|target-repo') 'journal excludes prompt, reply and raw target path'
    $oldDate = [DateTimeOffset]::UtcNow.AddDays(31)
    $candidates = @(& $retention -Path (Split-Path -Parent $passResult.LogPath) -AsOf $oldDate)
    Assert-Check ($passResult.TaskId -in $candidates.TaskId) 'executor journal eligible for 30-day retention policy'

    # 4. JSONL fallback when -o file is empty/missing
    $env:FAKE_CODEX_MODE = 'jsonl-only'
    $fallbackResult = & $executor -TargetDirectory $targetRepo -Task 'JSONL fallback test' -CodexPath $fakeCodex | ConvertFrom-Json
    Assert-Check ($LASTEXITCODE -eq 0 -and $fallbackResult.Reply -ceq 'Đề xuất tiếng Việt, 日本語, 中文, 😀') 'JSONL agent_message fallback works'

    # 5. Non-zero exit code returns FAIL + exit 1 without storing error text in JSONL
    $env:FAKE_CODEX_MODE = 'fail'
    $failResult = & $executor -TargetDirectory $targetRepo -Task 'Failure test' -CodexPath $fakeCodex | ConvertFrom-Json
    Assert-Check ($LASTEXITCODE -eq 1 -and $failResult.Status -eq 'FAIL' -and $failResult.ExecutionStatus -eq 'FAIL' -and $failResult.ExitCode -eq 7 -and $failResult.Error -eq 'Synthetic executor error') 'failure returns structured FAIL and exit 1'
    Assert-Check ((Get-Content -LiteralPath $failResult.LogPath -Raw) -notmatch 'Synthetic executor error') 'raw error omitted from JSONL'

    # A run whose every shell command was refused by the sandbox is not a PASS.
    $env:FAKE_CODEX_MODE = 'shell-blocked'
    $shellResult = & $executor -TargetDirectory $targetRepo -Task 'Blocked shell test' -CodexPath $fakeCodex 2>$null | ConvertFrom-Json
    Assert-Check ($LASTEXITCODE -eq 1 -and $shellResult.Status -eq 'FAIL' -and $shellResult.Reason -eq 'SANDBOX_SHELL_BLOCKED' -and $shellResult.CommandsBlocked -eq 1 -and $shellResult.Reply) 'blocked shell returns FAIL with its reason and keeps the reply'
    $shellEvent = (& $reader -Path $shellResult.LogPath).Events[-1].Data
    Assert-Check ($shellEvent.Reason -eq 'SANDBOX_SHELL_BLOCKED' -and (Get-Content -LiteralPath $shellResult.LogPath -Raw) -notmatch 'CreateProcess') 'journal records the reason without raw output'
    $env:FAKE_CODEX_MODE = 'shell-silent'
    $silentResult = & $executor -TargetDirectory $targetRepo -Task 'Blocked shell without reply' -CodexPath $fakeCodex 2>$null | ConvertFrom-Json
    Assert-Check ($LASTEXITCODE -eq 1 -and $silentResult.Reason -eq 'SANDBOX_SHELL_BLOCKED' -and -not $silentResult.Reply) 'blocked shell keeps its reason when the reply is empty'
    $env:FAKE_CODEX_MODE = 'shell-partial'
    $partialResult = & $executor -TargetDirectory $targetRepo -Task 'Partly blocked shell test' -CodexPath $fakeCodex 2>$null | ConvertFrom-Json
    Assert-Check ($LASTEXITCODE -eq 0 -and $partialResult.CommandsRun -eq 1 -and $partialResult.CommandsBlocked -eq 1) 'a command that ran and failed is not treated as a blocked shell'

    # Store app folders are hidden from Codex; other PATH entries survive.
    $savedPath = $env:PATH
    try {
        $env:FAKE_CODEX_MODE = 'normal'
        $env:PATH = "$env:LOCALAPPDATA\Microsoft\WindowsApps;$env:LOCALAPPDATA\Microsoft\WindowsApps\Sample_1\;$env:ProgramFiles\WindowsApps\Sample;$extraDir;$savedPath"
        $null = & $executor -TargetDirectory $targetRepo -Task 'PATH test' -CodexPath $fakeCodex 2>$null
        $childPath = ([IO.File]::ReadAllText($env:FAKE_CODEX_ARGS_OUT) | ConvertFrom-Json).path -split ';'
        Assert-Check (-not @($childPath -match '\\WindowsApps(\\|$)').Count -and $extraDir -in $childPath) "Store folders removed from Codex PATH: $($childPath -match 'WindowsApps')"
    } finally { $env:PATH = $savedPath }

    # 6. Timeout containment reaps stub and child process
    $env:FAKE_CODEX_MODE = 'hang'
    $timeoutMarker = Join-Path $fixture 'timeout-pids.txt'
    $env:FAKE_CODEX_MARKER = $timeoutMarker
    $timeoutResult = & $executor -TargetDirectory $targetRepo -Task 'Timeout test' -TimeoutSeconds 2 -CodexPath $fakeCodex | ConvertFrom-Json
    Assert-Check ($LASTEXITCODE -eq 1 -and $timeoutResult.ExecutionStatus -eq 'TIMEOUT' -and $timeoutResult.TimeoutScope -eq 'PROVIDER') 'executor timeout recorded'
    $pids = (Get-Content -LiteralPath $timeoutMarker -Raw).Trim() -split ','
    foreach ($pidStr in $pids) {
        Assert-Check (-not (Get-Process -Id ([int]$pidStr) -ErrorAction SilentlyContinue)) "timeout reaped PID $pidStr"
    }

    # 7. Cooperative cancellation via Stop-WorkstationCouncil.ps1 -TaskId
    $cancelMarker = Join-Path $fixture 'cancel-pids.txt'
    $env:FAKE_CODEX_MARKER = $cancelMarker
    $runnerScript = Join-Path $fixture 'run-cancel.ps1'
    Set-Content -LiteralPath $runnerScript -Encoding utf8NoBOM -Value @"
[Console]::OutputEncoding = [Text.UTF8Encoding]::new(`$false)
& '$executor' -TargetDirectory '$targetRepo' -Task 'Cancel test' -TimeoutSeconds 30 -CodexPath '$fakeCodex'
exit `$LASTEXITCODE
"@
    $psi = [Diagnostics.ProcessStartInfo]::new((Join-Path $PSHOME 'pwsh.exe'))
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
    foreach ($a in '-NoProfile', '-NonInteractive', '-File', $runnerScript) { $psi.ArgumentList.Add($a) }
    $proc = [Diagnostics.Process]::Start($psi)
    $sidecars.Add($proc)
    $stdoutTask = $proc.StandardOutput.ReadToEndAsync()
    $stderrLine = $proc.StandardError.ReadLineAsync()
    Assert-Check ($stderrLine.Wait(8000) -and $stderrLine.Result -match '^Workstation Executor TaskId: ([a-f0-9-]+)$') "TaskId announced on stderr: $($stderrLine.Result)"
    $cancelId = $Matches[1]
    for ($i = 0; $i -lt 100; $i++) {
        if (Test-Path -LiteralPath $cancelMarker) { break }
        Start-Sleep -Milliseconds 50
    }
    Assert-Check (Test-Path -LiteralPath $cancelMarker) 'stub started before cancel request'
    $stopResponse = & $controller -TaskId $cancelId
    Assert-Check ($stopResponse.Status -eq 'REQUESTED') "Stop-WorkstationCouncil returned REQUESTED (got $($stopResponse.Status))"
    Assert-Check ($proc.WaitForExit(10000) -and $proc.ExitCode -eq 1) 'cancelled executor exited cleanly'
    $cancelResult = $stdoutTask.GetAwaiter().GetResult() | ConvertFrom-Json
    Assert-Check ($cancelResult.TaskId -eq $cancelId -and $cancelResult.ExecutionStatus -eq 'CANCELLED') 'cancelled result matches TaskId'
    foreach ($pidStr in ((Get-Content -LiteralPath $cancelMarker -Raw).Trim() -split ',')) {
        Assert-Check (-not (Get-Process -Id ([int]$pidStr) -ErrorAction SilentlyContinue)) "cancel reaped PID $pidStr"
    }

    # 8. Real Codex CLI discovery check (no API call)
    $resolvedRealCodex = & {
        . (Join-Path $fixture 'WorkstationDataPolicy.ps1')
        $scriptAst = [System.Management.Automation.Language.Parser]::ParseFile($executor, [ref]$null, [ref]$null)
        $fnAst = $scriptAst.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Resolve-WorkstationCodexPath' }, $true)
        Invoke-Expression $fnAst.Extent.Text
        Resolve-WorkstationCodexPath
    }
    Assert-Check (Test-Path -LiteralPath $resolvedRealCodex -PathType Leaf) "Resolved real Codex CLI at $resolvedRealCodex"

    Write-Output "PASS: Invoke-WorkstationExecutor offline suite (guardrails, API-key block, multiline Unicode brief, metadata journal, fallback, timeout, TaskId cancel, Codex discovery)"
} finally {
    foreach ($p in $sidecars) {
        if (-not $p.HasExited) { $p.Kill(); $null = $p.WaitForExit(3000) }
        $p.Dispose()
    }
    $env:OPENAI_API_KEY = $oldOpenAi
    $env:CODEX_API_KEY = $oldCodexKey
    foreach ($v in 'FAKE_CODEX_ARGS_OUT', 'FAKE_CODEX_STARTS', 'FAKE_CODEX_NODE', 'FAKE_CODEX_MODE', 'FAKE_CODEX_MARKER') {
        [Environment]::SetEnvironmentVariable($v, $null)
    }
    $resolved = (Resolve-Path -LiteralPath $fixture).ProviderPath
    $tempBase = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    if ($resolved.StartsWith($tempBase, [StringComparison]::OrdinalIgnoreCase) -and (Split-Path -Leaf $resolved) -like 'workstation-executor-*') {
        Remove-Item -LiteralPath $resolved -Recurse -Force -ErrorAction SilentlyContinue
    }
}
