#Requires -Version 7.0
[CmdletBinding()]
param(
    [switch] $IncludeAntigravity,
    [string] $PreflightPath,
    [string] $CopilotPath,
    [string] $AntigravityPath
)

$ErrorActionPreference = 'Stop'
$bridge = Join-Path $PSScriptRoot 'Invoke-WorkstationAgent.ps1'

$providers = @('Copilot', 'Kilo')
if ($IncludeAntigravity) {
    $providers += 'Antigravity'
}

$launcherParameters = @{}
if ($PSBoundParameters.ContainsKey('CopilotPath')) { $launcherParameters.CopilotPath = $CopilotPath }
if ($PSBoundParameters.ContainsKey('AntigravityPath')) { $launcherParameters.AntigravityPath = $AntigravityPath }

$results = foreach ($providerName in $providers) {
    try {
        $reply = & $bridge -Provider $providerName -SmokeTest -PreflightPath $PreflightPath @launcherParameters
        [pscustomobject]@{ Provider = $providerName; Status = 'PASS'; Reply = $reply }
    } catch {
        [pscustomobject]@{ Provider = $providerName; Status = 'FAIL'; Reply = $_.Exception.Message }
    }
}

$results | ConvertTo-Json -AsArray
if ($results.Status -contains 'FAIL') {
    exit 1
}
exit 0
