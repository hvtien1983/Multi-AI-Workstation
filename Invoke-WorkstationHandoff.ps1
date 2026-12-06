#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('Receive','Publish','Read','Block','Recover','UpdateLatest')]
    [string] $Action,

    [Parameter(Mandatory)]
    [ValidatePattern('\A[A-Z][A-Z0-9]*(?:-[A-Z0-9]+){1,5}\z')]
    [ValidateLength(3,64)]
    [string] $TaskId,

    [string] $Root = $env:WORKSTATION_HANDOFF_ROOT,
    [guid] $ClaimId,
    [string] $ReportPath,
    [string] $ResponsePath,
    [ValidateSet('COMPLETED','PENDING_APPROVAL','BLOCKED')]
    [string] $Status,
    [ValidatePattern('\A[0-9a-f]{40}\z')]
    [string] $Commit,
    [switch] $ShareApproved,
    [switch] $OwnerApproved
)

$ErrorActionPreference = 'Stop'
$project = 'Multi-AI-Workstation'
$TaskId = $TaskId.ToUpperInvariant()
$utf8 = [Text.UTF8Encoding]::new($false, $true)
$names = 'REPORT.md','RESPONSE.md'
$shaPattern = '\A[0-9a-f]{64}\z'
$gitPattern = '\A[0-9a-f]{40}\z'

function Assert-SafePath([string] $Path, [bool] $Directory) {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($item -and (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $item.PSIsContainer -ne $Directory)) {
        throw "Unsafe handoff path: $Path"
    }
}

function Assert-SafeDirectoryChain([string] $Path) {
    for ($directory = [IO.DirectoryInfo]::new($Path); $directory; $directory = $directory.Parent) {
        Assert-SafePath $directory.FullName $true
    }
}

function Get-Hash([byte[]] $Bytes) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Bytes)).ToLowerInvariant()
}

function Write-LocalState($State) {
    $temporary = "$statePath.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        [IO.File]::WriteAllText($temporary, ($State | ConvertTo-Json -Depth 5), $utf8)
        [IO.File]::Move($temporary, $statePath, $true)
    } finally {
        [IO.File]::Delete($temporary)
    }
}

function Get-Request {
    $path = Join-Path $requests "$TaskId.md"
    $sidecar = "$path.sha256"
    Assert-SafePath $path $false
    Assert-SafePath $sidecar $false
    if (-not [IO.File]::Exists($path)) { throw "Request is missing or pending sync: $TaskId" }
    $bytes = [IO.File]::ReadAllBytes($path)
    $hash = Get-Hash $bytes
    $verified = [IO.File]::Exists($sidecar)
    if ($verified) {
        $expected = [IO.File]::ReadAllText($sidecar, $utf8).Trim()
        if ($expected -notmatch $shaPattern -or $hash -ine $expected) { throw 'Request checksum mismatch' }
    } else {
        Write-Warning 'No request SHA-256 sidecar. The reported hash identifies the bytes read, but has no independent checksum to compare.'
    }
    $body = $utf8.GetString($bytes).TrimStart([char]0xfeff)
    $header = ($body -split '(?m)^#{2,}\s', 2)[0]
    if ($header -notmatch "(?m)\A# $([regex]::Escape($TaskId))(?:[ \t]+|\r?$)") {
        throw 'Request title does not match TaskId'
    }
    $projects = [regex]::Matches($header, '(?im)(?:^|[.][ \t]+)Project:[ \t]*([^\r\n.]+)')
    $approvals = [regex]::Matches($header, '(?im)(?:^|[.][ \t]+)Status:[ \t]*([^\r\n.]+)')
    $baselines = [regex]::Matches($header, '(?im)(?:^|[.][ \t]+)Baseline:[ \t]*([^\r\n.]+)')
    if ($projects.Count -ne 1 -or $projects[0].Groups[1].Value.Trim() -cnotin $project, 'Multi-AI Workstation') { throw 'Request project mismatch' }
    if ($approvals.Count -ne 1 -or $approvals[0].Groups[1].Value.Trim() -cne 'OWNER_APPROVED / READY') {
        throw 'Request requires OWNER_APPROVED / READY'
    }
    if ($baselines.Count -ne 1 -or $baselines[0].Groups[1].Value.Trim() -notmatch $gitPattern) {
        throw 'Request requires one full baseline SHA'
    }
    $baseline = $baselines[0].Groups[1].Value.Trim().ToLowerInvariant()
    return @{ Baseline = $baseline; Sha256 = $hash; ChecksumVerified = $verified; Content = $body }
}

