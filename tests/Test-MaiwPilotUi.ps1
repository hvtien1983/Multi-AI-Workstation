$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot
$fixture = [IO.Directory]::CreateTempSubdirectory('maiw-ui-').FullName
$uiForm = $null
$driver = $null
try {
    $statePath = Join-Path $fixture '.workstation'
    $null = [IO.Directory]::CreateDirectory($statePath)
    foreach ($name in 'WorkstationMaiwPilotConfig.ps1', 'WorkstationMaiwOwnerApproval.ps1', 'Invoke-MaiwTask.ps1', 'WorkstationTaskStore.ps1', 'WorkstationMaiwGitFixture.ps1') {
        Copy-Item -LiteralPath (Join-Path $repo $name) -Destination $fixture
    }
    $db = Join-Path $statePath 'tasks.db'
    @{
        schemaVersion = 1
        projectRef = 'fixture-ui'
        storePath = $db
        ownerSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $statePath 'maiw-task.local.json') -Encoding utf8

    . (Join-Path $repo 'Start-MaiwPilotUi.ps1') -InstallPath $fixture
    $uiForm = $form
    if (-not $pilot.Config -or $pilot.Config.ProjectRef -cne 'fixture-ui') { throw $logBox.Text }
    $gitFixture.Checked = $true
    $form.ShowInTaskbar = $false
    $form.Opacity = 0
    $test = @{ Phase = 'decline'; Failure = $null; Done = $false }
    $textFixture = 'Xin chào MAIW {thử giao diện}'
    $elapsed = [Diagnostics.Stopwatch]::StartNew()
    $driver = [Windows.Forms.Timer]::new()
    $driver.Interval = 80
    $driver.Add_Tick({
        $approval = [Windows.Forms.Application]::OpenForms |
            Where-Object Text -eq 'Xác nhận Owner' | Select-Object -First 1
        try {
            if ($elapsed.Elapsed.TotalSeconds -gt 30) { throw "UI test timed out in $($test.Phase). $($logBox.Text)" }
            if ($approval) {
                $controls = $approval.Controls[0].Controls[1].Controls
                if ($controls[0].Text -cnotmatch '[A-F0-9]{8}$') { throw 'Confirmation code missing' }
                $challenge = $Matches[0]
                if ($test.Phase -eq 'verify-decline') {
                    $controls[1].Text = if ($challenge -ceq '00000000') { 'FFFFFFFF' } else { '00000000' }
                } else {
                    $controls[1].Text = $challenge
                }
                $controls[2].PerformClick()
                return
            }
            switch ($test.Phase) {
                'decline' {
                    $test.Phase = 'verify-decline'
                    $inputBox.Text = $textFixture
                    $send.PerformClick()
                }
                'verify-decline' {
                    if ((Test-Path -LiteralPath $db) -or $logBox.Text -cnotmatch 'OWNER_DECLINED') {
                        throw 'Incorrect confirmation reached SQLite'
                    }
                    $test.Phase = 'verify-submit'
                    $send.PerformClick()
                }
                'verify-submit' {
                    if ($pilot.Run) { return }
                    if (-not $pilot.LastTaskId -or $logBox.Text -cnotmatch 'submit ACCEPTED') { throw $logBox.Text }
                    $test.TaskId = $pilot.LastTaskId
                    # Clear the remembered ID to test an explicit paste of TaskId.
                    $pilot.LastTaskId = ''
                    $inputBox.Text = $test.TaskId
                    $test.Phase = 'verify-status'
                    $status.PerformClick()
                }
                'verify-status' {
                    if ($pilot.Run) { return }
                    if ($pilot.LastTaskId -cne $test.TaskId -or $logBox.Text -cnotmatch 'status ACCEPTED') { throw $logBox.Text }
                    $test.Phase = 'verify-work'
                    $work.PerformClick()
                }
                'verify-work' {
                    if ($pilot.Run) { return }
                    if ($logBox.Text -cnotmatch 'work COMPLETED' -or $chat.Text -cnotmatch [regex]::Escape("Kết quả giả lập • $textFixture")) {
                        throw $logBox.Text
                    }
                    $test.Phase = 'verify-result'
                    $inputBox.Text = $test.TaskId
                    $status.PerformClick()
                }
                'verify-result' {
                    if ($pilot.Run) { return }
                    if ($logBox.Text -cnotmatch 'status COMPLETED' -or $pilot.LastTaskId -cne $test.TaskId) { throw $logBox.Text }
                    if ([regex]::Matches($chat.Text, '\+status=ready').Count -ne 2 -or
                        [regex]::Matches($logBox.Text, 'Verify Gate PASS').Count -ne 2 -or
                        [regex]::Matches($logBox.Text, 'PASS • git diff --check').Count -ne 2) { throw $logBox.Text }
                    $test.Done = $true
                    $driver.Stop()
                    $form.Close()
                }
            }
        } catch {
            $test.Failure = $_
            $driver.Stop()
            if ($approval) { $approval.Close() }
            if ($pilot.Run) {
                if (-not $pilot.Run.Process.HasExited) { $pilot.Run.Process.Kill($true) }
                $pilot.Run.Process.Dispose()
                $pilot.Run = $null
            }
            $form.Close()
        }
    })
    $driver.Start()
    $null = $form.ShowDialog()
    if ($test.Failure) { throw $test.Failure }
    if (-not $test.Done) { throw 'UI test did not finish' }

    . (Join-Path $repo 'WorkstationTaskStore.ps1')
    $connection = Open-MaiwStore $db -ReadOnly
    try {
        $rows = @(Invoke-MaiwSql $connection 'SELECT task_id, NULL, accepted_utc, payload FROM tasks;' @())
        if ($rows.Count -ne 1 -or $rows[0].TaskId -cne $test.TaskId) { throw 'Expected one task' }
        $payload = ConvertFrom-Json $rows[0].Payload
        if ($payload.requestedScope[0] -cne $textFixture -or $payload.dataClassification -cne 'SYNTHETIC') {
            throw 'Approved draft did not reach the database intact'
        }
        $saved = Get-MaiwSyntheticResult $connection $test.TaskId
        $evidence = $saved.evidence
        $digest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($evidence.diff)))
        if ($evidence.taskId -cne $test.TaskId -or $evidence.attemptId -cne $saved.attemptId -or
            $evidence.baselineSha -cne $payload.baselineSha -or $evidence.diffSha256 -cne $digest) {
            throw 'Stored evidence is not bound to the tested diff'
        }
        "Git evidence: TaskId $($evidence.taskId), AttemptId $($evidence.attemptId), baseline $($evidence.baselineSha), SHA-256 $digest."
    } finally { [void][MaiwSqlite]::sqlite3_close($connection) }
    'PASS: WinForms Owner decline, Unicode submit, status before work, approved work and result lookup.'
} finally {
    if ($driver) { $driver.Dispose() }
    if ($uiForm) {
        $timer.Dispose()
        $uiForm.Dispose()
    }
    $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar)
    if ([IO.Path]::GetDirectoryName($fixture) -ieq $tempRoot -and (Split-Path $fixture -Leaf) -like 'maiw-ui-*') {
        Remove-Item -LiteralPath $fixture -Recurse -ErrorAction Continue
    }
}
