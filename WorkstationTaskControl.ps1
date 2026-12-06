#Requires -Version 7.0

function Assert-WorkstationControlPath {
    param([string] $Path, [switch] $Directory)

    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($item -and (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            $item.PSIsContainer -ne $Directory.IsPresent)) {
        throw "Invalid Workstation control path: $Path"
    }
}

function Get-WorkstationControlPaths {
    param([guid] $TaskId, [switch] $Create)

    $workspace = Join-Path $PSScriptRoot '.workstation'
    $control = Join-Path $workspace 'control'
    $directory = Join-Path $control $TaskId.ToString('D')
    foreach ($path in $workspace, $control, $directory) {
        Assert-WorkstationControlPath -Path $path -Directory
        if ($Create) { $null = [IO.Directory]::CreateDirectory($path) }
    }
    $paths = @{
        Lease = Join-Path $directory 'active.json'
        Signal = Join-Path $directory 'cancel'
        Journal = Join-Path (Join-Path $workspace 'tasks') "$TaskId.jsonl"
    }
    Assert-WorkstationControlPath -Path (Join-Path $workspace 'tasks') -Directory
    foreach ($path in $paths.Values) { Assert-WorkstationControlPath -Path $path }
    return $paths
}

function Enter-WorkstationTaskGate {
    param([guid] $TaskId)

    $gate = [Threading.Mutex]::new($false, "Global\MultiAIWorkstation-$TaskId")
    try {
        $acquired = $false
        try { $acquired = $gate.WaitOne(5000) }
        catch [Threading.AbandonedMutexException] { $acquired = $true }
        if (-not $acquired) { throw "Workstation task control is busy: $TaskId" }
        return $gate
    } catch {
        $gate.Dispose()
        throw
    }
}