function Get-RepoHead {
    $head = git -c "safe.directory=$PSScriptRoot" -C $PSScriptRoot rev-parse --verify HEAD
    if ($LASTEXITCODE -ne 0 -or $head -notmatch $gitPattern) { throw 'Cannot verify checkout HEAD' }
    return $head
}

function Read-Package([string] $Directory, [switch] $Legacy) {
    Assert-SafePath $Directory $true
    try {
        $manifestPath = Join-Path $Directory 'manifest.json'
        Assert-SafePath $manifestPath $false
        $manifest = [IO.File]::ReadAllText($manifestPath, $utf8) | ConvertFrom-Json -AsHashtable
        $isLegacy = $Legacy -and -not $manifest.Contains('project')
        if ($manifest.schemaVersion -ne 1 -or $manifest.taskId -cne $TaskId -or $manifest.baseline -notmatch $gitPattern -or
            ($manifest.Contains('project') -and $manifest.project -cne $project) -or
            (-not $isLegacy -and ($manifest.project -cne $project -or $manifest.status -cnotin $terminalStates -or
                ($manifest.Contains('commitSha') -and $manifest.commitSha -notmatch $gitPattern))) -or
            $manifest.files -isnot [Collections.IDictionary] -or $manifest.files.Count -ne $names.Count) {
            throw 'Manifest identity, schema or status is invalid'
        }
        $timestamp = $manifest.handoffAtUtc
        if ($timestamp -is [datetime]) { $timestamp = $timestamp.ToString('o') }
        $parsed = [datetimeoffset]::MinValue
        if (-not $isLegacy -and ($timestamp -notmatch '(?:Z|\+00:00)\z' -or
                -not [datetimeoffset]::TryParse($timestamp, [ref]$parsed) -or $parsed.Offset -ne [timespan]::Zero)) {
            throw 'Manifest UTC timestamp is invalid'
        }
        $contents = @{}
        foreach ($name in $names) {
            $path = Join-Path $Directory $name
            Assert-SafePath $path $false
            $bytes = [IO.File]::ReadAllBytes($path)
            if ($manifest.files[$name].sha256 -notmatch $shaPattern -or (Get-Hash $bytes) -ine $manifest.files[$name].sha256) {
                throw "Checksum mismatch for $name"
            }
            $contents[$name] = $utf8.GetString($bytes)
        }
        return @{ TaskId = $TaskId; Status = 'VERIFIED'; Manifest = $manifest; Contents = $contents }
    } catch {
        throw "PENDING: $TaskId package is incomplete, unsafe or failed verification. $($_.Exception.Message)"
    }
}

function Set-Latest {
    $latest = Join-Path $projectRoot 'LATEST.md'
    Assert-SafePath $latest $false
    $pointer = "# Bàn giao mới nhất — $project" + [Environment]::NewLine +
        [Environment]::NewLine + "TaskId: $TaskId" + [Environment]::NewLine +
        [Environment]::NewLine + ($(@($names) + 'manifest.json' | ForEach-Object {
            "- [$_](Tasks/$TaskId/$_)"
        }) -join [Environment]::NewLine) + [Environment]::NewLine
    # Keep the existing Drive file identity and exclude concurrent local writers.
    $stream = [IO.File]::Open($latest, 'OpenOrCreate', 'ReadWrite', 'None')
    try {
        $previous = [IO.MemoryStream]::new()
        try {
            $stream.CopyTo($previous)
            $oldBytes = $previous.ToArray()
        } finally {
            $previous.Dispose()
        }
        $bytes = $utf8.GetBytes($pointer)
        try {
            $stream.Position = 0
            $stream.Write($bytes)
            $stream.SetLength($bytes.Length)
            $stream.Flush()
            $readback = [byte[]]::new($bytes.Length)
            $stream.Position = 0
            $offset = 0
            while ($offset -lt $readback.Length) {
                $count = $stream.Read($readback, $offset, $readback.Length - $offset)
                if (-not $count) { throw 'LATEST readback ended early' }
                $offset += $count
            }
            if ((Get-Hash $readback) -ne (Get-Hash $bytes)) { throw 'LATEST readback mismatch' }
        } catch {
            $stream.Position = 0
            $stream.Write($oldBytes)
            $stream.SetLength($oldBytes.Length)
            $stream.Flush()
            throw
        }
    } finally {
        $stream.Dispose()
    }
}

