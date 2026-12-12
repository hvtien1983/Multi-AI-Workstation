$ErrorActionPreference='Stop'
$repo = Split-Path $PSScriptRoot
$fixture = [IO.Directory]::CreateTempSubdirectory('maiw-task-').FullName
$db = Join-Path $fixture 'tasks.db'
$ownerSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
function New-Deployment([string]$Name, [string]$Project, [string]$StorePath, [string]$AllowedOwner = $ownerSid) {
 $install = Join-Path $fixture $Name
 $configDir = Join-Path $install '.workstation'
 $null = New-Item -ItemType Directory -Path $configDir
 foreach ($file in @('Invoke-MaiwTask.ps1','WorkstationTaskStore.ps1','WorkstationMaiwPilotConfig.ps1','WorkstationMaiwGitFixture.ps1',
     'Confirm-MaiwPilotTask.ps1','WorkstationMaiwOwnerApproval.ps1')) {
  Copy-Item -LiteralPath (Join-Path $repo $file) -Destination $install
 }
 if ($Project) {
  @{schemaVersion=1;projectRef=$Project;storePath=$StorePath;ownerSid=$AllowedOwner} |
   ConvertTo-Json | Set-Content -LiteralPath (Join-Path $configDir 'maiw-task.local.json') -Encoding utf8
 }
 return (Join-Path $install 'Invoke-MaiwTask.ps1')
}
$cli = New-Deployment 'primary' 'fixture' $db
$foreignCli = New-Deployment 'other' 'fixture-two' $db
$missingCli = New-Deployment 'missing'
$invalidCli = New-Deployment 'invalid' 'fixture' 'relative.db'
$deniedCli = New-Deployment 'denied' 'fixture' $db 'S-1-5-18'
$ownerConsole = Join-Path (Split-Path $cli) 'Confirm-MaiwPilotTask.ps1'
$req=[ordered]@{schemaVersion=1;idempotencyKey='same';projectRef='fixture';workspaceRef='synthetic';baselineSha=('a'*40);briefRef='brief.md';briefSha256=('b'*64);risk='R0';dataClassification='SYNTHETIC';requestedScope=@('fixture');acceptanceCriteria=@('done')}
function Submit($inputObject,[string]$entry=$cli) { $json=ConvertTo-Json -InputObject $inputObject -Compress -Depth 30; $out=$json | & pwsh -NoProfile -File $entry submit; return [pscustomobject]@{Value=($out|ConvertFrom-Json);Exit=$LASTEXITCODE} }
try {
 $missing = Submit $req $missingCli
 if ($missing.Exit -ne 4 -or $missing.Value.error -cne 'PILOT_CONFIG_MISSING') { throw 'missing config failed' }
 $invalid = Submit $req $invalidCli
 if ($invalid.Exit -ne 4 -or $invalid.Value.error -cne 'PILOT_CONFIG_INVALID') { throw 'invalid config failed' }
 $denied = Submit $req $deniedCli
 if ($denied.Exit -ne 3 -or $denied.Value.error -cne 'OWNER_REQUIRED' -or (Test-Path -LiteralPath $db)) {
  throw 'non-owner submit reached store'
 }
 $id = [guid]::NewGuid().ToString('D')
 $deniedStatus = & pwsh -NoProfile -File $deniedCli status -TaskId $id | ConvertFrom-Json
 if ($LASTEXITCODE -ne 3 -or $deniedStatus.error -cne 'OWNER_REQUIRED') { throw 'non-owner status reached store' }
 $consoleDenied = '{"action":"status","taskId":"' + $id + '"}' | & pwsh -NoProfile -File $ownerConsole | ConvertFrom-Json
 if ($LASTEXITCODE -ne 4 -or $consoleDenied.error -cne 'LOCAL_CONSOLE_REQUIRED') { throw 'owner console accepted redirected approval' }
 . (Join-Path $repo 'WorkstationMaiwOwnerApproval.ps1')
 $draftJson = @{action='submit';request=$req} | ConvertTo-Json -Compress -Depth 30
 $operation = Read-MaiwPilotDraft $draftJson 'fixture'
 $req.idempotencyKey = 'edited'
 if ($operation.Preview -cne "submit $($operation.RequestJson)" -or
     ($operation.RequestJson | ConvertFrom-Json).idempotencyKey -cne 'same') {
  throw 'approval snapshot changed'
 }
 $req.idempotencyKey = 'same'
 try { $null = Read-MaiwPilotDraft $draftJson 'other'; throw 'draft scope bypass' }
 catch { if ($_.Exception.Message -cne 'PROJECT_FORBIDDEN') { throw } }
 $real = $draftJson.Replace('SYNTHETIC','INTERNAL')
 try { $null = Read-MaiwPilotDraft $real 'fixture'; throw 'non-synthetic draft accepted' }
 catch { if ($_.Exception.Message -cne 'SYNTHETIC_REQUIRED') { throw } }
 $realDenied = Submit ($real | ConvertFrom-Json -AsHashtable).request
 if ($realDenied.Exit -ne 3 -or $realDenied.Value.error -cne 'SYNTHETIC_REQUIRED' -or (Test-Path -LiteralPath $db)) {
  throw 'non-synthetic submit reached store'
 }
 $unknown = & pwsh -NoProfile -File $cli status -TaskId $id | ConvertFrom-Json
 if ($LASTEXITCODE -ne 3 -or $unknown.error -cne 'TASK_NOT_FOUND' -or (Test-Path -LiteralPath $db)) { throw 'status created a store' }
 $unknownWork = & pwsh -NoProfile -File $cli work -TaskId $id | ConvertFrom-Json
 if ($LASTEXITCODE -ne 3 -or $unknownWork.error -cne 'TASK_NOT_FOUND' -or (Test-Path -LiteralPath $db)) { throw 'work created a store' }
 $redirect = Join-Path $fixture 'redirect.db'
 $overrideOutput = & pwsh -NoProfile -File $cli status -TaskId $id -ProjectRef 'fixture-two' -StorePath $redirect 2>$null
 if ($LASTEXITCODE -eq 0 -or $overrideOutput -or (Test-Path -LiteralPath $redirect)) { throw 'CLI accepted override parameters' }
 $injected = [ordered]@{}
 foreach ($key in $req.Keys) { $injected[$key] = $req[$key] }
 $injected.storePath = $redirect
 $override = Submit $injected
 if ($override.Exit -ne 2 -or $override.Value.error -cne 'INVALID_REQUEST' -or (Test-Path -LiteralPath $db) -or (Test-Path -LiteralPath $redirect)) {
  throw 'request accepted a DB override'
 }
 $a=Submit $req;if($a.Exit -ne 0 -or $a.Value.replayed){throw 'first submit failed'}
 $b=Submit $req;if($b.Exit -ne 0 -or -not $b.Value.replayed -or $b.Value.taskId -ne $a.Value.taskId){throw 'replay failed'}
 $reordered=[ordered]@{};foreach($k in @($req.Keys)[-1..-($req.Count)]){$reordered[$k]=$req[$k]}
 $replayOrder=Submit $reordered;if($replayOrder.Exit -ne 0 -or -not $replayOrder.Value.replayed -or $replayOrder.Value.taskId -ne $a.Value.taskId){throw 'canonical order failed'}
 $status=& pwsh -NoProfile -File $cli status -TaskId $a.Value.taskId | ConvertFrom-Json
 if($LASTEXITCODE -ne 0 -or $status.status -ne 'ACCEPTED' -or $status.verifyGate -ne 'NOT_RUN'){throw 'status failed'}
 $changed=[ordered]@{};foreach($k in $req.Keys){$changed[$k]=$req[$k]};$changed.briefSha256='c'*64
 $conflict=Submit $changed;if($conflict.Exit -ne 3 -or $conflict.Value.error -ne 'IDEMPOTENCY_CONFLICT'){throw 'conflict failed'}
 $foreign=& pwsh -NoProfile -File $foreignCli status -TaskId $a.Value.taskId | ConvertFrom-Json
 if($LASTEXITCODE -ne 3 -or $foreign.error -ne 'TASK_NOT_FOUND'){throw 'scope failed'}
 $badId=& pwsh -NoProfile -File $cli status -TaskId invalid | ConvertFrom-Json
 if($LASTEXITCODE -ne 2 -or $badId.error -ne 'INVALID_TASK_ID'){throw 'invalid ID failed'}
 $badRequest=[ordered]@{};foreach($k in $req.Keys){$badRequest[$k]=$req[$k]};$badRequest.Remove('briefSha256')
 $bad=Submit $badRequest;if($bad.Exit -ne 2 -or $bad.Value.error -ne 'INVALID_REQUEST'){throw 'invalid request failed'}
 $outside=Submit $req $foreignCli;if($outside.Exit -ne 3 -or $outside.Value.error -ne 'PROJECT_FORBIDDEN'){throw 'project request scope failed'}
 $otherProject=[ordered]@{};foreach($k in $req.Keys){$otherProject[$k]=$req[$k]};$otherProject.projectRef='fixture-two'
 $cross=Submit $otherProject $foreignCli;if($cross.Exit -ne 0 -or $cross.Value.taskId -eq $a.Value.taskId){throw 'project key partition failed'}
 $req.idempotencyKey='parallel';$json=ConvertTo-Json -InputObject $req -Compress -Depth 30
 $jobs=@(1,2|ForEach-Object {Start-Job -ArgumentList $cli,$json -ScriptBlock {param($c,$j);$o=$j|& pwsh -NoProfile -File $c submit;[pscustomobject]@{Output=$o;Exit=$LASTEXITCODE}}})
 $null=$jobs|Wait-Job -Timeout 20;$parallel=@($jobs|Receive-Job);$jobs|Remove-Job -Force
 if($parallel.Count -ne 2 -or @($parallel|Where-Object Exit -ne 0).Count -ne 0){throw 'parallel submit failed'}
 $results=@($parallel|ForEach-Object{$_.Output|ConvertFrom-Json});if($results[0].taskId -ne $results[1].taskId -or @($results|Where-Object { -not $_.replayed }).Count -ne 1){throw 'parallel idempotency failed'}
 $req.idempotencyKey='abort-before';$env:MAIW_TEST_ABORT_BEFORE_KEY='1';$aborted=Submit $req;Remove-Item Env:MAIW_TEST_ABORT_BEFORE_KEY
 if($aborted.Exit -ne 91){throw 'precommit fault did not stop process'}
 $after=Submit $req;if($after.Exit -ne 0 -or $after.Value.replayed){throw 'rollback recovery failed'}
 $req.idempotencyKey='abort-after';$env:MAIW_TEST_ABORT_AFTER_COMMIT='1';$aborted=Submit $req;Remove-Item Env:MAIW_TEST_ABORT_AFTER_COMMIT
 if($aborted.Exit -ne 92){throw 'postcommit fault did not stop process'}
 $after=Submit $req;if($after.Exit -ne 0 -or -not $after.Value.replayed){throw 'commit recovery failed'}
 $store=Join-Path (Split-Path $PSScriptRoot) 'WorkstationTaskStore.ps1'
 $lock=Start-Job -ArgumentList $store,$db -ScriptBlock {param($s,$d);. $s;$conn=Open-MaiwStore $d;$null=Invoke-MaiwSql $conn 'BEGIN IMMEDIATE;' @();Start-Sleep -Seconds 4;$null=Invoke-MaiwSql $conn 'ROLLBACK;' @();[void][MaiwSqlite]::sqlite3_close($conn)}
 Start-Sleep -Milliseconds 700;$req.idempotencyKey='busy';$busy=Submit $req
 $null=$lock|Wait-Job -Timeout 10;$lock|Remove-Job -Force
 if($busy.Exit -ne 4 -or $busy.Value.error -ne 'STORE_RETRYABLE'){throw 'busy timeout failed'}
 $after=Submit $req;if($after.Exit -ne 0 -or $after.Value.replayed){throw 'busy retry failed'}
 . $store;$conn=Open-MaiwStore $db -ReadOnly
 try {$tasks=@(Invoke-MaiwSql $conn 'SELECT task_id,NULL,accepted_utc,payload FROM tasks;' @());$keys=@(Invoke-MaiwSql $conn 'SELECT task_id,fingerprint,NULL,NULL FROM idempotency;' @());if($tasks.Count -ne 6 -or $keys.Count -ne 6){throw "record count mismatch: $($tasks.Count)/$($keys.Count)"}}finally{[void][MaiwSqlite]::sqlite3_close($conn)}
 'PASS: Owner SID, local console requirement, approval snapshot, synthetic-only, trusted config, scoped status, duplicate protection and recovery (6/6).'

 $taskId = $a.Value.taskId
 $deniedWork = & pwsh -NoProfile -File $deniedCli work -TaskId $taskId | ConvertFrom-Json
 if ($LASTEXITCODE -ne 3 -or $deniedWork.error -cne 'OWNER_REQUIRED') { throw 'worker accepted wrong SID' }
 $foreignWork = & pwsh -NoProfile -File $foreignCli work -TaskId $taskId | ConvertFrom-Json
 if ($LASTEXITCODE -ne 3 -or $foreignWork.error -cne 'TASK_NOT_FOUND') { throw 'worker accepted task from another project' }

 $install = Split-Path $cli
 $configPath = Join-Path $install '.workstation/maiw-task.local.json'
 $before = @(Get-FileHash -LiteralPath $db,$configPath | ForEach-Object Hash)
 $aclBefore = (Get-Acl -LiteralPath $cli).Sddl
 $null = & (Join-Path $repo 'Install-MaiwPilot.ps1') -Update -InstallPath $install
 $afterUpdate = @(Get-FileHash -LiteralPath $db,$configPath | ForEach-Object Hash)
 if (Compare-Object $before $afterUpdate) { throw 'update changed DB or configuration' }
 if ((Get-Acl -LiteralPath $cli).Sddl -cne $aclBefore) { throw 'update changed CLI ACL' }

 $jobs = @(1,2 | ForEach-Object {
  Start-Job -ArgumentList $cli,$taskId -ScriptBlock {
   param($entry,$id)
   $response = & pwsh -NoProfile -File $entry work -TaskId $id | ConvertFrom-Json
   [pscustomobject]@{ Exit = $LASTEXITCODE; Reply = $response }
  }
 })
 try {
  $null = $jobs | Wait-Job -Timeout 20
  $work = @($jobs | Receive-Job)
 } finally { $jobs | Remove-Job -Force }
 if ($work.Count -ne 2 -or @($work | Where-Object Exit -ne 0).Count) { throw 'concurrent work failed' }
 $completed = @($work | ForEach-Object Reply)
 if (@($completed | Where-Object { -not $_.replayed }).Count -ne 1 -or
     $completed[0].attemptId -cne $completed[1].attemptId -or -not $completed[0].attemptId) {
  throw 'expected exactly one committed work attempt'
 }
 $status = & pwsh -NoProfile -File $cli status -TaskId $taskId.ToUpperInvariant() | ConvertFrom-Json
 if ($LASTEXITCODE -ne 0 -or $status.taskId -cne $taskId -or $status.status -cne 'COMPLETED' -or
     $status.attemptId -cne $completed[0].attemptId -or $status.verifyGate -cne 'NOT_RUN' -or
     $status.result.kind -cne 'SYNTHETIC_ECHO' -or $status.result.lines[0] -cne 'fixture') {
  throw 'status did not read back committed result'
 }
 $req.idempotencyKey = 'worker-r1'
 $req.risk = 'R1'
 $blockedTask = Submit $req
 $blocked = & pwsh -NoProfile -File $cli work -TaskId $blockedTask.Value.taskId | ConvertFrom-Json
 if ($LASTEXITCODE -ne 3 -or $blocked.error -cne 'WORKER_R0_REQUIRED') { throw 'worker accepted risk R1' }
 'PASS: Worker Owner/project/R0 guards, update preserves legacy DB/config/CLI ACL, concurrent work reuses AttemptId, persistent status result.'
} finally {
 # Only remove the uniquely allocated, absolute fixture directory.
 $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
 if ([IO.Path]::GetDirectoryName($fixture) -ieq $tempRoot.TrimEnd('\') -and
     (Split-Path $fixture -Leaf) -like 'maiw-task-*') {
  Remove-Item -LiteralPath $fixture -Recurse
 }
}
