$script:MaiwGitFixtureBaseline = 'e03dc1c493419f170860888f2542e9b40aa29359'

function Invoke-MaiwFixtureGit($Root, [string[]]$Arguments, [int]$ExpectedExitCode = 0) {
    $git = (Get-Command git.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    $info = [Diagnostics.ProcessStartInfo]::new($git)
    $info.WorkingDirectory = $Root
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $info.StandardOutputEncoding = [Text.Encoding]::UTF8
    foreach ($key in @($info.Environment.Keys)) {
        if ($key.StartsWith('GIT_', [StringComparison]::OrdinalIgnoreCase)) { $null = $info.Environment.Remove($key) }
    }
    $info.Environment['GIT_CONFIG_NOSYSTEM'] = '1'
    $info.Environment['GIT_CONFIG_GLOBAL'] = 'NUL'
    $info.Environment['GIT_AUTHOR_DATE'] = '2000-01-01T00:00:00Z'
    $info.Environment['GIT_COMMITTER_DATE'] = '2000-01-01T00:00:00Z'
    $info.Environment['LC_ALL'] = 'C'
    $info.Environment['GIT_NO_LAZY_FETCH'] = '1'
    $safeRoot = $Root.Replace('\','/')
    foreach ($argument in @('-c',"safe.directory=$safeRoot",'-c','core.autocrlf=false',
        '-c','user.name=MAIW Fixture','-c','user.email=fixture@example.invalid') + $Arguments) {
        $info.ArgumentList.Add($argument)
    }
    $process = [Diagnostics.Process]::Start($info)
    try {
        $output = $process.StandardOutput.ReadToEndAsync()
        $diagnostics = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit(5000)) { $process.Kill($true); throw 'GIT_FIXTURE_TIMEOUT' }
        $errorText = $diagnostics.GetAwaiter().GetResult()
        if ($process.ExitCode -ne $ExpectedExitCode) { throw "GIT_FIXTURE_FAILED:$errorText" }
        return $output.GetAwaiter().GetResult()
    } finally { $process.Dispose() }
}

function Invoke-MaiwHtmlR1($Route, [string]$TaskId, [string]$AttemptId) {
    $root = Assert-LocalPilotPath $Route.RepoPath
    $options = @('--no-optional-locks','-c','core.fsmonitor=false')
    $gitFile = Assert-LocalPilotPath (Join-Path $root '.git')
    $top = (Invoke-MaiwFixtureGit $root ($options + @('rev-parse','--show-toplevel'))).Trim()
    $branch = (Invoke-MaiwFixtureGit $root ($options + @('branch','--show-current'))).Trim()
    if (-not [IO.File]::Exists($gitFile) -or [IO.Path]::GetFullPath($top) -ine $root -or $branch) {
        throw 'R1_WORKSPACE_INVALID'
    }
    $head = (Invoke-MaiwFixtureGit $root ($options + @('rev-parse','--verify','HEAD'))).Trim()
    if ($head -cne $Route.BaselineSha) { throw 'R1_BASELINE_MISMATCH' }
    $files = [ordered]@{
        'index.html' = @'
<!doctype html>
<html lang="vi">
<head>
  <meta charset="utf-8">
  <title>MAIW</title>
  <script src="test.js" defer></script>
</head>
<body>
  <h1>Xin chào thế giới! Tôi là MAIW.</h1>
  <button id="first-code" type="button">Dòng code đầu tiên</button>
</body>
</html>
'@
        'test.js' = @'
document.getElementById('first-code').addEventListener('click', () => {
  window.alert('Dòng code đầu tiên');
});
'@
    }
    foreach ($name in $files.Keys) {
        $path = Assert-LocalPilotPath (Join-Path $root $name)
        if (Test-Path -LiteralPath $path) { throw 'R1_FILE_EXISTS' }
    }
    $statusArgs = $options + @('status','--porcelain=v1','--untracked-files=all')
    if (Invoke-MaiwFixtureGit $root $statusArgs) { throw 'R1_DIRTY_WORKTREE' }
    $created = [Collections.Generic.List[string]]::new()
    try {
        foreach ($name in $files.Keys) {
            $path = Join-Path $root $name
            $bytes = [Text.Encoding]::UTF8.GetBytes(($files[$name] -replace "`r`n","`n") + "`n")
            $stream = [IO.File]::Open($path, 'CreateNew', 'Write', 'None')
            $created.Add($path)
            try { $stream.Write($bytes, 0, $bytes.Length) } finally { $stream.Dispose() }
        }
        $status = Invoke-MaiwFixtureGit $root $statusArgs
        $entries = @($status -split '\r?\n' | Where-Object { $_ })
        if ($entries.Count -ne 2 -or '?? index.html' -cnotin $entries -or '?? test.js' -cnotin $entries -or
            (Invoke-MaiwFixtureGit $root ($options + @('rev-parse','--verify','HEAD'))).Trim() -cne $head) {
            throw 'GIT_FIXTURE_TEST_FAILED'
        }
        $diff = foreach ($name in $files.Keys) {
            Invoke-MaiwFixtureGit $root ($options + @('diff','--no-index','--no-ext-diff','--no-textconv','--no-color','--','/dev/null',$name)) 1
        }
        $patch = $diff -join ''
        return [ordered]@{
            taskId = $TaskId
            attemptId = $AttemptId
            baselineSha = $head
            diff = $patch
            diffSha256 = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($patch)))
            checks = @('Detached worktree at approved baseline','Only index.html and test.js added')
            outcome = 'PASS'
        }
    } catch {
        foreach ($path in $created) { [IO.File]::Delete($path) }
        throw
    }
}

