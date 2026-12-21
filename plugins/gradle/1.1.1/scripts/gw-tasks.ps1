# gw-tasks: the Gradle tasks of the project in this folder, one per line as
# "name<TAB>description", for goatty's task picker (goatty's gradle plugin,
# Windows).
#
# With the plugin's "tasks of every subproject" setting on, the project's own
# tasks are followed by every task of the build by its full path
# (`:app:run`, `:26.3-fabric:runClient`, `:clean` for the root project's),
# which runs from anywhere in the build. Those come from `tasks --all` in the
# build's root folder (the one with settings.gradle or settings.gradle.kts):
# Gradle lists every subproject there, also the ones the settings script
# makes in code (Stonecutter versions, loops over folders), which reading
# the include() lines would miss.
#
# Asking Gradle takes seconds (minutes on a cold daemon), so each list is
# cached per folder in goatty's cache folder. A cached list is printed at
# once and refreshed in the background when a build file changed: then this
# answers "pending" (exit 75) with the old list, so the picker shows it and
# asks again until the refresh is done (goatty on Windows stops what a list
# program leaves running unless it answers pending, goatty-dev/goatty#657).
# Without a list this waits for Gradle a moment (with --cached it doesn't
# wait, for Tab completion). A cold Gradle often needs longer than goatty
# gives a list (10 s), so after 2 s this answers "pending" (exit 75, with how long Gradle
# has been at it on stderr) and the picker asks again until the list is
# there. `gw-tasks --refresh` asks Gradle again.
$mode = if ($args.Count -gt 0) { [string]$args[0] } else { '' }

# The setting, from the file goatty writes for this plugin next to its
# scripts' folder (GW_ALL_PROJECTS=1 or 0 overrides it).
$all = $false
switch ([string]$env:GW_ALL_PROJECTS) {
    { $_ -in '1', 'true' } { $all = $true; break }
    { $_ -in '0', 'false' } { break }
    default {
        $conf = [IO.Path]::Combine($PSScriptRoot, '..', 'plugins', 'gradle', 'gw-tasks.conf')
        if (Test-Path -LiteralPath $conf -PathType Leaf) {
            $all = @(Get-Content -LiteralPath $conf -ErrorAction SilentlyContinue) -contains 'all_projects=true'
        }
    }
}

$cacheRoot = if ($env:LOCALAPPDATA) { $env:LOCALAPPDATA } else { Join-Path $HOME '.cache' }
$cacheDir = Join-Path (Join-Path $cacheRoot 'goatty') 'gradle-tasks'
# The cache of a folder's list (".2": task names may start with a digit now).
function Get-CachePath([string]$folder) {
    $key = ($folder -replace '[^A-Za-z0-9._-]', '_')
    if ($key.Length -gt 200) { $key = $key.Substring(0, 200) }
    Join-Path $cacheDir "$key.2.tsv"
}

# Is the refresh holding $lock still running? It writes its process id
# there; without one yet, a lock younger than a minute counts as running.
# (goatty on Windows without goatty-dev/goatty#652 stops what a list program
# started when it exits, which leaves the lock behind.)
function Test-LockAlive([string]$lock) {
    $item = Get-Item -LiteralPath $lock -ErrorAction SilentlyContinue
    if (-not $item) { return $false }
    $id = Get-Content -LiteralPath (Join-Path $lock 'pid') -ErrorAction SilentlyContinue | Select-Object -First 1
    if ("$id" -match '^\d+$') { return [bool](Get-Process -Id ([int]$id) -ErrorAction SilentlyContinue) }
    return $item.LastWriteTimeUtc -gt [DateTime]::UtcNow.AddMinutes(-1)
}

