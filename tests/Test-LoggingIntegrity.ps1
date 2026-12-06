#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('workstation-fix001-' + [guid]::NewGuid())
$null = [IO.Directory]::CreateDirectory($fixture)
$oldPath = $env:Path
$oldEncoding = [Console]::OutputEncoding
$node = (Get-Command node.exe -CommandType Application | Select-Object -First 1).Source
$utf8 = [Text.UTF8Encoding]::new($false, $true)

function Assert-Check([bool] $Condition, [string] $Description) {
    if (-not $Condition) { throw "FAIL: $Description" }
}

try {
    Copy-Item -LiteralPath (Join-Path $root 'Invoke-WorkstationAgent.ps1') -Destination (Join-Path $fixture 'RealBridge.ps1')
    foreach ($name in 'Invoke-WorkstationCouncil.ps1','Test-Workstation.ps1','Read-WorkstationJournal.ps1','WorkstationProcess.ps1','WorkstationProcessJob.cs','WorkstationDataPolicy.ps1') {
        Copy-Item -LiteralPath (Join-Path $root $name) -Destination $fixture
    }
    $fakeKilo = Join-Path $fixture 'node_modules/@kilocode/cli/bin'
    $null = [IO.Directory]::CreateDirectory($fakeKilo)

    $fakeSource = @'
const provider = process.env.FIX001_PROVIDER;
require('node:fs').appendFileSync(process.env.FIX001_STARTS, provider + '\n');
if (process.env.FIX001_FAIL === provider) {
  process.exitCode = 9;
} else {
  const smoke = { Copilot: 'WORKSTATION_BRIDGE_OK', Kilo: 'KILO_BRIDGE_OK', Antigravity: 'ANTIGRAVITY_BRIDGE_OK' };
  const reply = process.env.FIX001_SMOKE === 'True' ? smoke[provider] : process.env.FIX001_REPLY;
  const event = provider === 'Antigravity' ? { status: 'SUCCESS', response: reply }
    : provider === 'Kilo' ? { type: 'text', part: { text: reply } }
    : { type: 'assistant.message', data: { content: reply } };
  process.stdout.write(JSON.stringify(event) + '\n', 'utf8');
}
'@
    Set-Content -LiteralPath (Join-Path $fixture 'provider.cjs') -Value $fakeSource -Encoding utf8NoBOM
    Set-Content -LiteralPath (Join-Path $fakeKilo 'kilo') -Value $fakeSource -Encoding utf8NoBOM
    Set-Content -LiteralPath (Join-Path $fixture 'fake-cli.cmd') -Value @('@echo off', ('"{0}" "%~dp0provider.cjs"' -f $node)) -Encoding utf8NoBOM
    Set-Content -LiteralPath (Join-Path $fixture 'kilo.cmd') -Value '@exit /b 90' -Encoding utf8NoBOM

    $proxy = @'
param($Provider, $Mode, $Task, [switch] $SmokeTest, [switch] $PreserveReplyWhitespace, [int] $TimeoutSeconds, [string] $CancellationFile, [long] $CouncilDeadlineTimestamp, [string] $DataClassification)
$env:FIX001_PROVIDER = $Provider
$env:FIX001_SMOKE = [string] $SmokeTest.IsPresent
Add-Content -LiteralPath (Join-Path $PSScriptRoot 'calls.txt') -Encoding utf8NoBOM -Value ($Provider + ':' + $Mode)
$fake = Join-Path $PSScriptRoot 'fake-cli.cmd'
$params = @{ Provider = $Provider; CopilotPath = $fake; AntigravityPath = $fake }
if ($SmokeTest) {
    $params.SmokeTest = $true
} else {
    $params.Task = $Task
    $params.DataClassification = $DataClassification
    $params.Mode = $Mode
    $params.PreserveReplyWhitespace = $PreserveReplyWhitespace
    if ($TimeoutSeconds) { $params.TimeoutSeconds = $TimeoutSeconds }
    $params.CancellationFile = $CancellationFile
    $params.CouncilDeadlineTimestamp = $CouncilDeadlineTimestamp
}
& (Join-Path $PSScriptRoot 'RealBridge.ps1') @params
'@
    Set-Content -LiteralPath (Join-Path $fixture 'Invoke-WorkstationAgent.ps1') -Value $proxy -Encoding utf8NoBOM

    $env:Path = "$fixture;$oldPath"
    $env:FIX001_STARTS = Join-Path $fixture 'provider-starts.txt'
    Assert-Check ((Get-Command kilo.cmd -CommandType Application | Select-Object -First 1).Source -eq (Join-Path $fixture 'kilo.cmd')) 'Kilo resolves only to the local stub'
    [Text.Encoding]::RegisterProvider([Text.CodePagesEncodingProvider]::Instance)
    [Console]::OutputEncoding = [Text.Encoding]::GetEncoding(437)
    $sample = " Tiếng Việt đầy đủ dấu: Đề xuất, Nguyễn, thử nghiệm." + [Environment]::NewLine +
        'English "quoted", backslash \, slash /, 日本語, 中文, 😀, ☕, ✓.' + [char]10 + 'Dòng thứ ba.' + [char]10
    $env:FIX001_REPLY = $sample
    $bridge = Join-Path $fixture 'Invoke-WorkstationAgent.ps1'
    foreach ($provider in 'Antigravity','Copilot','Kilo') {
        $response = & $bridge -Provider $provider -Mode AUDIT -Task 'Synthetic fixture' -DataClassification SYNTHETIC -PreserveReplyWhitespace
        Assert-Check ([string]::Equals($response, $sample, [StringComparison]::Ordinal)) "$provider UTF-8 stdout under CP437"
        Assert-Check ([Console]::OutputEncoding.CodePage -eq 437) "$provider restores the console encoding"
    }
    $legacyReply = & $bridge -Provider Copilot -Mode CONSULT -Task 'Legacy trim check' -DataClassification PUBLIC
    Assert-Check ([string]::Equals($legacyReply, $sample.Trim(), [StringComparison]::Ordinal)) 'direct bridge keeps legacy trimming'
    Write-Output 'PASS: three native JSON paths retain exact Unicode while caller remains CP437'

    $council = Join-Path $fixture 'Invoke-WorkstationCouncil.ps1'
    $reader = Join-Path $fixture 'Read-WorkstationJournal.ps1'
    $run = & $council -Mode AUDIT -Task 'Unicode round-trip' -DataClassification SYNTHETIC -Providers Copilot,Kilo,Antigravity | ConvertFrom-Json
    $journal = & $reader -Path $run.LogPath
    Assert-Check ($journal.IsComplete -and -not $journal.HasTruncatedTail -and $journal.Events.Count -eq 5) 'journal completeness'
    Assert-Check ($run.Status -eq 'PASS' -and $run.ValidationStatus -eq 'NOT TESTED' -and $run.AcceptanceStatus -eq 'NOT TESTED') 'legacy call preserves execution result'
    $raw = [IO.File]::ReadAllBytes($run.LogPath)
    Assert-Check ($raw[0] -eq 123) 'UTF-8 without BOM'
    $null = $utf8.GetString($raw)
    foreach ($event in ($journal.Events | Where-Object Type -eq 'provider_completed')) {
        Assert-Check (-not $event.Data.Contains('Reply')) 'provider reply excluded from journal'
        Assert-Check ([string]::Equals(($run.Results | Where-Object Provider -eq $event.Data.Provider).Reply, $sample, [StringComparison]::Ordinal)) 'exact Unicode in returned response'
    }
    $legacyPath = Join-Path $fixture 'legacy.jsonl'
    @{ Type = 'provider_completed'; Data = @{ Reply = $sample } } | ConvertTo-Json -Depth 5 -Compress | Set-Content -LiteralPath $legacyPath -Encoding utf8NoBOM
    Assert-Check ([string]::Equals((& $reader -Path $legacyPath).Events[0].Data.Reply, $sample, [StringComparison]::Ordinal)) 'legacy UTF-8 reader preserves response exactly'
    Write-Output 'PASS: Unicode round-trip, legacy reader and metadata-only journal'

    $tornPath = Join-Path $fixture 'torn.jsonl'
    $prefix = $utf8.GetBytes('{"Type":"task_started"}' + [char]10)
    $tail = $utf8.GetBytes('{"Type":"provider_completed","Data":"')
    [IO.File]::WriteAllBytes($tornPath, [byte[]]($prefix + $tail + [byte[]](0xE1, 0xBB)))
    $before = (Get-FileHash -LiteralPath $tornPath).Hash
    $torn = & $reader -Path $tornPath
    Assert-Check ($torn.HasTruncatedTail -and -not $torn.IsComplete -and $torn.Events.Count -eq 1 -and $torn.Events[0].Type -eq 'task_started') 'partial JSON and UTF-8 tail preserves preceding event'
    Assert-Check ((Get-FileHash -LiteralPath $tornPath).Hash -eq $before) 'reader leaves torn file unchanged'
    $invalidPath = Join-Path $fixture 'invalid.jsonl'
    [IO.File]::WriteAllText($invalidPath, '{"Type":"task_started"}' + [char]10 + '{"Type":' + [char]10 + '{"Type":"task_completed"}', $utf8)
    try {
        $null = & $reader -Path $invalidPath
        throw 'Invalid interior line passed.'
    } catch {
        Assert-Check ($_.Exception.Message -like 'Invalid JSONL record at line 2:*') 'reject malformed completed line'
    }
    [IO.File]::WriteAllText($invalidPath, '{"Type":"task_started"}' + [char]10 + '{"Type":"task_completed"}', $utf8)
    Assert-Check ((& $reader -Path $invalidPath).IsComplete) 'accept a valid final line without LF'
    Write-Output 'PASS: truncated tail detected without changing bytes, malformed interior rejected'

    $modes = @('CONSULT', 'RESEARCH', 'AUDIT')
    foreach ($count in 199..201) {
        $env:FIX001_REPLY = ('từ ' * $count) + ' *** 😊'
        $mode = $modes[$count - 199]
        $beforeCalls = @(Get-Content -LiteralPath (Join-Path $fixture 'calls.txt')).Count
        $global:LASTEXITCODE = 0
        $result = & $council -Mode $mode -Task 'Length fixture' -DataClassification SYNTHETIC -MaxResponseWords 200 | ConvertFrom-Json
        $exitCode = $LASTEXITCODE
        $expected = if ($count -le 200) { 'PASS' } else { 'FAIL' }
        $log = & $reader -Path $result.LogPath
        Assert-Check ($log.Events[0].Data.Mode -eq $mode -and $log.Events[0].Data.MaxResponseWords -eq 200) "$mode and limit metadata"
        Assert-Check ($result.Status -eq 'PASS' -and $result.ValidationStatus -eq $expected -and $result.AcceptanceStatus -eq $expected -and $exitCode -eq 0) "$count words preserve execution status and exit"
        Assert-Check ($log.Events[-1].Data.ValidationStatus -eq $expected -and $log.Events[-1].Data.AcceptanceStatus -eq $expected) "$count words final journal status"
        foreach ($item in $result.Results) {
            Assert-Check ($item.WordCount -eq $count -and $item.ValidationStatus -eq $expected -and $item.Reply -ceq $env:FIX001_REPLY) "$count words counted without changing original"
            if ($count -gt 200) { Assert-Check ([bool] $item.ValidationError) 'violation includes reason' }
        }
        $calls = @(Get-Content -LiteralPath (Join-Path $fixture 'calls.txt') | Select-Object -Skip $beforeCalls)
        Assert-Check ($calls.Count -eq 2 -and @($calls | Where-Object { $_ -like "*:$mode" }).Count -eq 2) "$mode passed through and no provider retried"
        Write-Output "PASS: $mode, $count words, validation $expected, exit 0"
    }

    $env:FIX001_FAIL = 'Copilot'
    $global:LASTEXITCODE = 0
    $mixed = & $council -Task 'Failed execution fixture' -DataClassification SYNTHETIC -MaxResponseWords 500 | ConvertFrom-Json
    $exitCode = $LASTEXITCODE
    Assert-Check ($exitCode -eq 1 -and $mixed.Status -eq 'FAIL' -and $mixed.ValidationStatus -eq 'NOT TESTED' -and $mixed.AcceptanceStatus -eq 'FAIL') 'execution failure retains exit 1'
    Assert-Check ($mixed.Results[0].Status -eq 'FAIL' -and $mixed.Results[1].Status -eq 'PASS') 'agent after failed execution still runs'
    Remove-Item Env:FIX001_FAIL
    $smoke = & (Join-Path $fixture 'Test-Workstation.ps1') -IncludeAntigravity | ConvertFrom-Json
    Assert-Check ($smoke.Count -eq 3 -and @($smoke | Where-Object Status -eq PASS).Count -eq 3) 'existing smoke tests pass with local fixtures'
    Write-Output 'PASS: failure keeps exit 1; all three legacy smoke paths pass'
    $blockedText = 'DATA_POLICY_FIXTURE_NEVER_WRITE'
    $providerStarts = Join-Path $fixture 'provider-starts.txt'
    $startCount = @(Get-Content -LiteralPath $providerStarts).Count
    $proxyCount = @(Get-Content -LiteralPath (Join-Path $fixture 'calls.txt')).Count
    foreach ($classification in 'UNKNOWN','INTERNAL','CONFIDENTIAL','SECRET','invalid','') {
        $options = @{ Providers = @('Copilot','Kilo'); Task = $blockedText }
        if ($classification) { $options.DataClassification = $classification }
        $global:LASTEXITCODE = 0
        $denied = & $council @options | ConvertFrom-Json
        Assert-Check ($LASTEXITCODE -eq 1 -and $denied.ExecutionStatus -eq 'BLOCKED' -and $denied.Policy.Decision -eq 'DENY') "Council blocks classification [$classification]"
        Assert-Check (-not ($denied.Results.Started -contains $true)) 'blocked Council starts no provider'
        $journal = & $reader -Path $denied.LogPath
        Assert-Check ($journal.IsComplete -and $journal.Events[-1].Data.Policy.Decision -eq 'DENY') 'record blocked decision'
    }
    Assert-Check (@(Get-Content -LiteralPath (Join-Path $fixture 'calls.txt')).Count -eq $proxyCount) 'blocked Council never dispatches Bridge'
    $fake = Join-Path $fixture 'fake-cli.cmd'
    $real = Join-Path $fixture 'RealBridge.ps1'
    $cases = @(
        @{ Text = $blockedText; Level = 'UNKNOWN'; Reason = 'CLASSIFICATION_NOT_ALLOWED' },
        @{ Text = ('password: ' + $blockedText); Level = 'PUBLIC'; Reason = 'CREDENTIAL_PATTERN' },
        @{ Text = ('See ./local/' + $blockedText + '.txt'); Level = 'SYNTHETIC'; Reason = 'LOCAL_FILE_REFERENCE' }
    )
    foreach ($case in $cases) {
        try {
            $null = & $real -Provider Copilot -CopilotPath $fake -Task $case.Text -DataClassification $case.Level
            throw 'Direct Bridge unexpectedly allowed the prompt.'
        } catch {
            Assert-Check ($_.Exception.Data['ExecutionStatus'] -eq 'BLOCKED' -and $_.Exception.Message.Contains($case.Reason) -and -not $_.Exception.Message.Contains($blockedText)) 'direct Bridge fails closed with safe diagnostic'
        }
    }
    Assert-Check (@(Get-Content -LiteralPath $providerStarts).Count -eq $startCount) 'blocked requests never start a native fixture'
    $journalFiles = Get-ChildItem -LiteralPath (Join-Path $fixture '.workstation/tasks') -File
    Assert-Check (-not ($journalFiles | Select-String -SimpleMatch $blockedText -Quiet | Where-Object {$_})) 'blocked contents absent from all logs'
    $env:FIX001_REPLY = 'password: FAKE_ONLY_RESPONSE_MARKER'
    try {
        $null = & $bridge -Provider Copilot -Mode AUDIT -Task 'Synthetic output screening' -DataClassification SYNTHETIC
        throw 'Credential-like response unexpectedly returned.'
    } catch {
        Assert-Check ($_.Exception.Data['PolicyReason'] -eq 'CREDENTIAL_PATTERN' -and -not $_.Exception.Message.Contains('FAKE_ONLY_RESPONSE_MARKER')) 'credential-like fixture reply withheld'
    }
    Write-Output 'PASS: classification matrix, direct bypass prevention, safe logs and credential-like output screening'
} finally {
    [Console]::OutputEncoding = $oldEncoding
    $env:Path = $oldPath
    foreach ($key in 'FIX001_PROVIDER','FIX001_SMOKE','FIX001_REPLY','FIX001_FAIL','FIX001_STARTS') {
        Remove-Item "Env:$key" -ErrorAction SilentlyContinue
    }
    $tempBase = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    $resolved = (Resolve-Path -LiteralPath $fixture).ProviderPath
    if ($resolved.StartsWith($tempBase, [StringComparison]::OrdinalIgnoreCase) -and (Split-Path -Leaf $resolved) -like 'workstation-fix001-*') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
