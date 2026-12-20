# gw-tasks: the Gradle tasks of the project in this folder, one per line as
# "name<TAB>description", for goatty's task picker (goatty's gradle plugin,
# Windows).
#
# Asking Gradle takes seconds (minutes on a cold daemon), so the list is
# cached per folder in goatty's cache folder. A cached list is printed at
# once and refreshed in the background when a build file changed; without
# one this waits for Gradle (with --cached it doesn't wait, for Tab
# completion). `gw-tasks --refresh` asks Gradle again.
$mode = if ($args.Count -gt 0) { [string]$args[0] } else { '' }

# The nearest project folder (one with a build or settings file); the
# tasks are that project's.
$dir = (Get-Location).ProviderPath
$project = $null
while ($dir -and -not $project) {
    foreach ($f in 'build.gradle.kts', 'build.gradle', 'settings.gradle.kts', 'settings.gradle') {
        if (Test-Path -LiteralPath (Join-Path $dir $f) -PathType Leaf) { $project = $dir; break }
    }
    if ($project) { break }
    $parent = [IO.Directory]::GetParent($dir)
    if ($null -eq $parent) { break }
    $dir = $parent.FullName
}
if (-not $project) {
    [Console]::Error.WriteLine('gw-tasks: not in a Gradle project (no build.gradle(.kts) or settings.gradle(.kts) here or in a parent folder)')
    exit 1
}
$root = $project
while ($root -and -not (Test-Path -LiteralPath (Join-Path $root 'gradlew.bat') -PathType Leaf)) {
    $parent = [IO.Directory]::GetParent($root)
    if ($null -eq $parent) { $root = $project; break }
    $root = $parent.FullName
}

$cacheRoot = if ($env:LOCALAPPDATA) { $env:LOCALAPPDATA } else { Join-Path $HOME '.cache' }
$cacheDir = Join-Path (Join-Path $cacheRoot 'goatty') 'gradle-tasks'
$key = ($project -replace '[^A-Za-z0-9._-]', '_')
if ($key.Length -gt 200) { $key = $key.Substring(0, 200) }
$cache = Join-Path $cacheDir "$key.tsv"

# Is a build file (or the wrapper's version) newer than the cache?
function Test-Stale {
    if (-not (Test-Path -LiteralPath $cache -PathType Leaf)) { return $true }
    $stamp = (Get-Item -LiteralPath $cache).LastWriteTimeUtc
    $names = @('*.gradle', '*.gradle.kts', 'gradle.properties', '*.versions.toml', 'gradle-wrapper.properties')
    $skip = @('build', '.gradle', '.git', 'node_modules')
    $queue = New-Object System.Collections.Generic.Queue[object]
    $queue.Enqueue(@($root, 0))
    while ($queue.Count -gt 0) {
        $item = $queue.Dequeue()
        foreach ($e in Get-ChildItem -LiteralPath $item[0] -Force -ErrorAction SilentlyContinue) {
            if ($e.PSIsContainer) {
                if ($item[1] -lt 3 -and $e.Name -notin $skip) { $queue.Enqueue(@($e.FullName, $item[1] + 1)) }
            } elseif ($e.LastWriteTimeUtc -gt $stamp) {
                foreach ($n in $names) { if ($e.Name -like $n) { return $true } }
            }
        }
    }
    return $false
}

function Invoke-Refresh {
    if (-not (Test-Path -LiteralPath $cacheDir)) { [void](New-Item -ItemType Directory -Path $cacheDir -Force) }
    # One refresh per folder at a time (a lock left by a killed one expires).
    $lock = "$cache.lock"
    $old = Get-Item -LiteralPath $lock -ErrorAction SilentlyContinue
    if ($old -and $old.LastWriteTimeUtc -lt [DateTime]::UtcNow.AddMinutes(-10)) { Remove-Item -LiteralPath $lock -Force -ErrorAction SilentlyContinue }
    try { [void](New-Item -ItemType Directory -Path $lock -ErrorAction Stop) } catch { return }
    try {
        # gw.ps1 sits next to this script (goatty puts both in one folder).
        $gw = Join-Path $PSScriptRoot 'gw.ps1'
        if (-not (Test-Path -LiteralPath $gw -PathType Leaf)) {
            $c = Get-Command -Name 'gw.ps1' -CommandType ExternalScript -ErrorAction SilentlyContinue | Select-Object -First 1
            if (-not $c) { return }
            $gw = $c.Source
        }
        Push-Location -LiteralPath $project
        try { $out = & $gw tasks --all --quiet --console=plain 2>$null } finally { Pop-Location }
        $seen = @{}
        $lines = foreach ($line in $out) {
            $l = [string]$line
            if ($l -match '^([A-Za-z][A-Za-z0-9_.:-]*)(?: - (.*))?$') {
                if (-not $seen.ContainsKey($Matches[1])) { $seen[$Matches[1]] = 1; "$($Matches[1])`t$($Matches[2])" }
            }
        }
        if ($lines) {
            $tmp = "$cache.tmp.$PID"
            [IO.File]::WriteAllLines($tmp, [string[]]@($lines))
            Move-Item -LiteralPath $tmp -Destination $cache -Force
        }
    } finally {
        Remove-Item -LiteralPath $lock -Force -ErrorAction SilentlyContinue
    }
}

# Refresh outside goatty's time limit for listing, in a process of its own.
function Start-Refresh {
    $exe = (Get-Process -Id $PID).Path
    $self = $PSCommandPath
    Start-Process -FilePath $exe -ArgumentList @('-NoProfile', '-NonInteractive', '-File', "`"$self`"", '--refresh') `
        -WorkingDirectory $project -WindowStyle Hidden | Out-Null
}

if ($mode -eq '--refresh') { Invoke-Refresh; exit 0 }

if (Test-Path -LiteralPath $cache -PathType Leaf) {
    Get-Content -LiteralPath $cache
    if (Test-Stale) { Start-Refresh }
    exit 0
}
Start-Refresh
# Tab completion doesn't wait: it has the list next time.
if ($mode -eq '--cached') { exit 0 }
# First time here: wait for Gradle, but keep the refresh running if goatty
# gives up on us, so the next try has the list.
for ($i = 0; $i -lt 95; $i++) {
    if (Test-Path -LiteralPath $cache -PathType Leaf) { Get-Content -LiteralPath $cache; exit 0 }
    Start-Sleep -Milliseconds 100
}
[Console]::Error.WriteLine('gw-tasks: Gradle is still starting; try again in a moment')
exit 1
