[CmdletBinding(PositionalBinding=$false)]
param(
 [Parameter(Position=0,Mandatory)][ValidateSet('submit','status','work')][string]$Action,
 [string]$TaskId
)
$ErrorActionPreference='Stop'

. "$PSScriptRoot/WorkstationMaiwPilotConfig.ps1"

function Canon($v){if($v -is [System.Collections.IDictionary]){$o=[ordered]@{};foreach($k in ($v.Keys|Sort-Object -CaseSensitive)){$o[$k]=Canon $v[$k]};return $o};if($v -is [array]){return ,@($v|ForEach-Object{Canon $_})};return $v}

function New-MaiwTaskStatus($Task, $Result) {
 $response = [ordered]@{
  schemaVersion = 1
  taskId = $Task.TaskId
  status = 'ACCEPTED'
  reason = $null
  attemptId = $null
  verifyGate = 'NOT_RUN'
  acceptedAtUtc = $Task.AcceptedUtc
  updatedAtUtc = $Task.AcceptedUtc
 }
 if ($Result) {
  $response.status = if ($Result.status) { $Result.status } else { 'COMPLETED' }
  $response.reason = $Result.reason
  $response.attemptId = $Result.attemptId
  $response.updatedAtUtc = $Result.finishedAtUtc
  $response.result = [ordered]@{ kind = $Result.kind; lines = @($Result.lines) }
  if ($Result.coordination) { $response.result.coordination = $Result.coordination }
  if ($Result.evidence) {
   $response.result.evidence = $Result.evidence
   $response.verifyGate = $Result.evidence.outcome
  }
 }
 return $response
}
try {
 $config = Read-PilotConfiguration
 Assert-PilotOwner $config
 $ProjectRef = $config.ProjectRef
 $StorePath = $config.StorePath
 . "$PSScriptRoot/WorkstationTaskStore.ps1"
 . "$PSScriptRoot/WorkstationMaiwGitFixture.ps1"
 $kiloWorker = Join-Path $PSScriptRoot 'WorkstationMaiwKiloPilot.ps1'
 if (Test-Path -LiteralPath $kiloWorker -PathType Leaf) { . $kiloWorker }
 elseif ($config.KiloPilot) { throw 'PILOT_CONFIG_INVALID' }
 $applyWorker = Join-Path $PSScriptRoot 'WorkstationMaiwApply.ps1'
 if (Test-Path -LiteralPath $applyWorker -PathType Leaf) { . $applyWorker }
 $principal=$config.OwnerSid
 if($Action -eq 'submit'){
  $raw=[Console]::In.ReadToEnd();try{$request=ConvertFrom-Json -InputObject $raw -AsHashtable -ErrorAction Stop}catch{throw 'INVALID_REQUEST'}
  $allowedFields = @('schemaVersion','idempotencyKey','projectRef','workspaceRef','baselineSha','briefRef','briefSha256','risk','dataClassification','requestedScope','acceptanceCriteria','parentTaskId','file','files','coordinator','workers','costTier')
  if ($request -isnot [System.Collections.IDictionary] -or @($request.Keys | Where-Object { $_ -cnotin $allowedFields }).Count -gt 0 -or $request.projectRef -isnot [string]) {
   throw 'INVALID_REQUEST'
  }
  if($request.schemaVersion -ne 1 -or -not $request.idempotencyKey -or $request.idempotencyKey.Length -gt 256 -or -not $request.projectRef -or -not $request.workspaceRef -or -not $request.baselineSha -or -not $request.briefRef -or -not $request.briefSha256 -or -not $request.risk -or -not $request.dataClassification -or -not $request.requestedScope -or -not $request.acceptanceCriteria){throw 'INVALID_REQUEST'}
  if($request.projectRef -cne $ProjectRef){throw 'PROJECT_FORBIDDEN'}
  if($request.dataClassification -isnot [string] -or $request.dataClassification -cne 'SYNTHETIC'){throw 'SYNTHETIC_REQUIRED'}
  $scope = @($request.requestedScope)
  if ($scope.Count -eq 1 -and $scope[0] -ceq 'create-js-file') {
   Assert-MaiwCodeFileRequest $request
   if (-not $config.HtmlR1 -or $request.workspaceRef -cne $config.HtmlR1.WorkspaceRef) {
    throw 'WORKER_SCOPE_INVALID'
   }
  } elseif (($scope.Count -eq 1 -and $scope[0] -ceq 'create-text-file') -or $request.ContainsKey('file') -or $request.ContainsKey('files') -or
      $request.ContainsKey('coordinator') -or $request.ContainsKey('workers') -or $request.ContainsKey('costTier')) {
   Assert-MaiwTextFileRequest $request
   if (-not $config.HtmlR1 -or $request.workspaceRef -cne $config.HtmlR1.WorkspaceRef) {
    throw 'WORKER_SCOPE_INVALID'
   }
  }
  $canonical=ConvertTo-Json -InputObject (Canon $request) -Depth 80 -Compress
  $hash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($canonical)))
 }
 else {
  $id = [guid]::Empty
  if (-not [guid]::TryParse($TaskId,[ref]$id)) { throw 'INVALID_TASK_ID' }
  $TaskId = $id.ToString('D')
 }
 $db=Open-MaiwStore $StorePath -ReadOnly:($Action -eq 'status') -Existing:($Action -eq 'work')
 try {
  if($Action -eq 'submit'){$row=Submit-MaiwStoredTask $db $principal $ProjectRef $request.idempotencyKey $hash $canonical;$response=[ordered]@{schemaVersion=1;taskId=$row.TaskId;replayed=$row.Replayed;status='ACCEPTED';attemptId=$null;verifyGate='NOT_RUN';acceptedAtUtc=$row.AcceptedUtc}}
  elseif ($Action -eq 'work') {
   $row = Get-MaiwStoredTask $db $principal $ProjectRef $TaskId
   $request = ConvertFrom-Json $row.Payload -AsHashtable -DateKind String
   if ($request.workspaceRef -is [string] -and $request.workspaceRef -ceq 'synthetic-kilo') {
    if (-not (Get-Command Invoke-MaiwKiloPilot -CommandType Function -ErrorAction SilentlyContinue)) { throw 'KILO_OWNER_APPROVAL_REQUIRED' }
    $run = Invoke-MaiwKiloPilot $db $row $request $config.KiloPilot
    $response = New-MaiwTaskStatus $row $run.Result
   } else {
    $run = Invoke-MaiwSyntheticWork $db $principal $ProjectRef $TaskId $config.ReadOnlyR0 $config.HtmlR1
    $response = New-MaiwTaskStatus $run.Task $run.Result
   }
   $response.replayed = $run.Replayed
  }
  else {
   $row = Get-MaiwStoredTask $db $principal $ProjectRef $TaskId
   $result = if (Get-Command Get-MaiwKiloPilotResult -CommandType Function -ErrorAction SilentlyContinue) {
    Get-MaiwKiloPilotResult $db $row.TaskId
   }
   if (-not $result) { $result = Get-MaiwSyntheticResult $db $row.TaskId }
   $response = New-MaiwTaskStatus $row $result
   if (Get-Command Get-MaiwApplyReceipt -CommandType Function -ErrorAction SilentlyContinue) {
    $receipt = Get-MaiwApplyReceipt $db $row.TaskId
    if ($receipt) { $response.apply = $receipt }
   }
  }
  [Console]::Out.WriteLine((ConvertTo-Json -InputObject $response -Compress -Depth 20 -EscapeHandling EscapeNonAscii));exit 0
 }finally{[void][MaiwSqlite]::sqlite3_close($db)}
}catch{
 $code=$_.Exception.Message.Split(':')[0]
 $exit=if($code -cin @('INVALID_REQUEST','INVALID_TASK_ID')){2}elseif($code -cin @(
  'IDEMPOTENCY_CONFLICT','PROJECT_FORBIDDEN','TASK_NOT_FOUND','OWNER_REQUIRED','SYNTHETIC_REQUIRED',
  'WORKER_R0_REQUIRED','WORKER_SCOPE_INVALID','WORKER_SYNTHETIC_WORKSPACE_REQUIRED','GIT_FIXTURE_BASELINE_MISMATCH',
  'R0_OWNER_APPROVAL_REQUIRED','R0_BASELINE_MISMATCH','R0_WORKSPACE_MISMATCH','R0_SNAPSHOT_CHANGED','R0_GIT_READ_FAILED',
  'R1_OWNER_APPROVAL_REQUIRED','R1_BASELINE_MISMATCH','R1_WORKSPACE_INVALID','R1_FILE_EXISTS','R1_DIRTY_WORKTREE',
  'KILO_OWNER_APPROVAL_REQUIRED','KILO_SCOPE_INVALID'
 )){3}else{4}
 if ($exit -eq 4 -and $code -cnotin @('PILOT_CONFIG_MISSING','PILOT_CONFIG_INVALID','STORE_RETRYABLE','STORE_OPEN_FAILED',
  'STORE_ERROR','GIT_FIXTURE_TIMEOUT','GIT_FIXTURE_FAILED','GIT_FIXTURE_TEST_FAILED')) { $code = 'STORE_ERROR' }
 [Console]::Out.WriteLine((ConvertTo-Json -Compress -InputObject ([ordered]@{schemaVersion=1;error=$code})));exit $exit
}
