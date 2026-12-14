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

function Assert-MaiwTextFileRequest($Request) {
    $files = if ($Request.files) { @($Request.files) } elseif ($Request.file) { @($Request.file) } else { @() }
    if ($Request.risk -cne 'R1' -or $Request.requestedScope -isnot [array] -or
        $Request.requestedScope.Count -ne 1 -or $Request.requestedScope[0] -cne 'create-text-file' -or
        $Request.coordinator -isnot [string] -or [string]::IsNullOrWhiteSpace($Request.coordinator) -or
        $Request.coordinator.Length -gt 80 -or $Request.workers -isnot [array] -or
        $Request.workers.Count -ne 1 -or $Request.workers[0] -cne 'PowerShell' -or $Request.costTier -cne 'LOW' -or
        $files.Count -lt 1 -or $files.Count -gt 2 -or
        @($files | Where-Object { $_ -isnot [System.Collections.IDictionary] -or $_.Count -ne 2 -or
            $_.name -isnot [string] -or $_.name -cnotmatch '^[a-z0-9][a-z0-9_-]{0,63}\.(md|txt)\z' -or
            $_.name -match '^(con|prn|aux|nul|com[0-9]|lpt[0-9])\.' -or
            $_.content -isnot [string] -or [string]::IsNullOrWhiteSpace($_.content) -or
            [Text.Encoding]::UTF8.GetByteCount($_.content) -gt 8192 -or
            $_.content -match '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]' }).Count -gt 0 -or
        @($files.name | Group-Object).Where({ $_.Count -gt 1 }).Count) {
        throw 'INVALID_REQUEST'
    }
}

function Assert-MaiwCodeFileRequest($Request) {
    if ($Request.risk -cne 'R1' -or $Request.requestedScope -isnot [array] -or $Request.requestedScope.Count -ne 1 -or
        $Request.coordinator -isnot [string] -or [string]::IsNullOrWhiteSpace($Request.coordinator) -or
        $Request.coordinator.Length -gt 80 -or $Request.workers -isnot [array] -or
        $Request.workers.Count -ne 1 -or $Request.workers[0] -cne 'PowerShell' -or
        $Request.costTier -cne 'LOW' -or $Request.ContainsKey('files') -or
        $Request.requestedScope[0] -cne 'create-js-file' -or $Request.file -isnot [System.Collections.IDictionary] -or
        $Request.file.Count -ne 2 -or $Request.file.name -isnot [string] -or
        $Request.file.name -cnotmatch '^[a-z0-9][a-z0-9_-]{0,63}\.js\z' -or
        $Request.file.name -match '^(con|prn|aux|nul|com[0-9]|lpt[0-9])\.' -or
        $Request.file.content -isnot [string] -or [string]::IsNullOrWhiteSpace($Request.file.content) -or
        [Text.Encoding]::UTF8.GetByteCount($Request.file.content) -gt 8192 -or
        $Request.file.content -match '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]') { throw 'INVALID_REQUEST' }
}

