$ErrorActionPreference = 'Stop'
$source = Split-Path $PSScriptRoot
. (Join-Path $PSScriptRoot 'New-ProviderPreflightFixture.ps1')
$root = [IO.Directory]::CreateTempSubdirectory('maiw-kilo-cli-test-').FullName
$originalPath = $env:PATH
$worker = $null
function Assert-Check($Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}
try {
    $state = Join-Path $root '.workstation'
    $null = New-Item -ItemType Directory $state
    $bin = Join-Path $root 'node_modules/@kilocode/cli/bin'
    $null = New-Item -ItemType Directory $bin
    $entry = Join-Path $bin 'kilo'
    $shim = Join-Path $root 'kilo.cmd'
    [IO.File]::WriteAllText($shim, '@exit /b 90')
    [IO.File]::WriteAllText($entry, @'
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '../../../..');
const args = process.argv.slice(2);
const config = JSON.parse(process.env.KILO_CONFIG_CONTENT);
if (!args.includes('kilo/kilo-auto/free') || config.permission !== 'deny' ||
    !args.at(-1).includes('function hello()') || !args.includes('--pure')) process.exit(71);
fs.appendFileSync(path.join(root, 'started.txt'), 'started\n');
const started = Date.now();
const timer = setInterval(() => {
    if (Date.now() - started > 45000) process.exit(72);
    if (!fs.existsSync(path.join(root, 'release'))) return;
    clearInterval(timer);
    console.log(JSON.stringify({type: 'text', part: {text: 'function hello() { return "Xin chao MAIW"; }'}}));
}, 50);
'@)
    $env:PATH = "$root;$originalPath"
    Assert-Check ((Get-Command kilo.cmd -CommandType Application | Select-Object -First 1).Source -ieq $shim) 'Kilo must resolve to fake launcher'
    foreach ($name in 'Invoke-MaiwTask.ps1','WorkstationTaskStore.ps1','WorkstationMaiwPilotConfig.ps1',
        'WorkstationMaiwGitFixture.ps1','WorkstationMaiwKiloPilot.ps1','WorkstationMaiwOwnerApproval.ps1',
        'WorkstationMaiwApply.ps1','Confirm-MaiwPilotTask.ps1','Invoke-WorkstationAgent.ps1',
        'WorkstationDataPolicy.ps1','WorkstationProviderPreflight.ps1','WorkstationOutputConstraints.ps1',
        'WorkstationProcess.ps1','WorkstationProcessJob.cs') {
        Copy-Item -LiteralPath (Join-Path $source $name) -Destination $root
    }
    $cli = Join-Path $root 'Invoke-MaiwTask.ps1'
    $starts = Join-Path $root 'started.txt'
    $preflight = Join-Path $state 'preflight.json'
    $bundle = New-ProviderPreflightFixture -KiloEntryPath $entry
    $bundle | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $preflight -Encoding utf8
    . (Join-Path $root 'WorkstationMaiwGitFixture.ps1')
    $seed = Join-Path $root 'repo'
    $target = Join-Path $root 'apply-worktree'
    $null = New-Item -ItemType Directory $seed
    $null = Invoke-MaiwFixtureGit $seed @('init','--quiet','--template=')
    $null = Invoke-MaiwFixtureGit $seed @('commit','--quiet','--allow-empty','--no-gpg-sign','-m','Synthetic apply baseline')
    $baseline = (Invoke-MaiwFixtureGit $seed @('rev-parse','HEAD')).Trim()
    $null = Invoke-MaiwFixtureGit $seed @('worktree','add','--quiet','--detach',$target,$baseline)
    $config = @{
        schemaVersion=1; projectRef='kilo-offline'; storePath=(Join-Path $state 'tasks.db')
        ownerSid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        kiloPilot=@{baselineSha=$baseline; approvedTaskId=[guid]::Empty.ToString(); preflightPath=$preflight; applyRepoPath=$target}
    }
    function Save-Config { $config | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $state 'maiw-task.local.json') -Encoding utf8 }
    function Invoke-Case([string]$Action, [string]$Id, [int]$Code = 0) {
        $out = if ($Action -ceq 'submit') { $request | ConvertTo-Json -Compress | & pwsh -NoProfile -File $cli submit }
               else { & pwsh -NoProfile -File $cli $Action -TaskId $Id }
        Assert-Check ($LASTEXITCODE -eq $Code) "Unexpected $Action exit: $out"
        $out | ConvertFrom-Json
    }
    Save-Config
    $request = @{schemaVersion=1; idempotencyKey='kilo-race'; projectRef='kilo-offline'; workspaceRef='synthetic-kilo'
        baselineSha=$baseline; briefRef='fixture'; briefSha256=('a'*64); risk='R1'; dataClassification='SYNTHETIC'
        requestedScope=@('draft-hello-js'); acceptanceCriteria=@('hello function')}
    $task = Invoke-Case submit
    $id = $task.taskId
    Assert-Check ($id -and $task.status -ceq 'ACCEPTED') 'Task was not accepted'
    Assert-Check ((Invoke-Case work $id 3).error -ceq 'KILO_OWNER_APPROVAL_REQUIRED' -and -not (Test-Path $starts)) 'Work started before approval'
    $config.kiloPilot.approvedTaskId = $id
    Save-Config
    $worker = Start-Job -ArgumentList $cli,$id -ScriptBlock {
        param($entryPoint,$taskId)
        $out = & pwsh -NoProfile -File $entryPoint work -TaskId $taskId
        @{ exit = $LASTEXITCODE; reply = ($out | ConvertFrom-Json) }
    }
    $until = [DateTime]::UtcNow.AddSeconds(25)
    while (-not (Test-Path $starts) -and $worker.State -in @('NotStarted','Running') -and [DateTime]::UtcNow -lt $until) {
        Start-Sleep -Milliseconds 80
    }
    Assert-Check (Test-Path $starts) "Fake Kilo did not start: $(Receive-Job $worker -Keep | ConvertTo-Json -Compress)"
    $running = Invoke-Case status $id
    $duplicate = Invoke-Case work $id
    Assert-Check ($running.status -ceq 'RUNNING' -and $running.taskId -ceq $id -and $running.attemptId -and
        $duplicate.replayed -and $duplicate.attemptId -ceq $running.attemptId -and
        @(Get-Content -LiteralPath $starts).Count -eq 1) 'Concurrent work did not reuse the reserved attempt'
    [IO.File]::WriteAllText((Join-Path $root 'release'),'')
    Assert-Check (Wait-Job $worker -Timeout 25) 'Fake worker did not finish'
    $worked = Receive-Job $worker
    $opened = Invoke-Case status $id
    $replay = Invoke-Case work $id
    $proof = $opened.result.evidence
    $digest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($proof.diff)))
    Assert-Check ($worked.exit -eq 0 -and $worked.reply.attemptId -ceq $running.attemptId -and
        $opened.taskId -ceq $id -and $opened.attemptId -ceq $running.attemptId -and $opened.status -ceq 'COMPLETED' -and
        $opened.verifyGate -ceq 'PASS' -and $proof.taskId -ceq $id -and $proof.attemptId -ceq $opened.attemptId -and
        $proof.baselineSha -ceq $baseline -and $proof.diffSha256 -ceq $digest -and
        $opened.result.coordination.providerInvocations -eq 1 -and $replay.replayed -and
        @(Get-Content -LiteralPath $starts).Count -eq 1) 'Attempt or evidence readback mismatch'
    "PASS: TaskId=$id AttemptId=$($opened.attemptId) DiffSHA256=$digest launchCount=1"

    . (Join-Path $root 'WorkstationMaiwPilotConfig.ps1')
    . (Join-Path $root 'WorkstationMaiwOwnerApproval.ps1')
    . (Join-Path $root 'WorkstationTaskStore.ps1')
    . (Join-Path $root 'WorkstationMaiwKiloPilot.ps1')
    . (Join-Path $root 'WorkstationMaiwApply.ps1')
    $applyDraft = @{action='apply';taskId=$id;attemptId=$opened.attemptId;diffSha256=$digest} | ConvertTo-Json -Compress
    $op = Read-MaiwPilotDraft $applyDraft $config.projectRef
    $deniedConsole = $applyDraft | & pwsh -NoProfile -File (Join-Path $root 'Confirm-MaiwPilotTask.ps1') | ConvertFrom-Json
    Assert-Check ($deniedConsole.error -ceq 'LOCAL_CONSOLE_REQUIRED') 'Redirected apply reached the Owner action'
    $trusted = Read-PilotConfiguration $root
    $file = Join-Path $target 'hello.js'
    $db = Open-MaiwStore $trusted.StorePath -Existing
    try {
        function Expect-ApplyError($Operation, [string]$Expected) {
            try {
                $null = Invoke-MaiwApprovedApply $db $trusted $Operation
                throw "Expected $Expected"
            } catch {
                if ($_.Exception.Message -cne $Expected) { throw }
            }
            Assert-Check (-not (Test-Path -LiteralPath $file)) 'Rejected apply changed worktree'
        }
        $bad = $op.PSObject.Copy()
        $bad.TaskId = [guid]::NewGuid().ToString('D')
        Expect-ApplyError $bad TASK_NOT_FOUND
        $bad = $op.PSObject.Copy()
        $bad.AttemptId = [guid]::NewGuid().ToString('D')
        Expect-ApplyError $bad APPLY_EVIDENCE_MISMATCH
        $bad = $op.PSObject.Copy()
        $bad.DiffSha256 = 'F' * 64
        Expect-ApplyError $bad APPLY_EVIDENCE_MISMATCH
        $trusted.KiloPilot.ApplyRepoPath = $seed
        Expect-ApplyError $op APPLY_WORKTREE_INVALID
        $trusted.KiloPilot.ApplyRepoPath = $target
        $null = Invoke-MaiwFixtureGit $target @('commit','--quiet','--allow-empty','--no-gpg-sign','-m','Wrong baseline')
        Expect-ApplyError $op APPLY_BASELINE_MISMATCH
        $null = Invoke-MaiwFixtureGit $target @('checkout','--quiet','--detach',$baseline)
        $firstApply = Invoke-MaiwApprovedApply $db $trusted $op
        $firstWrite = (Get-Item -LiteralPath $file).LastWriteTimeUtc
        $secondApply = Invoke-MaiwApprovedApply $db $trusted $op
        Assert-Check ($firstApply.status -ceq 'APPLIED' -and $firstApply.verifyGate -ceq 'PASS' -and
            -not $firstApply.replayed -and $secondApply.replayed -and
            (Get-Item -LiteralPath $file).LastWriteTimeUtc -eq $firstWrite -and
            $secondApply.diffSha256 -ceq $digest) 'Apply replay did not return the saved receipt'
    } finally { [void][MaiwSqlite]::sqlite3_close($db) }
    $afterApply = Invoke-Case status $id
    Assert-Check ($afterApply.apply.status -ceq 'APPLIED' -and $afterApply.apply.taskId -ceq $id -and
        $afterApply.apply.attemptId -ceq $opened.attemptId -and $afterApply.apply.diffSha256 -ceq $digest) 'Apply receipt missing in status'
    node --check $file
    Assert-Check ($LASTEXITCODE -eq 0) 'Applied hello.js failed syntax check'
    node -e 'const fs=require("node:fs"),vm=require("node:vm");if(vm.runInNewContext(fs.readFileSync(process.argv[1],"utf8")+"\nhello()",{}, {timeout:1000})!=="Xin chao MAIW")process.exit(1)' $file
    Assert-Check ($LASTEXITCODE -eq 0) 'Applied hello.js failed execution check'
    'PASS: offline apply validates identity, diff, worktree and baseline; replay is read-only; status persists the receipt'

    $request.idempotencyKey = 'preflight-denied'
    $denied = Invoke-Case submit
    $config.kiloPilot.approvedTaskId = $denied.taskId
    Save-Config
    $bundle.Providers.Kilo.OwnerConfirmed = $false
    $bundle | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $preflight -Encoding utf8
    $blocked = Invoke-Case work $denied.taskId
    $blockedAgain = Invoke-Case work $denied.taskId
    Assert-Check ($blocked.status -ceq 'BLOCKED' -and $blocked.result.coordination.providerInvocations -eq 0 -and
        $blockedAgain.replayed -and $blockedAgain.attemptId -ceq $blocked.attemptId -and
        @(Get-Content -LiteralPath $starts).Count -eq 1) 'Blocked preflight reached launcher'

    # Seed the state left by a process lost after reservation and before finalization.
    $request.idempotencyKey = 'interrupted-attempt'
    $interrupted = Invoke-Case submit
    $lostId = [guid]::NewGuid().ToString('D')
    $lost = @{attemptId=$lostId; status='RUNNING'; deadline=[DateTimeOffset]::UtcNow.AddMinutes(-1).ToString('o')
        kind='KILO_SYNTHETIC'; lines=@(); coordination=@{providerInvocations='UNKNOWN'}}
    . (Join-Path $root 'WorkstationTaskStore.ps1')
    $db = Open-MaiwStore $config.storePath -Existing
    try {
        $json = ConvertTo-Json -InputObject $lost -Depth 8 -Compress
        $null = Invoke-MaiwSql $db 'INSERT INTO kilo_attempts(task_id,result) VALUES(?,?);' @($interrupted.taskId,$json)
    } finally { [void][MaiwSqlite]::sqlite3_close($db) }
    $unknown = Invoke-Case status $interrupted.taskId
    $unknownWork = Invoke-Case work $interrupted.taskId
    Assert-Check ($unknown.status -ceq 'UNKNOWN' -and $unknown.attemptId -ceq $lostId -and
        $unknownWork.replayed -and $unknownWork.status -ceq 'UNKNOWN' -and $unknownWork.attemptId -ceq $lostId -and
        @(Get-Content -LiteralPath $starts).Count -eq 1) 'Interrupted reservation relaunched'
    'PASS: offline Kilo routing, Owner approval, concurrent work, status reopen, preflight denial and unresolved attempt'
} finally {
    $env:PATH = $originalPath
    if ($worker) { $worker | Stop-Job; $worker | Remove-Job }
    if ([IO.Path]::GetDirectoryName($root) -ieq [IO.Path]::GetTempPath().TrimEnd('\') -and
        (Split-Path $root -Leaf) -like 'maiw-kilo-cli-test-*') {
        Remove-Item -LiteralPath $root -Recurse -Force
    }
}
