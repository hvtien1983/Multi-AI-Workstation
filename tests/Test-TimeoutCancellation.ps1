#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$node = (Get-Command node.exe -CommandType Application | Select-Object -First 1).Source
$tempBase = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
$fixture = Join-Path $tempBase ('workstation-hardening-' + [guid]::NewGuid())
$null = [IO.Directory]::CreateDirectory($fixture)
$fixtureScript = Join-Path $fixture 'fixture.cjs'
$sidecars = [Collections.Generic.List[Diagnostics.Process]]::new()
$variables = 'WORKSTATION_FAKE_PROVIDER','WORKSTATION_FAKE_ANTIGRAVITY','WORKSTATION_FAKE_COPILOT','WORKSTATION_FAKE_MARKER'
$originalEnvironment = @{}
foreach ($name in $variables) { $originalEnvironment[$name] = [Environment]::GetEnvironmentVariable($name) }

function Assert-Check([bool] $Condition, [string] $Description) {
    if (-not $Condition) { throw "FAIL: $Description" }
}

function Start-TestSidecar([string] $Executable, [string[]] $Arguments) {
    $info = [Diagnostics.ProcessStartInfo]::new($Executable)
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    foreach ($arg in $Arguments) { $info.ArgumentList.Add($arg) }
    $process = [Diagnostics.Process]::Start($info)
    $sidecars.Add($process)
    return $process
}

function Wait-TestMarker([string] $Path) {
    for ($i = 0; $i -lt 100; $i++) {
        if (Test-Path -LiteralPath $Path) { return }
        Start-Sleep -Milliseconds 50
    }
    throw "Missing process evidence: $(Split-Path -Leaf $Path)"
}

function Assert-TestTreeStopped([string] $Marker, [Diagnostics.Process] $Unrelated) {
    foreach ($path in $Marker, "$Marker.child") {
        Assert-Check (Test-Path -LiteralPath $path) 'provider and descendant started'
    }
    $owner = Get-Content -LiteralPath $Marker -Raw | ConvertFrom-Json
    $leaf = Get-Content -LiteralPath "$Marker.child" -Raw | ConvertFrom-Json
    Assert-Check ($owner.child -eq $leaf.root -and $leaf.child -gt 0) 'fixture recorded a child and grandchild'
    foreach ($processId in $owner.root, $owner.child, $leaf.child) {
        Assert-Check (-not (Get-Process -Id $processId -ErrorAction SilentlyContinue)) "owned PID $processId was reaped"
    }
    Assert-Check (-not $Unrelated.HasExited) 'unrelated process still runs'
}