function Invoke-MaiwHtmlR1($Route, [string]$TaskId, [string]$AttemptId, [string]$Scope = 'create-maiw-hello-page', $Request) {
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
    if ($Scope -cnotin @('create-maiw-hello-page','create-sum-page','create-sum-demo','create-text-file','create-js-file')) { throw 'WORKER_SCOPE_INVALID' }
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
    if ($Scope -cin @('create-sum-page','create-sum-demo')) {
        $files = [ordered]@{
            'index.html' = @'
<!doctype html>
<html lang="vi">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Tính tổng hai số | MAIW</title>
  <link rel="stylesheet" href="style.css">
  <script src="script.js" defer></script>
</head>
<body>
  <main class="calculator" aria-labelledby="page-title">
    <h1 id="page-title">Tính tổng hai số</h1>
    <form id="sum-form">
      <label for="first-number">Số thứ nhất</label>
      <input id="first-number" name="firstNumber" type="number" step="any" required>
      <label for="second-number">Số thứ hai</label>
      <input id="second-number" name="secondNumber" type="number" step="any" required>
      <button type="submit">Tính tổng</button>
    </form>
    <p id="result" role="status" aria-live="polite">Nhập hai số rồi bấm “Tính tổng”.</p>
  </main>
</body>
</html>
'@
            'style.css' = @'
:root { font-family: system-ui, sans-serif; color: #1f2937; background: #f3f4f6; }
* { box-sizing: border-box; }
body { display: grid; min-height: 100vh; margin: 0; place-items: center; }
.calculator { width: min(100% - 2rem, 28rem); padding: 2rem; background: white; border: 1px solid #d1d5db; border-radius: 0.75rem; }
h1 { margin-top: 0; }
label { display: block; margin: 1rem 0 0.35rem; font-weight: 600; }
input, button { width: 100%; padding: 0.7rem; font: inherit; }
button { margin-top: 1.25rem; cursor: pointer; }
#result { min-height: 1.5rem; margin-bottom: 0; font-weight: 600; }
'@
            'script.js' = @'
const form = document.getElementById('sum-form');
const result = document.getElementById('result');
form.addEventListener('submit', (event) => {
  event.preventDefault();
  const first = Number(document.getElementById('first-number').value);
  const second = Number(document.getElementById('second-number').value);
  result.textContent = `Kết quả: ${first + second}`;
});
'@
        }
    }
    if ($Scope -ceq 'create-sum-demo') {
        $files = [ordered]@{
            'sum-demo.html' = $files['index.html'].Replace('href="style.css"','href="sum-demo.css"').Replace('src="script.js"','src="sum-demo.js"')
            'sum-demo.css' = $files['style.css']
            'sum-demo.js' = $files['script.js']
        }
    }
    if ($Scope -ceq 'create-text-file') {
        Assert-MaiwTextFileRequest $Request
        $files = [ordered]@{}
        foreach ($file in $(if ($Request.files) { @($Request.files) } else { @($Request.file) })) {
            $files[$file.name] = $file.content
        }
    }
    if ($Scope -ceq 'create-js-file') {
        Assert-MaiwCodeFileRequest $Request
        $files = [ordered]@{ $Request.file.name = $Request.file.content }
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
            $content = $files[$name] -replace '\r\n|\r', "`n"
            if (-not $content.EndsWith("`n")) { $content += "`n" }
            $bytes = [Text.Encoding]::UTF8.GetBytes($content)
            $stream = [IO.File]::Open($path, 'CreateNew', 'Write', 'None')
            $created.Add($path)
            try { $stream.Write($bytes, 0, $bytes.Length) } finally { $stream.Dispose() }
            if ([IO.File]::ReadAllText($path) -cne $content) { throw 'GIT_FIXTURE_TEST_FAILED' }
        }
        $status = Invoke-MaiwFixtureGit $root $statusArgs
        $entries = @($status -split '\r?\n' | Where-Object { $_ })
        $expectedEntries = @($files.Keys | ForEach-Object { "?? $_" })
        if ($entries.Count -ne $expectedEntries.Count -or @($expectedEntries | Where-Object { $_ -cnotin $entries }).Count -gt 0 -or
            (Invoke-MaiwFixtureGit $root ($options + @('rev-parse','--verify','HEAD'))).Trim() -cne $head) {
            throw 'GIT_FIXTURE_TEST_FAILED'
        }
        $checks = @('Detached worktree at approved baseline',"Only $($files.Keys -join ', ') added")
        if ($Scope -ceq 'create-js-file') {
            $node = Get-Command node.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1
            $nodePath = Join-Path $root $Request.file.name
            $savedNodeOptions = $env:NODE_OPTIONS
            try {
                $env:NODE_OPTIONS = $null
                & $node.Source --check $nodePath 2>&1 | Out-Null
                if ($LASTEXITCODE -ne 0) { throw 'GIT_FIXTURE_TEST_FAILED' }
            } finally { $env:NODE_OPTIONS = $savedNodeOptions }
            $checks += 'Node.js syntax check'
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
            checks = $checks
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
