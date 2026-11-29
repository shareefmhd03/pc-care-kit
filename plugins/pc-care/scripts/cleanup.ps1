# pc-care-kit: cleans a fixed list of cache/temp locations inside the current user's profile.
# Default is a PREVIEW that deletes nothing. Deleting needs -Apply and an explicit -Targets list.
# Never needs Administrator rights, never follows links, never stops a program or service.
param(
    [string[]]$Targets,
    [switch]$Apply,
    [string]$RunId
)

. (Join-Path $PSScriptRoot 'lib.ps1')
Assert-NotElevated
$ErrorActionPreference = 'Stop'

$local = [Environment]::GetFolderPath('LocalApplicationData')

# The only places this script can ever delete from. All are under %LOCALAPPDATA%.
# Glob = profile-folder wildcard allowed in exactly one path segment. BlockedBy = skip while that program runs.
$catalog = [ordered]@{
    UserTemp     = @{ About = 'Temporary files older than 1 day';      MinAgeDays = 1; BlockedBy = @();          Paths = @('Temp') }
    CrashDumps   = @{ About = 'Application crash dumps';               MinAgeDays = 0; BlockedBy = @();          Paths = @('CrashDumps') }
    ErrorReports = @{ About = 'Windows Error Reporting archives';      MinAgeDays = 0; BlockedBy = @();          Paths = @('Microsoft\Windows\WER\ReportArchive', 'Microsoft\Windows\WER\ReportQueue') }
    ChromeCache  = @{ About = 'Google Chrome cache (not history, passwords or cookies)'; MinAgeDays = 0; BlockedBy = @('chrome');  Paths = @('Google\Chrome\User Data\*\Cache', 'Google\Chrome\User Data\*\Code Cache', 'Google\Chrome\User Data\*\GPUCache') }
    EdgeCache    = @{ About = 'Microsoft Edge cache (not history, passwords or cookies)'; MinAgeDays = 0; BlockedBy = @('msedge');  Paths = @('Microsoft\Edge\User Data\*\Cache', 'Microsoft\Edge\User Data\*\Code Cache', 'Microsoft\Edge\User Data\*\GPUCache') }
    FirefoxCache = @{ About = 'Mozilla Firefox cache (not history, passwords or cookies)'; MinAgeDays = 0; BlockedBy = @('firefox'); Paths = @('Mozilla\Firefox\Profiles\*\cache2') }
    NpmCache     = @{ About = 'npm download cache (re-downloads on demand)';   MinAgeDays = 0; BlockedBy = @('node'); Paths = @('npm-cache\_cacache') }
    PipCache     = @{ About = 'pip download cache (re-downloads on demand)';   MinAgeDays = 0; BlockedBy = @();      Paths = @('pip\Cache') }
    NuGetCache   = @{ About = 'NuGet HTTP cache (re-downloads on demand)';     MinAgeDays = 0; BlockedBy = @();      Paths = @('NuGet\v3-cache') }
}

