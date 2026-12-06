#Requires -Version 7.0

function Get-WorkstationDataDecision {
    param([string] $Classification, [string] $Text, [switch] $Response)

    $level = $Classification.Trim().ToUpperInvariant()
    if (-not $level) { $level = 'UNKNOWN' }
    $recognized = @('PUBLIC','SYNTHETIC','INTERNAL','CONFIDENTIAL','SECRET','UNKNOWN')
    $reason = if ($level -notin $recognized) {
        $level = 'UNKNOWN'
        'INVALID_CLASSIFICATION'
    } elseif ($level -notin 'PUBLIC','SYNTHETIC') {
        'CLASSIFICATION_NOT_ALLOWED'
    } elseif ($Text -match '(?i)-----BEGIN [A-Z ]*PRIVATE KEY-----|\b(?:gh[pousr]_|github_pat_|sk-(?:proj-)?|AIza|AKIA)[A-Z0-9_-]{12,}\b|\b(?:password|passwd|mật khẩu|api[_ -]?key|(?:access|refresh)[_ -]?token|client[_ -]?secret)\s*[:=]\s*\S+|\bBearer\s+[A-Z0-9._~+/=-]{12,}') {
        'CREDENTIAL_PATTERN'
    } elseif (-not $Response -and $Text -match '(?im)file:/{1,3}|(?<![a-z0-9_])[a-z]:[\\/]|\\\\[^\\\s]+\\|(?<![\w:/])\.\.?[\\/]|(?<![\w:/])/(?:etc|home|users|var|tmp|mnt|root|proc)/|(?<![\w@])@(?:["'']|\S+[\\/]|\S+\.[a-z0-9]{1,8}\b)') {
        'LOCAL_FILE_REFERENCE'
    } else {
        'CLASSIFICATION_ALLOWED'
    }

    [ordered]@{
        Classification = $level
        Decision = $(if ($reason -eq 'CLASSIFICATION_ALLOWED') { 'ALLOW' } else { 'DENY' })
        Reason = $reason
    }
}

function Write-WorkstationTaskEvent {
    param([string] $LogPath, [string] $TaskId, [string] $Type, [System.Collections.IDictionary] $Data)

    $entry = [ordered]@{
        SchemaVersion = 1
        TaskId = $TaskId
        Timestamp = [DateTimeOffset]::UtcNow.ToString('o')
        Type = $Type
        Data = $Data
    } | ConvertTo-Json -Depth 6 -Compress
    Add-Content -LiteralPath $LogPath -Value $entry -Encoding utf8NoBOM
}
