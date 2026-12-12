# Run as the Windows account that will confirm operations as Owner.
[CmdletBinding(PositionalBinding=$false, DefaultParameterSetName='Install')]
param(
    [Parameter(Mandatory,ParameterSetName='Install')][ValidatePattern('^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$')][string]$ProjectRef,
    [Parameter(Mandatory,ParameterSetName='Install')][string]$CodexAccount,
    [Parameter(Mandatory,ParameterSetName='Update')][switch]$Update,
    [string]$InstallPath
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/WorkstationMaiwPilotConfig.ps1"

$localAppData = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
if (-not $InstallPath) { $InstallPath = Join-Path $localAppData 'MAIW-SyntheticPilot' }
$install = Assert-LocalPilotPath $InstallPath
# Publish the store first so the CLI can use it as soon as the CLI is replaced.
$legacyScripts = @('WorkstationTaskStore.ps1','Invoke-MaiwTask.ps1','WorkstationMaiwOwnerApproval.ps1',
    'Confirm-MaiwPilotTask.ps1','WorkstationMaiwPilotConfig.ps1')
$scripts = @('WorkstationMaiwGitFixture.ps1','WorkstationMaiwKiloPilot.ps1','WorkstationMaiwApply.ps1',
    'Invoke-WorkstationAgent.ps1','WorkstationDataPolicy.ps1','WorkstationOutputConstraints.ps1',
    'WorkstationProviderPreflight.ps1','WorkstationProcess.ps1','WorkstationProcessJob.cs') + $legacyScripts
if ($Update) {
    $current = Read-PilotConfiguration $install
    Assert-PilotOwner $current
    foreach ($name in $scripts) {
        $destination = Assert-LocalPilotPath (Join-Path $install $name)
        if (-not [IO.File]::Exists($destination) -and $name -in $legacyScripts) { throw "Pilot script missing: $name" }
    }
    foreach ($name in $scripts) {
        $destination = Join-Path $install $name
        $staged = Join-Path $install ("update-" + [guid]::NewGuid().ToString('N') + '.tmp')
        try {
            [IO.File]::Copy((Join-Path $PSScriptRoot $name), $staged)
            if ([IO.File]::Exists($destination)) {
                [IO.File]::Replace($staged, $destination, [NullString]::Value)
            } else {
                [IO.File]::Move($staged, $destination)
            }
        } finally {
            if ([IO.File]::Exists($staged)) { [IO.File]::Delete($staged) }
        }
    }
    return [pscustomobject]@{ InstallPath = $install; ProjectRef = $current.ProjectRef; Updated = $true }
}

$owner = [Security.Principal.WindowsIdentity]::GetCurrent().User
$codex = [Security.Principal.NTAccount]::new($CodexAccount).Translate([Security.Principal.SecurityIdentifier])
$administrators = [Security.Principal.SecurityIdentifier]::new('S-1-5-32-544')
if ($owner.Equals($codex)) {
    throw 'Owner and Codex Desktop must use different Windows accounts.'
}
$codexUser = Get-LocalUser -SID $codex
if (-not $codexUser.Enabled -or @((Get-LocalGroupMember -SID $administrators).SID.Value) -contains $codex.Value) {
    throw 'Codex Desktop must use an enabled standard local Windows account.'
}

if (Test-Path -LiteralPath $install) {
    throw 'A pilot installation already exists. Preserve its database and configuration.'
}
if (-not [IO.Directory]::Exists([IO.Path]::GetDirectoryName($install))) {
    throw 'The installation parent must be an existing trusted directory.'
}

$acl = [Security.AccessControl.DirectorySecurity]::new()
$acl.SetOwner($owner)
$acl.SetAccessRuleProtection($true, $false)
$system = [Security.Principal.SecurityIdentifier]::new('S-1-5-18')
$inheritance = [Security.AccessControl.InheritanceFlags]::ContainerInherit -bor
    [Security.AccessControl.InheritanceFlags]::ObjectInherit
foreach ($sid in @($owner, $administrators, $system)) {
    $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new(
        $sid, 'FullControl', $inheritance, 'None', 'Allow'))
}
[IO.FileSystemAclExtensions]::Create([IO.DirectoryInfo]::new($install), $acl)

$configDirectory = Join-Path $install '.workstation'
$null = [IO.Directory]::CreateDirectory($configDirectory)
foreach ($file in $scripts) {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $file) -Destination $install
}
$config = [ordered]@{
    schemaVersion = 1
    projectRef = $ProjectRef
    storePath = Join-Path $configDirectory 'tasks.db'
    ownerSid = $owner.Value
}
$config | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $configDirectory 'maiw-task.local.json') -Encoding utf8

[pscustomobject]@{
    InstallPath = $install
    OwnerSid = $owner.Value
    CodexSid = $codex.Value
    ProjectRef = $ProjectRef
}
