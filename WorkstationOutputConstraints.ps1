#Requires -Version 7.0

function Resolve-WorkstationOutputConstraints {
    param(
        [string] $Task,
        [System.Collections.IDictionary] $Constraints,
        [switch] $HasConstraints,
        [string] $LegacyMaxWords,
        [switch] $HasLegacyMax
    )

    # Detect common competing instructions without treating free text as configuration.
    $units = '(?:words?|từ)\b'
    $number = '\d+(?:\s*(?:[-–—]|to|đến)\s*\d+)?'
    $prefix = '\b(?:under|less than|fewer than|at most|up to|within|exactly|no more than|(?:a )?max(?:imum)?(?: of)?|approx(?:imately)?|about|around|dưới|ít hơn|tối đa|không quá|không vượt quá|khoảng|đúng|giới hạn|mục tiêu)\s+'
    $suffix = '\s+(?:or (?:fewer|less|less than that)|max(?:imum)?|trở xuống|là tối đa)\b'
    $label = '\b(?:TargetWords|MaxWords|MaxResponseWords|word limit|word count limit|giới hạn số từ)\s*[:=]'
    $responseLength = '\b(?:respond|reply|answer|trả lời|phản hồi)\s+(?:(?:in|within|bằng|trong)\s+)?'
    $cap = '\b(?:limit (?:the |your )?(?:reply|response|answer) to|giới hạn (?:câu trả lời|phản hồi) (?:là|ở))\s+'
    if ($Task -match "(?:$prefix$number\s*$units|$number\s*$units$suffix|$responseLength$number\s*$units|$cap$number\s*$units|$label)") {
        throw 'Output length appears in Task. Clarify the target and inclusive maximum, remove the wording from Task, and use -OutputConstraints.'
    }

    $legacyMaximum = 0
    if ($HasLegacyMax -and (-not [int]::TryParse($LegacyMaxWords, [ref]$legacyMaximum) -or $legacyMaximum -lt 1)) {
        throw 'MaxResponseWords must be a positive whole number within the Int32 range.'
    }
    if (-not $HasConstraints) {
        if ($HasLegacyMax) { return @{ MaxWords = $legacyMaximum } }
        return
    }
    $resolved = @{}
    foreach ($key in $Constraints.Keys) {
        if ($key -notin 'TargetWords','MaxWords') {
            throw 'OutputConstraints accepts only TargetWords and MaxWords.'
        }
        if ($resolved.ContainsKey($key)) {
            throw 'Conflicting output constraints. Each key may be declared only once.'
        }
        $value = $Constraints[$key]
        if (($value -isnot [int] -and $value -isnot [long]) -or $value -lt 1 -or $value -gt [int]::MaxValue) {
            throw "$key must be a positive whole number within the Int32 range."
        }
        $resolved[$key] = [int]$value
    }
    if (-not $resolved.ContainsKey('MaxWords')) {
        throw 'OutputConstraints requires MaxWords as a positive whole number. Confirm the maximum before dispatch.'
    }
    if ($resolved.TargetWords -gt $resolved.MaxWords -or ($HasLegacyMax -and $legacyMaximum -ne $resolved.MaxWords)) {
        throw 'Conflicting output constraints. Confirm one inclusive maximum and a target at or below it before dispatch.'
    }
    return $resolved
}

function Get-WorkstationOutputInstruction {
    param([hashtable] $Constraints)

    if (-not $Constraints) { return '' }
    $instruction = "Output constraints: use at most $($Constraints.MaxWords) words (inclusive). Count each whitespace-delimited token containing a Unicode letter or number as one word."
    if ($Constraints.ContainsKey('TargetWords')) {
        $instruction += " Aim for $($Constraints.TargetWords) words as a guideline."
    }
    return "$instruction`n`n"
}

function Test-WorkstationOutputLength {
    param([hashtable] $Constraints, [string] $Reply)

    $validation = @{ ValidationStatus = 'NOT TESTED' }
    if (-not $Constraints) { return $validation }

    $count = [regex]::Matches($Reply, '\S+').Where({ $_.Value -match '[\p{L}\p{N}]' }).Count
    $validation.WordCount = $count
    $validation.ValidationStatus = 'PASS'
    if ($Constraints.ContainsKey('TargetWords')) {
        $validation.TargetExceeded = $count -gt $Constraints.TargetWords
    }
    if ($count -gt $Constraints.MaxWords) {
        $validation.ValidationStatus = 'FAIL'
        $validation.ValidationError = "Response has $count words, exceeding the limit of $($Constraints.MaxWords)."
    }
    return $validation
}
