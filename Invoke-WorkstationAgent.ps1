#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory, ParameterSetName = 'Task')]
    [ValidateNotNullOrEmpty()]
    [string] $Task,

    [Parameter(ParameterSetName = 'Task')]
    [ValidateSet('CONSULT', 'RESEARCH', 'AUDIT')]
    [string] $Mode = 'CONSULT',

    [Parameter(Mandatory, ParameterSetName = 'SmokeTest')]
    [switch] $SmokeTest,

    [string] $CopilotPath = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'GitHubCopilotCLI/copilot.exe')
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

if (-not (Test-Path -LiteralPath $CopilotPath -PathType Leaf)) {
    throw 'Copilot CLI executable not found. Pass its full path with -CopilotPath.'
}
$CopilotPath = (Resolve-Path -LiteralPath $CopilotPath).ProviderPath

$roles = @{
    CONSULT = 'Compare options and explain trade-offs. Recommend a next step.'
    RESEARCH = 'Summarize what you know and identify claims that need independent verification. Cite only sources supplied in the task.'
    AUDIT = 'Review the supplied material for concrete problems. Prioritize findings and explain how to verify them.'
}

$prompt = if ($SmokeTest) {
    'Reply with exactly this text: WORKSTATION_BRIDGE_OK'
} else {
    "You are an advisory agent. $($roles[$Mode]) Work only with the material supplied below.`n`nTask:`n$Task"
}

$scratch = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid()))
try {
    Push-Location -LiteralPath $scratch.FullName
    try {
        $events = & $CopilotPath --no-auto-update --no-ask-user --no-custom-instructions --disable-builtin-mcps --available-tools=none --output-format json -p $prompt
        $exitCode = $LASTEXITCODE
    } finally {
        Pop-Location
    }
} finally {
    Remove-Item -LiteralPath $scratch.FullName
}

if ($exitCode -ne 0) {
    throw "Copilot CLI exited with code $exitCode. Check CLI authentication and usage limits."
}

$messages = foreach ($line in $events) {
    $event = $line | ConvertFrom-Json
    if ($event.type -eq 'assistant.message' -and $event.data.content) {
        $event.data.content
    }
}
$reply = ($messages -join "`n").Trim()
if (-not $reply) {
    throw 'Copilot CLI returned no assistant message.'
}
if ($SmokeTest -and $reply -cne 'WORKSTATION_BRIDGE_OK') {
    throw 'Copilot CLI returned an unexpected smoke-test response.'
}
$reply
