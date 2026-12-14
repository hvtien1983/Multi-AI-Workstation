if (-not ('MaiwSqlite' -as [type])) {
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class MaiwSqlite {
 [DllImport("winsqlite3.dll", CallingConvention=CallingConvention.Cdecl)] public static extern int sqlite3_open_v2(byte[] filename, out IntPtr db, int flags, IntPtr vfs);
 [DllImport("winsqlite3.dll", CallingConvention=CallingConvention.Cdecl)] public static extern int sqlite3_close(IntPtr db);
 [DllImport("winsqlite3.dll", CallingConvention=CallingConvention.Cdecl)] public static extern int sqlite3_busy_timeout(IntPtr db, int ms);
 [DllImport("winsqlite3.dll", CallingConvention=CallingConvention.Cdecl)] public static extern int sqlite3_exec(IntPtr db, byte[] sql, IntPtr callback, IntPtr arg, out IntPtr error);
 [DllImport("winsqlite3.dll", CallingConvention=CallingConvention.Cdecl)] public static extern int sqlite3_prepare_v2(IntPtr db, byte[] sql, int n, out IntPtr stmt, IntPtr tail);
 [DllImport("winsqlite3.dll", CallingConvention=CallingConvention.Cdecl)] public static extern int sqlite3_bind_text(IntPtr stmt, int index, byte[] value, int n, IntPtr destructor);
 [DllImport("winsqlite3.dll", CallingConvention=CallingConvention.Cdecl)] public static extern int sqlite3_step(IntPtr stmt);
 [DllImport("winsqlite3.dll", CallingConvention=CallingConvention.Cdecl)] public static extern int sqlite3_finalize(IntPtr stmt);
 [DllImport("winsqlite3.dll", CallingConvention=CallingConvention.Cdecl)] public static extern int sqlite3_changes(IntPtr db);
 [DllImport("winsqlite3.dll", CallingConvention=CallingConvention.Cdecl)] public static extern IntPtr sqlite3_column_text(IntPtr stmt, int index);
 [DllImport("winsqlite3.dll", CallingConvention=CallingConvention.Cdecl)] public static extern IntPtr sqlite3_errmsg(IntPtr db);
 public static byte[] Utf8(string s) { var b=Encoding.UTF8.GetBytes(s); var z=new byte[b.Length+1]; Array.Copy(b,z,b.Length); return z; }
 public static string Column(IntPtr stmt,int i) { var p=sqlite3_column_text(stmt,i); if(p==IntPtr.Zero)return null; int n=0; while(Marshal.ReadByte(p,n)!=0)n++; var b=new byte[n]; Marshal.Copy(p,b,0,n); return Encoding.UTF8.GetString(b); }
 public static string Error(IntPtr db) { return Marshal.PtrToStringUTF8(sqlite3_errmsg(db)); }
}
'@
}
function Open-MaiwStore([string]$Path,[switch]$ReadOnly,[switch]$Existing) {
 $full=[IO.Path]::GetFullPath($Path); $parent=[IO.Path]::GetDirectoryName($full)
 if (($ReadOnly -or $Existing) -and -not [IO.File]::Exists($full)) {throw 'TASK_NOT_FOUND'}
 if (-not ($ReadOnly -or $Existing) -and -not [IO.Directory]::Exists($parent)) { [void][IO.Directory]::CreateDirectory($parent) }
 $db=[IntPtr]::Zero; $flags=if($ReadOnly){1}elseif($Existing){2}else{6}; $rc=[MaiwSqlite]::sqlite3_open_v2([MaiwSqlite]::Utf8($full),[ref]$db,$flags,[IntPtr]::Zero)
 if($rc -ne 0){
  if ($db -ne [IntPtr]::Zero) { [void][MaiwSqlite]::sqlite3_close($db) }
  throw "STORE_OPEN_FAILED:$rc"
 }
 [void][MaiwSqlite]::sqlite3_busy_timeout($db,1500)
 try { if(-not ($ReadOnly -or $Existing)){Invoke-MaiwSql $db 'CREATE TABLE IF NOT EXISTS tasks(task_id TEXT PRIMARY KEY, principal TEXT NOT NULL, project TEXT NOT NULL, accepted_utc TEXT NOT NULL, payload TEXT NOT NULL);' @() | Out-Null; Invoke-MaiwSql $db 'CREATE TABLE IF NOT EXISTS idempotency(principal TEXT NOT NULL, project TEXT NOT NULL, idem_key TEXT NOT NULL, fingerprint TEXT NOT NULL, task_id TEXT NOT NULL REFERENCES tasks(task_id), PRIMARY KEY(principal,project,idem_key));' @() | Out-Null}; return $db }
 catch { [void][MaiwSqlite]::sqlite3_close($db); throw }
}
function Invoke-MaiwSql([IntPtr]$Db,[string]$Sql,[string[]]$Values) {
 $stmt=[IntPtr]::Zero; $rc=[MaiwSqlite]::sqlite3_prepare_v2($Db,[MaiwSqlite]::Utf8($Sql),-1,[ref]$stmt,[IntPtr]::Zero)
 if($rc -eq 5){throw 'STORE_RETRYABLE'};if($rc -ne 0){throw "STORE_ERROR:$rc $([MaiwSqlite]::Error($Db))"}
 try {
  for($i=0;$i -lt $Values.Count;$i++){ $v=[MaiwSqlite]::Utf8($Values[$i]);$rc=[MaiwSqlite]::sqlite3_bind_text($stmt,$i+1,$v,$v.Length-1,[IntPtr](-1));if($rc -ne 0){throw "STORE_ERROR:$rc"} }
  $rows=@();while(($rc=[MaiwSqlite]::sqlite3_step($stmt)) -eq 100){$rows+=,[pscustomobject]@{TaskId=[MaiwSqlite]::Column($stmt,0);Fingerprint=[MaiwSqlite]::Column($stmt,1);AcceptedUtc=[MaiwSqlite]::Column($stmt,2);Payload=[MaiwSqlite]::Column($stmt,3)}}
  if($rc -eq 5){throw 'STORE_RETRYABLE'};if($rc -ne 101){throw "STORE_ERROR:$rc $([MaiwSqlite]::Error($Db))"};return $rows
 } finally {[void][MaiwSqlite]::sqlite3_finalize($stmt)}
}
function Submit-MaiwStoredTask([IntPtr]$Db,[string]$Principal,[string]$Project,[string]$Key,[string]$Fingerprint,[string]$Payload) {
 $id=[guid]::NewGuid().ToString('D');$utc=[DateTime]::UtcNow.ToString('o')
 $null=Invoke-MaiwSql $Db 'BEGIN IMMEDIATE;' @()
 try {
  $rows=Invoke-MaiwSql $Db 'SELECT i.task_id,i.fingerprint,t.accepted_utc,t.payload FROM idempotency i JOIN tasks t ON t.task_id=i.task_id WHERE i.principal=? AND i.project=? AND i.idem_key=?;' @($Principal,$Project,$Key)
  if($rows.Count -eq 1){if($rows[0].Fingerprint -cne $Fingerprint){throw 'IDEMPOTENCY_CONFLICT'};$result=[pscustomobject]@{TaskId=$rows[0].TaskId;Replayed=$true;AcceptedUtc=$rows[0].AcceptedUtc}}
  else {
   $null=Invoke-MaiwSql $Db 'INSERT INTO tasks VALUES(?,?,?,?,?);' @($id,$Principal,$Project,$utc,$Payload)
   if($env:MAIW_TEST_ABORT_BEFORE_KEY -eq '1'){[Environment]::Exit(91)}
   $null=Invoke-MaiwSql $Db 'INSERT INTO idempotency VALUES(?,?,?,?,?);' @($Principal,$Project,$Key,$Fingerprint,$id)
   $result=[pscustomobject]@{TaskId=$id;Replayed=$false;AcceptedUtc=$utc}
  }
  $null=Invoke-MaiwSql $Db 'COMMIT;' @()
  if($env:MAIW_TEST_ABORT_AFTER_COMMIT -eq '1'){[Environment]::Exit(92)}
  return $result
 } catch {$null=Invoke-MaiwSql $Db 'ROLLBACK;' @();throw}
}
function Get-MaiwStoredTask([IntPtr]$Db,[string]$Principal,[string]$Project,[string]$TaskId) {
 $rows=Invoke-MaiwSql $Db 'SELECT task_id,NULL,accepted_utc,payload FROM tasks WHERE principal=? AND project=? AND task_id=?;' @($Principal,$Project,$TaskId)
 if($rows.Count -ne 1){throw 'TASK_NOT_FOUND'};return $rows[0]
}

