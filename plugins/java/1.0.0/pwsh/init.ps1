# java for goatty on PowerShell: points JAVA_HOME (and the JDK's bin on
# PATH) at the Java a project asks for in .java-version, .sdkmanrc or
# .tool-versions, falls back to the default version from the settings, and
# adds `jdk use` / `jdk auto`. The jdk script (jdk.ps1 on PATH) finds the
# JDKs; this file only switches.
# $goatty_settings values are a bool and a version string from plugin.toml.
$global:_goatty_java_auto = ($goatty_settings['auto_switch'] -eq 'true')
$global:_goatty_java_default = [string]$goatty_settings['default_version']

# `goatty-reload` runs this again: keep what this shell already did.
if ($null -eq $global:_goatty_java_loaded) {
    $global:_goatty_java_loaded = $true
    # The JAVA_HOME this plugin set ($null: the shell's own), the version it
    # was asked for and why, and `jdk use`'s version for this shell.
    $global:_goatty_java_home = $null
    $global:_goatty_java_pin = $null
    # What the shell started with, to put back outside projects.
    $global:_goatty_java_orig = $env:JAVA_HOME
    $global:_goatty_java_homes = @{}
    $global:_goatty_java_warned = @{}
}
$global:_goatty_java_want = '-'
$global:_goatty_java_why = ''

function global:_goatty_java_script {
    $c = Get-Command -Name 'jdk.ps1' -CommandType ExternalScript -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c) { return $c.Source }
    return $null
}

# The nearest version file in $dir or a parent: @(spec, file), or $null.
function global:_goatty_java_project_spec([string]$dir) {
    while ($dir) {
        $f = Join-Path $dir '.java-version'
        if (Test-Path -LiteralPath $f -PathType Leaf) {
            foreach ($line in [IO.File]::ReadAllLines($f)) {
                $s = ($line -replace '#.*$', '') -replace '\s', ''
                if ($s) { return @($s, $f) }
            }
        }
        $f = Join-Path $dir '.sdkmanrc'
        if (Test-Path -LiteralPath $f -PathType Leaf) {
            foreach ($line in [IO.File]::ReadAllLines($f)) {
                if ($line -match '^\s*java\s*=\s*([^\s#]+)') { return @($Matches[1], $f) }
            }
        }
        $f = Join-Path $dir '.tool-versions'
        if (Test-Path -LiteralPath $f -PathType Leaf) {
            foreach ($line in [IO.File]::ReadAllLines($f)) {
                if ($line -match '^\s*java\s+([^\s#]+)') { return @($Matches[1], $f) }
            }
        }
        $parent = [IO.Directory]::GetParent($dir)
        if ($null -eq $parent) { break }
        $dir = $parent.FullName
    }
    return $null
}

# The JDK folder for version $spec (asks the jdk script once per version and shell).
function global:_goatty_java_resolve([string]$spec) {
    $h = $global:_goatty_java_homes[$spec]
    if ($h -and (Test-Path -LiteralPath (Join-Path $h 'bin\java.exe'))) { return $h }
    $script = _goatty_java_script
    if (-not $script) { return $null }
    $h = & $script --quiet home -- $spec 2>$null | Select-Object -First 1
    if (-not $h) { return $null }
    $global:_goatty_java_homes[$spec] = [string]$h
    return [string]$h
}

# Use the JDK in folder $h, or with no folder the Java the shell started with.
function global:_goatty_java_set([string]$h) {
    $sep = [IO.Path]::PathSeparator
    if ($global:_goatty_java_home) {
        $bin = Join-Path $global:_goatty_java_home 'bin'
        $env:PATH = (($env:PATH -split [regex]::Escape($sep)) | Where-Object { $_ -and $_ -ne $bin }) -join $sep
    }
    if ($h) {
        $env:JAVA_HOME = $h
        $env:PATH = (Join-Path $h 'bin') + $sep + $env:PATH
        $global:_goatty_java_home = $h
    } else {
        if ($null -ne $global:_goatty_java_orig) {
            $env:JAVA_HOME = $global:_goatty_java_orig
        } else {
            Remove-Item -Path 'Env:JAVA_HOME' -ErrorAction SilentlyContinue
        }
        $global:_goatty_java_home = $null
    }
}

