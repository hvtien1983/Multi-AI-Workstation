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

    [ValidateSet('Copilot', 'Kilo', 'Antigravity')]
    [string] $Provider = 'Copilot',

    [string] $CopilotPath = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'GitHubCopilotCLI/copilot.exe'),

    [string] $AntigravityPath = (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'agy/bin/agy.exe'),

    [Parameter(ParameterSetName = 'Task')]
    [switch] $PreserveReplyWhitespace
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

if ($Provider -eq 'Copilot') {
    if (-not (Test-Path -LiteralPath $CopilotPath -PathType Leaf)) {
        throw 'Copilot CLI executable not found. Pass its full path with -CopilotPath.'
    }
    $CopilotPath = (Resolve-Path -LiteralPath $CopilotPath).ProviderPath
} elseif ($Provider -eq 'Kilo') {
    $kiloShim = Get-Command kilo.cmd -CommandType Application | Select-Object -First 1
    $kiloEntry = Join-Path (Split-Path $kiloShim.Source) 'node_modules/@kilocode/cli/bin/kilo'
    $node = Get-Command node.exe -CommandType Application | Select-Object -First 1
} else {
    if (-not (Test-Path -LiteralPath $AntigravityPath -PathType Leaf)) {
        throw 'Antigravity CLI executable not found. Pass its full path with -AntigravityPath.'
    }
    $AntigravityPath = (Resolve-Path -LiteralPath $AntigravityPath).ProviderPath
}

$roles = @{
    CONSULT = 'Compare options and explain trade-offs. Recommend a next step.'
    RESEARCH = 'Summarize what you know and identify claims that need independent verification. Cite only sources supplied in the task.'
    AUDIT = 'Review the supplied material for concrete problems. Prioritize findings and explain how to verify them.'
}

$expected = @{
    Copilot = 'WORKSTATION_BRIDGE_OK'
    Kilo = 'KILO_BRIDGE_OK'
    Antigravity = 'ANTIGRAVITY_BRIDGE_OK'
}[$Provider]
$prompt = if ($SmokeTest) {
    "Reply with exactly this text: $expected"
} else {
    "You are an advisory agent. $($roles[$Mode]) Work only with the material supplied below.`n`nTask:`n$Task"
}

$scratch = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid()))
$kiloConfig = Join-Path $scratch.FullName 'kilo.json'
try {
    Push-Location -LiteralPath $scratch.FullName
    $previousConsoleEncoding = [Console]::OutputEncoding
    try {
        # PowerShell decodes native stdout using Console.OutputEncoding.
        [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
        if ($Provider -eq 'Kilo') {
            '{"permission":"deny","model":"kilo/kilo-auto/free","small_model":"kilo/kilo-auto/free","share":"disabled"}' |
                Set-Content -LiteralPath $kiloConfig -Encoding utf8
            $events = & $node.Source $kiloEntry run --dir $scratch.FullName --pure --agent plan --model kilo/kilo-auto/free --format json -- $prompt
        } elseif ($Provider -eq 'Antigravity') {
            $events = & $AntigravityPath --sandbox --mode plan --model gemini-4-hydrogen-low --print-timeout 45s --output-format json -p $prompt
        } else {
            $events = & $CopilotPath --no-auto-update --no-ask-user --no-custom-instructions --disable-builtin-mcps --available-tools=none --output-format json -p $prompt
        }
        $exitCode = $LASTEXITCODE
    } finally {
        [Console]::OutputEncoding = $previousConsoleEncoding
        Pop-Location
    }
} finally {
    if (Test-Path -LiteralPath $kiloConfig) {
        Remove-Item -LiteralPath $kiloConfig
    }
    Remove-Item -LiteralPath $scratch.FullName
}

if ($exitCode -ne 0) {
    throw "$Provider CLI exited with code $exitCode. Check CLI authentication and usage limits."
}

if ($Provider -eq 'Antigravity') {
    $result = ($events -join "`n") | ConvertFrom-Json
    if ($result.status -ne 'SUCCESS') {
        throw 'Antigravity CLI did not complete the request successfully.'
    }
    $reply = [string] $result.response
} else {
    $messages = foreach ($line in $events) {
        $event = $line | ConvertFrom-Json
        if ($event.type -eq 'assistant.message' -and $event.data.content) {
            $event.data.content
        } elseif ($event.type -eq 'text' -and $event.part.text) {
            $event.part.text
        }
    }
    $reply = $messages -join "`n"
}
if (-not $PreserveReplyWhitespace) {
    $reply = $reply.Trim()
}
if ([string]::IsNullOrWhiteSpace($reply)) {
    throw "$Provider CLI returned no assistant message."
}
if ($SmokeTest -and $reply -cne $expected) {
    throw "$Provider CLI returned an unexpected smoke-test response."
}
$reply
