#Requires -Version 7.0
[CmdletBinding()]
param([switch] $IncludeAntigravity, [string] $PreflightPath)

$ErrorActionPreference = 'Stop'
$bridge = Join-Path $PSScriptRoot 'Invoke-WorkstationAgent.ps1'

$providers = @('Copilot', 'Kilo')
if ($IncludeAntigravity) {
    $providers += 'Antigravity'
}

$results = foreach ($providerName in $providers) {
    try {
        $reply = & $bridge -Provider $providerName -SmokeTest -PreflightPath $PreflightPath
        [pscustomobject]@{ Provider = $providerName; Status = 'PASS'; Reply = $reply }
    } catch {
        [pscustomobject]@{ Provider = $providerName; Status = 'FAIL'; Reply = $_.Exception.Message }
    }
}

$results | ConvertTo-Json -AsArray
if ($results.Status -contains 'FAIL') {
    exit 1
}
