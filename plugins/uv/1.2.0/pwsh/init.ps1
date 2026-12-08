# uv for goatty on PowerShell: activates a project's .venv when you cd into it
# and deactivates it when you leave (setting auto_activate_venv).
# $goatty_settings values are fixed bools validated from plugin.toml.
$global:_goatty_uv_auto = ($goatty_settings['auto_activate_venv'] -eq 'true')

# $global:_goatty_uv_venv is the .venv this hook activated, _goatty_uv_env the
# VIRTUAL_ENV its activate script set.
if (-not $global:_goatty_uv_auto) {
    # Turned off by `goatty-reload`: deactivate the hook's environment.
    if ($global:_goatty_uv_env -and $env:VIRTUAL_ENV -eq $global:_goatty_uv_env -and (Test-Path -LiteralPath 'Function:deactivate')) {
        deactivate
    }
    $global:_goatty_uv_venv = $null
    $global:_goatty_uv_env = $null
    return
}

# Windows venvs keep their scripts in Scripts\, others in bin/.
$global:_goatty_uv_activate = if ($IsWindows -or $PSVersionTable.PSVersion.Major -lt 6) { 'Scripts\activate.ps1' } else { 'bin/activate.ps1' }

# The nearest .venv with an activate script in $dir or its parents, stopping
# below your home folder (a ~/.venv belongs to no project). One check per
# folder level.
function global:_goatty_uv_find_venv([string]$dir) {
    while (-not [string]::IsNullOrEmpty($dir) -and -not [string]::Equals($dir.TrimEnd('\', '/'), $HOME.TrimEnd('\', '/'), [System.StringComparison]::OrdinalIgnoreCase)) {
        $venv = Join-Path $dir '.venv'
        if (Test-Path -LiteralPath (Join-Path $venv $global:_goatty_uv_activate) -PathType Leaf) {
            return $venv
        }
        $parent = [System.IO.Directory]::GetParent($dir)
        if ($null -eq $parent) { break }
        $dir = $parent.FullName
    }
    return $null
}

# An environment you activated yourself is never touched; one of ours that you
# deactivated or replaced stays that way until you leave its project.
function global:_goatty_uv_venv_hook {
    $loc = $ExecutionContext.SessionState.Path.CurrentLocation
    if ($loc.Provider.Name -ne 'FileSystem') { return }
    $venv = _goatty_uv_find_venv $loc.ProviderPath
    if ($global:_goatty_uv_venv) {
        if ($env:VIRTUAL_ENV -eq $global:_goatty_uv_env) {
            if ($venv -eq $global:_goatty_uv_venv) { return }
            if (Test-Path -LiteralPath 'Function:deactivate') { deactivate }
        } elseif ($venv -eq $global:_goatty_uv_venv) {
            return
        }
        $global:_goatty_uv_venv = $null
        $global:_goatty_uv_env = $null
    }
    if (-not $venv -or $env:VIRTUAL_ENV) { return }
    # activate.ps1 otherwise wraps `prompt` to show "(name)", and its
    # `deactivate` puts back the prompt from before, dropping goatty's prompt
    # handling that was added since. Starship shows the environment anyway.
    $oldDisable = $env:VIRTUAL_ENV_DISABLE_PROMPT
    $env:VIRTUAL_ENV_DISABLE_PROMPT = '1'
    try {
        . (Join-Path $venv $global:_goatty_uv_activate)
    } finally {
        if ($null -eq $oldDisable) { Remove-Item -Path 'Env:VIRTUAL_ENV_DISABLE_PROMPT' -ErrorAction SilentlyContinue } else { $env:VIRTUAL_ENV_DISABLE_PROMPT = $oldDisable }
    }
    $global:_goatty_uv_venv = $venv
    $global:_goatty_uv_env = $env:VIRTUAL_ENV
}

# Check after each change of folder, from the prompt (works in Windows
# PowerShell 5.1 too), wrapping the current prompt and keeping $? and
# $LASTEXITCODE for it. The marker keeps `goatty-reload` from wrapping twice.
if (($null -eq $global:_goatty_uv_inner_prompt) -or ($function:prompt.ToString() -notlike '*_goatty_uv_prompt_wrapper*')) {
    $global:_goatty_uv_inner_prompt = $function:prompt
}
function global:prompt {
    # marker: _goatty_uv_prompt_wrapper
    $lastOk = $?
    $lastExit = $global:LASTEXITCODE
    if ($global:_goatty_uv_auto) {
        $cwd = $ExecutionContext.SessionState.Path.CurrentLocation.Path
        if ($cwd -ne $global:_goatty_uv_last_dir) {
            $global:_goatty_uv_last_dir = $cwd
            try { _goatty_uv_venv_hook } catch {}
        }
    }
    $global:LASTEXITCODE = $lastExit
    $inner = $global:_goatty_uv_inner_prompt
    if ($inner) {
        if ($lastOk) { $null = $true } else { $global:LASTEXITCODE = if (($null -ne $lastExit) -and ($lastExit -ne 0)) { $lastExit } else { 1 } }
        $out = & $inner
        $global:LASTEXITCODE = $lastExit
        return $out
    }
    return "PS $($executionContext.SessionState.Path.CurrentLocation)> "
}

# The folder the shell starts in counts too (the first prompt checks it).
$global:_goatty_uv_last_dir = $null