try {
    $source = @'
const fs = require('node:fs');
const { spawn } = require('node:child_process');
const provider = process.env.WORKSTATION_FAKE_PROVIDER;
const mode = process.argv[2] || process.env['WORKSTATION_FAKE_' + provider.toUpperCase()];
const marker = process.argv[3] || process.env.WORKSTATION_FAKE_MARKER;
const unicode = 'Đề xuất tiếng Việt, 日本語, 中文, 😀';
const hold = () => setInterval(() => {}, 1000);
const write = (path, text) => {
  fs.writeFileSync(path + '.tmp', text);
  fs.renameSync(path + '.tmp', path);
};
if (mode === 'idle') {
  hold();
} else if (mode === 'leaf') {
  const child = spawn(process.execPath, [__filename, 'idle'], { stdio: 'ignore', windowsHide: true });
  write(marker + '.child', JSON.stringify({ root: process.pid, child: child.pid }));
  hold();
} else if (mode === 'cancel-when-ready') {
  const flag = process.argv[4];
  const timer = setInterval(() => {
    if (!fs.existsSync(marker) || !fs.existsSync(marker + '.child')) return;
    clearInterval(timer);
    write(flag, 'cancel');
  }, 25);
  setTimeout(() => process.exit(8), 15000).unref();
} else if (mode === 'tree' || mode === 'tree-exits') {
  const child = spawn(process.execPath, [__filename, 'leaf', marker], { stdio: 'ignore', windowsHide: true });
  write(marker, JSON.stringify({ root: process.pid, child: child.pid }));
  process.stdout.write(unicode + '\n');
  process.stderr.write('fixture warning\n');
  if (mode === 'tree-exits') {
    const timer = setInterval(() => {
      if (!fs.existsSync(marker + '.child')) return;
      clearInterval(timer);
      child.unref();
    }, 25);
  } else {
    hold();
  }
} else if (mode === 'flood') {
  process.stdout.write('stdout: ' + 'x'.repeat(750000) + '\n');
  process.stderr.write('stderr: ' + 'y'.repeat(750000) + '\n');
} else if (mode === 'normal') {
  const line = provider === 'Antigravity' ? { status: 'SUCCESS', response: unicode }
    : provider === 'Copilot' ? { type: 'assistant.message', data: { content: unicode } } : unicode;
  process.stdout.write((typeof line === 'string' ? line : JSON.stringify(line)) + '\n');
  process.stderr.write('fixture warning\n');
} else {
  process.exitCode = 9;
}
'@
    Set-Content -LiteralPath $fixtureScript -Value $source -Encoding utf8NoBOM
    foreach ($name in 'WorkstationProcess.ps1','WorkstationProcessJob.cs','Invoke-WorkstationCouncil.ps1','WorkstationTaskControl.ps1','Stop-WorkstationCouncil.ps1','Read-WorkstationJournal.ps1','WorkstationDataPolicy.ps1','WorkstationProviderPreflight.ps1','WorkstationOutputConstraints.ps1') {
        Copy-Item -LiteralPath (Join-Path $root $name) -Destination $fixture
    }
    Copy-Item -LiteralPath (Join-Path $root 'Invoke-WorkstationAgent.ps1') -Destination (Join-Path $fixture 'RealBridge.ps1')
    Set-Content -LiteralPath (Join-Path $fixture 'fake-cli.cmd') -Value @('@echo off', ('"{0}" "%~dp0fixture.cjs"' -f $node)) -Encoding utf8NoBOM
    . (Join-Path $PSScriptRoot 'New-ProviderPreflightFixture.ps1')
    New-ProviderPreflightFixture -LauncherPath (Join-Path $fixture 'fake-cli.cmd') |
        ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $fixture 'preflight.json') -Encoding utf8NoBOM
    $proxy = @'