# After each change of folder: the project's version, else the default.
# Hands off while `jdk use` holds this shell or JAVA_HOME was changed by hand.
function global:_goatty_java_hook([bool]$Quiet = $false) {
    if ($global:_goatty_java_pin) { return }
    if ($global:_goatty_java_home -and $env:JAVA_HOME -ne $global:_goatty_java_home) { return }
    $loc = $ExecutionContext.SessionState.Path.CurrentLocation
    if ($loc.Provider.Name -ne 'FileSystem') { return }
    $spec = ''; $why = ''
    $found = if ($global:_goatty_java_auto) { _goatty_java_project_spec $loc.ProviderPath } else { $null }
    if ($found) { $spec = $found[0]; $why = $found[1] }
    elseif ($global:_goatty_java_default) { $spec = $global:_goatty_java_default; $why = 'default' }
    $global:_goatty_java_why = $why
    if ($spec -eq $global:_goatty_java_want) { return }
    $global:_goatty_java_want = $spec
    if (-not $spec -or $spec -eq 'system') { _goatty_java_set ''; return }
    $h = _goatty_java_resolve $spec
    if ($h) { _goatty_java_set $h; return }
    if (-not $Quiet -and -not $global:_goatty_java_warned.ContainsKey($spec)) {
        $global:_goatty_java_warned[$spec] = $true
        if ($why -eq 'default') {
            [Console]::Error.WriteLine("jdk: the default Java version, $spec, isn't installed (jdk install $spec)")
        } else {
            [Console]::Error.WriteLine("jdk: $(Split-Path -Leaf $why) asks for Java $spec, which isn't installed (jdk install $spec)")
        }
    }
    # Not there: the default instead, else the shell's own Java.
    $d = if ($why -ne 'default' -and $global:_goatty_java_default) { _goatty_java_resolve $global:_goatty_java_default } else { $null }
    _goatty_java_set $d
}

function global:_goatty_java_current {
    $h = $env:JAVA_HOME
    if (-not $h) {
        $java = Get-Command -Name 'java' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($java) { "JAVA_HOME isn't set; java on PATH is $($java.Source)" } else { 'No Java in this shell. Install one with: jdk install' }
        return
    }
    $ver = ''; $impl = ''
    $release = Join-Path $h 'release'
    if (Test-Path -LiteralPath $release -PathType Leaf) {
        foreach ($line in [IO.File]::ReadAllLines($release)) {
            if ($line -match '^JAVA_VERSION="?([^"]*)"?$') { $ver = $Matches[1] }
            elseif ($line -match '^IMPLEMENTOR="?([^"]*)"?$') { $impl = $Matches[1] }
        }
    }
    $v = if ($ver) { $ver } else { '(unknown version)' }
    $i = if ($impl) { " ($impl)" } else { '' }
    "Java $v$i in $h"
    $want = $global:_goatty_java_want
    if ($global:_goatty_java_pin) {
        '  set with jdk use in this shell (jdk auto goes back)'
    } elseif (-not $global:_goatty_java_home -or $h -ne $global:_goatty_java_home) {
        if ($want -and $want -ne '-' -and $want -ne 'system') {
            "  the shell's own JAVA_HOME: Java $want ($($global:_goatty_java_why)) isn't installed"
        } else {
            "  the shell's own JAVA_HOME (no project version or default applies here)"
        }
    } elseif ($global:_goatty_java_why -eq 'default') {
        "  the default version from the java plugin's settings ($($global:_goatty_java_default))"
    } else {
        "  asked for by $($global:_goatty_java_why) ($want)"
    }
}

