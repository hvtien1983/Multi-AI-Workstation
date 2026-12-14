$ErrorActionPreference = 'Stop'
$source = Split-Path $PSScriptRoot
. (Join-Path $source 'WorkstationMaiwGitFixture.ps1')
$fixture = [IO.Directory]::CreateTempSubdirectory('maiw-r0-0026-').FullName
$root = Join-Path $fixture 'repo'
$state = Join-Path $fixture '.workstation'
$null = [IO.Directory]::CreateDirectory($root)
$null = [IO.Directory]::CreateDirectory($state)
$configPath = Join-Path $state 'maiw-task.local.json'
$cli = Join-Path $fixture 'Invoke-MaiwTask.ps1'
$owner = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
foreach ($name in 'Invoke-MaiwTask.ps1','WorkstationTaskStore.ps1','WorkstationMaiwPilotConfig.ps1','WorkstationMaiwGitFixture.ps1') {
    Copy-Item -LiteralPath (Join-Path $source $name) -Destination $fixture
}
function Assert-Check($Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}
function Save-Config {
    $config | ConvertTo-Json | Set-Content -LiteralPath $configPath -Encoding utf8
}
function Invoke-Case([string]$Action, [string]$Id, $Payload, [int]$ExpectedExit = 0, [string]$ExpectedError) {
    if ($Action -ceq 'submit') {
        $reply = $Payload | ConvertTo-Json -Compress | & pwsh -NoProfile -File $cli $Action
    } else {
        $reply = & pwsh -NoProfile -File $cli $Action -TaskId $Id
    }
    $code = $LASTEXITCODE
    $result = $reply | ConvertFrom-Json
    Assert-Check ($code -eq $ExpectedExit -and [string]$result.error -ceq $ExpectedError) "$Action exit=$code; expected exit=$ExpectedExit, error=$ExpectedError; reply=$reply"
    $result
}
try {
    $null = Invoke-MaiwFixtureGit $root @('init','--quiet','--template=','--initial-branch=r0')
    $sample = Join-Path $root 'sample.txt'
    [IO.File]::WriteAllText($sample, "pending`n")
    $null = Invoke-MaiwFixtureGit $root @('add','--','sample.txt')
    $null = Invoke-MaiwFixtureGit $root @('commit','--quiet','--no-gpg-sign','-m','R0 baseline')
    [IO.File]::WriteAllText($sample, "ready`n")
    $head = (Invoke-MaiwFixtureGit $root @('rev-parse','HEAD')).Trim()
    $statusArgs = @('--no-optional-locks','status','--porcelain=v1','--untracked-files=all','--ignore-submodules=all')
    $expected = Invoke-MaiwFixtureGit $root $statusArgs
    $hash = (Get-FileHash -LiteralPath $sample).Hash
    $route = @{ workspaceRef='r0-fixture'; repoPath=(Join-Path $fixture 'missing'); baselineSha=$head; approvedTaskId=[guid]::Empty.ToString() }
    $config = @{ schemaVersion=1; projectRef='r0-offline'; storePath=(Join-Path $state 'tasks.db'); ownerSid=$owner; readOnlyR0=$route }
    Save-Config
    $request = @{ schemaVersion=1; idempotencyKey='r0'; projectRef='r0-offline'; workspaceRef='r0-fixture'; baselineSha=$head
        briefRef='synthetic.md'; briefSha256=('a'*64); risk='R0'; dataClassification='SYNTHETIC'; requestedScope=@('git-status'); acceptanceCriteria=@('snapshot') }
    $task = Invoke-Case submit '' $request
    $id = $task.taskId
    $replay = Invoke-Case submit '' $request
    Assert-Check ($replay.replayed -and $replay.taskId -ceq $id) 'submit replay changed TaskId'
    $bad = $request.Clone()
    $bad.acceptanceCriteria = @('changed')
    $null = Invoke-Case submit '' $bad 3 IDEMPOTENCY_CONFLICT
    $null = Invoke-Case work $id $null 3 R0_OWNER_APPROVAL_REQUIRED
    $route.approvedTaskId = $id
    $config.ownerSid = 'S-1-5-18'
    Save-Config
    $null = Invoke-Case work $id $null 3 OWNER_REQUIRED
    $config.ownerSid = $owner
    $config.projectRef = 'foreign'
    Save-Config
    $null = Invoke-Case work $id $null 3 TASK_NOT_FOUND
    $config.projectRef = $request.projectRef
    $route.workspaceRef = 'foreign-workspace'
    Save-Config
    $null = Invoke-Case work $id $null 3 WORKER_SYNTHETIC_WORKSPACE_REQUIRED
    $route.workspaceRef = $request.workspaceRef
    Save-Config
    $bad = $request.Clone()
    $bad.idempotencyKey = 'bad-operation'
    $bad.requestedScope = @('git-diff')
    $badTask = Invoke-Case submit '' $bad
    $route.approvedTaskId = $badTask.taskId
    Save-Config
    $null = Invoke-Case work $badTask.taskId $null 3 WORKER_SCOPE_INVALID
    $route.approvedTaskId = $id
    Save-Config
    $null = Invoke-Case work $id $null 3 R0_GIT_READ_FAILED
    $route.repoPath = $root
    $null = Invoke-MaiwFixtureGit $root @('commit','--quiet','--allow-empty','--no-gpg-sign','-m','Moved baseline')
    Save-Config
    $null = Invoke-Case work $id $null 3 R0_BASELINE_MISMATCH
    $null = Invoke-MaiwFixtureGit $root @('reset','--mixed',$head)
    $pending = Invoke-Case status $id
    Assert-Check ($pending.verifyGate -ceq 'NOT_RUN' -and -not $pending.attemptId) 'blocked work published evidence'
    $work = Invoke-Case work $id
    $opened = Invoke-Case status $id
    $evidence = $opened.result.evidence
    Assert-Check ($opened.status -ceq 'COMPLETED' -and $opened.verifyGate -ceq 'PASS' -and
        $opened.taskId -ceq $id -and $opened.attemptId -and $opened.attemptId -ceq $work.attemptId -and
        $evidence.taskId -ceq $id -and $evidence.attemptId -ceq $work.attemptId -and
        $evidence.baselineSha -ceq $head -and $evidence.branch -ceq 'r0' -and $evidence.gitStatus -ceq $expected -and
        $null -eq $evidence.diffId -and $evidence.providerInvocations -eq 0 -and $evidence.executorInvocations -eq 0) 'reopened evidence mismatch'
    Assert-Check (((Invoke-MaiwFixtureGit $root @('rev-parse','HEAD')).Trim() -ceq $head) -and
        ((Invoke-MaiwFixtureGit $root @('branch','--show-current')).Trim() -ceq 'r0') -and
        ((Invoke-MaiwFixtureGit $root $statusArgs) -ceq $expected) -and
        ((Get-FileHash -LiteralPath $sample).Hash -ceq $hash)) 'repo changed during R0 work'
    $null = Invoke-Case status ([guid]::NewGuid().ToString()) $null 3 TASK_NOT_FOUND
    "PASS: TaskId=$id AttemptId=$($opened.attemptId) baseline=$head"

    # Inject a changed observation only in the test process.
    function Invoke-MaiwFixtureGit($Root, [string[]]$Arguments) {
        if ($Arguments -contains '--show-toplevel') { return $Root }
        if ($Arguments -contains 'HEAD') { return $head }
        if ($Arguments -contains 'branch') { return 'r0' }
        if ($Arguments -contains 'status') { return [guid]::NewGuid().ToString() }
        throw 'Unexpected Git arguments'
    }
    try {
        $null = Invoke-MaiwReadOnlyR0 $route $id $opened.attemptId
        throw 'Changed snapshot returned PASS'
    } catch {
        if ($_.Exception.Message -cne 'R0_SNAPSHOT_CHANGED') { throw }
    }
    'PASS: R0 admission, idempotency, Git read failures, snapshot stability and cross-process evidence'
} finally {
    if ([IO.Path]::GetDirectoryName($fixture) -ieq [IO.Path]::GetTempPath().TrimEnd('\') -and
        (Split-Path $fixture -Leaf) -like 'maiw-r0-0026-*') {
        Remove-Item -LiteralPath $fixture -Recurse -Force
    }
}
