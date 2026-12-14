function Assert-LocalPilotPath([string]$Path) {
 # A trusted installation and its DB directory must be protected by Windows ACLs.
 # Reject path redirection through existing symlinks/junctions as well as UNC paths.
 if ($Path -notmatch '^[A-Za-z]:\\[^:]+' -or $Path.Substring(2).Contains(':')) {
  throw 'PILOT_CONFIG_INVALID'
 }
 $fullPath = [IO.Path]::GetFullPath($Path)
 $root = [IO.Path]::GetPathRoot($fullPath)
 if ([IO.DriveInfo]::new($root).DriveType -ne [IO.DriveType]::Fixed) {
  throw 'PILOT_CONFIG_INVALID'
 }
 for ($part = $fullPath; $part; $part = [IO.Path]::GetDirectoryName($part)) {
  try { $attributes = [IO.File]::GetAttributes($part) }
  catch [IO.FileNotFoundException], [IO.DirectoryNotFoundException] { continue }
  if ($attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'PILOT_CONFIG_INVALID' }
 }
 return $fullPath
}

function Read-PilotConfiguration([string]$InstallRoot = $PSScriptRoot) {
 try {
  $path = Assert-LocalPilotPath (Join-Path $InstallRoot '.workstation/maiw-task.local.json')
  $config = [IO.File]::ReadAllText($path, [Text.UTF8Encoding]::new($false, $true)) |
   ConvertFrom-Json -AsHashtable
  if ($config -isnot [System.Collections.IDictionary] -or
      @($config.Keys | Where-Object { $_ -cnotin @('schemaVersion','projectRef','storePath','ownerSid','readOnlyR0','htmlR1','kiloPilot') }).Count -or
      $config.schemaVersion -isnot [long] -or $config.schemaVersion -ne 1 -or
      $config.projectRef -isnot [string] -or $config.projectRef -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$' -or
      $config.storePath -isnot [string] -or $config.ownerSid -isnot [string]) {
   throw 'PILOT_CONFIG_INVALID'
  }
  $result = @{
   ProjectRef = $config.projectRef
   OwnerSid = [Security.Principal.SecurityIdentifier]::new($config.ownerSid).Value
   StorePath = Assert-LocalPilotPath $config.storePath
  }
  foreach ($routeName in 'readOnlyR0','htmlR1') {
   if (-not $config.Contains($routeName)) { continue }
   $route = $config[$routeName]
   $approved = [guid]::Empty
   if ($route -isnot [System.Collections.IDictionary] -or $route.Count -ne 4 -or
       $route.workspaceRef -isnot [string] -or $route.workspaceRef -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$' -or
       $route.workspaceRef -iin @('synthetic','synthetic-git') -or
       $route.repoPath -isnot [string] -or $route.baselineSha -isnot [string] -or
       $route.baselineSha -cnotmatch '^[0-9a-f]{40}$' -or
       $route.approvedTaskId -isnot [string] -or -not [guid]::TryParseExact($route.approvedTaskId, 'D', [ref]$approved)) {
    throw 'PILOT_CONFIG_INVALID'
   }
   $result[$routeName] = @{
    WorkspaceRef = $route.workspaceRef
    RepoPath = Assert-LocalPilotPath $route.repoPath
    BaselineSha = $route.baselineSha
    ApprovedTaskId = $approved.ToString('D')
   }
  }
  if ($result.ReadOnlyR0 -and $result.HtmlR1 -and $result.ReadOnlyR0.WorkspaceRef -ieq $result.HtmlR1.WorkspaceRef) {
   throw 'PILOT_CONFIG_INVALID'
  }
  if ($config.Contains('kiloPilot')) {
   $route = $config.kiloPilot
   $approved = [guid]::Empty
   if ($route -isnot [System.Collections.IDictionary] -or
       @($route.Keys | Where-Object { $_ -cnotin @('preflightPath','baselineSha','approvedTaskId','applyRepoPath') }).Count -or
       $route.preflightPath -isnot [string] -or $route.baselineSha -isnot [string] -or
       $route.baselineSha -cnotmatch '^[0-9a-f]{40}$' -or $route.approvedTaskId -isnot [string] -or
       -not [guid]::TryParseExact($route.approvedTaskId, 'D', [ref]$approved)) { throw 'PILOT_CONFIG_INVALID' }
   $result.KiloPilot = @{
    PreflightPath = Assert-LocalPilotPath $route.preflightPath
    BaselineSha = $route.baselineSha
    ApprovedTaskId = $approved.ToString('D')
   }
   if ($route.Contains('applyRepoPath')) {
    if ($route.applyRepoPath -isnot [string]) { throw 'PILOT_CONFIG_INVALID' }
    $result.KiloPilot.ApplyRepoPath = Assert-LocalPilotPath $route.applyRepoPath
   }
  }
  foreach ($routeName in 'ReadOnlyR0','HtmlR1') {
   if ($result[$routeName] -and $result[$routeName].WorkspaceRef -ieq 'synthetic-kilo') { throw 'PILOT_CONFIG_INVALID' }
  }
  return $result
 } catch [IO.FileNotFoundException], [IO.DirectoryNotFoundException] {
  throw 'PILOT_CONFIG_MISSING'
 } catch {
  throw 'PILOT_CONFIG_INVALID'
 }
}

function Assert-PilotOwner($Config) {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    try {
        if ($identity.User.Value -cne $Config.OwnerSid) { throw 'OWNER_REQUIRED' }
    } finally { $identity.Dispose() }
}