# `gradle tasks --all` in $folder, with headings, blank lines and rules
# dropped: what's left is "name - description" (or a bare name). From a
# build's root folder the subprojects' tasks come as "sub:name".
function Invoke-Refresh([string]$folder, [bool]$locked = $false) {
    if (-not (Test-Path -LiteralPath $cacheDir)) { [void](New-Item -ItemType Directory -Path $cacheDir -Force) }
    $cache = Get-CachePath $folder
    # One refresh per folder at a time (not counting one that was stopped).
    $lock = "$cache.lock"
    # With $locked, Start-LockedRefresh made the lock for this process (it
    # has no process id yet).
    $adopt = $locked -and (Test-Path -LiteralPath $lock -PathType Container) -and -not (Test-Path -LiteralPath (Join-Path $lock 'pid'))
    if (-not $adopt) {
        if ((Test-Path -LiteralPath $lock) -and -not (Test-LockAlive $lock)) { Remove-Item -LiteralPath $lock -Recurse -Force -ErrorAction SilentlyContinue }
        try { [void](New-Item -ItemType Directory -Path $lock -ErrorAction Stop) } catch { return $true }
    }
    try {
        [IO.File]::WriteAllText((Join-Path $lock 'pid'), [string]$PID)
        [IO.File]::WriteAllText((Join-Path $lock 'started'), [string][DateTimeOffset]::UtcNow.ToUnixTimeSeconds())
        # gw.ps1 sits next to this script (goatty puts both in one folder).
        $gw = Join-Path $PSScriptRoot 'gw.ps1'
        if (-not (Test-Path -LiteralPath $gw -PathType Leaf)) {
            $c = Get-Command -Name 'gw.ps1' -CommandType ExternalScript -ErrorAction SilentlyContinue | Select-Object -First 1
            if (-not $c) { return $false }
            $gw = $c.Source
        }
        Push-Location -LiteralPath $folder
        try { $both = @(& $gw tasks --all --quiet --console=plain 2>&1) } finally { Pop-Location }
        $out = $both | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }
        # Gradle's errors go to $cache.err, for the picker to show.
        $errors = @($both | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } | ForEach-Object { $_.ToString() })
        $seen = @{}
        $lines = foreach ($line in $out) {
            $l = [string]$line
            if ($l -match '^([A-Za-z0-9_][A-Za-z0-9_.:-]*)(?: - (.*))?$') {
                if (-not $seen.ContainsKey($Matches[1])) { $seen[$Matches[1]] = 1; "$($Matches[1])`t$($Matches[2])" }
            }
        }
        if (-not $lines) {
            if (-not $errors) { $errors = @('gradle tasks --all failed') }
            [IO.File]::WriteAllLines("$cache.err", [string[]]$errors)
            return $false
        }
        $tmp = "$cache.tmp.$PID"
        [IO.File]::WriteAllLines($tmp, [string[]]@($lines))
        Move-Item -LiteralPath $tmp -Destination $cache -Force
        Remove-Item -LiteralPath "$cache.err" -Force -ErrorAction SilentlyContinue
        return $true
    } finally {
        Remove-Item -LiteralPath $lock -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# Refresh $folder outside goatty's time limit for listing, in a process of
# its own (with -Locked: it takes over the lock Start-LockedRefresh made).
function Start-Refresh {
    [CmdletBinding()]
    param([string]$folder, [switch]$Locked)
    $exe = (Get-Process -Id $PID).Path
    $self = $PSCommandPath
    $list = @('-NoProfile', '-NonInteractive', '-File', "`"$self`"", '--refresh-dir', "`"$folder`"")
    if ($Locked) { $list += '--locked' }
    Start-Process -FilePath $exe -ArgumentList $list -WorkingDirectory $folder -WindowStyle Hidden | Out-Null
}

# Start-Refresh, taking the refresh's lock here first: the picker asks again
# after 1.5 s, while the new PowerShell may still be starting, and should see
# that one running instead of starting another. $false when one already runs.
function Start-LockedRefresh([string]$folder) {
    if (-not (Test-Path -LiteralPath $cacheDir)) { [void](New-Item -ItemType Directory -Path $cacheDir -Force) }
    $lock = "$(Get-CachePath $folder).lock"
    if ((Test-Path -LiteralPath $lock) -and -not (Test-LockAlive $lock)) { Remove-Item -LiteralPath $lock -Recurse -Force -ErrorAction SilentlyContinue }
    try { [void](New-Item -ItemType Directory -Path $lock -ErrorAction Stop) } catch { return $false }
    try {
        [IO.File]::WriteAllText((Join-Path $lock 'started'), [string][DateTimeOffset]::UtcNow.ToUnixTimeSeconds())
        Start-Refresh $folder -Locked -ErrorAction Stop
    } catch {
        Remove-Item -LiteralPath $lock -Recurse -Force -ErrorAction SilentlyContinue
        return $false
    }
    return $true
}

if ($mode -eq '--refresh-dir') { [void](Invoke-Refresh ([string]$args[1]) ($args.Count -gt 2 -and $args[2] -eq '--locked')); exit 0 }

# The nearest project folder (one with a build or settings file), the
# tasks are that project's; the build it belongs to (the nearest folder with
# a settings file, from there up); and a gradlew.bat above it.
function Get-Parent([string]$d) { $p = [IO.Directory]::GetParent($d); if ($null -eq $p) { $null } else { $p.FullName } }
$dir = (Get-Location).ProviderPath
$project = $null
while ($dir -and -not $project) {
    foreach ($f in 'build.gradle.kts', 'build.gradle', 'settings.gradle.kts', 'settings.gradle') {
        if (Test-Path -LiteralPath (Join-Path $dir $f) -PathType Leaf) { $project = $dir; break }
    }
    if ($project) { break }
    $dir = Get-Parent $dir
}
if (-not $project) {
    [Console]::Error.WriteLine('gw-tasks: not in a Gradle project (no build.gradle(.kts) or settings.gradle(.kts) here or in a parent folder)')
    exit 1
}
$build = $null
$dir = $project
while ($dir -and -not $build) {
    foreach ($f in 'settings.gradle.kts', 'settings.gradle') {
        if (Test-Path -LiteralPath (Join-Path $dir $f) -PathType Leaf) { $build = $dir; break }
    }
    $dir = Get-Parent $dir
}
if (-not $build) { $build = $project }
$root = $project
while ($root -and -not (Test-Path -LiteralPath (Join-Path $root 'gradlew.bat') -PathType Leaf)) {
    $parent = Get-Parent $root
    if ($null -eq $parent) { $root = $project; break }
    $root = $parent
}
# Where to look for changed build files: the higher of the two.
$top = if ($build.Length -lt $root.Length) { $build } else { $root }

$cache = Get-CachePath $project
$bcache = Get-CachePath $build

if ($mode -eq '--refresh') {
    if (-not (Invoke-Refresh $project)) { exit 1 }
    if ($all -and $build -ne $project -and -not (Invoke-Refresh $build)) { exit 1 }
    exit 0
}

function Test-Have([string]$file) { Test-Path -LiteralPath $file -PathType Leaf }

# Is a build file (or the wrapper's version) newer than cache $file? One
# dated in the future (copied from a machine with another clock) counts once
# it's changed here: else the picker would wait for a refresh after every
# refresh.
function Test-Stale([string]$file) {
    if (-not (Test-Have $file)) { return $true }
    $stamp = (Get-Item -LiteralPath $file).LastWriteTimeUtc
    $future = [DateTime]::UtcNow.AddMinutes(1)
    $names = @('*.gradle', '*.gradle.kts', 'gradle.properties', '*.versions.toml', 'gradle-wrapper.properties')
    $skip = @('build', '.gradle', '.git', 'node_modules')
    $queue = New-Object System.Collections.Generic.Queue[object]
    $queue.Enqueue(@($top, 0))
    while ($queue.Count -gt 0) {
        $item = $queue.Dequeue()
        foreach ($e in Get-ChildItem -LiteralPath $item[0] -Force -ErrorAction SilentlyContinue) {
            if ($e.PSIsContainer) {
                if ($item[1] -lt 3 -and $e.Name -notin $skip) { $queue.Enqueue(@($e.FullName, $item[1] + 1)) }
            } elseif ($e.LastWriteTimeUtc -gt $stamp -and $e.LastWriteTimeUtc -lt $future) {
                foreach ($n in $names) { if ($e.Name -like $n) { return $true } }
            }
        }
    }
    return $false
}

# Wait for list $file, keeping the refresh running after that: the picker
# asks again while we answer pending. 2 s when a refresh outlived an
# earlier run; else up to 8.5 s after this process started (goatty's limit
# is 10 s), as a goatty without #652 stops the refresh when we exit.
# 'waiting': still listing; 'failed': the refresh ended without one (Gradle
# failed); 'stopped': it was stopped before it got there.
$script:waitStart = [DateTime]::Now
$script:waitSeconds = 8.5
function Wait-For([string]$file) {
    $deadline = (Get-Process -Id $PID).StartTime.AddSeconds(8.5)
    $short = $script:waitStart.AddSeconds($script:waitSeconds)
    if ($short -lt $deadline) { $deadline = $short }
    while ([DateTime]::Now -lt $deadline) {
        if (Test-Have $file) { return 'ok' }
        # (A refresh just started may not have its lock yet: PowerShell can
        # take a few seconds to start.)
        if (([DateTime]::Now - $script:waitStart).TotalSeconds -ge 3 -and -not (Test-LockAlive "$file.lock")) {
            if (Test-Have $file) { return 'ok' }
            if (Test-Path -LiteralPath "$file.lock") { return 'stopped' }
            return 'failed'
        }
        Start-Sleep -Milliseconds 100
    }
    if (Test-Have $file) { return 'ok' }
    return 'waiting'
}

# Why there's no list $file (Wait-For's $state), for the picker to show.
function Exit-NoList([string]$file, [string]$state) {
    if ($state -eq 'failed') {
        $why = $null
        if (Test-Have "$file.err") {
            # Gradle's "What went wrong" (and its first "> " detail), or else
            # its first line.
            $lines = @(Get-Content -LiteralPath "$file.err")
            $at = -1
            for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -like '`* What went wrong:*') { $at = $i; break } }
            if ($at -ge 0 -and $at + 1 -lt $lines.Count) {
                $parts = @($lines[($at + 1)..($lines.Count - 1)] | Where-Object { $_.Trim() } | Select-Object -First 2 | ForEach-Object { $_.Trim().TrimStart('>').Trim() })
                if ($parts.Count -gt 1) { $parts[0] = $parts[0].TrimEnd('.') }
                $why = $parts -join ': '
            }
            if (-not $why) { $why = $lines | Where-Object { $_.Trim() } | Select-Object -First 1 }
        }
        if ($why) { [Console]::Error.WriteLine("gw-tasks: Gradle couldn't list the tasks: $why") }
        else { [Console]::Error.WriteLine("gw-tasks: Gradle couldn't list the tasks (run gw tasks to see why)") }
    } elseif ($state -eq 'stopped') {
        # A goatty without #652 stops what a list program leaves running: the
        # listing has to finish in one run. In a terminal it can take as long
        # as it needs.
        Remove-Item -LiteralPath "$file.lock" -Recurse -Force -ErrorAction SilentlyContinue
        [Console]::Error.WriteLine('gw-tasks: Gradle needs longer than goatty lets the picker run it here: run gw-tasks --refresh in a terminal once, then try again')
    } else {
        $took = ''
        $since = Get-Content -LiteralPath (Join-Path "$file.lock" 'started') -ErrorAction SilentlyContinue | Select-Object -First 1
        if ("$since" -match '^\d+$') {
            $took = " ($([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - [long]$since) s so far; the first time in a build takes longest)"
        }
        # Pending: goatty keeps the picker open and asks again (#649).
        [Console]::Error.WriteLine("Gradle is still listing the tasks$took")
        exit 75
    }
    exit 1
}

