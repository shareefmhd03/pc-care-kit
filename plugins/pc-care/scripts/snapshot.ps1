# pc-care-kit: read-only before/after measurement. Changes nothing.
# Take 'before' at the start of a run and 'after' at the end with the same -RunId to see the difference.
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('before', 'after')]
    [string]$Label,
    [string]$RunId
)

. (Join-Path $PSScriptRoot 'lib.ps1')
Assert-NotElevated
$ErrorActionPreference = 'SilentlyContinue'
$runDir = Get-RunDir $RunId

$os = Get-CimInstance Win32_OperatingSystem
$sysDrive = $env:SystemDrive
if ($sysDrive -notmatch '^[A-Za-z]:$') { $sysDrive = 'C:' }
$vol = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$sysDrive'"
$startup = @(Get-StartupEntries)

$snap = [ordered]@{
    Label          = $Label
    Taken          = (Get-Date).ToString('s')
    SystemDrive    = $sysDrive
    FreeGB         = [math]::Round($vol.FreeSpace / 1GB, 2)
    RamUsedMB      = [math]::Round(($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / 1KB)
    RamTotalMB     = [math]::Round($os.TotalVisibleMemorySize / 1KB)
    Processes      = @(Get-Process).Count
    StartupEnabled = @($startup | Where-Object { $_.Enabled }).Count
    StartupTotal   = $startup.Count
}
Write-JsonFile (Join-Path $runDir "snapshot-$Label.json") $snap

Write-Host "pc-care-kit snapshot '$Label' (read-only)"
Write-Host "RunId: $(Split-Path $runDir -Leaf)"
Write-Host ("  Free on {0}: {1} GB | RAM in use: {2} of {3} MB | processes: {4} | startup enabled: {5} of {6}" -f `
    $snap.SystemDrive, $snap.FreeGB, $snap.RamUsedMB, $snap.RamTotalMB, $snap.Processes, $snap.StartupEnabled, $snap.StartupTotal)

if ($Label -eq 'after') {
    $beforePath = Join-Path $runDir 'snapshot-before.json'
    if (Test-Path -LiteralPath $beforePath) {
        $b = Get-Content -LiteralPath $beforePath -Raw | ConvertFrom-Json
        Write-Host 'Change since "before":'
        Write-Host ("  Free space     : {0:+0.00;-0.00;0} GB" -f ([double]$snap.FreeGB - [double]$b.FreeGB))
        Write-Host ("  RAM in use     : {0:+0;-0;0} MB (varies with what is open right now)" -f ([double]$snap.RamUsedMB - [double]$b.RamUsedMB))
        Write-Host ("  Processes      : {0:+0;-0;0}" -f ([int]$snap.Processes - [int]$b.Processes))
        Write-Host ("  Startup enabled: {0:+0;-0;0} (RAM and boot gains show after the next sign-in)" -f ([int]$snap.StartupEnabled - [int]$b.StartupEnabled))
    } else {
        Write-Host 'No "before" snapshot in this run, so there is nothing to compare with.'
    }
}