function Get-ReviewedArtifact([string] $Path, [string] $Name) {
    if (-not $Path -or [IO.Path]::GetFileName($Path) -cne $Name) { throw "Expected an explicit $Name artifact" }
    $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    Assert-SafeDirectoryChain ([IO.Path]::GetDirectoryName($fullPath))
    Assert-SafePath $fullPath $false
    $bytes = [IO.File]::ReadAllBytes($fullPath)
    $content = $utf8.GetString($bytes)
    if ([string]::IsNullOrWhiteSpace($content) -or $content -match $sensitivePattern) {
        throw "$Name is empty or matches a sensitive-data pattern"
    }
    return ,$bytes
}

if (-not $Root -or -not [IO.Path]::IsPathFullyQualified($Root)) { throw 'Configure an absolute WORKSTATION_HANDOFF_ROOT' }
$rootPath = [IO.Path]::GetFullPath($Root)
$projectRoot = Join-Path $rootPath $project
$requests = Join-Path $projectRoot 'Requests'
$tasks = Join-Path $projectRoot 'Tasks'
$destination = Join-Path $tasks $TaskId
Assert-SafeDirectoryChain $destination
Assert-SafeDirectoryChain $requests
foreach ($path in $requests, $tasks, (Join-Path $projectRoot 'Decisions')) {
    Assert-SafeDirectoryChain $path
    if (-not [IO.Directory]::Exists($path)) { throw "Handoff layout is missing: $path" }
}

$terminalStates = 'COMPLETED','PENDING_APPROVAL','BLOCKED'
$sensitivePattern = '(?im)-----BEGIN .*PRIVATE KEY-----|(?:gh[pousr]_|github_pat_|sk-(?:proj-)?)[A-Za-z0-9_-]{20,}|AIza[0-9A-Za-z_-]{35}|Authorization\s*:\s*Bearer\s+\S+|(?:api[_ -]?key|password|access[_ -]?token|refresh[_ -]?token)\s*[:=]\s*\S+|^[ \t]*\{.*"(?:SchemaVersion|ExecutionStatus|TaskId)"|[A-Z]:[\\/](?:Users|Documents and Settings)[\\/]'
if ($Action -eq 'Read') { return Read-Package $destination -Legacy }

