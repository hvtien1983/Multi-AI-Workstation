#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$fixture = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ('ws-retention-' + [guid]::NewGuid()))
function Assert-Check($condition, $message) { if (-not $condition) { throw $message } }

try {
    $asOf = [DateTimeOffset]::Parse('2026-12-06T00:00:00Z')
    function Add-Fixture([int] $Age, [string] $Kind) {
        $id = [guid]::NewGuid().ToString()
        $f = Join-Path $fixture.FullName "$id.jsonl"
        $first = @{SchemaVersion=1;TaskId=$id;Type='task_started';Timestamp=$asOf.AddDays(-$Age).ToString('o');Data=@{}}
        $last = @{SchemaVersion=1;TaskId=$id;Type='task_completed';Timestamp=$asOf.AddDays(-$Age).ToString('o');Data=@{ContentStored=$false}}
        if ($Kind -eq 'legacy') { $first.Data.Task = 'Historical synthetic fixture'; $last.Data.Remove('ContentStored') }
        if ($Kind -eq 'mixed') { $first.Data.Task = 'Should never be eligible' }
        if ($Kind -eq 'foreign') { $first.TaskId = [guid]::NewGuid().ToString() }
        if ($Kind -eq 'partial') { $last.Type = 'provider_completed' }
        @($first,$last) | ForEach-Object { $_ | ConvertTo-Json -Depth 4 -Compress } | Set-Content -LiteralPath $f -Encoding utf8NoBOM
        return $id
    }
    $expired = Add-Fixture 31 metadata
    $boundary = Add-Fixture 30 metadata
    $null = Add-Fixture 29 metadata
    $null = Add-Fixture 45 legacy
    $null = Add-Fixture 45 mixed
    $null = Add-Fixture 45 foreign
    $null = Add-Fixture 45 partial
    Set-Content -LiteralPath (Join-Path $fixture.FullName 'report.md') -Value 'Internal report fixture'
    $before = @(Get-ChildItem $fixture.FullName -File | Get-FileHash | ForEach-Object {"$($_.Path):$($_.Hash)"})
    $listed = @(& (Join-Path $root 'Get-WorkstationJournalRetention.ps1') -Path $fixture.FullName -AsOf $asOf)
    Assert-Check ($listed.Count -eq 2 -and $expired -in $listed.TaskId -and $boundary -in $listed.TaskId) 'Unexpected retention candidates'
    $after = @(Get-ChildItem $fixture.FullName -File | Get-FileHash | ForEach-Object {"$($_.Path):$($_.Hash)"})
    Assert-Check (-not @(Compare-Object $before $after).Count) 'Dry-run changed test files'
    'PASS retention 29/30/31 days, historical/mixed/incomplete/foreign/report skipped, hashes unchanged'

    $aclPath = (New-Item -ItemType Directory -Path (Join-Path $fixture.FullName 'acl')).FullName
    $original = Get-Acl -LiteralPath $aclPath
    $rules = Get-Acl -LiteralPath $aclPath
    $rules.SetAccessRuleProtection($true,$false)
    foreach ($rule in @($rules.Access)) { $rules.RemoveAccessRuleSpecific($rule) }
    $userSid = [Security.Principal.WindowsIdentity]::GetCurrent().User
    $admins = [Security.Principal.SecurityIdentifier]::new('S-1-5-32-544')
    $system = [Security.Principal.SecurityIdentifier]::new('S-1-5-18')
    foreach ($entry in @(@{Sid=$userSid;Rights='Modify'},@{Sid=$admins;Rights='FullControl'},@{Sid=$system;Rights='FullControl'})) {
        $rules.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($entry.Sid,$entry.Rights,'ContainerInherit,ObjectInherit','None','Allow'))
    }
    Set-Acl -LiteralPath $aclPath -AclObject $rules
    try {
        $current = Get-Acl -LiteralPath $aclPath
        $allowed = @($current.Access | ForEach-Object {$_.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value})
        Assert-Check ($current.AreAccessRulesProtected -and -not @(Compare-Object ($allowed|Sort-Object) (@($userSid.Value,$admins.Value,$system.Value)|Sort-Object)).Count) 'Unexpected fixture ACL'
        $sample = Join-Path $aclPath 'journal.jsonl'
        $record = '{"Type":"task_completed"}'
        Set-Content -LiteralPath $sample -Value $record -Encoding utf8NoBOM
        Assert-Check ((Get-Content -LiteralPath $sample) -ceq $record) 'Operating account cannot read/write'
    } finally {
        # Restore the DACL only: writing the full descriptor needs SeSecurityPrivilege.
        $restore = [Security.AccessControl.DirectorySecurity]::new()
        $restore.SetSecurityDescriptorSddlForm($original.GetSecurityDescriptorSddlForm('Access'), 'Access')
        [IO.FileSystemAclExtensions]::SetAccessControl([IO.DirectoryInfo]::new($aclPath), $restore)
    }
    $restored = Get-Acl -LiteralPath $aclPath
    Assert-Check ($restored.GetSecurityDescriptorSddlForm('Access') -ceq $original.GetSecurityDescriptorSddlForm('Access')) 'Fixture DACL restore differs'
    'PASS fixture ACL, operating account read/write, original DACL restored'

    $shim = Join-Path $fixture.FullName 'fake-skill-cli.ps1'
    $source = '
param($SkillRoot, $PolicyPath, [string]$DataClassification = "UNKNOWN")
$skill = Join-Path $SkillRoot "multi-ai-orchestrator/SKILL.md"
if ((Get-Content -LiteralPath $skill -Raw) -notmatch "(?m)^name: multi-ai-orchestrator\s*$" -or
    (Get-Content -LiteralPath $skill -Raw) -notmatch "-DataClassification") { exit 2 }
. $PolicyPath
Get-WorkstationDataDecision -Classification $DataClassification -Text "public fixture" | ConvertTo-Json -Compress
'
    Set-Content -LiteralPath $shim -Value $source -Encoding utf8NoBOM
    $skillRoot = Join-Path $root 'skills'
    $policy = Join-Path $root 'WorkstationDataPolicy.ps1'
    $allowed = pwsh -NoProfile -File $shim -SkillRoot $skillRoot -PolicyPath $policy -DataClassification PUBLIC | ConvertFrom-Json
    if ($LASTEXITCODE -ne 0) { throw 'Fake CLI explicit classification failed' }
    $denied = pwsh -NoProfile -File $shim -SkillRoot $skillRoot -PolicyPath $policy | ConvertFrom-Json
    if ($LASTEXITCODE -ne 0) { throw 'Fake CLI default classification failed' }
    Assert-Check ($allowed.Classification -eq 'PUBLIC' -and $allowed.Decision -eq 'ALLOW' -and $denied.Classification -eq 'UNKNOWN' -and $denied.Decision -eq 'DENY') 'Unexpected fake skill routing'
    'PASS simulated skill discovery in fresh processes and explicit/default classification'
} finally {
    $path = (Resolve-Path -LiteralPath $fixture.FullName).ProviderPath
    $temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    if ($path.StartsWith($temp,[StringComparison]::OrdinalIgnoreCase) -and (Split-Path -Leaf $path) -like 'ws-retention-*') { Remove-Item -LiteralPath $path -Recurse -Force }
}