function Get-MaiwSyntheticResult([IntPtr]$Db, [string]$TaskId) {
    # A read-only lookup must also work before the first worker run on a v1 DB.
    $table = Invoke-MaiwSql $Db "SELECT name,NULL,NULL,NULL FROM sqlite_master WHERE type='table' AND name='synthetic_results';" @()
    if (-not $table) { return }
    $row = Invoke-MaiwSql $Db 'SELECT task_id,NULL,NULL,result FROM synthetic_results WHERE task_id=?;' @($TaskId)
    if ($row) { ConvertFrom-Json -InputObject $row.Payload -AsHashtable -DateKind String }
}

function Invoke-MaiwSyntheticWork([IntPtr]$Db, [string]$Principal, [string]$Project, [string]$TaskId, $ReadOnlyR0, $HtmlR1) {
    # Only a committed result is durable. The Git fixture uses a private temporary repo.
    $null = Invoke-MaiwSql $Db 'BEGIN IMMEDIATE;' @()
    try {
        $task = Get-MaiwStoredTask $Db $Principal $Project $TaskId
        $request = ConvertFrom-Json -InputObject $task.Payload -AsHashtable -DateKind String
        if ($request.dataClassification -isnot [string] -or $request.dataClassification -cne 'SYNTHETIC') {
            throw 'SYNTHETIC_REQUIRED'
        }
        $isReadOnlyR0 = $ReadOnlyR0 -and $request.workspaceRef -is [string] -and
            $request.workspaceRef -ceq $ReadOnlyR0.WorkspaceRef
        $isHtmlR1 = $HtmlR1 -and $request.workspaceRef -is [string] -and $request.workspaceRef -ceq $HtmlR1.WorkspaceRef
        if (-not $isHtmlR1 -and ('create-text-file' -cin @($request.requestedScope) -or
            'create-js-file' -cin @($request.requestedScope))) {
            throw 'WORKER_SCOPE_INVALID'
        }
        if (-not $isReadOnlyR0 -and -not $isHtmlR1 -and ($request.workspaceRef -isnot [string] -or $request.workspaceRef -cnotin @('synthetic','synthetic-git'))) {
            throw 'WORKER_SYNTHETIC_WORKSPACE_REQUIRED'
        }
        $requiredRisk = if ($isHtmlR1) { 'R1' } else { 'R0' }
        if ($request.risk -isnot [string] -or $request.risk -cne $requiredRisk) {
            if ($isHtmlR1) { throw 'WORKER_SCOPE_INVALID' }
            throw 'WORKER_R0_REQUIRED'
        }
        if ($request.requestedScope -isnot [array] -or -not $request.requestedScope.Count -or
            @($request.requestedScope | Where-Object { $_ -isnot [string] -or [string]::IsNullOrWhiteSpace($_) }).Count) {
            throw 'WORKER_SCOPE_INVALID'
        }
        if ($isReadOnlyR0) {
            if ($TaskId -cne $ReadOnlyR0.ApprovedTaskId) { throw 'R0_OWNER_APPROVAL_REQUIRED' }
            if ($request.requestedScope.Count -ne 1 -or $request.requestedScope[0] -cne 'git-status') {
                throw 'WORKER_SCOPE_INVALID'
            }
            if ($request.baselineSha -isnot [string] -or $request.baselineSha -cne $ReadOnlyR0.BaselineSha) {
                throw 'R0_BASELINE_MISMATCH'
            }
        }
        if ($isHtmlR1) {
            if ($TaskId -cne $HtmlR1.ApprovedTaskId) { throw 'R1_OWNER_APPROVAL_REQUIRED' }
            if ($request.requestedScope.Count -ne 1 -or $request.requestedScope[0] -cnotin @('create-maiw-hello-page','create-sum-page','create-sum-demo','create-text-file','create-js-file')) {
                throw 'WORKER_SCOPE_INVALID'
            }
            if ($request.baselineSha -isnot [string] -or $request.baselineSha -cne $HtmlR1.BaselineSha) {
                throw 'R1_BASELINE_MISMATCH'
            }
        }

        $result = Get-MaiwSyntheticResult $Db $TaskId
        $replayed = $null -ne $result
        if (-not $replayed) {
            $result = [ordered]@{
                attemptId = [guid]::NewGuid().ToString('D')
                kind = 'SYNTHETIC_ECHO'
                lines = @($request.requestedScope)
            }
            if ($isHtmlR1) {
                $result.kind = 'R1_HTML_PAGE'
                $result.evidence = Invoke-MaiwHtmlR1 $HtmlR1 $TaskId $result.attemptId $request.requestedScope[0] $request
                if ($request.requestedScope[0] -ceq 'create-text-file') {
                    $result.kind = 'R1_TEXT_FILE'
                    $result.coordination = @{coordinator=$request.coordinator; worker=$request.workers[0]; costTier=$request.costTier; providerInvocations=0}
                }
                if ($request.requestedScope[0] -ceq 'create-js-file') {
                    $result.kind = 'R1_JS_FILE'
                    $result.coordination = @{coordinator=$request.coordinator; worker=$request.workers[0]; costTier=$request.costTier; providerInvocations=0}
                }
            } elseif ($isReadOnlyR0) {
                $result.kind = 'R0_GIT_STATUS'
                $result.evidence = Invoke-MaiwReadOnlyR0 $ReadOnlyR0 $TaskId $result.attemptId
            } elseif ($request.workspaceRef -ceq 'synthetic-git') {
                if ($request.baselineSha -isnot [string] -or $request.baselineSha -cne $script:MaiwGitFixtureBaseline) {
                    throw 'GIT_FIXTURE_BASELINE_MISMATCH'
                }
                $result.kind = 'SYNTHETIC_GIT'
                $result.evidence = Invoke-MaiwGitFixture $TaskId $result.attemptId $request.baselineSha
            }
            $result.finishedAtUtc = [DateTime]::UtcNow.ToString('o')
            $json = ConvertTo-Json -InputObject $result -Depth 8 -Compress -EscapeHandling EscapeNonAscii
            $null = Invoke-MaiwSql $Db 'CREATE TABLE IF NOT EXISTS synthetic_results(task_id TEXT PRIMARY KEY REFERENCES tasks(task_id), result TEXT NOT NULL);' @()
            $null = Invoke-MaiwSql $Db 'INSERT INTO synthetic_results(task_id,result) VALUES(?,?);' @($TaskId,$json)
        }
        $null = Invoke-MaiwSql $Db 'COMMIT;' @()
        return @{ Task = $task; Result = $result; Replayed = $replayed }
    } catch {
        $null = Invoke-MaiwSql $Db 'ROLLBACK;' @()
        throw
    }
}
