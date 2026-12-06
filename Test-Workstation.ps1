#Requires -Version 7.0
[CmdletBinding()]
param([switch] $IncludeAntigravity)

$ErrorActionPreference = 'Stop'
$bridge = Join-Path $PSScriptRoot 'Invoke-WorkstationAgent.ps1'

$providers = @('Copilot', 'Kilo')
if ($IncludeAntigravity) {
    $providers += 'Antigravity'
}

$results = foreach ($providerName in $providers) {
    try {
        $reply = & $bridge -Provider $providerName -SmokeTest
        [pscustomobject]@{ Provider = $providerName; Status = 'PASS'; Reply = $reply }
    } catch {
        [pscustomobject]@{ Provider = $providerName; Status = 'FAIL'; Reply = $_.Exception.Message }
    }
}

$results | ConvertTo-Json -AsArray
if ($results.Status -contains 'FAIL') {
    exit 1
}
