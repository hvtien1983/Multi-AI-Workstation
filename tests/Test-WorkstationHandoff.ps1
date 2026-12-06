#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$script:command = Join-Path $repo 'Invoke-WorkstationHandoff.ps1'
$base = Join-Path ([IO.Path]::GetTempPath()) ('workstation-handoff-' + [guid]::NewGuid().ToString('N'))
$oldRoot = $env:WORKSTATION_HANDOFF_ROOT
$oldState = $env:WORKSTATION_HANDOFF_STATE_ROOT
$env:WORKSTATION_HANDOFF_ROOT = Join-Path $base 'drive'
$env:WORKSTATION_HANDOFF_STATE_ROOT = Join-Path $base 'state'
$project = Join-Path $env:WORKSTATION_HANDOFF_ROOT 'Multi-AI-Workstation'
$requests = Join-Path $project 'Requests'
$tasks = Join-Path $project 'Tasks'
$latest = Join-Path $project 'LATEST.md'
$baseline = git -c "safe.directory=$repo" -C $repo rev-parse --verify HEAD
if ($LASTEXITCODE) { throw 'Cannot verify fixture baseline' }

function Assert-Test([bool] $Condition, [string] $Message) {
    if (-not $Condition) { throw "FAIL: $Message" }
}

function Assert-Throws([scriptblock] $Run, [string] $Pattern) {
    try { $null = & $Run }
    catch {
        if ($_.Exception.Message -match $Pattern) { return }
        throw
    }
    throw "Expected refusal: $Pattern"
}

function New-Request {
    param([string] $Id,[string] $Approval = 'OWNER_APPROVED / READY',
        [string] $ExpectedHead = $baseline,[string] $ProjectName = 'Multi-AI-Workstation',[switch] $Checksum)
    $target = Join-Path $requests "$Id.md"
    Set-Content -LiteralPath $target -Value "# $Id — Synthetic fixture", '',
        "Status: $Approval. Mode: FAST. Project: $ProjectName.", "Baseline: $ExpectedHead.", '',
        '## Scope', 'Write-Error "This text must never execute"' -Encoding utf8NoBOM
    if ($Checksum) { Set-Content -LiteralPath "$target.sha256" -Value (Get-FileHash -LiteralPath $target).Hash }
}

