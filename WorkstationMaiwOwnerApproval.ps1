function Read-MaiwPilotDraft([string]$DraftJson, [string]$ProjectRef) {
    if ([string]::IsNullOrWhiteSpace($DraftJson) -or $DraftJson.Length -gt 32768) {
        throw 'INVALID_DRAFT'
    }
    try {
        $draft = ConvertFrom-Json -InputObject $DraftJson -AsHashtable -Depth 32 -DateKind String -NoEnumerate
    } catch { throw 'INVALID_DRAFT' }
    if ($draft -isnot [System.Collections.IDictionary]) {
        throw 'INVALID_DRAFT'
    }
    if ($draft.action -is [string] -and $draft.action -ceq 'apply') {
        $task = [guid]::Empty
        $attempt = [guid]::Empty
        if ($draft.Count -ne 4 -or $draft.taskId -isnot [string] -or
            -not [guid]::TryParseExact($draft.taskId, 'D', [ref]$task) -or
            $draft.attemptId -isnot [string] -or -not [guid]::TryParseExact($draft.attemptId, 'D', [ref]$attempt) -or
            $draft.diffSha256 -isnot [string] -or $draft.diffSha256 -notmatch '^[0-9A-Fa-f]{64}$') { throw 'INVALID_DRAFT' }
        return [pscustomobject]@{
            Action = 'apply'; TaskId = $task.ToString('D'); AttemptId = $attempt.ToString('D')
            DiffSha256 = $draft.diffSha256.ToUpperInvariant()
            Preview = "apply TaskId=$task AttemptId=$attempt SHA-256=$($draft.diffSha256.ToUpperInvariant())"
        }
    }
    if ($draft.Count -ne 2) { throw 'INVALID_DRAFT' }
    if ($draft.action -ceq 'submit' -and $draft.action -is [string]) {
        if ($draft.request -isnot [System.Collections.IDictionary]) { throw 'INVALID_DRAFT' }
        if ($draft.request.projectRef -isnot [string] -or $draft.request.projectRef -cne $ProjectRef) {
            throw 'PROJECT_FORBIDDEN'
        }
        if ($draft.request.dataClassification -isnot [string] -or $draft.request.dataClassification -cne 'SYNTHETIC') {
            throw 'SYNTHETIC_REQUIRED'
        }
        $requestJson = ConvertTo-Json -InputObject $draft.request -Depth 32 -Compress -EscapeHandling EscapeNonAscii
        return [pscustomobject]@{
            Action = 'submit'
            RequestJson = $requestJson
            Preview = "submit $requestJson"
        }
    }
    if ($draft.action -is [string] -and $draft.action -cin @('status','work')) {
        $id = [guid]::Empty
        if ($draft.taskId -isnot [string] -or -not [guid]::TryParseExact($draft.taskId, 'D', [ref]$id)) {
            throw 'INVALID_DRAFT'
        }
        return [pscustomobject]@{
            Action = $draft.action
            TaskId = $id.ToString('D')
            Preview = "$($draft.action) $($id.ToString('D'))"
        }
    }
    throw 'INVALID_DRAFT'
}