# `jdk use` and `jdk auto` change this shell; the rest is the jdk script.
function global:jdk {
    $all = @($args)
    $script = _goatty_java_script
    $sub = if ($all.Count -gt 0) { [string]$all[0] } else { '' }
    switch ($sub) {
        'use' {
            $v = if ($all.Count -gt 1) { [string]$all[1] } else { '' }
            if (-not $v) {
                [Console]::Error.WriteLine('usage: jdk use VERSION   (21, 17.0.9, temurin-21, a JDK folder, system or auto)')
                return
            }
            if ($v -eq 'auto') { jdk auto; return }
            if ($v -eq 'system') {
                $global:_goatty_java_pin = 'system'
                _goatty_java_set ''
            } else {
                $h = _goatty_java_resolve $v
                if (-not $h) { if ($script) { & $script home -- $v | Out-Null }; return }
                $global:_goatty_java_pin = $v
                _goatty_java_set $h
            }
            _goatty_java_current
        }
        'auto' {
            $global:_goatty_java_pin = $null
            # Take over a JAVA_HOME set by hand, too.
            if ($env:JAVA_HOME -and $env:JAVA_HOME -ne $global:_goatty_java_home) { $global:_goatty_java_home = $env:JAVA_HOME }
            $global:_goatty_java_want = '-'
            _goatty_java_hook
            _goatty_java_current
        }
        'current' { _goatty_java_current }
        { $_ -in 'install', 'local', 'refresh', 'remove', 'uninstall' } {
            if (-not $script) { [Console]::Error.WriteLine('jdk: the jdk script is missing; reinstall the java plugin'); return }
            & $script @all
            if ($LASTEXITCODE -ne 0) { return }
            # A new JDK or version file: look again.
            $global:_goatty_java_homes = @{}
            $global:_goatty_java_warned = @{}
            $global:_goatty_java_want = '-'
            _goatty_java_hook
        }
        default {
            if (-not $script) { [Console]::Error.WriteLine('jdk: the jdk script is missing; reinstall the java plugin'); return }
            & $script @all
        }
    }
}

Register-ArgumentCompleter -CommandName jdk -Native -ScriptBlock {
    param($wordToComplete, $commandAst, $cursorPosition)
    $words = @($commandAst.CommandElements | ForEach-Object { $_.ToString() })
    $n = $words.Count
    if ($wordToComplete) { $n-- }
    $items = @()
    if ($n -le 1) {
        $items = @('list', 'use', 'auto', 'current', 'local', 'install', 'remove', 'home', 'which', 'refresh', 'help')
    } elseif ($n -eq 2) {
        if ($words[1] -in 'use', 'home', 'local', 'remove', 'uninstall') {
            $script = _goatty_java_script
            if ($script) { $items = @(& $script list --ids 2>$null) }
            if ($words[1] -eq 'use') { $items += @('auto', 'system') }
        } elseif ($words[1] -eq 'install') {
            $items = @('25', '21', '17', '11', '8')
        }
    }
    $items | Where-Object { $_ -like "$wordToComplete*" } | ForEach-Object {
        [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
    }
}

# Check after each change of folder, from the prompt (works in Windows
# PowerShell 5.1 too), wrapping the current prompt and keeping $? and
# $LASTEXITCODE for it. The marker keeps `goatty-reload` from wrapping twice.
if (($null -eq $global:_goatty_java_inner_prompt) -or ($function:prompt.ToString() -notlike '*_goatty_java_prompt_wrapper*')) {
    $global:_goatty_java_inner_prompt = $function:prompt
}
function global:prompt {
    # marker: _goatty_java_prompt_wrapper
    $lastOk = $?
    $lastExit = $global:LASTEXITCODE
    $cwd = $ExecutionContext.SessionState.Path.CurrentLocation.Path
    if ($cwd -ne $global:_goatty_java_last_dir) {
        # Only the first check (the folder the shell starts in) is quiet.
        $quiet = $null -eq $global:_goatty_java_last_dir
        $global:_goatty_java_last_dir = $cwd
        if ($quiet -or $global:_goatty_java_auto) {
            try { _goatty_java_hook -Quiet $quiet } catch {}
        }
    }
    $global:LASTEXITCODE = $lastExit
    $inner = $global:_goatty_java_inner_prompt
    if ($inner) {
        if ($lastOk) { $null = $true } else { $global:LASTEXITCODE = if (($null -ne $lastExit) -and ($lastExit -ne 0)) { $lastExit } else { 1 } }
        $out = & $inner
        $global:LASTEXITCODE = $lastExit
        return $out
    }
    return "PS $($executionContext.SessionState.Path.CurrentLocation)> "
}

# The folder the shell is in counts too (the next prompt checks it, quietly).
$global:_goatty_java_last_dir = $null