param($Provider, $Mode, $Task, [switch] $PreserveReplyWhitespace, [int] $TimeoutSeconds, [string[]] $CancellationFile, [long] $CouncilDeadlineTimestamp, [string] $DataClassification, [string] $PreflightPath, [ref] $PreflightResult, [System.Collections.IDictionary] $OutputConstraints, [switch] $AsResult)
if ($env:WORKSTATION_FAKE_CONTROL) {
    Add-Content -LiteralPath "$env:WORKSTATION_FAKE_MARKER.calls" -Value $Provider -Encoding utf8NoBOM
} else {
    Add-Content -LiteralPath (Join-Path $PSScriptRoot 'calls.txt') -Value $Provider -Encoding utf8NoBOM
}
if ($Provider -eq 'Kilo') {
    if ($env:WORKSTATION_FAKE_COPILOT -eq 'normal' -and $env:WORKSTATION_FAKE_CONTROL) {
        [IO.File]::WriteAllText("$env:WORKSTATION_FAKE_MARKER.final-ready", '')
        $until = [Diagnostics.Stopwatch]::StartNew()
        while (-not [IO.File]::Exists("$env:WORKSTATION_FAKE_MARKER.final-go")) {
            if ($until.Elapsed.TotalSeconds -ge 8) { throw 'Fixture final release missing' }
            Start-Sleep -Milliseconds 10
        }
    }
    return @{ Provider = 'Kilo'; ExecutionStatus = 'PASS'; Status = 'PASS'; Started = $true; Reply = 'Offline Kilo fixture'; ValidationStatus = 'NOT TESTED' }
}
$env:WORKSTATION_FAKE_PROVIDER = $Provider
$fake = Join-Path $PSScriptRoot 'fake-cli.cmd'
$limit = @{}
if ($PSBoundParameters.ContainsKey('OutputConstraints')) { $limit.OutputConstraints = $OutputConstraints }
& (Join-Path $PSScriptRoot 'RealBridge.ps1') -AsResult:$AsResult @limit -Provider $Provider -Mode $Mode -Task $Task -DataClassification $DataClassification -PreserveReplyWhitespace:$PreserveReplyWhitespace -TimeoutSeconds $TimeoutSeconds -CancellationFile $CancellationFile -CouncilDeadlineTimestamp $CouncilDeadlineTimestamp -CopilotPath $fake -AntigravityPath $fake -PreflightPath (Join-Path $PSScriptRoot 'preflight.json') -PreflightResult $PreflightResult
'@
    Set-Content -LiteralPath (Join-Path $fixture 'Invoke-WorkstationAgent.ps1') -Value $proxy -Encoding utf8NoBOM

    . (Join-Path $fixture 'WorkstationProcess.ps1')
    $common = @{ FilePath = $node; WorkingDirectory = $fixture }
    $unrelated = Start-TestSidecar $node @($fixtureScript, 'idle')
    $unicode = 'Đề xuất tiếng Việt, 日本語, 中文, 😀'
    $normal = Invoke-WorkstationProcess @common -Arguments @($fixtureScript, 'normal') -TimeoutSeconds 15
    Assert-Check ($normal.ExecutionStatus -eq 'PASS' -and $normal.ExitCode -eq 0 -and $normal.Stdout.TrimEnd() -ceq $unicode -and $normal.Stderr.Contains('fixture warning')) 'normal completion, Unicode and separated stderr'
    $flood = Invoke-WorkstationProcess @common -Arguments @($fixtureScript, 'flood') -TimeoutSeconds 15
    Assert-Check ($flood.ExecutionStatus -eq 'PASS' -and $flood.Stdout.TrimEnd().Length -eq 750008 -and $flood.Stderr.TrimEnd().Length -eq 750008) 'complete concurrent stdout and stderr capture'
    Write-Output 'PASS: normal completion and concurrent 750 KB stdout/stderr streams'

    $marker = Join-Path $fixture 'single-tree.json'
    $timeout = Invoke-WorkstationProcess @common -Arguments @($fixtureScript, 'tree', $marker) -TimeoutSeconds 3
    Assert-Check ($timeout.ExecutionStatus -eq 'TIMEOUT' -and $timeout.TimeoutScope -eq 'PROVIDER' -and $timeout.Stdout.TrimEnd() -ceq $unicode -and $timeout.Stderr.Contains('fixture warning')) 'provider timeout preserves captured Unicode diagnostics'
    Assert-TestTreeStopped $marker $unrelated
    $marker = Join-Path $fixture 'success-descendants.json'
    $normalTree = Invoke-WorkstationProcess @common -Arguments @($fixtureScript, 'tree-exits', $marker) -TimeoutSeconds 15
    Assert-Check ($normalTree.ExecutionStatus -eq 'PASS') 'provider root exited normally with lingering descendants'
    Assert-TestTreeStopped $marker $unrelated
    Write-Output 'PASS: provider timeout preserves Unicode; job removes child/grandchild on timeout and success'

    $council = Join-Path $fixture 'Invoke-WorkstationCouncil.ps1'
    $reader = Join-Path $fixture 'Read-WorkstationJournal.ps1'

    function Invoke-TestCouncil {
        param([int] $Timeout, [hashtable] $ProviderTimeouts, [string[]] $Providers, [string] $CancelPath)
        $callsFile = Join-Path $fixture 'calls.txt'
        $before = @(Get-Content -LiteralPath $callsFile -ErrorAction SilentlyContinue).Count
        $global:LASTEXITCODE = 0
        $result = & $council -Task 'Synthetic timeout acceptance' -DataClassification SYNTHETIC -Providers $Providers -TimeoutSeconds $Timeout -ProviderTimeoutSeconds $ProviderTimeouts -CancellationFile $CancelPath -MaxResponseWords 30 | ConvertFrom-Json
        $code = $LASTEXITCODE
        $journal = & $reader -Path $result.LogPath
        $newCalls = @(Get-Content -LiteralPath $callsFile | Select-Object -Skip $before)
        $terminal = $journal.Events[-1]
        Assert-Check ($code -eq 1 -and $result.Status -eq 'FAIL' -and $result.AcceptanceStatus -eq 'FAIL') 'legacy Council exit/status on interrupted execution'
        Assert-Check ($journal.IsComplete -and -not $journal.HasTruncatedTail -and $journal.Events.Count -eq ($Providers.Count + 2) -and $terminal.Data.ExecutionStatus -eq $result.ExecutionStatus) 'coherent terminal JSONL event'
        Assert-Check (@($journal.Events | Where-Object TaskId -ne $result.TaskId).Count -eq 0) 'all events share TaskId'
        Assert-Check ($newCalls.Count -eq 2 -and ($newCalls -join ',') -eq 'Antigravity,Copilot') 'two expected calls, no retry or third call'
        return $result
    }

    $env:WORKSTATION_FAKE_ANTIGRAVITY = 'tree'
    $env:WORKSTATION_FAKE_COPILOT = 'normal'
    $env:WORKSTATION_FAKE_MARKER = Join-Path $fixture 'mixed-timeout.json'
    $mixed = Invoke-TestCouncil -Timeout 25 -ProviderTimeouts @{Antigravity=3;Copilot=12} -Providers Antigravity,Copilot
    Assert-Check ($mixed.ExecutionStatus -eq 'TIMEOUT' -and $mixed.TimeoutScope -eq 'PROVIDER' -and $mixed.Results[0].ExecutionStatus -eq 'TIMEOUT' -and $mixed.Results[1].Reply -ceq $unicode -and $mixed.Results[1].ExecutionStatus -eq 'PASS') 'Antigravity timeout continues to Copilot and preserves success'
    Assert-TestTreeStopped $env:WORKSTATION_FAKE_MARKER $unrelated
    Write-Output 'PASS: provider timeout leaves the next provider eligible and preserves its reply and JSONL'

    $env:WORKSTATION_FAKE_ANTIGRAVITY = 'normal'
    $env:WORKSTATION_FAKE_COPILOT = 'tree'
    $env:WORKSTATION_FAKE_MARKER = Join-Path $fixture 'council-deadline.json'
    $total = Invoke-TestCouncil -Timeout 6 -ProviderTimeouts @{Antigravity=12;Copilot=12;Kilo=12} -Providers Antigravity,Copilot,Kilo
    Assert-Check ($total.ExecutionStatus -eq 'TIMEOUT' -and $total.TimeoutScope -eq 'COUNCIL' -and $total.Results[0].Reply -ceq $unicode -and $total.Results[1].TimeoutScope -eq 'COUNCIL' -and -not $total.Results[2].Started) 'total deadline stops current provider and skips remaining provider'
    Assert-TestTreeStopped $env:WORKSTATION_FAKE_MARKER $unrelated
    Write-Output 'PASS: Council deadline preserves the first reply, stops the active tree and skips the third provider'

    $env:WORKSTATION_FAKE_MARKER = Join-Path $fixture 'council-cancel.json'
    $flag = Join-Path $fixture 'cancel.flag'
    $timer = Start-TestSidecar $node @($fixtureScript, 'cancel-when-ready', $env:WORKSTATION_FAKE_MARKER, $flag)
    $cancelled = Invoke-TestCouncil -Timeout 25 -ProviderTimeouts @{Antigravity=12;Copilot=12;Kilo=12} -Providers Antigravity,Copilot,Kilo -CancelPath $flag
    Assert-Check ($cancelled.ExecutionStatus -eq 'CANCELLED' -and $cancelled.Results[0].Reply -ceq $unicode -and $cancelled.Results[1].ExecutionStatus -eq 'CANCELLED' -and -not $cancelled.Results[2].Started) 'cooperative cancellation preserves completed agent and skips next'
    Assert-TestTreeStopped $env:WORKSTATION_FAKE_MARKER $unrelated
    Assert-Check ($timer.WaitForExit(2000) -and $timer.ExitCode -eq 0) 'cancellation came from independent local process'
    Write-Output 'PASS: local cancellation preserves reply, terminates owned descendants and writes valid JSONL'


    $controlRunner = Join-Path $fixture 'control-runner.ps1'
    Set-Content -LiteralPath $controlRunner -Encoding utf8NoBOM -Value @'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$env:WORKSTATION_FAKE_CONTROL = 1