$stateBase = $env:WORKSTATION_HANDOFF_STATE_ROOT
if (-not $stateBase) { $stateBase = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'WorkstationHandoff' }
if (-not [IO.Path]::IsPathFullyQualified($stateBase)) { throw 'Handoff state root must be absolute and local' }
$stateBase = [IO.Path]::GetFullPath($stateBase)
$drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($stateBase))
if ($drive.DriveType -ne [IO.DriveType]::Fixed -or $stateBase -ieq $rootPath -or
    $stateBase.StartsWith(([IO.Path]::TrimEndingDirectorySeparator($rootPath) + [IO.Path]::DirectorySeparatorChar), [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Claim state must be on a local fixed volume outside the handoff tree'
}
$stateRoot = Join-Path $stateBase $project
Assert-SafeDirectoryChain $stateRoot
$null = [IO.Directory]::CreateDirectory($stateRoot)
$statePath = Join-Path $stateRoot "$TaskId.json"
$gatePath = Join-Path $stateRoot 'handoff.lock'
Assert-SafePath $statePath $false
Assert-SafePath $gatePath $false
try {
    $gate = [IO.File]::Open($gatePath, 'OpenOrCreate', 'ReadWrite', 'None')
} catch [IO.IOException] {
    throw 'Local handoff is busy. Recheck state before submitting another operation.'
}
try {
    $state = if ([IO.File]::Exists($statePath)) { [IO.File]::ReadAllText($statePath, $utf8) | ConvertFrom-Json -AsHashtable }
    if ($state -and ($state.TaskId -cne $TaskId -or $state.Status -cnotin (@('READY','IN_PROGRESS') + $terminalStates))) {
        throw 'Invalid local claim state'
    }

    if ($Action -eq 'UpdateLatest') {
        if (-not $OwnerApproved) { throw 'Owner approval required to repoint LATEST' }
        $package = Read-Package $destination
        Set-Latest
        return @{ TaskId = $TaskId; Status = $package.Manifest.status; Latest = 'VERIFIED' }
    }

    if ([IO.Directory]::Exists($destination)) { throw "A result already exists for $TaskId. Verify it with Read. A rerun would overwrite history." }
    if ($Action -eq 'Receive') {
        if ($state -and $state.Status -ne 'READY') { throw "Task cannot be claimed in state $($state.Status)" }
        $request = Get-Request
        if ((Get-RepoHead) -ne $request.Baseline) { throw 'Stale request baseline' }
        $state = @{ TaskId = $TaskId; Status = 'IN_PROGRESS'; ClaimId = [guid]::NewGuid().ToString(); Baseline = $request.Baseline; RequestSha256 = $request.Sha256; UpdatedAtUtc = [datetime]::UtcNow.ToString('o') }
        Write-LocalState $state
        return $state + @{ ChecksumVerified = $request.ChecksumVerified; Content = $request.Content }
    }

    if (-not $state -or $state.ClaimId -ne $ClaimId.ToString()) { throw 'The current local claim ID is required' }
    if ($Action -eq 'Recover') {
        if (-not $OwnerApproved -or $state.Status -notin 'IN_PROGRESS','BLOCKED') { throw 'Owner-approved recovery requires an active or blocked unpublished claim' }
        $state.Status = 'READY'
        $state.ClaimId = $null
        $state.UpdatedAtUtc = [datetime]::UtcNow.ToString('o')
        Write-LocalState $state
        return @{ TaskId = $TaskId; Status = 'READY' }
    }
    if ($state.Status -ne 'IN_PROGRESS') { throw "Current claim is $($state.Status)" }
    if ($Action -eq 'Block') {
        $state.Status = 'BLOCKED'
        $state.UpdatedAtUtc = [datetime]::UtcNow.ToString('o')
        Write-LocalState $state
        return @{ TaskId = $TaskId; Status = 'BLOCKED' }
    }

    if (-not $ShareApproved -or -not $Status) { throw 'Publish requires a terminal Status and explicit review with ShareApproved' }
    $request = Get-Request
    if ($request.Sha256 -ne $state.RequestSha256 -or $request.Baseline -ne $state.Baseline) { throw 'Request changed after claim' }
    $head = Get-RepoHead
    if (($Commit -and $head -ne $Commit) -or (-not $Commit -and $head -ne $state.Baseline)) { throw 'HEAD does not match the claim baseline or supplied commit' }
    if ($Commit) {
        git -c "safe.directory=$PSScriptRoot" -C $PSScriptRoot merge-base --is-ancestor $state.Baseline $Commit
        if ($LASTEXITCODE -ne 0) { throw 'Supplied commit is outside the claim baseline history' }
    }
    $report = Get-ReviewedArtifact $ReportPath 'REPORT.md'
    $response = Get-ReviewedArtifact $ResponsePath 'RESPONSE.md'
    Assert-SafePath (Join-Path $projectRoot 'LATEST.md') $false
    $manifest = [ordered]@{ schemaVersion = 1; project = $project; taskId = $TaskId; baseline = $state.Baseline; status = $Status; handoffAtUtc = [datetime]::UtcNow.ToString('o'); files = @{ 'REPORT.md' = @{ sha256 = Get-Hash $report }; 'RESPONSE.md' = @{ sha256 = Get-Hash $response } } }
    if ($Commit) { $manifest.commitSha = $Commit }
    $stage = Join-Path $tasks ".staging-$TaskId-$([guid]::NewGuid().ToString('N'))"
    $null = New-Item -ItemType Directory -Path $stage
    try {
        [IO.File]::WriteAllBytes((Join-Path $stage 'REPORT.md'), $report)
        [IO.File]::WriteAllBytes((Join-Path $stage 'RESPONSE.md'), $response)
        [IO.File]::WriteAllText((Join-Path $stage 'manifest.json'), ($manifest | ConvertTo-Json -Depth 6), $utf8)
        $null = Read-Package $stage
        [IO.Directory]::Move($stage, $destination)
    } finally {
        if ([IO.Directory]::Exists($stage)) {
            Assert-SafeDirectoryChain $stage
            foreach ($name in @($names) + 'manifest.json') { [IO.File]::Delete((Join-Path $stage $name)) }
            [IO.Directory]::Delete($stage)
        }
    }
    $null = Read-Package $destination
    $state.Status = $Status
    $state.UpdatedAtUtc = [datetime]::UtcNow.ToString('o')
    Write-LocalState $state
    Set-Latest
    return @{ TaskId = $TaskId; Status = $Status; Latest = 'VERIFIED'; Manifest = $manifest }
} finally {
    $gate.Dispose()
}
