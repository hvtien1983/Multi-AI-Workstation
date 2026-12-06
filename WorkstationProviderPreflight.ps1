#Requires -Version 7.0

function Get-WorkstationProviderRoute {
    param([string] $Provider)

    switch ($Provider) {
        Copilot {
            @{ Provider = 'Copilot'; Model = 'claude-haiku-4.5'; BackgroundModel = $null; Route = 'GITHUB_SUBSCRIPTION'; QuotaKind = 'AI_CREDITS'; Source = 'OWNER_GITHUB_BILLING'; Plan = 'PRO_ACTIVE' }
        }
        Antigravity {
            @{ Provider = 'Antigravity'; Model = 'gemini-4-hydrogen-low'; BackgroundModel = $null; Route = 'ANTIGRAVITY_INCLUDED'; QuotaKind = 'INCLUDED_MODEL_QUOTA'; Source = 'OWNER_ANTIGRAVITY_USAGE'; Plan = 'INCLUDED_ACTIVE' }
        }
        Kilo {
            @{ Provider = 'Kilo'; Model = 'kilo/kilo-auto/free'; BackgroundModel = 'kilo/kilo-auto/free'; Route = 'KILO_AUTO_FREE'; QuotaKind = 'FREE_ROUTE'; Source = 'OWNER_KILO_CATALOG'; Plan = 'FREE_ROUTE_ACTIVE' }
        }
    }
}

function ConvertTo-WorkstationEvidenceTime {
    param($Value)

    if ($Value -is [datetimeoffset]) { return $Value.ToUniversalTime() }
    if ($Value -is [datetime] -and $Value.Kind -ne [DateTimeKind]::Unspecified) {
        return ([datetimeoffset]$Value).ToUniversalTime()
    }
    if ($Value -is [string] -and $Value -match '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d{1,7})?(?:Z|[+-]\d\d:\d\d)$') {
        $parsed = [datetimeoffset]::MinValue
        if ([datetimeoffset]::TryParse($Value, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$parsed)) {
            return $parsed.ToUniversalTime()
        }
    }
}

