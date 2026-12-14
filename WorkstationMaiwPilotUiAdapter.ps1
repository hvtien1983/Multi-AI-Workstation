function New-MaiwUiDraft {
    param(
        [string]$Action,
        [string]$ProjectRef,
        [string]$Text,
        [string]$IdempotencyKey,
        [switch]$GitFixture
    )

    if ($Action -cin @('status','work')) {
        return @{ action = $Action; taskId = $Text } | ConvertTo-Json -Compress
    }
    if ($Action -cne 'submit' -or [string]::IsNullOrWhiteSpace($Text) -or $Text.Length -gt 2000) {
        throw 'INVALID_DRAFT'
    }

    $briefHash = [Convert]::ToHexString(
        [Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Text))).ToLowerInvariant()
    $workspace = if ($GitFixture) { 'synthetic-git' } else { 'synthetic' }
    $baseline = if ($GitFixture) { $script:MaiwGitFixtureBaseline } else { '6082e623669448e72db03297a64ed031d888b9d0' }
    $criteria = if ($GitFixture) { 'Change sample.txt from status=pending to status=ready and show the checked Git diff' }
                else { 'A synthetic task can be read by its TaskId' }
    @{
        action = 'submit'
        request = [ordered]@{
            schemaVersion = 1
            idempotencyKey = $IdempotencyKey
            projectRef = $ProjectRef
            workspaceRef = $workspace
            baselineSha = $baseline
            briefRef = 'pilot-ui:inline'
            briefSha256 = $briefHash
            risk = 'R0'
            dataClassification = 'SYNTHETIC'
            requestedScope = @($Text)
            acceptanceCriteria = @($criteria)
        }
    } | ConvertTo-Json -Depth 8 -Compress
}

function Start-MaiwUiCli($CliPath, $Operation) {
    $info = [Diagnostics.ProcessStartInfo]::new((Join-Path $PSHOME 'pwsh.exe'))
    $info.WorkingDirectory = $PSHOME
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardInput = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardInputEncoding = [Text.UTF8Encoding]::new($false)
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    $null = $info.Environment.Remove('MAIW_TEST_ABORT_BEFORE_KEY')
    $null = $info.Environment.Remove('MAIW_TEST_ABORT_AFTER_COMMIT')
    foreach ($argument in @('-NoLogo','-NoProfile','-NonInteractive','-File',$CliPath,$Operation.Action)) {
        $info.ArgumentList.Add($argument)
    }
    if ($Operation.Action -cin @('status','work')) {
        $info.ArgumentList.Add('-TaskId')
        $info.ArgumentList.Add($Operation.TaskId)
    }

    $process = [Diagnostics.Process]::Start($info)
    try {
        $result = $process.StandardOutput.ReadToEndAsync()
        $diagnostics = $process.StandardError.ReadToEndAsync()
        $request = if ($Operation.Action -ceq 'submit') { $Operation.RequestJson } else { '' }
        $write = $process.StandardInput.WriteAsync($request)
        [pscustomobject]@{
            Process = $process
            Result = $result
            Diagnostics = $diagnostics
            Write = $write
            Clock = [Diagnostics.Stopwatch]::StartNew()
            InputClosed = $false
            Operation = $Operation
        }
    } catch {
        try { if (-not $process.HasExited) { $process.Kill($true) } }
        finally { $process.Dispose() }
        throw
    }
}

function Receive-MaiwUiCli($Run) {
    if ($Run.Clock.Elapsed.TotalSeconds -ge 20) { throw 'CLI_TIMEOUT' }
    if (-not $Run.InputClosed -and $Run.Write.IsCompleted) {
        $null = $Run.Write.GetAwaiter().GetResult()
        $Run.Process.StandardInput.Close()
        $Run.InputClosed = $true
    }
    if (-not ($Run.Process.HasExited -and $Run.Result.IsCompleted -and $Run.Diagnostics.IsCompleted)) { return }

    try { $reply = ConvertFrom-Json -InputObject $Run.Result.GetAwaiter().GetResult() -AsHashtable -NoEnumerate }
    catch { throw 'CLI_RESPONSE_INVALID' }
    if ($reply -isnot [System.Collections.IDictionary] -or $reply.schemaVersion -ne 1) {
        throw 'CLI_RESPONSE_INVALID'
    }
    if ($Run.Process.ExitCode -ne 0) {
        if ($reply.error -is [string] -and $reply.error -cmatch '^[A-Z][A-Z0-9_]{1,63}$') { throw $reply.error }
        throw 'CLI_FAILED'
    }
    $taskId = [guid]::Empty
    $attemptId = [guid]::Empty
    $action = $Run.Operation.Action
    if ($reply.taskId -isnot [string] -or -not [guid]::TryParseExact($reply.taskId, 'D', [ref]$taskId) -or
        ($action -cne 'submit' -and $reply.taskId -cne $Run.Operation.TaskId) -or
        ($action -cne 'status' -and $reply.replayed -isnot [bool])) {
        throw 'CLI_RESPONSE_INVALID'
    }
    if ($reply.status -ceq 'ACCEPTED' -and $action -cne 'work' -and $null -eq $reply.attemptId -and
        $reply.verifyGate -ceq 'NOT_RUN') {
        return $reply
    }
    if ($reply.status -cne 'COMPLETED' -or $action -ceq 'submit' -or
        $reply.attemptId -isnot [string] -or -not [guid]::TryParseExact($reply.attemptId,'D',[ref]$attemptId) -or
        $reply.result -isnot [System.Collections.IDictionary] -or
        $reply.result.lines -isnot [array] -or -not $reply.result.lines.Count -or
        @($reply.result.lines | Where-Object { $_ -isnot [string] }).Count) {
        throw 'CLI_RESPONSE_INVALID'
    }
    if ($reply.result.kind -ceq 'SYNTHETIC_ECHO' -and $reply.verifyGate -ceq 'NOT_RUN') { return $reply }
    $evidence = $reply.result.evidence
    if ($reply.result.kind -cne 'SYNTHETIC_GIT' -or $reply.verifyGate -cne 'PASS' -or
        $evidence -isnot [System.Collections.IDictionary] -or $evidence.taskId -cne $reply.taskId -or
        $evidence.attemptId -cne $reply.attemptId -or $evidence.baselineSha -cne $script:MaiwGitFixtureBaseline -or
        $evidence.outcome -cne 'PASS' -or $evidence.diff -isnot [string] -or
        $evidence.checks -isnot [array] -or -not $evidence.checks.Count -or
        @($evidence.checks | Where-Object { $_ -isnot [string] }).Count) {
        throw 'CLI_RESPONSE_INVALID'
    }
    $diffHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($evidence.diff)))
    if ($diffHash -cne $evidence.diffSha256) { throw 'CLI_RESPONSE_INVALID' }
    return $reply
}
