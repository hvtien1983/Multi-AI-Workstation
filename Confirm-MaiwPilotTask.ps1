# Run from an interactive local PowerShell console in the configured Owner account.
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/WorkstationMaiwPilotConfig.ps1"
. "$PSScriptRoot/WorkstationMaiwOwnerApproval.ps1"

try {
    $config = Read-PilotConfiguration
    Assert-PilotOwner $config
    if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected -or
        -not [Environment]::UserInteractive) {
        throw 'LOCAL_CONSOLE_REQUIRED'
    }

    [Console]::WriteLine("Project: $($config.ProjectRef)")
    [Console]::WriteLine('Paste one line of draft JSON, then press Enter:')
    $operation = Read-MaiwPilotDraft ([Console]::ReadLine()) $config.ProjectRef
    if ($operation.Action -ceq 'apply') {
        if (-not $config.KiloPilot.ApplyRepoPath) { throw 'APPLY_NOT_CONFIGURED' }
        [Console]::WriteLine("Workspace: $($config.KiloPilot.ApplyRepoPath)")
        [Console]::WriteLine("Baseline: $($config.KiloPilot.BaselineSha)")
    }
    [Console]::WriteLine($operation.Preview)
    $challenge = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(4))
    [Console]::WriteLine("To approve exactly the operation above, type $challenge and press Enter:")
    if ([Console]::ReadLine() -cne $challenge) {
        throw 'OWNER_DECLINED'
    }
    if ($operation.Action -ceq 'apply') {
        . "$PSScriptRoot/WorkstationTaskStore.ps1"
        . "$PSScriptRoot/WorkstationMaiwGitFixture.ps1"
        . "$PSScriptRoot/WorkstationMaiwKiloPilot.ps1"
        . "$PSScriptRoot/WorkstationMaiwApply.ps1"
        $db = Open-MaiwStore $config.StorePath -Existing
        try {
            $result = Invoke-MaiwApprovedApply $db $config $operation
            [Console]::WriteLine(($result | ConvertTo-Json -Depth 10 -Compress))
        } finally { [void][MaiwSqlite]::sqlite3_close($db) }
        exit 0
    }

    $processInfo = [Diagnostics.ProcessStartInfo]::new((Join-Path $PSHOME 'pwsh.exe'))
    $processInfo.UseShellExecute = $false
    $processInfo.RedirectStandardInput = $true
    $processInfo.StandardInputEncoding = [Text.UTF8Encoding]::new($false)
    $null = $processInfo.Environment.Remove('MAIW_TEST_ABORT_BEFORE_KEY')
    $null = $processInfo.Environment.Remove('MAIW_TEST_ABORT_AFTER_COMMIT')
    foreach ($arg in @('-NoLogo','-NoProfile','-NonInteractive','-File',
        (Join-Path $PSScriptRoot 'Invoke-MaiwTask.ps1'), $operation.Action)) {
        $processInfo.ArgumentList.Add($arg)
    }
    if ($operation.Action -cin @('status','work')) {
        $processInfo.ArgumentList.Add('-TaskId')
        $processInfo.ArgumentList.Add($operation.TaskId)
    }
    $process = [Diagnostics.Process]::Start($processInfo)
    try {
        if ($operation.Action -ceq 'submit') {
            $process.StandardInput.Write($operation.RequestJson)
        }
        $process.StandardInput.Close()
        $process.WaitForExit()
        exit $process.ExitCode
    } finally {
        $process.Dispose()
    }
} catch {
    $code = $_.Exception.Message
    if ($code -cnotin @('PILOT_CONFIG_MISSING','PILOT_CONFIG_INVALID','OWNER_REQUIRED',
        'LOCAL_CONSOLE_REQUIRED','INVALID_DRAFT','PROJECT_FORBIDDEN','SYNTHETIC_REQUIRED','OWNER_DECLINED','TASK_NOT_FOUND',
        'APPLY_NOT_CONFIGURED','APPLY_EVIDENCE_MISMATCH','APPLY_WORKTREE_INVALID','APPLY_BASELINE_MISMATCH',
        'APPLY_WORKTREE_DIRTY','APPLY_ALREADY_RESERVED','APPLY_GIT_CHECK_FAILED','APPLY_VERIFY_FAILED')) {
        $code = 'OWNER_CONSOLE_ERROR'
    }
    [Console]::WriteLine((@{schemaVersion = 1; error = $code} | ConvertTo-Json -Compress))
    exit 4
}
