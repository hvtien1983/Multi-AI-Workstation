#Requires -Version 7.0
param([switch] $Worker)

if ($Worker) {
    $ErrorActionPreference = 'Stop'
    $PSNativeCommandUseErrorActionPreference = $false
    [Console]::InputEncoding = [Text.UTF8Encoding]::new($false)
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
    try {
        # The parent sends this line only after placing this process in its Windows job.
        $request = [Console]::ReadLine() | ConvertFrom-Json
        if (-not $request.FilePath) { throw 'Worker received no executable path.' }
        # Store pwsh prepends its own folder to PATH at startup, so restore the caller's value here.
        if ($request.Path) { $env:PATH = $request.Path }
        $arguments = @($request.Arguments)
        $arguments = [string[]]@($request.Arguments | ForEach-Object { [string]$_ })
        $extension = [IO.Path]::GetExtension($request.FilePath)
        if ($extension -ieq '.ps1') {
            & $request.FilePath @arguments
            exit $LASTEXITCODE
        }

        if (-not ('Workstation.ProcessJob' -as [type])) {
            Add-Type -Path (Join-Path $PSScriptRoot 'WorkstationProcessJob.cs')
        }
        $childJob = [Workstation.ProcessJob]::new()
        try {
            if ($extension -ieq '.cmd' -or $extension -ieq '.bat') {
                $cmdPath = Join-Path ([Environment]::SystemDirectory) 'cmd.exe'
                $inner = [Workstation.ProcessJob]::BuildCommandLine($request.FilePath, $arguments)
                $exitCode = $childJob.RunContainedRaw($cmdPath, "/d /s /c `"$inner`"", $request.StdinFilePath)
            } else {
                $resolved = (Get-Command -Name $request.FilePath -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1)
                $targetExe = if ($resolved) { $resolved.Source } else { $request.FilePath }
                $exitCode = $childJob.RunContained($targetExe, $arguments, $request.StdinFilePath)
            }
            exit $exitCode
        } finally {
            $childJob.Dispose()
        }
        exit $LASTEXITCODE
    } catch {
        [Console]::Error.WriteLine($_.Exception.Message)
        exit 1
    }
}

function Get-WorkstationProviderTimeout {
    param([string] $Provider)
    if ($Provider -eq 'Antigravity') { return 45 }
    return 60
}

function Get-WorkstationStopReason {
    param([string[]] $CancellationFile, [long] $CouncilDeadlineTimestamp, [long] $ProviderDeadlineTimestamp)

    foreach ($signal in $CancellationFile) {
        if (Test-Path -LiteralPath $signal -PathType Leaf) {
            return @{ ExecutionStatus = 'CANCELLED'; TimeoutScope = $null }
        }
    }
    $now = [Diagnostics.Stopwatch]::GetTimestamp()
    if ($CouncilDeadlineTimestamp -and $now -ge $CouncilDeadlineTimestamp) {
        return @{ ExecutionStatus = 'TIMEOUT'; TimeoutScope = 'COUNCIL' }
    }
    if ($ProviderDeadlineTimestamp -and $now -ge $ProviderDeadlineTimestamp) {
        return @{ ExecutionStatus = 'TIMEOUT'; TimeoutScope = 'PROVIDER' }
    }
}

function Invoke-WorkstationProcess {
    param(
        [string] $FilePath,
        [string[]] $Arguments,
        [string] $WorkingDirectory,
        [int] $TimeoutSeconds,
        [string[]] $CancellationFile,
        [long] $CouncilDeadlineTimestamp,
        [hashtable] $Environment = @{},
        [string] $StdinText
    )

    $startedAt = [Diagnostics.Stopwatch]::GetTimestamp()
    $deadline = $startedAt + ([long]$TimeoutSeconds * [Diagnostics.Stopwatch]::Frequency)
    $stopParameters = @{
        CancellationFile = $CancellationFile
        CouncilDeadlineTimestamp = $CouncilDeadlineTimestamp
        ProviderDeadlineTimestamp = $deadline
    }
    $stop = Get-WorkstationStopReason @stopParameters
    if ($stop) { return $stop + @{ Started = $false } }
    if (-not [OperatingSystem]::IsWindows()) { throw 'Provider process containment requires Windows.' }
    if (-not ('Workstation.ProcessJob' -as [type])) {
        Add-Type -Path (Join-Path $PSScriptRoot 'WorkstationProcessJob.cs')
    }

    $stop = Get-WorkstationStopReason @stopParameters
    if ($stop) { return $stop + @{ Started = $false } }

    $stdinFile = $null
    $encoding = [Text.UTF8Encoding]::new($false)
    if ($PSBoundParameters.ContainsKey('StdinText')) {
        $stdinFile = Join-Path ([IO.Path]::GetTempPath()) ("workstation-stdin-" + [guid]::NewGuid().ToString('N') + '.txt')
        [IO.File]::WriteAllText($stdinFile, $StdinText, $encoding)
    }
    $payloadObject = @{ FilePath = $FilePath; Arguments = $Arguments }
    if ($stdinFile) { $payloadObject.StdinFilePath = $stdinFile }
    if ($Environment.PATH) { $payloadObject.Path = $Environment.PATH }
    $payload = $payloadObject | ConvertTo-Json -Compress
    $encoding = [Text.UTF8Encoding]::new($false)
    $launch = [Diagnostics.ProcessStartInfo]::new((Join-Path $PSHOME 'pwsh.exe'))
    foreach ($argument in '-NoLogo','-NoProfile','-NonInteractive','-File',$PSCommandPath,'-Worker') {
        $launch.ArgumentList.Add($argument)
    }
    $launch.WorkingDirectory = $WorkingDirectory
    foreach ($key in $Environment.Keys) { $launch.Environment[$key] = $Environment[$key] }
    $launch.UseShellExecute = $false
    $launch.CreateNoWindow = $true
    $launch.RedirectStandardInput = $true
    $launch.RedirectStandardOutput = $true
    $launch.RedirectStandardError = $true
    $launch.StandardInputEncoding = $encoding
    $launch.StandardOutputEncoding = $encoding
    $launch.StandardErrorEncoding = $encoding

    $process = [Diagnostics.Process]::new()
    $process.StartInfo = $launch
    $job = [Workstation.ProcessJob]::new()
    $started = $false
    try {
        if (-not $process.Start()) { throw 'Could not start the provider worker.' }
        try {
            $job.Add($process.Handle)
        } catch {
            # The worker has not received a command and cannot have started a provider.
            if (-not $process.HasExited) { $process.Kill() }
            throw
        }

        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        $stop = Get-WorkstationStopReason @stopParameters
        if (-not $stop) {
            $send = $process.StandardInput.WriteLineAsync($payload)
            $started = $true
            do {
                if ($send -and $send.IsCompleted) {
                    $null = $send.GetAwaiter().GetResult()
                    $process.StandardInput.Close()
                    $send = $null
                }
                if ($process.WaitForExit(50)) { break }
                $stop = Get-WorkstationStopReason @stopParameters
            } while (-not $stop)
        }

        # Closing the job also removes descendants that still hold a pipe after the worker exits.
        $job.Dispose()
        if (-not $process.WaitForExit(5000)) { throw 'Provider worker did not exit after job cleanup.' }
        $drain = [Threading.Tasks.Task]::WhenAll([Threading.Tasks.Task[]]@($stdout, $stderr))
        if (-not $drain.Wait(5000)) { throw 'Provider stdout/stderr did not close after job cleanup.' }

        $result = @{
            Started = $started
            ExitCode = $process.ExitCode
            Stdout = $stdout.GetAwaiter().GetResult()
            Stderr = $stderr.GetAwaiter().GetResult()
        }
        if ($stop) { return $result + $stop }
        return $result + @{ ExecutionStatus = $(if ($result.ExitCode -eq 0) { 'PASS' } else { 'FAIL' }) }
    } finally {
        $job.Dispose()
        $process.Dispose()
        if ($stdinFile) { Remove-Item -LiteralPath $stdinFile -ErrorAction SilentlyContinue }
    }
}