# Start listing $folder (list $file), unless that failed in the last minute
# and no build file changed since: then say why. (The picker asks again
# while the listing runs; it shouldn't start a failing Gradle each time.)
function Start-Listing([string]$folder, [string]$file) {
    $lock = "$file.lock"
    if (Test-Path -LiteralPath $lock) {
        # A refresh from an earlier run: still running (a goatty with #652
        # lets it, so a short wait will do), or stopped when that run ended.
        if (Test-LockAlive $lock) { $script:waitSeconds = 2; return }
        if ($mode -eq '--cached') { Remove-Item -LiteralPath $lock -Recurse -Force -ErrorAction SilentlyContinue; Start-Refresh $folder; return }
        Exit-NoList $file 'stopped'
    }
    $err = Get-Item -LiteralPath "$file.err" -ErrorAction SilentlyContinue
    if ($err -and -not (Test-Path -LiteralPath "$file.lock") -and $err.LastWriteTimeUtc -gt [DateTime]::UtcNow.AddMinutes(-1) -and -not (Test-Stale "$file.err")) {
        if ($mode -eq '--cached') { exit 0 }
        Exit-NoList $file 'failed'
    }
    Start-Refresh $folder
}

# Cache $file of $folder is older than a build file: refresh it in the
# background. $true when the picker should get a pending answer with the
# list as it is (exit 75), so it asks again and shows the new one; $false
# for Tab completion (--cached: it has the new list next time) and when the
# last refresh failed since and no build file changed after that (Gradle's
# error is in $file.err; the old list is what there is).
function Update-Stale([string]$folder, [string]$file) {
    if (Test-LockAlive "$file.lock") { return ($mode -ne '--cached') }
    $err = Get-Item -LiteralPath "$file.err" -ErrorAction SilentlyContinue
    if ($err -and $err.LastWriteTimeUtc -gt (Get-Item -LiteralPath $file).LastWriteTimeUtc -and -not (Test-Stale "$file.err")) { return $false }
    $started = Start-LockedRefresh $folder
    return ($mode -ne '--cached') -and ($started -or (Test-LockAlive "$file.lock"))
}

