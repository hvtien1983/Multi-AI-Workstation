function Get-MaiwApplyReceipt([IntPtr]$Db, [string]$TaskId) {
    $table = Invoke-MaiwSql $Db "SELECT name,NULL,NULL,NULL FROM sqlite_master WHERE type='table' AND name='kilo_applies';" @()
    if (-not $table) { return }
    $row = Invoke-MaiwSql $Db 'SELECT task_id,NULL,NULL,receipt FROM kilo_applies WHERE task_id=?;' @($TaskId)
    if ($row) { ConvertFrom-Json $row.Payload -AsHashtable -DateKind String }
}

function Invoke-MaiwApprovedApply([IntPtr]$Db, $Config, $Operation) {
    $route = $Config.KiloPilot
    if (-not $route.ApplyRepoPath) { throw 'APPLY_NOT_CONFIGURED' }
    $root = Assert-LocalPilotPath $route.ApplyRepoPath
    $id = $Operation.TaskId
    $null = Get-MaiwStoredTask $Db $Config.OwnerSid $Config.ProjectRef $id
    $result = Get-MaiwKiloPilotResult $Db $id
    if (-not $result -or $result.lines.Count -ne 1) { throw 'APPLY_EVIDENCE_MISMATCH' }
    $evidence = $result.evidence
    $source = [string]$result.lines[0]
    if ($result.status -cne 'COMPLETED' -or $result.kind -cne 'KILO_SYNTHETIC' -or $evidence.outcome -cne 'PASS' -or
        $evidence.taskId -cne $id -or $result.attemptId -cne $Operation.AttemptId -or
        $evidence.attemptId -cne $Operation.AttemptId -or $evidence.baselineSha -cne $route.BaselineSha -or
        $evidence.diffSha256 -cne $Operation.DiffSha256 -or
        $source -cnotmatch '\Afunction[ \t]+hello[ \t]*\([ \t]*\)[ \t]*\{[ \t]*return[ \t]+(?:"Xin chao MAIW"|''Xin chao MAIW'')[ \t]*;?[ \t]*\}[ \t]*;?\z') {
        throw 'APPLY_EVIDENCE_MISMATCH'
    }
    $expectedPatch = "diff --git a/hello.js b/hello.js`nnew file mode 100644`n--- /dev/null`n+++ b/hello.js`n@@ -0,0 +1 @@`n+$source`n"
    $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($expectedPatch)))
    if ($evidence.diff -cne $expectedPatch -or $hash -cne $Operation.DiffSha256) { throw 'APPLY_EVIDENCE_MISMATCH' }
    $options = @('--no-optional-locks','-c','core.fsmonitor=false')
    $null = Invoke-MaiwSql $Db 'BEGIN IMMEDIATE;' @()
    try {
        $previous = Get-MaiwApplyReceipt $Db $id
        if ($previous) {
            if ($previous.attemptId -cne $Operation.AttemptId -or $previous.diffSha256 -cne $hash -or
                $previous.worktree -ine $root -or $previous.baselineSha -cne $route.BaselineSha) { throw 'APPLY_EVIDENCE_MISMATCH' }
            if ($previous.status -cne 'APPLIED') { throw 'APPLY_ALREADY_RESERVED' }
            $null = Invoke-MaiwSql $Db 'COMMIT;' @()
            $previous.replayed = $true
            return $previous
        }
        $gitFile = Assert-LocalPilotPath (Join-Path $root '.git')
        if (-not [IO.File]::Exists($gitFile)) { throw 'APPLY_WORKTREE_INVALID' }
        $top = (Invoke-MaiwFixtureGit $root ($options + @('rev-parse','--show-toplevel'))).Trim()
        $branch = (Invoke-MaiwFixtureGit $root ($options + @('branch','--show-current'))).Trim()
        if ([IO.Path]::GetFullPath($top) -ine $root -or $branch) { throw 'APPLY_WORKTREE_INVALID' }
        $head = (Invoke-MaiwFixtureGit $root ($options + @('rev-parse','HEAD'))).Trim()
        if ($head -cne $route.BaselineSha) { throw 'APPLY_BASELINE_MISMATCH' }
        $file = Assert-LocalPilotPath (Join-Path $root 'hello.js')
        $statusArgs = $options + @('status','--porcelain=v1','--untracked-files=all')
        if ((Test-Path -LiteralPath $file) -or (Invoke-MaiwFixtureGit $root $statusArgs)) { throw 'APPLY_WORKTREE_DIRTY' }
        $receipt = [ordered]@{
            schemaVersion=1; taskId=$id; attemptId=$Operation.AttemptId; diffSha256=$hash
            baselineSha=$head; worktree=$root; status='RESERVED'; verifyGate='NOT_RUN'; replayed=$false
        }
        $null = Invoke-MaiwSql $Db 'CREATE TABLE IF NOT EXISTS kilo_applies(task_id TEXT PRIMARY KEY REFERENCES tasks(task_id), receipt TEXT NOT NULL);' @()
        $json = ConvertTo-Json -InputObject $receipt -Compress
        $null = Invoke-MaiwSql $Db 'INSERT INTO kilo_applies(task_id,receipt) VALUES(?,?);' @($id,$json)
        $null = Invoke-MaiwSql $Db 'COMMIT;' @()
    } catch {
        $null = Invoke-MaiwSql $Db 'ROLLBACK;' @()
        throw
    }

    $patchFile = [IO.Path]::GetTempFileName()
    try {
        [IO.File]::WriteAllText($patchFile,$expectedPatch,[Text.UTF8Encoding]::new($false))
        try {
            $null = Invoke-MaiwFixtureGit $root ($options + @('apply','--check','--whitespace=error',$patchFile))
            $null = Invoke-MaiwFixtureGit $root ($options + @('apply','--whitespace=error',$patchFile))
        } catch { throw 'APPLY_GIT_CHECK_FAILED' }
        if ([IO.File]::ReadAllText($file) -cne "$source`n" -or
            (Invoke-MaiwFixtureGit $root $statusArgs).Trim() -cne '?? hello.js' -or
            (Invoke-MaiwFixtureGit $root ($options + @('rev-parse','HEAD'))).Trim() -cne $head) { throw 'APPLY_VERIFY_FAILED' }
        $receipt.status = 'APPLIED'
        $receipt.verifyGate = 'PASS'
        $receipt.checks = @('git apply --check','Only hello.js added','File content matches approved diff','HEAD unchanged')
        $json = ConvertTo-Json -InputObject $receipt -Compress -Depth 8
        $null = Invoke-MaiwSql $Db 'UPDATE kilo_applies SET receipt=? WHERE task_id=?;' @($json,$id)
        return $receipt
    } finally { [IO.File]::Delete($patchFile) }
}