& (Join-Path $PSScriptRoot 'Invoke-WorkstationCouncil.ps1') -Task 'Synthetic TaskId test' -DataClassification SYNTHETIC -Providers Antigravity,Copilot,Kilo -TimeoutSeconds 90
exit $LASTEXITCODE
'@
    function Start-ControlCouncil([string] $Marker, [string] $Mode) {
        $env:WORKSTATION_FAKE_MARKER = $Marker
        $env:WORKSTATION_FAKE_COPILOT = $Mode
        $info = [Diagnostics.ProcessStartInfo]::new((Join-Path $PSHOME 'pwsh.exe'))
        $info.UseShellExecute = $false
        $info.CreateNoWindow = $true
        $info.RedirectStandardOutput = $true
        $info.RedirectStandardError = $true
        $info.StandardOutputEncoding = [Text.Encoding]::UTF8
        foreach ($arg in '-NoProfile','-NonInteractive','-File',$controlRunner) { $info.ArgumentList.Add($arg) }
        $process = [Diagnostics.Process]::Start($info)
        $sidecars.Add($process)
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $announcement = $process.StandardError.ReadLineAsync()
        Assert-Check ($announcement.Wait(8000) -and $announcement.Result -match '^Workstation Council TaskId: ([a-f0-9-]+)$') "TaskId published on stderr: $($announcement.Result)"
        return @{ Process = $process; Stdout = $stdout; Id = $Matches[1] }
    }

    function Read-ControlCouncil($Run) {
        Assert-Check ($Run.Process.WaitForExit(10000)) 'fixture Council stopped within its test bound'
        $result = $Run.Stdout.GetAwaiter().GetResult() | ConvertFrom-Json
        Assert-Check ($result.TaskId -eq $Run.Id) 'stdout contains a single JSON result for the announced TaskId'
        return $result
    }

    $controller = Join-Path $fixture 'Stop-WorkstationCouncil.ps1'
    $invalidRejected = $false
    try { & $controller -TaskId '../other-task' } catch [Management.Automation.ParameterBindingException] { $invalidRejected = $true }
    Assert-Check $invalidRejected 'invalid TaskId rejected at parameter binding'
    Assert-Check ((& $controller ([guid]::NewGuid())).Status -eq 'NOT_FOUND') 'unknown TaskId does not signal any task'
    $targetMarker = Join-Path $fixture 'control-target.json'
    $parallelMarker = Join-Path $fixture 'control-parallel.json'
    $target = Start-ControlCouncil $targetMarker 'tree'
    $parallel = Start-ControlCouncil $parallelMarker 'tree'
    Wait-TestMarker "$targetMarker.child"
    Wait-TestMarker "$parallelMarker.child"

    . (Join-Path $fixture 'WorkstationTaskControl.ps1')
    # Keep finalization behind the gate until both requests have been issued.
    $gate = Enter-WorkstationTaskGate $target.Id
    try {
        $watch = [Diagnostics.Stopwatch]::StartNew()
        $request = & $controller $target.Id.ToUpperInvariant()
        $duplicate = & $controller $target.Id
    } finally {
        $gate.ReleaseMutex()
        $gate.Dispose()
    }
    $result = Read-ControlCouncil $target
    Assert-TestTreeStopped $targetMarker $unrelated
    $elapsed = $watch.Elapsed.TotalMilliseconds
    Assert-Check ($request.Status -eq 'REQUESTED' -and $duplicate.Status -eq 'ALREADY_REQUESTED') "idempotent request: $($request.Status)/$($duplicate.Status)"
    Assert-Check ($elapsed -le 10000 -and $target.Process.ExitCode -eq 1) 'host receives cancel and cleans up within 10 seconds'
    Assert-Check ($result.ExecutionStatus -eq 'CANCELLED' -and $null -eq $result.TimeoutScope -and $result.Results[0].Reply -ceq $unicode -and $result.Results[1].ExecutionStatus -eq 'CANCELLED' -and -not $result.Results[2].Started) "kept first reply, cancelled second and skipped third: $($result | ConvertTo-Json -Depth 4 -Compress)"
    $journal = & $reader -Path $result.LogPath
    Assert-Check ($journal.IsComplete -and @($journal.Events | Where-Object Type -eq task_completed).Count -eq 1 -and -not $journal.Events[-1].Data.Contains('TimeoutScope')) 'one terminal cancellation without TimeoutScope'
    Assert-Check ((Get-Content -LiteralPath $result.LogPath -Raw) -notmatch 'Synthetic TaskId test|Reply|Đề xuất') 'journal remains metadata-only'
    Assert-Check (-not $parallel.Process.HasExited -and -not (Test-Path (Get-WorkstationControlPaths $parallel.Id).Signal)) 'concurrent Council remains active without a signal'
    Assert-Check ((& $controller $target.Id).Status -eq 'FINISHED') 'late request cannot change a terminal Council'

    $parallel.Process.StandardError.Dispose()
    Start-Sleep -Milliseconds 250
    Assert-Check (-not $parallel.Process.HasExited) 'status-stream disconnect does not cancel Council'
    Assert-Check ((& $controller $parallel.Id).Status -eq 'REQUESTED') 'parallel task can be cancelled separately'
    $parallelResult = Read-ControlCouncil $parallel
    Assert-TestTreeStopped $parallelMarker $unrelated
    Assert-Check ($parallelResult.ExecutionStatus -eq 'CANCELLED' -and $parallelResult.LogPath -ne $result.LogPath) 'independent terminal journal for parallel task'

    Assert-Check (((Get-Content -LiteralPath "$targetMarker.calls") -join ',') -eq 'Antigravity,Copilot') 'exactly two provider dispatches without retry'
    $raceMarker = Join-Path $fixture 'control-race.json'
    $racing = Start-ControlCouncil $raceMarker 'normal'
    Wait-TestMarker "$raceMarker.final-ready"
    [IO.File]::WriteAllText("$raceMarker.final-go", '')
    $raceRequest = & $controller $racing.Id
    $raceResult = Read-ControlCouncil $racing
    $raceJournal = & $reader -Path $raceResult.LogPath
    Assert-Check (($raceRequest.Status -eq 'REQUESTED' -and $raceResult.ExecutionStatus -eq 'CANCELLED') -or
        ($raceRequest.Status -eq 'FINISHED' -and $raceResult.ExecutionStatus -eq 'PASS')) 'completion race resolves to cancellation or prior completion'
    Assert-Check (@($raceJournal.Events | Where-Object Type -eq task_completed).Count -eq 1) 'one terminal event in race'
    $abnormalId = [guid]::NewGuid()
    $abnormalPaths = Get-WorkstationControlPaths $abnormalId -Create
    [IO.File]::WriteAllText($abnormalPaths.Lease, '{}')
    Assert-Check ((& $controller $abnormalId).Status -eq 'ABNORMAL' -and -not (Test-Path $abnormalPaths.Signal)) 'stale lease reports ABNORMAL without a signal'
    Write-Output ('PASS: TaskId cancellation, retained output, cleanup in {0:N0} ms, independent Council, idempotency, terminal race, abnormal state and observer disconnect' -f $elapsed)

    $abrupt = Join-Path $fixture 'abrupt.ps1'
    $abruptSource = @'