# Exit, after the list was printed: pending while a refresh runs.
function Exit-Listed([bool]$pending) {
    if ($pending) {
        [Console]::Error.WriteLine('Updating the task list (a build file changed)')
        exit 75
    }
    exit 0
}

# A list's own tasks: the subprojects' ones ("sub:name") are in the
# qualified part.
function Get-Own([string]$file) { Get-Content -LiteralPath $file | Where-Object { -not ($_.Split("`t", 2)[0]).Contains(':') } }

# Every task of the build list $file by its full path; with $skipRoot
# without the root project's own (they're listed as they are, from the root
# folder).
function Get-Qualified([string]$file, [bool]$skipRoot) {
    foreach ($line in Get-Content -LiteralPath $file) {
        $parts = ([string]$line).Split("`t", 2)
        $name = $parts[0].TrimStart(':')
        if ($skipRoot -and -not $name.Contains(':')) { continue }
        $desc = if ($parts.Length -gt 1) { $parts[1] } else { '' }
        ":$name`t$desc"
    }
}

# One list, from this folder's project: 1.0.0's behaviour, and with the
# setting on in a build's root folder, where that list has everything.
$pending = $false
if (-not $all -or $build -eq $project) {
    if (-not (Test-Have $cache)) {
        Start-Listing $project $cache
        # Tab completion doesn't wait: it has the list next time.
        if ($mode -eq '--cached') { exit 0 }
        $state = Wait-For $cache
        if ($state -ne 'ok') { Exit-NoList $cache $state }
    } elseif (Test-Stale $cache) {
        $pending = Update-Stale $project $cache
    }
    if ($all) {
        Get-Own $cache
        Get-Qualified $cache $true
    } else {
        Get-Content -LiteralPath $cache
    }
    Exit-Listed $pending
}