function Resolve-TargetRoots([string]$Relative) {
    # Expands at most one '*' segment, then keeps only real directories that sit under %LOCALAPPDATA%
    # with no link or junction anywhere between %LOCALAPPDATA% and the folder itself.
    $roots = @()
    $candidates = @()
    if ($Relative.Contains('*')) {
        $parts = $Relative.Split('*')
        $before = Join-Path $local $parts[0].TrimEnd('\')
        $after = $parts[1].TrimStart('\')
        if (Test-Path -LiteralPath $before) {
            Get-ChildItem -LiteralPath $before -Directory -Force -ErrorAction SilentlyContinue | ForEach-Object {
                $candidates += (Join-Path $_.FullName $after)
            }
        }
    } else {
        $candidates += (Join-Path $local $Relative)
    }
    foreach ($c in $candidates) {
        $full = [IO.Path]::GetFullPath($c)
        if (-not $full.StartsWith($local + '\', [StringComparison]::OrdinalIgnoreCase)) { continue }
        if (-not (Test-Path -LiteralPath $full -PathType Container)) { continue }
        $ok = $true
        $walk = $full
        while ($walk.Length -gt $local.Length) {
            if (Test-ReparsePoint $walk) { $ok = $false; break }
            $walk = Split-Path $walk -Parent
        }
        if ($ok) { $roots += $full }
    }
    return $roots
}

function Invoke-TreeClean([string]$Root, [int]$MinAgeDays, [bool]$DoDelete) {
    $stat = @{ Bytes = [double]0; Files = 0; Skipped = 0 }
    $cutoff = (Get-Date).AddDays(-$MinAgeDays)
    $dirs = New-Object System.Collections.ArrayList
    $stack = New-Object System.Collections.Stack
    $stack.Push($Root)
    while ($stack.Count -gt 0) {
        $dir = $stack.Pop()
        $items = @()
        try { $items = @(Get-ChildItem -LiteralPath $dir -Force -ErrorAction Stop) } catch { $stat.Skipped++; continue }
        foreach ($it in $items) {
            if (($it.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { $stat.Skipped++; continue }  # never follow or delete links
            if ($it.PSIsContainer) {
                [void]$dirs.Add($it.FullName)
                $stack.Push($it.FullName)
                continue
            }
            if ($it.LastWriteTime -gt $cutoff) { continue }
            if ($DoDelete) {
                try {
                    [IO.File]::Delete($it.FullName)
                    $stat.Bytes += $it.Length; $stat.Files++
                } catch { $stat.Skipped++ }   # in use or protected: leave it
            } else {
                $stat.Bytes += $it.Length; $stat.Files++
            }
        }
    }
    if ($DoDelete) {
        # Remove folders left empty, deepest first. Directory.Delete(path, false) refuses non-empty folders.
        $sorted = @($dirs | Sort-Object { $_.Length } -Descending)
        foreach ($d in $sorted) {
            try { [IO.Directory]::Delete($d, $false) } catch { }
        }
    }
    return $stat
}

$runDir = Get-RunDir $RunId

if (-not $Targets -or $Targets.Count -eq 0) {
    if ($Apply) {
        Write-Host 'REFUSED: -Apply needs an explicit -Targets list. Run a preview first and let the user choose.'
        exit 2
    }
    $Targets = @($catalog.Keys)
}
$Targets = @($Targets | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
foreach ($t in $Targets) {
    if (-not $catalog.Contains($t)) {
        Write-Host "REFUSED: unknown target '$(ConvertTo-SafeText $t 40)'. Allowed: $($catalog.Keys -join ', ')"
        exit 2
    }
}

$rows = @()
foreach ($t in $Targets) {
    $def = $catalog[$t]
    $blocked = $null
    foreach ($proc in $def.BlockedBy) {
        if (Get-Process -Name $proc -ErrorAction SilentlyContinue) { $blocked = $proc; break }
    }
    $bytes = [double]0; $files = 0; $skipped = 0; $found = 0
    $status = 'ok'
    if ($blocked) {
        $status = "skipped: $blocked is running (the user must close it; this kit never closes programs)"
    }
    foreach ($rel in $def.Paths) {
        foreach ($root in (Resolve-TargetRoots $rel)) {
            $found++
            $r = Invoke-TreeClean $root $def.MinAgeDays ([bool]($Apply -and -not $blocked))
            $bytes += $r.Bytes; $files += $r.Files; $skipped += $r.Skipped
        }
    }
    if ($found -eq 0 -and -not $blocked) { $status = 'not present' }
    $rows += [ordered]@{
        Target = $t; About = $def.About; Folders = $found; Files = $files
        Bytes = $bytes; Size = (Format-Size $bytes); LeftInPlace = $skipped; Status = $status
    }
}

$mode = if ($Apply) { 'APPLIED' } else { 'PREVIEW' }
$stamp = Get-Date -Format 'HHmmss'
$out = [ordered]@{ Mode = $mode; Taken = (Get-Date).ToString('s'); Targets = $rows }
Write-JsonFile (Join-Path $runDir ("cleanup-{0}-{1}.json" -f $mode.ToLower(), $stamp)) $out

if ($Apply) { Write-Host 'pc-care-kit cleanup: APPLIED (files below were permanently deleted)' }
else { Write-Host 'pc-care-kit cleanup: PREVIEW ONLY (nothing was deleted)' }
Write-Host "RunId: $(Split-Path $runDir -Leaf)"
$verb = if ($Apply) { 'freed' } else { 'can free' }
foreach ($r in $rows) {
    Write-Host ("  {0,-13} {1,10} {2,-9} {3,7} files  {4}  [{5}]" -f $r.Target, $r.Size, $verb, $r.Files, $r.About, $r.Status)
}
$total = ($rows | ForEach-Object { if ($_.Status -eq 'ok') { $_.Bytes } else { 0 } } | Measure-Object -Sum).Sum
Write-Host ("  TOTAL {0}: {1}" -f $verb, (Format-Size $total))