function Invoke-MaiwReadOnlyR0($Route, [string]$TaskId, [string]$AttemptId) {
    $root = $Route.RepoPath
    $options = @('--no-optional-locks','-c','core.fsmonitor=false','-c','core.untrackedCache=false')
    try {
        $top = (Invoke-MaiwFixtureGit $root ($options + @('rev-parse','--show-toplevel'))).Trim()
        if ([IO.Path]::GetFullPath($top) -ine $root) { throw 'R0_WORKSPACE_MISMATCH' }
        $before = $null
        for ($i = 0; $i -lt 2; $i++) {
            $head = (Invoke-MaiwFixtureGit $root ($options + @('rev-parse','--verify','HEAD'))).Trim()
            if ($head -cne $Route.BaselineSha) {
                if ($i -gt 0) { throw 'R0_SNAPSHOT_CHANGED' }
                throw 'R0_BASELINE_MISMATCH'
            }
            $branch = (Invoke-MaiwFixtureGit $root ($options + @('branch','--show-current'))).Trim()
            $status = Invoke-MaiwFixtureGit $root ($options + @('status','--porcelain=v1','--untracked-files=all','--ignore-submodules=all'))
            if ($i -eq 0) {
                $before = @{ branch = $branch; status = $status }
            } elseif ($branch -cne $before.branch -or $status -cne $before.status) {
                throw 'R0_SNAPSHOT_CHANGED'
            }
        }
    } catch {
        if ($_.Exception.Message -clike 'R0_*') { throw }
        throw 'R0_GIT_READ_FAILED'
    }
    return [ordered]@{
        taskId = $TaskId
        attemptId = $AttemptId
        baselineSha = $head
        branch = $branch
        gitStatus = $status
        diffId = $null
        providerInvocations = 0
        executorInvocations = 0
        outcome = 'PASS'
    }
}

function Invoke-MaiwGitFixture([string]$TaskId, [string]$AttemptId, [string]$Baseline) {
    $root = [IO.Directory]::CreateTempSubdirectory('maiw-git-fixture-').FullName
    try {
        $null = Invoke-MaiwFixtureGit $root @('init','--quiet','--template=','--object-format=sha1','--initial-branch=fixture')
        $file = Join-Path $root 'sample.txt'
        [IO.File]::WriteAllText($file, "status=pending`n")
        $null = Invoke-MaiwFixtureGit $root @('add','--','sample.txt')
        $null = Invoke-MaiwFixtureGit $root @('commit','--quiet','--no-gpg-sign','-m','Synthetic baseline')
        $head = (Invoke-MaiwFixtureGit $root @('rev-parse','HEAD')).Trim()
        if ($head -cne $Baseline) { throw "GIT_FIXTURE_BASELINE_MISMATCH:$head" }

        [IO.File]::WriteAllText($file, "status=ready`n")
        $diffArgs = @('diff','--no-ext-diff','--no-textconv','--no-color','--full-index','HEAD','--','sample.txt')
        $diff = Invoke-MaiwFixtureGit $root $diffArgs
        $null = Invoke-MaiwFixtureGit $root @('diff','--check','HEAD','--','sample.txt')
        if ([IO.File]::ReadAllText($file) -cne "status=ready`n" -or
            $diff -cnotmatch '(?m)^-status=pending\r?$' -or $diff -cnotmatch '(?m)^\+status=ready\r?$' -or
            (Invoke-MaiwFixtureGit $root $diffArgs) -cne $diff) { throw 'GIT_FIXTURE_TEST_FAILED' }
        return [ordered]@{
            taskId = $TaskId
            attemptId = $AttemptId
            baselineSha = $head
            diff = $diff
            diffSha256 = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($diff)))
            checks = @('git diff --check HEAD -- sample.txt','sample.txt = status=ready','Diff unchanged after checks')
            outcome = 'PASS'
        }
    } finally {
        $temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
        if ([IO.Path]::GetDirectoryName($root) -ieq $temp -and (Split-Path $root -Leaf) -like 'maiw-git-fixture-*') {
            Remove-Item -LiteralPath $root -Recurse -Force
        }
    }
}