# In a subproject with the setting on: the build root's list has everything.
if (-not (Test-Have $bcache)) {
    Start-Listing $build $bcache
    if ($mode -eq '--cached') { exit 0 }
    $state = Wait-For $bcache
    if ($state -ne 'ok') { Exit-NoList $bcache $state }
} elseif (Test-Stale $bcache) {
    $pending = Update-Stale $build $bcache
}
# This project's own tasks are the ones under its path there, which is its
# folder below the root (app\core → :app:core) unless the settings script
# put it somewhere else (projectDir); then ask Gradle in this folder too.
$prefix = ($project.Substring($build.Length).Trim('\', '/') -replace '[\\/]', ':') + ':'
$mine = @(foreach ($line in Get-Content -LiteralPath $bcache) {
        $parts = ([string]$line).Split("`t", 2)
        $name = $parts[0].TrimStart(':')
        if (-not $name.StartsWith($prefix, [StringComparison]::Ordinal)) { continue }
        $name = $name.Substring($prefix.Length)
        if ($name.Contains(':')) { continue }
        $desc = if ($parts.Length -gt 1) { $parts[1] } else { '' }
        "$name`t$desc"
    })
if ($mine.Count -eq 0) {
    if (Test-Have $cache) {
        if ((Test-Stale $cache) -and (Update-Stale $project $cache)) { $pending = $true }
    } elseif (-not (Test-Have "$cache.err") -or (Test-LockAlive "$cache.lock") -or (Test-Stale "$cache.err")) {
        Start-Refresh $project
        # Still listing: pending, for the whole list next time (a failed
        # one: the list without these).
        if ($mode -ne '--cached' -and (Wait-For $cache) -eq 'waiting') { Exit-NoList $cache 'waiting' }
    }
    if (Test-Have $cache) { $mine = @(Get-Own $cache) }
}
$mine
Get-Qualified $bcache $false
Exit-Listed $pending
