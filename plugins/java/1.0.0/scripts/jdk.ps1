# jdk: find, pick and install Java Development Kits (goatty's java plugin, Windows).
#
# In goatty shells the plugin's `jdk` function wraps this script and adds
# `jdk use` (switch this shell) and `jdk auto`. Everything else lands here,
# and the function asks `jdk home` which folder a version means.
#
# Environment (set from the plugin's settings):
#   JDK_INSTALL_DIR       where `jdk install` puts JDKs (default ~\.jdks)
#   JDK_SEARCH_PATH       more folders holding JDKs, separated like PATH
#   JDK_DEFAULT_VERSION   the version outside projects (may be empty)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2

$installDir = if ($env:JDK_INSTALL_DIR) { $env:JDK_INSTALL_DIR } else { Join-Path $HOME '.jdks' }
$cacheRoot = if ($env:LOCALAPPDATA) { $env:LOCALAPPDATA } else { Join-Path $HOME '.cache' }
$cache = Join-Path (Join-Path $cacheRoot 'goatty') 'java-jdks.tsv'
$quiet = $false

function Say([string]$text) { [Console]::Error.WriteLine($text) }
function Fail([string]$text) { [Console]::Error.WriteLine("jdk: $text"); exit 1 }

# --- Finding JDKs -------------------------------------------------------------

# Folders whose subfolders are JDKs: where installers, IDEs and version
# managers put them.
function Get-Roots {
    $roots = New-Object System.Collections.Generic.List[string]
    $roots.Add($installDir)
    if ($env:JDK_SEARCH_PATH) {
        foreach ($p in $env:JDK_SEARCH_PATH.Split([IO.Path]::PathSeparator)) { if ($p) { $roots.Add($p) } }
    }
    $roots.Add((Join-Path $HOME '.jdks'))
    $gradleHome = if ($env:GRADLE_USER_HOME) { $env:GRADLE_USER_HOME } else { Join-Path $HOME '.gradle' }
    $roots.Add((Join-Path $gradleHome 'jdks'))
    $roots.Add((Join-Path $HOME 'scoop\apps'))
    if ($env:LOCALAPPDATA) { $roots.Add((Join-Path $env:LOCALAPPDATA 'mise\installs\java')) }
    foreach ($base in @($env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramW6432)) {
        if (-not $base) { continue }
        foreach ($vendor in @('Java', 'Eclipse Adoptium', 'Eclipse Foundation', 'AdoptOpenJDK', 'Microsoft', 'Zulu',
                'Amazon Corretto', 'BellSoft', 'SapMachine', 'Semeru', 'IBM', 'GraalVM', 'OpenJDK', 'RedHat', 'Temurin')) {
            $roots.Add((Join-Path $base $vendor))
        }
    }
    $seen = @{}
    foreach ($r in $roots) { if (-not $seen.ContainsKey($r.ToLowerInvariant())) { $seen[$r.ToLowerInvariant()] = 1; $r } }
}

