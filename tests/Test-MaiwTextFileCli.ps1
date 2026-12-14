$ErrorActionPreference = 'Stop'
$code = Split-Path -Parent $PSScriptRoot
. (Join-Path $code 'WorkstationMaiwGitFixture.ps1')
$fixture = [IO.Directory]::CreateTempSubdirectory('maiw-text-cli-').FullName
$source = Join-Path $fixture 'source'
$target = Join-Path $fixture 'worktree'
$state = Join-Path $fixture '.workstation'
$null = New-Item -ItemType Directory -Path $source,$state
$null = Invoke-MaiwFixtureGit $source @('init','--quiet','--template=')
$null = Invoke-MaiwFixtureGit $source @('commit','--quiet','--allow-empty','--no-gpg-sign','-m','Test baseline')
$baseline = (Invoke-MaiwFixtureGit $source @('rev-parse','HEAD')).Trim()
$null = Invoke-MaiwFixtureGit $source @('worktree','add','--quiet','--detach',$target,$baseline)
foreach ($name in 'Invoke-MaiwTask.ps1','WorkstationTaskStore.ps1','WorkstationMaiwPilotConfig.ps1','WorkstationMaiwGitFixture.ps1') {
    Copy-Item -LiteralPath (Join-Path $code $name) -Destination $fixture
}
$cli = Join-Path $fixture 'Invoke-MaiwTask.ps1'
$config = @{
    schemaVersion=1; projectRef='R1TextFixture'; storePath=(Join-Path $state 'tasks.db')
    ownerSid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    htmlR1=@{workspaceRef='text-test'; repoPath=$target; baselineSha=$baseline; approvedTaskId=[guid]::Empty.ToString('D')}
}
function Save-TestConfiguration {
    $config | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $state 'maiw-task.local.json') -Encoding utf8
}
function Invoke-TestStep($action, $request, $id, $expectedExit=0) {
    $reply=if ($action -eq 'submit') {
        $request | ConvertTo-Json -Depth 8 -Compress -EscapeHandling EscapeNonAscii | pwsh -NoProfile -File $cli submit
    } else {
        pwsh -NoProfile -File $cli $action -TaskId $id
    }
    if ($LASTEXITCODE -ne $expectedExit) { throw "$action exit=$LASTEXITCODE $reply" }
    $reply | ConvertFrom-Json
}
Save-TestConfiguration
$request = @{
    schemaVersion=1; idempotencyKey='test-v1'; projectRef=$config.projectRef; workspaceRef='text-test'
    baselineSha=$baseline; briefRef='cli-fixture'; briefSha256=('a'*64); risk='R1'; dataClassification='SYNTHETIC'
    requestedScope=@('create-text-file'); acceptanceCriteria=@('Create the approved file')
    coordinator='Codex Desktop'; workers=@('PowerShell'); costTier='LOW'
    file=@{name='../outside.md'; content="Tiếng Việt`r`nDòng thứ hai"}
}
if ((Invoke-TestStep submit $request '' 2).error -cne 'INVALID_REQUEST') { throw 'Traversal was accepted' }
$request.file.name='notes.md'
$request.costTier='HIGH'
if ((Invoke-TestStep submit $request '' 2).error -cne 'INVALID_REQUEST') { throw 'Unconfigured tier was accepted' }
$request.costTier='LOW'
$request.workspaceRef='synthetic'
if ((Invoke-TestStep submit $request '' 3).error -cne 'WORKER_SCOPE_INVALID') { throw 'Wrong workspace was accepted' }
$request.workspaceRef='text-test'
$id=(Invoke-TestStep submit $request '').taskId
if ((Invoke-TestStep work $null $id 3).error -cne 'R1_OWNER_APPROVAL_REQUIRED') { throw 'Missing approval guard' }
$config.htmlR1.approvedTaskId=$id
Save-TestConfiguration
$worked=Invoke-TestStep work $null $id
$reopened=Invoke-TestStep status $null $id
if ($worked.verifyGate -cne 'PASS' -or $reopened.verifyGate -cne 'PASS' -or
    $reopened.result.kind -cne 'R1_TEXT_FILE' -or $reopened.result.coordination.costTier -cne 'LOW' -or
    $worked.attemptId -cne $reopened.attemptId -or -not (Invoke-TestStep work $null $id).replayed -or
    [IO.File]::ReadAllText((Join-Path $target 'notes.md')) -cne "Tiếng Việt`nDòng thứ hai`n") {
    throw 'Result, replay, or content verification failed'
}
$request.idempotencyKey='test-collision'
$id=(Invoke-TestStep submit $request '').taskId
$config.htmlR1.approvedTaskId=$id
Save-TestConfiguration
if ((Invoke-TestStep work $null $id 3).error -cne 'R1_FILE_EXISTS') { throw 'Overwrite guard failed' }
'PASS: generic R1 CLI, LOW policy, path validation, approval, exact text, replay and overwrite protection'

$jsRoot = Join-Path $fixture 'js-worktree'
$null = Invoke-MaiwFixtureGit $source @('worktree','add','--quiet','--detach',$jsRoot,$baseline)
$config.htmlR1.repoPath = $jsRoot
Save-TestConfiguration
$request.requestedScope = @('create-js-file')
$request.idempotencyKey = 'js-invalid'
$request.file = @{name='greeting.js'; content='function greet( {'}
$id = (Invoke-TestStep submit $request '').taskId
$config.htmlR1.approvedTaskId = $id
Save-TestConfiguration
if ((Invoke-TestStep work $null $id 4).error -cne 'GIT_FIXTURE_TEST_FAILED' -or
    (Invoke-MaiwFixtureGit $jsRoot @('status','--porcelain'))) { throw 'Invalid JavaScript was not rolled back' }
$request.idempotencyKey = 'js-valid'
$request.file.content = 'function greet(name) { return "Xin chào, " + name + "!"; }'
$id = (Invoke-TestStep submit $request '').taskId
$config.htmlR1.approvedTaskId = $id
Save-TestConfiguration
$worked = Invoke-TestStep work $null $id
$reopened = Invoke-TestStep status $null $id
if ($reopened.verifyGate -cne 'PASS' -or $reopened.result.kind -cne 'R1_JS_FILE' -or
    $worked.attemptId -cne $reopened.attemptId -or 'Node.js syntax check' -cnotin $reopened.result.evidence.checks -or
    -not (Invoke-TestStep work $null $id).replayed) { throw 'JavaScript evidence or replay failed' }
'PASS: JavaScript syntax, rollback, evidence and replay'
