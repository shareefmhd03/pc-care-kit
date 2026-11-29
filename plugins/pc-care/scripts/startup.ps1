# pc-care-kit: lists sign-in startup entries and switches CURRENT-USER entries off or on.
# It uses the same on/off flag as Task Manager's "Startup apps" tab, so nothing is deleted
# and every change is undone with -Action Enable (or in Task Manager).
# It cannot change machine-wide entries, security software, services or scheduled tasks.
param(
    [ValidateSet('List', 'Disable', 'Enable')]
    [string]$Action = 'List',
    [string[]]$Id,
    [switch]$Apply,
    [string]$RunId
)

. (Join-Path $PSScriptRoot 'lib.ps1')
Assert-NotElevated
$ErrorActionPreference = 'Stop'
$runDir = Get-RunDir $RunId
$entries = @(Get-StartupEntries)

function Show-Entries($list) {
    Write-UntrustedBanner
    foreach ($e in $list) {
        $state = if ($e.Enabled) { 'ON ' } else { 'off' }
        $flags = @()
        if ($e.Protected) { $flags += 'PROTECTED-security' }
        if ($e.Scope -eq 'Machine') { $flags += 'machine-wide (user changes it in Task Manager)' }
        if ($e.Updater) { $flags += 'updater - keeps an app patched' }
        Write-Host ("  [{0}] {1} {2,-7} {3,-13} {4}" -f $e.Id, $state, $e.Scope, $e.Source, $e.Name)
        Write-Host ("        {0}" -f $e.Command)
        if ($flags.Count) { Write-Host ("        note: {0}" -f ($flags -join '; ')) }
    }
    Write-UntrustedFooter
}

if ($Action -eq 'List') {
    Write-Host 'pc-care-kit startup: LIST (nothing was changed)'
    Write-Host "RunId: $(Split-Path $runDir -Leaf)"
    Show-Entries $entries
    Write-Host 'Each Id is fixed to one entry (scope + source + name), so it stays valid between listings.'
    exit 0
}

if (-not $Id -or $Id.Count -eq 0) {
    Write-Host 'REFUSED: -Id is required. Give the Ids the user approved, from a fresh -Action List.'
    exit 2
}

$Id = @($Id | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ })
$chosen = @()
foreach ($n in $Id) {
    if ($n -notmatch '^[0-9a-f]{8}$') { Write-Host 'REFUSED: an Id is 8 hex characters, copied from -Action List.'; exit 2 }
    $e = $entries | Where-Object { $_.Id -eq $n }
    if (-not $e) { Write-Host "REFUSED: no startup entry with Id $n. List again."; exit 2 }
    if ($e.Protected) { Write-Host "REFUSED: [$n] $($e.Name) is security software. This kit never changes it."; exit 2 }
    if ($e.Scope -ne 'User') {
        Write-Host "REFUSED: [$n] $($e.Name) is machine-wide. The user can switch it in Task Manager > Startup apps."
        exit 2
    }
    $chosen += $e
}

$wantEnabled = ($Action -eq 'Enable')
if (-not $Apply) {
    Write-Host "pc-care-kit startup: PREVIEW of $Action (nothing was changed)"
    Show-Entries $chosen
    Write-Host 'Show this list to the user. Run again with -Apply only for the entries they approve by name.'
    exit 0
}

$log = Join-Path $runDir 'startup-changes.log'
foreach ($e in $chosen) {
    if ($wantEnabled) {
        $bytes = [byte[]](2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    } else {
        $bytes = [byte[]](3, 0, 0, 0) + [BitConverter]::GetBytes([DateTime]::UtcNow.ToFileTimeUtc())
    }
    $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey((Get-ApprovedKeyPath $e.Source))
    $key.SetValue($e.RawName, $bytes, [Microsoft.Win32.RegistryValueKind]::Binary)
    $key.Close()
    $line = "{0}  {1}  {2}  {3}" -f (Get-Date).ToString('s'), $Action, $e.Source, $e.Name
    Add-Content -LiteralPath $log -Value $line -Encoding UTF8
    Write-Host ("  {0}: {1}" -f $Action.ToUpper(), $e.Name)
}
Write-Host "pc-care-kit startup: APPLIED. Takes effect at next sign-in; running programs were not closed."
Write-Host "Undo: run this script with the opposite -Action, or use Task Manager > Startup apps."
Write-Host "Log: $log"
