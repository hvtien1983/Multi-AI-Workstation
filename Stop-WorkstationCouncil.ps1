#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('\A[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}\z')]
    [string] $TaskId
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'WorkstationTaskControl.ps1')
$id = [guid]::ParseExact($TaskId, 'D')
$gate = Enter-WorkstationTaskGate $id
try {
    $paths = Get-WorkstationControlPaths $id
    $active = $false
    if ([IO.File]::Exists($paths.Lease)) {
        try {
            $probe = [IO.File]::Open($paths.Lease, [IO.FileMode]::Open,
                [IO.FileAccess]::Read, [IO.FileShare]::None)
            $probe.Dispose()
        } catch [IO.IOException] {
            if (($_.Exception.HResult -band 0xffff) -ne 32) { throw }
            $active = $true
        }
    }

    $receivedAt = [datetimeoffset]::UtcNow
    $status = if ($active) {
        if ([IO.File]::Exists($paths.Signal)) {
            'ALREADY_REQUESTED'
        } else {
            # File existence is the signal. CreateNew publishes it in one filesystem operation.
            [IO.File]::Open($paths.Signal, [IO.FileMode]::CreateNew,
                [IO.FileAccess]::Write, [IO.FileShare]::Read).Dispose()
            'REQUESTED'
        }
    } elseif ([IO.File]::Exists($paths.Journal)) {
        try {
            $journal = & (Join-Path $PSScriptRoot 'Read-WorkstationJournal.ps1') -Path $paths.Journal
            if ($journal.IsComplete -and $journal.Events[-1].TaskId -eq $id.ToString()) {
                'FINISHED'
            } else {
                'ABNORMAL'
            }
        } catch {
            'ABNORMAL'
        }
    } elseif ([IO.File]::Exists($paths.Lease)) {
        'ABNORMAL'
    } else {
        'NOT_FOUND'
    }

    [pscustomobject]@{ TaskId = $id.ToString(); Status = $status; ReceivedAtUtc = $receivedAt }
} finally {
    $gate.ReleaseMutex()
    $gate.Dispose()
}
