#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('workstation-fix001-' + [guid]::NewGuid())
$null = [IO.Directory]::CreateDirectory($fixture)
$oldPath = $env:Path
. (Join-Path $PSScriptRoot 'New-ProviderPreflightFixture.ps1')
$oldEncoding = [Console]::OutputEncoding
$node = (Get-Command node.exe -CommandType Application | Select-Object -First 1).Source
$utf8 = [Text.UTF8Encoding]::new($false, $true)

function Assert-Check([bool] $Condition, [string] $Description) {
    if (-not $Condition) { throw "FAIL: $Description" }
}

try {
    Copy-Item -LiteralPath (Join-Path $root 'Invoke-WorkstationAgent.ps1') -Destination (Join-Path $fixture 'RealBridge.ps1')
    foreach ($name in 'Invoke-WorkstationCouncil.ps1','WorkstationTaskControl.ps1','Stop-WorkstationCouncil.ps1','Test-Workstation.ps1','Read-WorkstationJournal.ps1','WorkstationProcess.ps1','WorkstationProcessJob.cs','WorkstationDataPolicy.ps1','WorkstationProviderPreflight.ps1','WorkstationOutputConstraints.ps1') {
        Copy-Item -LiteralPath (Join-Path $root $name) -Destination $fixture
    }
    $fakeKilo = Join-Path $fixture 'node_modules/@kilocode/cli/bin'
    $null = [IO.Directory]::CreateDirectory($fakeKilo)

    $fakeSource = @'
const provider = process.env.FIX001_PROVIDER;
if (provider === 'Kilo') {
  if (process.env.FIX001_PROMPT) require('node:fs').writeFileSync(process.env.FIX001_PROMPT, JSON.stringify(process.argv.at(-1)));
  const config = JSON.parse(process.env.KILO_CONFIG_CONTENT);
  if (config.model !== 'kilo/kilo-auto/free' || config.small_model !== config.model || !process.argv.includes(config.model)) {
    throw new Error('Kilo fixture received an unpinned model');
  }
}
require('node:fs').appendFileSync(process.env.FIX001_STARTS, provider + '\n');
if (process.env.FIX001_FAIL === provider) {
  process.stderr.write('err02-raw-fixture-marker');
  process.exitCode = 9;
} else if (process.env.FIX001_BAD_OUTPUT === 'invalid') {
  process.stdout.write('err02-raw-fixture-marker');
} else if (process.env.FIX001_BAD_OUTPUT !== 'empty') {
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

    $fixtureEvidence = Join-Path $fixture 'preflight.json'
    New-ProviderPreflightFixture -LauncherPath (Join-Path $fixture 'fake-cli.cmd') -KiloEntryPath (Join-Path $fakeKilo 'kilo') |
        ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $fixtureEvidence -Encoding utf8NoBOM

    $proxy = @'
param($Provider, $Mode, $Task, [switch] $SmokeTest, [switch] $PreserveReplyWhitespace, [int] $TimeoutSeconds, [string[]] $CancellationFile, [long] $CouncilDeadlineTimestamp, [string] $DataClassification, [string] $PreflightPath, [ref] $PreflightResult, [System.Collections.IDictionary] $OutputConstraints, [switch] $AsResult, [string] $CopilotPath, [string] $AntigravityPath)
$env:FIX001_PROVIDER = $Provider
$env:FIX001_SMOKE = [string] $SmokeTest.IsPresent
Add-Content -LiteralPath (Join-Path $PSScriptRoot 'calls.txt') -Encoding utf8NoBOM -Value ($Provider + ':' + $Mode)
$fake = Join-Path $PSScriptRoot 'fake-cli.cmd'
if (-not $PreflightPath) { $PreflightPath = Join-Path $PSScriptRoot 'preflight.json' }
$params = @{ Provider = $Provider; CopilotPath = $fake; AntigravityPath = $fake; PreflightPath = $PreflightPath }
if ($PreflightResult) { $params.PreflightResult = $PreflightResult }
if ($PSBoundParameters.ContainsKey('CopilotPath')) { $params.CopilotPath = $CopilotPath }
if ($PSBoundParameters.ContainsKey('AntigravityPath')) { $params.AntigravityPath = $AntigravityPath }
if ($SmokeTest) {
    $params.SmokeTest = $true
} else {
    $params.Task = $Task
    if ($PSBoundParameters.ContainsKey('OutputConstraints')) { $params.OutputConstraints = $OutputConstraints }
    $params.AsResult = $AsResult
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
    foreach ($case in @(
        @{ Mode = 'exit'; Code = 'CLI_EXIT_NONZERO'; Hint = 'quota' },
        @{ Mode = 'invalid'; Code = 'INVALID_JSON'; Hint = 'output mode' },
        @{ Mode = 'empty'; Code = 'EMPTY_REPLY'; Hint = 'assistant reply' }
    )) {
        try {
            $env:FIX001_BAD_OUTPUT = $case.Mode
            if ($case.Mode -eq 'exit') { $env:FIX001_FAIL = 'Antigravity' }
            $directError = try {
                & $bridge -Provider Antigravity -Mode AUDIT -Task 'Synthetic error fixture' -DataClassification SYNTHETIC
                $null
            } catch { $_.Exception }
            Assert-Check ($directError.Data['ErrorCode'] -eq $case.Code -and $directError.Message -match $case.Hint -and $directError.Message -notmatch 'err02-raw-fixture-marker') "direct error classification for $($case.Mode)"

            $failed = & $council -Mode AUDIT -Task 'Synthetic error fixture' -DataClassification SYNTHETIC -Providers Antigravity,Kilo | ConvertFrom-Json
            $fixtureExit = $LASTEXITCODE
            $first = $failed.Results[0]
            Assert-Check ($fixtureExit -eq 1 -and $first.ExecutionStatus -eq 'FAIL' -and $first.ErrorCode -eq $case.Code -and $first.Recovery -match $case.Hint) "Council diagnostics for $($case.Mode)"
            $rawJournal = Get-Content -LiteralPath $failed.LogPath -Raw
            Assert-Check ($rawJournal -match $case.Code -and $rawJournal -notmatch 'err02-raw-fixture-marker|Recovery') "journal keeps only safe error metadata for $($case.Mode)"
        } finally {
            Remove-Item Env:FIX001_FAIL,Env:FIX001_BAD_OUTPUT -ErrorAction SilentlyContinue
        }
    }
    Write-Output 'PASS: ERR-02 classifies exit, invalid JSON and empty stdout without exposing raw output'

    $alternateLauncher = Join-Path $fixture 'alternate-cli.cmd'
    Copy-Item -LiteralPath (Join-Path $fixture 'fake-cli.cmd') -Destination $alternateLauncher
    $explicitPaths = @{ CopilotPath = $alternateLauncher; AntigravityPath = $alternateLauncher }
    $explicitRun = & $council -Mode AUDIT -Task 'Synthetic launcher fixture' -DataClassification SYNTHETIC -Providers Antigravity,Copilot @explicitPaths | ConvertFrom-Json
    Assert-Check ($LASTEXITCODE -eq 0 -and @($explicitRun.Results | Where-Object { $_.Preflight.Decision -eq 'ALLOW' }).Count -eq 2) 'Council accepts verified explicit launchers'
    $explicitSmoke = & (Join-Path $fixture 'Test-Workstation.ps1') -IncludeAntigravity @explicitPaths | ConvertFrom-Json
    Assert-Check ($LASTEXITCODE -eq 0 -and @($explicitSmoke | Where-Object Status -eq PASS).Count -eq 3) 'smoke test accepts verified explicit launchers'
    $explicitPaths.CopilotPath = Join-Path $fixture 'missing-cli.cmd'
    $missingRun = & $council -Mode AUDIT -Task 'Synthetic launcher fixture' -DataClassification SYNTHETIC -Providers Antigravity,Copilot @explicitPaths | ConvertFrom-Json
    $missing = $missingRun.Results | Where-Object Provider -eq Copilot
    Assert-Check ($LASTEXITCODE -eq 1 -and $missing.Preflight.Reason -eq 'LAUNCHER_UNAVAILABLE' -and -not $missing.Started) 'Council forwards missing explicit launcher and preflight blocks it'
    $missingSmoke = & (Join-Path $fixture 'Test-Workstation.ps1') -IncludeAntigravity @explicitPaths | ConvertFrom-Json
    $missing = $missingSmoke | Where-Object Provider -eq Copilot
    Assert-Check ($LASTEXITCODE -eq 1 -and $missing.Status -eq 'FAIL' -and $missing.Reply -match 'LAUNCHER_UNAVAILABLE') 'smoke test forwards missing explicit launcher and preflight blocks it'
    Write-Output 'PASS: explicit Council and smoke launcher paths still go through preflight'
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
    $env:FIX001_REPLY = 'Synthetic eligible reply'
    $startCount = @(Get-Content -LiteralPath $providerStarts).Count
    $direct = @{ Provider = 'Copilot'; CopilotPath = $fake; Task = 'Synthetic cost check'; DataClassification = 'SYNTHETIC' }
    function Assert-PreflightBlock([string] $Path, [string] $Decision, [string] $Reason) {
        $actual = $null
        try {
            $null = & $real @direct -PreflightPath $Path -PreflightResult ([ref]$actual)
            throw 'Unexpected direct Bridge launch'
        } catch {
            Assert-Check ($_.Exception.Data['ExecutionStatus'] -eq 'BLOCKED' -and $_.Exception.Data['Started'] -eq $false) "blocked direct Bridge for $Reason"
            Assert-Check ($actual.Decision -eq $Decision -and $actual.Reason -eq $Reason) "decision $Decision / $Reason"
        }
        Assert-Check (@(Get-Content -LiteralPath $providerStarts).Count -eq $startCount) "no CLI start for $Reason"
    }

    Assert-PreflightBlock '' 'ASK' 'EVIDENCE_MISSING'
    Assert-PreflightBlock (Join-Path $fixture 'absent.json') 'ASK' 'EVIDENCE_MISSING'
    $casePath = Join-Path $fixture 'preflight-case.json'
    Set-Content -LiteralPath $casePath -Value 'invalid JSON with private fixture marker'
    Assert-PreflightBlock $casePath 'ASK' 'EVIDENCE_INVALID'
    $cases = @(
        @{ Patch = @{ OwnerConfirmed = $false }; Decision = 'ASK'; Reason = 'OWNER_EVIDENCE_REQUIRED' },
        @{ Patch = @{ VerifiedAtUtc = [datetimeoffset]::UtcNow.AddMinutes(-12).ToString('o'); ExpiresAtUtc = [datetimeoffset]::UtcNow.AddMinutes(-2).ToString('o') }; Decision = 'ASK'; Reason = 'EVIDENCE_EXPIRED' },
        @{ Patch = @{ ExpiresAtUtc = [datetimeoffset]::UtcNow.AddMinutes(25).ToString('o') }; Decision = 'ASK'; Reason = 'EVIDENCE_WINDOW_INVALID' },
        @{ Patch = @{ QuotaAccount = 'different-fixture-account' }; Decision = 'SKIP'; Reason = 'ACCOUNT_MISMATCH' },
        @{ Patch = @{ QuotaStatus = 'EXHAUSTED'; QuotaRemaining = 0 }; Decision = 'SKIP'; Reason = 'QUOTA_EXHAUSTED' },
        @{ Patch = @{ QuotaRemaining = 0 }; Decision = 'SKIP'; Reason = 'QUOTA_EXHAUSTED' },
        @{ Patch = @{ Model = $null }; Decision = 'ASK'; Reason = 'ROUTE_UNVERIFIED' },
        @{ Patch = @{ QuotaStatus = 'UNKNOWN' }; Decision = 'ASK'; Reason = 'QUOTA_UNVERIFIED' },
        @{ Patch = @{ ProbeStatus = 'HTTP_403' }; Decision = 'ASK'; Reason = 'QUOTA_HTTP_403' },
        @{ Patch = @{ ProbeStatus = 'HTTP_404'; QuotaStatus = 'EXHAUSTED' }; Decision = 'ASK'; Reason = 'QUOTA_HTTP_404' },
        @{ Patch = @{ ProbeStatus = 'HTTP_429' }; Decision = 'ASK'; Reason = 'QUOTA_HTTP_429' },
        @{ Patch = @{ ProbeStatus = 'TIMEOUT' }; Decision = 'ASK'; Reason = 'QUOTA_TIMEOUT' },
        @{ Patch = @{ AdditionalUsage = 'ENABLED' }; Decision = 'SKIP'; Reason = 'ADDITIONAL_USAGE_ENABLED' },
        @{ Patch = @{ AdditionalUsage = 'UNKNOWN' }; Decision = 'ASK'; Reason = 'ADDITIONAL_USAGE_UNVERIFIED' },
        @{ Patch = @{ Fallback = 'PAID' }; Decision = 'SKIP'; Reason = 'PAID_FALLBACK' },
        @{ Patch = @{ Fallback = 'BYOK' }; Decision = 'SKIP'; Reason = 'PAID_FALLBACK' },
        @{ Patch = @{ Route = 'BYOK' }; Decision = 'SKIP'; Reason = 'ROUTE_NOT_ALLOWED' },
        @{ Patch = @{ LauncherSha256 = '0' * 64 }; Decision = 'ASK'; Reason = 'LAUNCHER_CHANGED' }
    )
    foreach ($case in $cases) {
        $bundle = Get-Content -LiteralPath $fixtureEvidence -Raw | ConvertFrom-Json -AsHashtable
        foreach ($key in $case.Patch.Keys) { $bundle.Providers.Copilot[$key] = $case.Patch[$key] }
        $bundle | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $casePath -Encoding utf8NoBOM
        Assert-PreflightBlock $casePath $case.Decision $case.Reason
    }

    $previousOverride = [Environment]::GetEnvironmentVariable('COPILOT_GITHUB_TOKEN')
    try {
        [Environment]::SetEnvironmentVariable('COPILOT_GITHUB_TOKEN', 'FAKE_ONLY_OVERRIDE')
        Assert-PreflightBlock $fixtureEvidence 'SKIP' 'ACCOUNT_OR_ROUTE_OVERRIDE'
    } finally {
        [Environment]::SetEnvironmentVariable('COPILOT_GITHUB_TOKEN', $previousOverride)
    }

    $bundle = Get-Content -LiteralPath $fixtureEvidence -Raw | ConvertFrom-Json -AsHashtable
    $bundle.Providers.Kilo.BackgroundModel = 'kilo/paid-fixture'
    $bundle.Providers.Antigravity.QuotaStatus = 'UNAVAILABLE'
    $bundle | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $casePath -Encoding utf8NoBOM
    $env:FIX001_SMOKE = 'True'
    try {
        $null = & $real -Provider Kilo -SmokeTest -PreflightPath $casePath
        throw 'SmokeTest unexpectedly launched an ineligible route'
    } catch {
        Assert-Check ($_.Exception.Message -match 'ROUTE_NOT_ALLOWED') 'SmokeTest applies cost policy to background model'
    }
    Assert-Check (@(Get-Content -LiteralPath $providerStarts).Count -eq $startCount) 'blocked smoke starts no native fixture'

    $mixed = & $council -Providers Copilot,Kilo,Antigravity -DataClassification SYNTHETIC -Task 'Synthetic cost check' -PreflightPath $casePath | ConvertFrom-Json
    Assert-Check ($LASTEXITCODE -eq 1 -and $mixed.ExecutionStatus -eq 'BLOCKED' -and $mixed.Status -eq 'FAIL') 'Council records cost block with legacy exit 1'
    $started = @(Get-Content -LiteralPath $providerStarts | Select-Object -Skip $startCount)
    Assert-Check ($started.Count -eq 1 -and $started[0] -eq 'Copilot') 'Council starts only eligible launcher'
    $byProvider = @{}
    foreach ($row in $mixed.Results) { $byProvider[$row.Provider] = $row }
    Assert-Check ($byProvider.Copilot.Preflight.Decision -eq 'ALLOW' -and $byProvider.Copilot.Started -and
        $byProvider.Kilo.Preflight.Reason -eq 'ROUTE_NOT_ALLOWED' -and -not $byProvider.Kilo.Started -and
        $byProvider.Antigravity.Preflight.Reason -eq 'MODEL_UNAVAILABLE' -and -not $byProvider.Antigravity.Started) 'Council carries the actual dispatch decisions'
    $journal = & $reader -Path $mixed.LogPath
    $rawJournal = Get-Content -LiteralPath $mixed.LogPath -Raw
    Assert-Check ($journal.IsComplete -and @($journal.Events | Where-Object {$_.Data.Preflight}).Count -eq 3 -and
        $rawJournal -notmatch 'fixture-account|FAKE_ONLY_OVERRIDE|Synthetic cost check|Synthetic eligible reply|preflight-case.json') 'journal records safe preflight metadata only'
    Write-Output 'PASS: cost preflight matrix, direct and smoke denial, eligible-only Council launches and metadata-only journal'
    $seenPrompt = Join-Path $fixture 'prompt.json'
    $env:FIX001_PROMPT = $seenPrompt
    $rules = @{ TargetWords = 215; MaxWords = 240 }
    foreach ($count in 239,240,241) {
        $env:FIX001_REPLY = '  ' + ('từ ' * ($count - 3)) + "English`n日本語`t中文  😀`n"
        $directResult = & $bridge -Provider Kilo -Mode RESEARCH -Task 'Synthetic structured check' -DataClassification SYNTHETIC -OutputConstraints $rules -AsResult
        $directPrompt = Get-Content -LiteralPath $seenPrompt -Raw | ConvertFrom-Json
        $global:LASTEXITCODE = 0
        $councilResult = & $council -Providers Kilo,Copilot -Mode RESEARCH -Task 'Synthetic structured check' -DataClassification SYNTHETIC -OutputConstraints $rules | ConvertFrom-Json
        $code = $LASTEXITCODE
        $councilPrompt = Get-Content -LiteralPath $seenPrompt -Raw | ConvertFrom-Json
        $expected = if ($count -le 240) { 'PASS' } else { 'FAIL' }
        Assert-Check ($directResult.Reply -ceq $env:FIX001_REPLY -and $directResult.TargetExceeded -and
            $directResult.ValidationStatus -eq $expected -and $directResult.AcceptanceStatus -eq $expected -and
            $directResult.ExecutionStatus -eq 'PASS' -and $directResult.WordCount -eq $count) "direct result at $count words"
        Assert-Check ($code -eq 0 -and $councilResult.ExecutionStatus -eq 'PASS' -and $councilResult.AcceptanceStatus -eq $expected -and
            @($councilResult.Results | Where-Object {$_.ValidationStatus -eq $expected -and $_.WordCount -eq $count -and $_.Reply -ceq $env:FIX001_REPLY}).Count -eq 2) "Council result at $count words with legacy exit code"
        Assert-Check ($directPrompt -ceq $councilPrompt -and $directPrompt.Contains('use at most 240 words (inclusive)') -and
            $directPrompt.Contains('Aim for 215 words as a guideline.')) 'same prompt generated and sent by both entry points'
        $journal = & $reader -Path $councilResult.LogPath
        $providerEvents = @($journal.Events | Where-Object Type -eq 'provider_completed')
        Assert-Check ($journal.IsComplete -and $journal.Events[0].Data.OutputConstraints.TargetWords -eq 215 -and
            $journal.Events[-1].Data.OutputConstraints.MaxWords -eq 240 -and $providerEvents.Count -eq 2 -and
            @($providerEvents | Where-Object {$_.Data.WordCount -eq $count -and $_.Data.OutputConstraints.MaxWords -eq 240 -and $_.Data.TargetExceeded}).Count -eq 2) 'journal records canonical constraints, count and target result'
        $raw = Get-Content -LiteralPath $councilResult.LogPath -Raw
        Assert-Check ($raw -notmatch 'Synthetic structured check|日本語|"Reply"|"Prompt"') 'no prompt or reply in journal'
    }
    $env:FIX001_PROVIDER = 'Kilo'
    $limitedText = & (Join-Path $fixture 'RealBridge.ps1') -Provider Kilo -Mode RESEARCH -Task 'Strict below fixture' -DataClassification SYNTHETIC -PreflightPath $fixtureEvidence -OutputConstraints @{ MaxWords = 239 } -InformationVariable information
    $record = @($information | Where-Object {$_.Tags -contains 'WorkstationOutputValidation'})
    Assert-Check ($limitedText -ceq $env:FIX001_REPLY -and $record.Count -eq 1 -and $record[0].MessageData.OutputConstraints.MaxWords -eq 239 -and
        $record[0].MessageData.ValidationStatus -eq 'FAIL') 'direct legacy string output remains intact, strict below 240 uses 239'

    $startCount = @(Get-Content -LiteralPath $env:FIX001_STARTS).Count
    $badRules = @(
        @{ MaxWords = 239; TargetWords = 240 },
        @{ TargetWords = 120 },
        @{},
        @{ MaxWords = $null },
        @{ MaxWords = -1 },
        @{ MaxWords = 0 },
        @{ MaxWords = 1.5 },
        @{ MaxWords = '200' },
        @{ MaxWords = 200; TargetWords = $null },
        @{ MaxWords = 200; TargetWords = 0 },
        @{ MaxWords = 200; TargetWords = -1 }
    )
    foreach ($invalid in $badRules) {
        foreach ($entryPoint in $real,$council) {
            try {
                $null = & $entryPoint -Mode CONSULT -Task 'Synthetic invalid configuration' -DataClassification SYNTHETIC -OutputConstraints $invalid
                throw 'Unexpected success for invalid configuration'
            } catch {
                Assert-Check ($_.Exception.Message -match 'requires MaxWords|positive whole number|Conflicting output') "invalid constraints blocked before dispatch ($entryPoint) [$($invalid | ConvertTo-Json -Compress)] $($_.Exception.Message)"
            }
        }
    }
    foreach ($freeText in 'Reply in under 240 words.','Trả lời dưới 240 từ.','Use at most 239 words.') {
        foreach ($entryPoint in $real,$council) {
            try {
                $null = & $entryPoint -Mode CONSULT -Task $freeText -DataClassification SYNTHETIC -OutputConstraints @{ MaxWords = 300 }
                throw 'Unexpected success with a Task length directive'
            } catch {
                Assert-Check ($_.Exception.Message -match 'Output length appears in Task') 'recognized free-text directive blocks dispatch'
            }
        }
    }
    try {
        $null = & $council -Task 'Synthetic conflicting knobs' -DataClassification SYNTHETIC -MaxResponseWords 300 -OutputConstraints @{ MaxWords = 239 }
        throw 'Unexpected success with conflicting maxima'
    } catch {
        Assert-Check ($_.Exception.Message -match 'Conflicting output constraints') 'structured/legacy conflict blocks dispatch'
    }
    foreach ($badLegacyLimit in 0, -1, 1.5, '1.5', '2147483648') {
        try {
            $null = & $council -Task 'Synthetic invalid legacy limit' -DataClassification SYNTHETIC -MaxResponseWords $badLegacyLimit
            throw 'Unexpected success for invalid legacy limit'
        } catch {
            Assert-Check ($_.Exception.Message -match 'MaxResponseWords' -and $_.Exception.Message -notmatch 'Unexpected success') 'invalid legacy limit is rejected without rounding'
        }
    }
    Assert-Check (@(Get-Content -LiteralPath $env:FIX001_STARTS).Count -eq $startCount) 'no native launches for malformed or conflicting constraints'
    Write-Output 'PASS: structured 239/240/241, unicode, target versus maximum, same dispatch instructions, direct output, JSONL and conflicts'


} finally {
    [Console]::OutputEncoding = $oldEncoding
    $env:Path = $oldPath
    foreach ($key in 'FIX001_PROVIDER','FIX001_SMOKE','FIX001_REPLY','FIX001_FAIL','FIX001_STARTS','FIX001_PROMPT') {
        Remove-Item "Env:$key" -ErrorAction SilentlyContinue
    }
    $tempBase = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    $resolved = (Resolve-Path -LiteralPath $fixture).ProviderPath
    if ($resolved.StartsWith($tempBase, [StringComparison]::OrdinalIgnoreCase) -and (Split-Path -Leaf $resolved) -like 'workstation-fix001-*') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