function Get-WorkstationProviderPreflight {
    param(
        [string] $Provider,
        [string] $EvidencePath,
        [string] $LauncherPath
    )

    $route = Get-WorkstationProviderRoute -Provider $Provider
    $Provider = $route.Provider
    $result = [ordered]@{
        Provider = $Provider; Decision = 'ASK'; Reason = 'EVIDENCE_MISSING'; MaxAdditionalUsd = 0
        AccountRef = $null; AccountStatus = 'UNKNOWN'; Model = $route.Model; BackgroundModel = $route.BackgroundModel
        Route = $route.Route; QuotaKind = $route.QuotaKind; QuotaStatus = 'UNKNOWN'; AdditionalUsage = 'UNKNOWN'
        Source = 'NONE'; VerifiedAtUtc = $null; ExpiresAtUtc = $null; ResetAtUtc = $null
    }
    if (-not $EvidencePath) { return $result }

    try {
        $file = Get-Item -LiteralPath $EvidencePath -ErrorAction Stop
        if ($file -isnot [IO.FileInfo] -or $file.Length -gt 32768 -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Invalid evidence file.' }
        $document = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json -AsHashtable
        if ($document -isnot [System.Collections.IDictionary] -or -not ($document.SchemaVersion -is [long] -or $document.SchemaVersion -is [int]) -or $document.SchemaVersion -ne 1 -or $document.Providers -isnot [System.Collections.IDictionary]) {
            throw 'Invalid evidence schema.'
        }
        $evidence = $document.Providers[$Provider]
        if ($null -eq $evidence) { return $result }
        if ($evidence -isnot [System.Collections.IDictionary]) { throw 'Invalid provider evidence.' }
    } catch [System.Management.Automation.ItemNotFoundException] {
        return $result
    } catch {
        $result.Reason = 'EVIDENCE_INVALID'
        return $result
    }

    # Only fixed labels, normalized times and an account fingerprint leave this function.
    if ($evidence.Source -ceq $route.Source) { $result.Source = $route.Source }
    if ($evidence.QuotaStatus -cin 'SUFFICIENT','EXHAUSTED','UNAVAILABLE','UNKNOWN') { $result.QuotaStatus = $evidence.QuotaStatus }
    if ($evidence.AdditionalUsage -cin 'DISABLED','HARD_CAP_ZERO','ENABLED','UNKNOWN') { $result.AdditionalUsage = $evidence.AdditionalUsage }
    $verified = ConvertTo-WorkstationEvidenceTime $evidence.VerifiedAtUtc
    $expires = ConvertTo-WorkstationEvidenceTime $evidence.ExpiresAtUtc
    $reset = ConvertTo-WorkstationEvidenceTime $evidence.ResetAtUtc
    if ($verified) { $result.VerifiedAtUtc = $verified.ToString('o') }
    if ($expires) { $result.ExpiresAtUtc = $expires.ToString('o') }
    if ($reset) { $result.ResetAtUtc = $reset.ToString('o') }

    if ($evidence.CliAccount -is [string] -and $evidence.QuotaAccount -is [string] -and
        $evidence.CliAccount -match '^[A-Za-z0-9][A-Za-z0-9_.@+-]{0,127}$' -and $evidence.QuotaAccount -match '^[A-Za-z0-9][A-Za-z0-9_.@+-]{0,127}$') {
        $result.AccountStatus = 'MISMATCH'
        if ($evidence.CliAccount -ieq $evidence.QuotaAccount) {
            $result.AccountStatus = 'MATCH_ATTESTED'
            $account = [Text.Encoding]::UTF8.GetBytes("$Provider/$($evidence.CliAccount.ToLowerInvariant())")
            $result.AccountRef = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($account))
        }
    }

    $remaining = 0.0
    $numericQuota = $evidence.QuotaRemaining -is [ValueType] -and
        [double]::TryParse([string]$evidence.QuotaRemaining, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$remaining) -and
        [double]::IsFinite($remaining) -and $remaining -ge 0
    $now = [datetimeoffset]::UtcNow
    $reason = if ($result.Source -eq 'NONE' -or $evidence.OwnerConfirmed -isnot [bool] -or -not $evidence.OwnerConfirmed) {
        'OWNER_EVIDENCE_REQUIRED'
    } elseif (-not $verified -or -not $expires -or $verified -gt $now -or $expires -le $verified -or ($expires - $verified).TotalMinutes -gt 15) {
        'EVIDENCE_WINDOW_INVALID'
    } elseif ($expires -le $now -or ($reset -and $reset -le $now)) {
        'EVIDENCE_EXPIRED'
    } elseif ($result.AccountStatus -eq 'MISMATCH') {
        'ACCOUNT_MISMATCH'
    } elseif ($result.AccountStatus -ne 'MATCH_ATTESTED') {
        'ACCOUNT_UNKNOWN'
    } elseif ($evidence.Plan -ceq 'INACTIVE') {
        'PLAN_INACTIVE'
    } elseif ($evidence.Plan -cne $route.Plan) {
        'PLAN_UNVERIFIED'
    } elseif (-not $evidence.Model -or -not $evidence.Route -or ($Provider -eq 'Kilo' -and -not $evidence.BackgroundModel)) {
        'ROUTE_UNVERIFIED'
    } elseif ($evidence.Model -cne $route.Model -or $evidence.Route -cne $route.Route -or $evidence.BackgroundModel -cne $route.BackgroundModel) {
        'ROUTE_NOT_ALLOWED'
    } elseif ($evidence.Fallback -cin 'PAID','BYOK') {
        'PAID_FALLBACK'
    } elseif ($result.AdditionalUsage -eq 'ENABLED') {
        'ADDITIONAL_USAGE_ENABLED'
    } elseif ($evidence.ProbeStatus -cin 'HTTP_403','HTTP_404','HTTP_429','TIMEOUT') {
        $result.QuotaStatus = 'UNKNOWN'
        "QUOTA_$($evidence.ProbeStatus)"
    } elseif ($result.QuotaStatus -eq 'EXHAUSTED' -or
        ($Provider -ne 'Kilo' -and $evidence.ProbeStatus -ceq 'VERIFIED' -and $numericQuota -and $remaining -eq 0)) {
        $result.QuotaStatus = 'EXHAUSTED'
        'QUOTA_EXHAUSTED'
    } elseif ($result.QuotaStatus -eq 'UNAVAILABLE') {
        'MODEL_UNAVAILABLE'
    } elseif ($evidence.ProbeStatus -cne 'VERIFIED' -or $result.QuotaStatus -ne 'SUFFICIENT' -or
        ($Provider -ne 'Kilo' -and (-not $numericQuota -or -not $reset -or $expires -gt $reset))) {
        'QUOTA_UNVERIFIED'
    } elseif ($result.AdditionalUsage -ne 'DISABLED' -and ($Provider -ne 'Copilot' -or $result.AdditionalUsage -ne 'HARD_CAP_ZERO')) {
        'ADDITIONAL_USAGE_UNVERIFIED'
    } elseif ($evidence.Fallback -cne 'NO_PAID_FALLBACK') {
        'FALLBACK_UNVERIFIED'
    } elseif ($evidence.LauncherSha256 -isnot [string] -or $evidence.LauncherSha256 -notmatch '^[a-fA-F0-9]{64}$') {
        'LAUNCHER_UNVERIFIED'
    } else {
        $overridePattern = switch ($Provider) {
            Copilot { '^(COPILOT_(?:GITHUB_TOKEN|MODEL|PROVIDER_.+|BYOK_.+|BASE_URL)|GH_TOKEN|GITHUB_TOKEN)$' }
            Antigravity { '^(GOOGLE_API_KEY|GEMINI_API_KEY|GOOGLE_APPLICATION_CREDENTIALS|ANTIGRAVITY_(?:API_KEY|ACCESS_TOKEN))$' }
            Kilo { '^(KILO_(?:CONFIG.*|SERVER.*|API_KEY|TOKEN)|NODE_OPTIONS|NODE_PATH)$' }
        }
        $override = Get-ChildItem Env: | Where-Object { $_.Name -match $overridePattern -and $_.Value } | Select-Object -First 1
        if ($override) {
            'ACCOUNT_OR_ROUTE_OVERRIDE'
        } else {
            try {
                if (-not $LauncherPath) { throw 'Launcher unavailable.' }
                $hash = (Get-FileHash -LiteralPath $LauncherPath -Algorithm SHA256 -ErrorAction Stop).Hash
                if ($hash -ine $evidence.LauncherSha256) { 'LAUNCHER_CHANGED' } else { 'VERIFIED' }
            } catch {
                'LAUNCHER_UNAVAILABLE'
            }
        }
    }
    $result.Reason = $reason
    $result.Decision = if ($reason -eq 'VERIFIED') {
        'ALLOW'
    } elseif ($reason -in 'ACCOUNT_MISMATCH','PLAN_INACTIVE','ROUTE_NOT_ALLOWED','PAID_FALLBACK','ADDITIONAL_USAGE_ENABLED','QUOTA_EXHAUSTED','MODEL_UNAVAILABLE','ACCOUNT_OR_ROUTE_OVERRIDE') {
        'SKIP'
    } else {
        'ASK'
    }
    return $result
}
