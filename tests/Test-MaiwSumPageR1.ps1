$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path $PSScriptRoot) 'WorkstationMaiwPilotConfig.ps1')
. (Join-Path (Split-Path $PSScriptRoot) 'WorkstationMaiwGitFixture.ps1')
$fixture = [IO.Directory]::CreateTempSubdirectory('maiw-sum-r1-').FullName
$sourceRoot = Join-Path $fixture 'source'
$root = Join-Path $fixture 'worktree'
try {
    $null = New-Item -ItemType Directory -Path $sourceRoot
    $null = Invoke-MaiwFixtureGit $sourceRoot @('init','--quiet','--template=','--initial-branch=fixture')
    $null = Invoke-MaiwFixtureGit $sourceRoot @('commit','--quiet','--allow-empty','--no-gpg-sign','-m','Sum page baseline')
    $baseline = (Invoke-MaiwFixtureGit $sourceRoot @('rev-parse','HEAD')).Trim()
    $null = Invoke-MaiwFixtureGit $sourceRoot @('worktree','add','--quiet','--detach',$root,$baseline)
    $route = @{ RepoPath = $root; BaselineSha = $baseline }
    $evidence = Invoke-MaiwHtmlR1 $route ([guid]::NewGuid().ToString('D')) ([guid]::NewGuid().ToString('D')) 'create-sum-page'
    $expected = 'index.html','style.css','script.js'
    $status = Invoke-MaiwFixtureGit $root @('--no-optional-locks','status','--porcelain=v1','--untracked-files=all')
    $actual = @($status -split '\r?\n' | Where-Object { $_ } | ForEach-Object { $_.Substring(3) })
    if (($actual | Sort-Object) -join ',' -cne (($expected | Sort-Object) -join ',')) { throw "Unexpected files: $($actual -join ', ')" }
    if ($evidence.outcome -cne 'PASS' -or (($evidence.checks -join '|') -notlike '*Only index.html, style.css, script.js added*')) { throw 'R1 sum evidence failed' }
    if ((Get-Content (Join-Path $root 'script.js') -Raw) -notmatch 'first \+ second') { throw 'Sum behavior missing' }
    'PASS: create-sum-page generated separate HTML, CSS and JavaScript with Verify Gate evidence'
} finally {
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}
