function Get-MaiwKiloPilotResult([IntPtr]$Db, [string]$TaskId) {
    $table = Invoke-MaiwSql $Db "SELECT name,NULL,NULL,NULL FROM sqlite_master WHERE type='table' AND name='kilo_attempts';" @()
    if (-not $table) { return }
    $row = Invoke-MaiwSql $Db 'SELECT task_id,NULL,NULL,result FROM kilo_attempts WHERE task_id=?;' @($TaskId)
    if (-not $row) { return }
    $result = ConvertFrom-Json $row.Payload -AsHashtable -DateKind String
    if ($result.status -ceq 'RUNNING' -and [DateTimeOffset]::UtcNow -ge [DateTimeOffset]::Parse($result.deadline)) {
        $result.status = 'UNKNOWN'
        $result.reason = 'KILO_ATTEMPT_UNRESOLVED'
    }
    return $result
}

function Invoke-MaiwKiloPilot([IntPtr]$Db, $Task, $Request, $Route) {
    $id = $Task.TaskId
    $null = Invoke-MaiwSql $Db 'BEGIN IMMEDIATE;' @()
    try {
        $result = Get-MaiwKiloPilotResult $Db $id
        if ($result) {
            $null = Invoke-MaiwSql $Db 'COMMIT;' @()
            return @{ Result = $result; Replayed = $true }
        }
        if (-not $Route -or $Route.ApprovedTaskId -cne $id) { throw 'KILO_OWNER_APPROVAL_REQUIRED' }
        if ($Request.risk -cne 'R1' -or $Request.dataClassification -cne 'SYNTHETIC' -or
            $Request.requestedScope -isnot [array] -or $Request.requestedScope.Count -ne 1 -or
            $Request.requestedScope[0] -cne 'draft-hello-js' -or $Request.baselineSha -cne $Route.BaselineSha) {
            throw 'KILO_SCOPE_INVALID'
        }
        $attempt = [guid]::NewGuid().ToString('D')
        $now = [DateTimeOffset]::UtcNow
        $result = [ordered]@{
            attemptId = $attempt; status = 'RUNNING'; reason = $null
            deadline = $now.AddSeconds(330).ToString('o'); finishedAtUtc = $now.ToString('o')
            kind = 'KILO_SYNTHETIC'; lines = @()
            coordination = @{
                worker = 'Kilo'; route = 'kilo/kilo-auto/free'; dataClassification = 'SYNTHETIC'
                providerInvocations = 'UNKNOWN'; model = 'UNKNOWN'; usage = 'UNKNOWN'
            }
        }
        $null = Invoke-MaiwSql $Db 'CREATE TABLE IF NOT EXISTS kilo_attempts(task_id TEXT PRIMARY KEY REFERENCES tasks(task_id), result TEXT NOT NULL);' @()
        $json = ConvertTo-Json -InputObject $result -Depth 10 -Compress
        $null = Invoke-MaiwSql $Db 'INSERT INTO kilo_attempts(task_id,result) VALUES(?,?);' @($id,$json)
        $null = Invoke-MaiwSql $Db 'COMMIT;' @()
    } catch {
        $null = Invoke-MaiwSql $Db 'ROLLBACK;' @()
        throw
    }

    try {
        $bridge = Join-Path $PSScriptRoot 'Invoke-WorkstationAgent.ps1'
        $reply = & $bridge -Provider Kilo -Mode CONSULT -DataClassification SYNTHETIC -PreflightPath $Route.PreflightPath `
            -TimeoutSeconds 300 -OutputConstraints @{MaxWords=80} -AsResult `
            -Task 'Write only JavaScript defining function hello() that returns the exact string "Xin chao MAIW".'
        if ($reply.Started -eq $true) { $result.coordination.providerInvocations = 1 }
        $source = ([string]$reply.Reply).Trim()
        if ($reply.Started -ne $true -or $reply.ExecutionStatus -cne 'PASS' -or $reply.ValidationStatus -cne 'PASS' -or
            $source -cnotmatch '\Afunction\s+hello\s*\(\s*\)\s*\{\s*return\s+(?:"Xin chao MAIW"|''Xin chao MAIW'')\s*;?\s*\}\s*;?\z' -or
            $source -match '[\r\n]') {
            $result.status = 'FAILED'
            $result.reason = 'KILO_OUTPUT_REJECTED'
        } else {
            $diff = "diff --git a/hello.js b/hello.js`nnew file mode 100644`n--- /dev/null`n+++ b/hello.js`n@@ -0,0 +1 @@`n+$source`n"
            $result.status = 'COMPLETED'
            $result.lines = @($source)
            $result.evidence = @{
                taskId = $id; attemptId = $attempt; baselineSha = $Route.BaselineSha
                diff = $diff
                diffSha256 = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($diff)))
                checks = @('Reply matches the permitted hello.js function grammar')
                outcome = 'PASS'
            }
        }
    } catch {
        $fault = $_.Exception.Data
        if ($fault['Started'] -eq $true) { $result.coordination.providerInvocations = 1 }
        if ($fault['Started'] -eq $false) { $result.coordination.providerInvocations = 0 }
        $result.status = switch ($fault['ExecutionStatus']) {
            'BLOCKED' { 'BLOCKED' }
            'TIMEOUT' { 'TIMEOUT' }
            'CANCELLED' { 'CANCELLED' }
            default { if ($result.coordination.providerInvocations -eq 'UNKNOWN') { 'UNKNOWN' } else { 'FAILED' } }
        }
        $result.reason = "KILO_$($result.status)"
    }
    $result.finishedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
    $json = ConvertTo-Json -InputObject $result -Depth 10 -Compress
    $null = Invoke-MaiwSql $Db 'UPDATE kilo_attempts SET result=? WHERE task_id=?;' @($json,$id)
    return @{ Result = $result; Replayed = $false }
}
