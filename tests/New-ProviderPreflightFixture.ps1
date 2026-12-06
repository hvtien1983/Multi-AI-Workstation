#Requires -Version 7.0

function New-ProviderPreflightFixture {
    param([string] $LauncherPath, [string] $KiloEntryPath)

    . (Join-Path (Split-Path -Parent $PSScriptRoot) 'WorkstationProviderPreflight.ps1')
    $now = [datetimeoffset]::UtcNow
    $providers = @{}
    $launchers = @{ Copilot = $LauncherPath; Antigravity = $LauncherPath; Kilo = $KiloEntryPath }
    foreach ($name in $launchers.Keys) {
        if (-not $launchers[$name]) { continue }
        $route = Get-WorkstationProviderRoute -Provider $name
        $record = @{
            CliAccount = 'fixture-account'; QuotaAccount = 'fixture-account'; OwnerConfirmed = $true
            Source = $route.Source; Plan = $route.Plan; Model = $route.Model; BackgroundModel = $route.BackgroundModel
            Route = $route.Route; ProbeStatus = 'VERIFIED'; QuotaStatus = 'SUFFICIENT'; QuotaRemaining = 10
            AdditionalUsage = 'DISABLED'; Fallback = 'NO_PAID_FALLBACK'
            VerifiedAtUtc = $now.ToString('o'); ExpiresAtUtc = $now.AddMinutes(12).ToString('o'); ResetAtUtc = $now.AddHours(1).ToString('o')
            LauncherSha256 = (Get-FileHash -LiteralPath $launchers[$name]).Hash
        }
        $providers[$name] = $record
    }
    @{ SchemaVersion = 1; Providers = $providers }
}