# The JDK home in folder $dir (the folder itself, or one level down like
# Gradle's archives and Scoop's `current`), or $null.
function Get-HomeIn([string]$dir) {
    $candidates = @($dir, (Join-Path $dir 'current'))
    $candidates += @(Get-ChildItem -LiteralPath $dir -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
    foreach ($h in $candidates) {
        if (Test-Path -LiteralPath (Join-Path $h 'bin\java.exe') -PathType Leaf) {
            return (Get-Item -LiteralPath $h).FullName.TrimEnd('\')
        }
    }
    return $null
}

function Get-VendorOf([string]$implementor) {
    $i = $implementor.ToLowerInvariant()
    switch -Wildcard ($i) {
        '*graalvm*' { return 'graalvm' }
        '*adoptium*' { return 'temurin' }
        '*adoptopenjdk*' { return 'temurin' }
        '*azul*' { return 'zulu' }
        '*amazon*' { return 'corretto' }
        '*bellsoft*' { return 'liberica' }
        '*microsoft*' { return 'microsoft' }
        '*sap*' { return 'sapmachine' }
        '*ibm*' { return 'semeru' }
        '*international business*' { return 'semeru' }
        '*jetbrains*' { return 'jbr' }
        '*tencent*' { return 'kona' }
        '*alibaba*' { return 'dragonwell' }
        '*red hat*' { return 'redhat' }
        '*oracle*' { return 'oracle' }
    }
    $w = (($i -split '\s+')[0]) -replace '[^a-z0-9]', ''
    if ($w -and $w -ne 'na') { return $w }
    return 'openjdk'
}

# 1.8.0_392 -> 8.0.392, 21.0.2+13 -> 21.0.2.13, 21-ea -> 21
function ConvertTo-Version([string]$v) {
    $v = $v -replace '^1\.', '' -replace '[_+]', '.' -replace '[^0-9.].*$', ''
    return $v.TrimEnd('.')
}

function Get-JdkInfo([string]$h) {
    $ver = ''; $impl = ''; $graal = $false
    $release = Join-Path $h 'release'
    if (Test-Path -LiteralPath $release -PathType Leaf) {
        foreach ($line in [IO.File]::ReadAllLines($release)) {
            if ($line -match '^JAVA_VERSION="?([^"]*)"?$' -and -not $ver) { $ver = $Matches[1] }
            elseif ($line -match '^IMPLEMENTOR="?([^"]*)"?$' -and -not $impl) { $impl = $Matches[1] }
            elseif ($line -match '^GRAALVM_VERSION=') { $graal = $true }
        }
    }
    if (-not $ver) {
        $props = & (Join-Path $h 'bin\java.exe') -XshowSettings:properties -version 2>&1 | ForEach-Object { "$_" }
        foreach ($line in $props) {
            if ($line -match '^\s*java\.version = (.*)$' -and -not $ver) { $ver = $Matches[1] }
            elseif ($line -match '^\s*java\.vendor = (.*)$' -and -not $impl) { $impl = $Matches[1] }
        }
    }
    if (-not $ver) { return $null }
    $v = ConvertTo-Version $ver
    $vendor = if ($graal) { 'graalvm' } else { Get-VendorOf $impl }
    $kind = if (Test-Path -LiteralPath (Join-Path $h 'bin\javac.exe') -PathType Leaf) { 'jdk' } else { 'jre' }
    $parts = $v.Split('.')
    $key = ''
    for ($i = 0; $i -lt 5; $i++) {
        $n = 0
        if ($i -lt $parts.Length) { [void][int]::TryParse($parts[$i], [ref]$n) }
        $key += $n.ToString('000000')
    }
    $key += $(if ($kind -eq 'jdk') { '1' } else { '0' })
    return [pscustomobject]@{ Key = $key; Id = "$v-$vendor"; Version = $v; Vendor = $vendor; Home = $h; Kind = $kind }
}

function Find-Jdks {
    $homes = @{}
    foreach ($root in Get-Roots) {
        if (-not (Test-Path -LiteralPath $root -PathType Container)) { continue }
        foreach ($d in Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue) {
            if ($d.Name -in @('current', 'default', 'latest')) { continue }
            # Scoop: only its JDK apps (temurin21-jdk, openjdk, zulu17-jdk, …).
            if ($root -like '*\scoop\apps' -and $d.Name -notmatch 'jdk|jre|java|temurin|zulu|corretto|liberica|graalvm|microsoft|sapmachine|semeru') { continue }
            $h = Get-HomeIn $d.FullName
            if ($h) { $homes[$h.ToLowerInvariant()] = $h }
        }
    }
    $seen = @{}
    foreach ($info in ($homes.Values | ForEach-Object { Get-JdkInfo $_ } | Where-Object { $_ } | Sort-Object -Property Key -Descending)) {
        if (-not $seen.ContainsKey($info.Id)) { $seen[$info.Id] = 1; $info }
    }
}

# The JDK list, from the cache while it's current: same folders, none of
# them changed since, every listed JDK still there.
function Get-Jdks([bool]$refresh = $false) {
    $rootsLine = '#roots' + "`t" + ((Get-Roots) -join '|')
    if (-not $refresh -and (Test-Path -LiteralPath $cache -PathType Leaf)) {
        $lines = [IO.File]::ReadAllLines($cache)
        $stamp = (Get-Item -LiteralPath $cache).LastWriteTimeUtc
        $ok = $lines.Length -gt 0 -and $lines[0] -eq $rootsLine
        if ($ok) {
            foreach ($r in Get-Roots) {
                $item = Get-Item -LiteralPath $r -ErrorAction SilentlyContinue
                if ($item -and $item.LastWriteTimeUtc -gt $stamp) { $ok = $false; break }
            }
        }
        if ($ok) {
            $list = foreach ($line in ($lines | Select-Object -Skip 1)) {
                $f = $line.Split("`t")
                if ($f.Length -lt 6) { continue }
                [pscustomobject]@{ Key = $f[0]; Id = $f[1]; Version = $f[2]; Vendor = $f[3]; Home = $f[4]; Kind = $f[5] }
            }
            if (-not ($list | Where-Object { -not (Test-Path -LiteralPath (Join-Path $_.Home 'bin\java.exe')) })) {
                return $list
            }
        }
    }
    $list = @(Find-Jdks)
    try {
        $dir = Split-Path -Parent $cache
        if (-not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
        $tmp = "$cache.tmp.$PID"
        $out = @($rootsLine) + @($list | ForEach-Object { @($_.Key, $_.Id, $_.Version, $_.Vendor, $_.Home, $_.Kind) -join "`t" })
        [IO.File]::WriteAllLines($tmp, [string[]]$out)
        Move-Item -LiteralPath $tmp -Destination $cache -Force
    } catch {}
    return $list
}

# --- Versions ------------------------------------------------------------------

# Version and vendor of a spec as version files write it: 21, 17.0.9, 1.8,
# temurin-21, zulu-17.0.9 (mise, asdf), 21.0.2-tem, 17.0.9-amzn (SDKMAN),
# openjdk64-17.0.2 (jenv).
function ConvertFrom-Spec([string]$spec) {
    $ver = ''; $vendor = ''
    foreach ($t in $spec.ToLowerInvariant().Split('-')) {
        if (-not $ver -and $t -match '^[0-9]') { $ver = $t; continue }
        $w = $t -replace '(32|64)$', ''
        if (-not $vendor -and $w -and $w -notmatch '^(open|openjdk|java|jdk|community|ce|ee|ga|lts)$') { $vendor = $w }
    }
    $ver = ConvertTo-Version $ver
    $vendor = switch -Regex ($vendor) {
        '^(tem|temurin|adoptium|adoptopenjdk|adopt|eclipse)$' { 'temurin'; break }
        '^(zulu|azul)$' { 'zulu'; break }
        '^(amzn|corretto|amazon)$' { 'corretto'; break }
        '^(graal|graalce|graalvm|grl|nik)$' { 'graalvm'; break }
        '^(librca|liberica|bellsoft)$' { 'liberica'; break }
        '^(ms|microsoft)$' { 'microsoft'; break }
        '^(sapmchn|sapmachine|sap)$' { 'sapmachine'; break }
        '^(sem|semeru|ibm)$' { 'semeru'; break }
        '^(jbr|jetbrains)$' { 'jbr'; break }
        '^(kona|tencent)$' { 'kona'; break }
        '^(albba|dragonwell|alibaba)$' { 'dragonwell'; break }
        default { $vendor }
    }
    return [pscustomobject]@{ Version = $ver; Vendor = $vendor }
}

function Test-VersionMatch([string]$have, [string]$want, [int]$upto) {
    $h = $have.Split('.'); $w = $want.Split('.')
    for ($i = 0; $i -lt $upto; $i++) {
        if ($i -ge $h.Length -or $i -ge $w.Length) { return $false }
        if ([int]$h[$i] -ne [int]$w[$i]) { return $false }
    }
    return $true
}

# The newest JDK matching $spec: the exact version from the named vendor,
# from any vendor, then the newest of the same major version.
function Resolve-Jdk([string]$spec) {
    if ($spec -and (Test-Path -LiteralPath (Join-Path $spec 'bin\java.exe') -PathType Leaf)) {
        return (Get-Item -LiteralPath $spec).FullName.TrimEnd('\')
    }
    $p = ConvertFrom-Spec $spec
    if (-not $p.Version) { return $null }
    $n = $p.Version.Split('.').Length
    $exact = $null; $majorV = $null; $major = $null
    foreach ($j in Get-Jdks) {
        if (Test-VersionMatch $j.Version $p.Version $n) {
            if ($p.Vendor -and $j.Vendor -eq $p.Vendor) { return $j.Home }
            if (-not $exact) { $exact = $j.Home }
        }
        if (Test-VersionMatch $j.Version $p.Version 1) {
            if ($p.Vendor -and $j.Vendor -eq $p.Vendor -and -not $majorV) { $majorV = $j.Home }
            if (-not $major) { $major = $j.Home }
        }
    }
    if ($exact) { return $exact }
    if ($majorV) { return $majorV }
    return $major
}

# The version $dir (or a parent) asks for: Spec and File, or $null.
function Get-ProjectSpec([string]$dir) {
    while ($dir) {
        $f = Join-Path $dir '.java-version'
        if (Test-Path -LiteralPath $f -PathType Leaf) {
            foreach ($line in [IO.File]::ReadAllLines($f)) {
                $s = ($line -replace '#.*$', '') -replace '\s', ''
                if ($s) { return [pscustomobject]@{ Spec = $s; File = $f } }
            }
        }
        $f = Join-Path $dir '.sdkmanrc'
        if (Test-Path -LiteralPath $f -PathType Leaf) {
            foreach ($line in [IO.File]::ReadAllLines($f)) {
                if ($line -match '^\s*java\s*=\s*([^\s#]+)') { return [pscustomobject]@{ Spec = $Matches[1]; File = $f } }
            }
        }
        $f = Join-Path $dir '.tool-versions'
        if (Test-Path -LiteralPath $f -PathType Leaf) {
            foreach ($line in [IO.File]::ReadAllLines($f)) {
                if ($line -match '^\s*java\s+([^\s#]+)') { return [pscustomobject]@{ Spec = $Matches[1]; File = $f } }
            }
        }
        $parent = [IO.Directory]::GetParent($dir)
        if ($null -eq $parent) { break }
        $dir = $parent.FullName
    }
    return $null
}

# --- Commands -----------------------------------------------------------------

function Get-ActiveHome {
    if ($env:JAVA_HOME -and (Test-Path -LiteralPath $env:JAVA_HOME -PathType Container)) {
        return (Get-Item -LiteralPath $env:JAVA_HOME).FullName.TrimEnd('\')
    }
    return ''
}

function Invoke-List([string]$mode, [bool]$refresh = $false) {
    $list = @(Get-Jdks $refresh)
    if ($list.Length -eq 0) {
        if ($mode) { return }
        Say 'No JDKs found. Install one with: jdk install 21'
        Say "(jdk looks in $installDir, ~\.gradle\jdks, Scoop, mise and the vendors' folders in Program Files.)"
        exit 1
    }
    switch ($mode) {
        '--plain' {
            foreach ($j in $list) {
                $jre = if ($j.Kind -eq 'jre') { ' (JRE)' } else { '' }
                "$($j.Id)`t$($j.Vendor) $($j.Version)$jre`t$($j.Home)"
            }
        }
        '--ids' { $list | ForEach-Object { $_.Id } }
        default {
            $active = Get-ActiveHome
            foreach ($j in $list) {
                $mark = if ($active -and $j.Home -ieq $active) { '*' } else { ' ' }
                $jre = if ($j.Kind -eq 'jre') { '  (JRE, no javac)' } else { '' }
                '{0} {1,-12} {2,-11} {3}{4}' -f $mark, $j.Version, $j.Vendor, $j.Home, $jre
            }
        }
    }
}

function Invoke-Home([string]$spec) {
    if (-not $spec) {
        $p = Get-ProjectSpec (Get-Location).ProviderPath
        $spec = if ($p) { $p.Spec } else { $env:JDK_DEFAULT_VERSION }
        if (-not $spec) {
            $a = Get-ActiveHome
            if ($a) { return $a }
            if (-not $quiet) { Say 'jdk: no version asked for here; pass one, like: jdk home 21' }
            exit 1
        }
    }
    $h = Resolve-Jdk $spec
    if (-not $h) {
        if (-not $quiet) { Say "jdk: Java $spec isn't installed. Install it with: jdk install $spec (or see: jdk list)" }
        exit 1
    }
    return $h
}

function Invoke-Which {
    $p = Get-ProjectSpec (Get-Location).ProviderPath
    if ($p) { return "$($p.Spec)`t$($p.File)" }
    if ($env:JDK_DEFAULT_VERSION) { return "$($env:JDK_DEFAULT_VERSION)`tdefault" }
    if (-not $quiet) { Say 'No .java-version, .sdkmanrc or .tool-versions here or in a parent folder, and no default version.' }
    exit 1
}

function Invoke-Local([string]$spec) {
    if (-not $spec) { Fail 'usage: jdk local VERSION  (writes .java-version here, like: jdk local 21)' }
    if ($spec -match '[\\/\s]') { Fail 'a version like 21, 17.0.9 or temurin-21, not a path' }
    $file = Join-Path (Get-Location).ProviderPath '.java-version'
    [IO.File]::WriteAllText($file, "$spec`n")
    "Wrote .java-version ($spec)"
    if (-not (Resolve-Jdk $spec)) { Say "Java $spec isn't installed yet. Install it with: jdk install $spec" }
}

function Invoke-Install([string]$spec) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    if (-not $spec) {
        $info = Invoke-RestMethod -Uri 'https://api.adoptium.net/v3/info/available_releases'
        $spec = [string]$info.most_recent_lts
        if (-not $spec) { Fail "couldn't ask Adoptium for the newest LTS version; name one, like: jdk install 21" }
        Say "Installing the newest LTS release, Java $spec"
    }
    $p = ConvertFrom-Spec $spec
    if ($p.Vendor -and $p.Vendor -ne 'temurin') {
        Fail "jdk install installs Eclipse Temurin. For $($p.Vendor), use its installer or IntelliJ (File > Project Structure > SDKs), then jdk finds it."
    }
    $feature = $p.Version.Split('.')[0]
    if ($feature -notmatch '^[0-9]+$') { Fail 'usage: jdk install VERSION  (a Java version like 21, 17 or 8)' }
    if ($feature -ne $p.Version) { Say "jdk install gets the newest Java $feature release (not exactly $($p.Version))" }
    $arch = switch ($env:PROCESSOR_ARCHITECTURE) { 'ARM64' { 'aarch64' } 'x86' { 'x86-32' } default { 'x64' } }
    # Adoptium's API answers with the GitHub release asset (and its published checksum).
    $assets = Invoke-RestMethod -Uri "https://api.adoptium.net/v3/assets/latest/$feature/hotspot?os=windows&architecture=$arch&image_type=jdk&vendor=eclipse"
    $pkg = @($assets | Where-Object { $_.binary.package.link -like '*.zip' } | Select-Object -First 1)
    if ($pkg.Length -eq 0) { Fail "Adoptium has no Temurin $feature JDK for windows/$arch" }
    $url = [string]$pkg[0].binary.package.link
    if ($url -notlike 'https://github.com/adoptium/*') { Fail "unexpected download location, not installing: $url" }
    $file = Split-Path -Leaf $url
    $sum = ((Invoke-WebRequest -UseBasicParsing -Uri "$url.sha256.txt").Content -split '\s+')[0].ToLowerInvariant()
    if ($sum -notmatch '^[0-9a-f]{64}$') { Fail "couldn't get the published SHA-256 of $file" }

    if (-not (Test-Path -LiteralPath $installDir)) { [void](New-Item -ItemType Directory -Path $installDir -Force) }
    $tmp = Join-Path $installDir (".jdk-install." + [IO.Path]::GetRandomFileName())
    [void](New-Item -ItemType Directory -Path $tmp)
    try {
        Say "Downloading $file"
        $zip = Join-Path $tmp $file
        $old = $ProgressPreference
        $ProgressPreference = 'SilentlyContinue'
        try { Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $zip } finally { $ProgressPreference = $old }
        if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLowerInvariant() -ne $sum) {
            Fail "$file doesn't match its published SHA-256: not installing"
        }
        $x = Join-Path $tmp 'x'
        Expand-Archive -LiteralPath $zip -DestinationPath $x
        $top = @(Get-ChildItem -LiteralPath $x)
        if ($top.Length -ne 1 -or -not $top[0].PSIsContainer) { Fail "unexpected archive layout in $file" }
        $h = Get-HomeIn $top[0].FullName
        if (-not $h) { Fail "no bin\java.exe in $file" }
        $info = Get-JdkInfo $h
        if (-not $info) { Fail "can't tell the version of the JDK in $file" }
        $dest = Join-Path $installDir "temurin-$($info.Version)"
        if (Test-Path -LiteralPath $dest) { Say "Temurin $($info.Version) is already installed in $dest"; return }
        Move-Item -LiteralPath $top[0].FullName -Destination $dest
        "Installed Temurin $($info.Version) in $dest"
    } finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-Remove([string]$spec) {
    if (-not $spec) { Fail 'usage: jdk remove VERSION' }
    $h = Resolve-Jdk $spec
    if (-not $h) { Fail "Java $spec isn't installed" }
    if (-not (Test-Path -LiteralPath $installDir)) { Fail "jdk only removes JDKs it installed (in $installDir)" }
    $base = (Get-Item -LiteralPath $installDir).FullName.TrimEnd('\')
    if (-not $h.StartsWith("$base\", [StringComparison]::OrdinalIgnoreCase)) {
        Fail "$h wasn't installed by jdk install; remove it with the tool that installed it"
    }
    $dir = Join-Path $base ($h.Substring($base.Length + 1).Split('\')[0])
    $answer = Read-Host "Remove $dir? [y/N]"
    if ($answer -notmatch '^(y|yes)$') { Say 'Nothing removed.'; exit 1 }
    Remove-Item -LiteralPath $dir -Recurse -Force
    "Removed $dir"
}

function Show-Usage {
    @'
jdk: find, pick and install Java Development Kits

  jdk list               the JDKs on this computer (* = JAVA_HOME)
  jdk use VERSION        use one in this shell (21, 17.0.9, temurin-21, a path, system)
  jdk auto               go back to picking it from version files and the default
  jdk current            the JDK in use and why
  jdk local VERSION      write .java-version in this folder (projects pick it up on cd)
  jdk install [VERSION]  download Eclipse Temurin (default: the newest LTS)
  jdk remove VERSION     remove a JDK that jdk install added
  jdk home [VERSION]     print a JDK's folder (no VERSION: this project's)
  jdk which              the version this folder asks for, and the file that says so
  jdk refresh            look for JDKs again (after installing one by hand)

Projects say which Java they want in .java-version, .sdkmanrc (java=21.0.2-tem)
or .tool-versions (java temurin-21), in their folder or a parent.
'@
}

$rest = @($args)
if ($rest.Length -gt 0 -and $rest[0] -eq '--quiet') { $quiet = $true; $rest = @($rest | Select-Object -Skip 1) }
$cmd = if ($rest.Length -gt 0) { [string]$rest[0] } else { 'list' }
$rest = @($rest | Select-Object -Skip 1)
if ($rest.Length -gt 0 -and $rest[0] -eq '--') { $rest = @($rest | Select-Object -Skip 1) }
$arg1 = if ($rest.Length -gt 0) { [string]$rest[0] } else { '' }
switch ($cmd) {
    { $_ -in 'list', 'ls' } { Invoke-List $arg1 }
    'refresh' { Invoke-List '' $true }
    'home' { Invoke-Home $arg1 }
    'which' { Invoke-Which }
    'local' { Invoke-Local $arg1 }
    'install' { Invoke-Install $arg1 }
    { $_ -in 'remove', 'uninstall' } { Invoke-Remove $arg1 }
    { $_ -in 'use', 'auto', 'current' } {
        Fail "``jdk $cmd`` changes your shell, so it works in goatty shells with the java plugin on (this is the jdk script)."
    }
    { $_ -in 'help', '-h', '--help' } { Show-Usage }
    default { Say "jdk: unknown command: $cmd"; [Console]::Error.WriteLine((Show-Usage)); exit 2 }
}