param($NodePath,$FixtureScript,$Marker)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'WorkstationProcess.ps1')
$null = Invoke-WorkstationProcess -FilePath $NodePath -Arguments @($FixtureScript,'tree',$Marker) -WorkingDirectory $PSScriptRoot -TimeoutSeconds 30
'@
    Set-Content -LiteralPath $abrupt -Value $abruptSource -Encoding utf8NoBOM
    $marker = Join-Path $fixture 'abrupt.json'
    $owner = Start-TestSidecar (Join-Path $PSHOME 'pwsh.exe') @('-NoProfile','-NonInteractive','-File',$abrupt,$node,$fixtureScript,$marker)
    Wait-TestMarker $marker
    Wait-TestMarker "$marker.child"
    $owner.Kill()
    Assert-Check ($owner.WaitForExit(3000)) 'test runner exits when terminated'
    for ($i = 0; $i -lt 50; $i++) {
        $ids = Get-Content -LiteralPath $marker -Raw | ConvertFrom-Json
        $leaf = Get-Content -LiteralPath "$marker.child" -Raw | ConvertFrom-Json
        if (-not (Get-Process -Id $ids.root,$ids.child,$leaf.child -ErrorAction SilentlyContinue)) { break }
        Start-Sleep -Milliseconds 50
    }
    Assert-TestTreeStopped $marker $unrelated
    Write-Output 'PASS: abrupt exit of job owner reaps the owned tree; unrelated process unaffected'
} finally {
    foreach ($process in $sidecars) {
        if (-not $process.HasExited) {
            $process.Kill()
            $null = $process.WaitForExit(3000)
        }
        $process.Dispose()
    }
    foreach ($name in $variables) { [Environment]::SetEnvironmentVariable($name,$originalEnvironment[$name]) }
    $resolved = (Resolve-Path -LiteralPath $fixture).ProviderPath
    if ($resolved.StartsWith($tempBase, [StringComparison]::OrdinalIgnoreCase) -and (Split-Path -Leaf $resolved) -like 'workstation-hardening-*') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