$jobs = @()
try {
    foreach ($path in $requests,$tasks,(Join-Path $project 'Decisions')) { $null = [IO.Directory]::CreateDirectory($path) }
    Set-Content -LiteralPath $latest -Value 'Old result pointer'
    $report = Join-Path $base 'REPORT.md'
    $response = Join-Path $base 'RESPONSE.md'
    Set-Content -LiteralPath $report -Value 'Offline report — tiếng Việt'
    Set-Content -LiteralPath $response -Value 'Offline response'

    New-Request 'TEST-001' -ProjectName 'Multi-AI Workstation' -Checksum
    $first = & $command Receive TEST-001
    Assert-Test ($first.Status -eq 'IN_PROGRESS' -and $first.ChecksumVerified -and $first.Content.Contains('Write-Error')) 'claim returns inert reviewable text'
    Assert-Throws { & $command Receive TEST-001 } 'cannot be claimed'
    Assert-Throws { & $command Publish TEST-001 -ClaimId ([guid]::NewGuid()) } 'current local claim'
    Assert-Throws { & $command Publish TEST-001 -ClaimId $first.ClaimId -Status COMPLETED } 'ShareApproved'
    New-Request 'TEST-002' -ExpectedHead ('0' * 40)
    Assert-Throws { & $command Receive TEST-002 -WarningAction SilentlyContinue } 'Stale'
    New-Request 'TEST-003' -Approval 'READY'
    Assert-Throws { & $command Receive TEST-003 -WarningAction SilentlyContinue } 'OWNER_APPROVED'
    New-Request 'TEST-004' -ProjectName 'Other-Project'
    Assert-Throws { & $command Receive TEST-004 -WarningAction SilentlyContinue } 'project mismatch'
    Assert-Throws { & $command Receive '../TEST-001' } 'validate|pattern'
    New-Request 'TEST-005' -Checksum
    Add-Content -LiteralPath (Join-Path $requests 'TEST-005.md') -Value 'Modified'
    Assert-Throws { & $command Receive TEST-005 } 'checksum mismatch'

    # Refuse a reparse point even when it points to an otherwise valid request.
    $junction = Join-Path $requests 'TEST-006.md'
    $null = New-Item -ItemType Junction -Path $junction -Target $tasks
    try { Assert-Throws { & $command Receive TEST-006 } 'Unsafe handoff path' }
    finally { [IO.Directory]::Delete($junction) }

    New-Request 'TEST-007'
    $jobs = @(1..2 | ForEach-Object { Start-Job -ArgumentList $command -ScriptBlock {
        param($Tool)
        try {
            $claim = & $Tool Receive TEST-007 -WarningAction SilentlyContinue
            @{ Status = $claim.Status; ClaimId = $claim.ClaimId; ChecksumVerified = $claim.ChecksumVerified }
        } catch { @{ Status = 'REFUSED'; Reason = $_.Exception.Message } }
    } })
    $outcomes = @($jobs | Receive-Job -Wait)
    $winner = @($outcomes | Where-Object Status -eq IN_PROGRESS)
    Assert-Test ($winner.Count -eq 1 -and -not $winner[0].ChecksumVerified -and @($outcomes | Where-Object Status -eq REFUSED).Count -eq 1) 'parallel claims have one winner and report missing checksum'
    Assert-Throws { & $command Recover TEST-007 -ClaimId $winner[0].ClaimId } 'Owner-approved'
    $ready = & $command Recover TEST-007 -ClaimId $winner[0].ClaimId -OwnerApproved
    Assert-Test ($ready.Status -eq 'READY') 'Owner authorizes recovery'
    $recovered = & $command Receive TEST-007 -WarningAction SilentlyContinue
    Assert-Test ($recovered.ClaimId -ne $winner[0].ClaimId) 'new claim token after recovery'
    Assert-Throws { & $command Block TEST-007 -ClaimId $winner[0].ClaimId } 'current local claim'
    Assert-Test ((& $command Block TEST-007 -ClaimId $recovered.ClaimId).Status -eq 'BLOCKED') 'explicit blocked state'
    Assert-Throws { & $command Receive TEST-007 -WarningAction SilentlyContinue } 'cannot be claimed'

    Set-Content -LiteralPath $report -Value 'password: synthetic-blocked'
    Assert-Throws { & $command Publish TEST-001 -ClaimId $first.ClaimId -Status COMPLETED -ShareApproved -ReportPath $report -ResponsePath $response } 'sensitive-data'
    Assert-Test ((Get-Content -LiteralPath $latest) -eq 'Old result pointer' -and -not (Test-Path -LiteralPath (Join-Path $tasks 'TEST-001'))) 'failed publish preserves old pointer and destination'
    Set-Content -LiteralPath $report -Value 'Offline report — tiếng Việt'
    $published = & $command Publish TEST-001 -ClaimId $first.ClaimId -Status PENDING_APPROVAL -ShareApproved -ReportPath $report -ResponsePath $response
    Assert-Test ($published.Status -eq 'PENDING_APPROVAL' -and (Get-Content $latest -Raw).Contains('Tasks/TEST-001/REPORT.md')) 'publish verifies files then updates pointer'
    Assert-Throws { & $command Receive TEST-001 } 'already exists'
    Assert-Throws { & $command Recover TEST-001 -ClaimId $first.ClaimId -OwnerApproved } 'already exists'
    $verified = & $command Read TEST-001
    Assert-Test ($verified.Status -eq 'VERIFIED' -and $verified.Contents['REPORT.md'].Contains('tiếng Việt')) 'readback validates bytes'
    Set-Content -LiteralPath $latest -Value 'A stale pointer'
    Assert-Test ((& $command Read TEST-001).Status -eq 'VERIFIED') 'direct read ignores stale pointer'
    Assert-Throws { & $command UpdateLatest TEST-001 } 'Owner approval'
    Assert-Test ((& $command UpdateLatest TEST-001 -OwnerApproved).Latest -eq 'VERIFIED') 'pointer repair verifies package and requires approval'


    New-Request 'TEST-008' -Checksum
    $lateClaim = & $command Receive TEST-008
    $before = (Get-FileHash -LiteralPath $latest).Hash
    $lock = [IO.File]::Open($latest,'Open','ReadWrite','None')
    try {
        Assert-Throws { & $command Publish TEST-008 -ClaimId $lateClaim.ClaimId -Status COMPLETED -ShareApproved -ReportPath $report -ResponsePath $response } 'used by another process'
    } finally { $lock.Dispose() }
    Assert-Test ((Get-FileHash -LiteralPath $latest).Hash -eq $before) 'pointer failure keeps old pointer'
    Assert-Test ((& $command Read TEST-008).Manifest.status -eq 'COMPLETED') 'verified package survives pointer failure'
    Assert-Throws { & $command Receive TEST-008 } 'already exists'
    Assert-Test ((& $command UpdateLatest TEST-008 -OwnerApproved).Latest -eq 'VERIFIED') 'repair publishes pointer without republishing bundle'

    $publishedReport = Join-Path $tasks 'TEST-001/REPORT.md'
    $saved = [IO.File]::ReadAllBytes($publishedReport)
    [IO.File]::Delete($publishedReport)
    Assert-Throws { & $command Read TEST-001 } 'PENDING'
    [IO.File]::WriteAllBytes($publishedReport,$saved)
    Add-Content -LiteralPath $publishedReport -Value 'Modified'
    Assert-Throws { & $command Read TEST-001 } 'PENDING.*Checksum mismatch'
    [IO.File]::WriteAllBytes($publishedReport,$saved)
    $manifestPath = Join-Path $tasks 'TEST-001/manifest.json'
    $m = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json -AsHashtable
    $m.project = 'Another-Project'
    Set-Content -LiteralPath $manifestPath -Value ($m | ConvertTo-Json -Depth 6)
    Assert-Throws { & $command Read TEST-001 } 'PENDING.*identity'
    'PASS: request guards, claim race/recovery, publish, readback, old pointer and invalid/incomplete bundles'
} finally {
    if ($jobs.Count) { $jobs | Remove-Job -Force }
    $env:WORKSTATION_HANDOFF_ROOT = $oldRoot
    $env:WORKSTATION_HANDOFF_STATE_ROOT = $oldState
    $resolved = (Resolve-Path -LiteralPath $base).ProviderPath
    if ($resolved -ne $base) { throw 'Unexpected fixture cleanup path' }
    Remove-Item -LiteralPath $resolved -Recurse -Force
}
