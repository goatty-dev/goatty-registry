# direnv for goatty on PowerShell: loads a folder's allowed .envrc when you
# enter it and unloads it when you leave. While this runs, $goatty_plugin_dir
# is the folder holding goatty's generated direnv.toml and direnvrc.

# direnv's PowerShell support needs 7.2 or newer (its own hook refuses older
# versions); Windows PowerShell 5.1 gets nothing rather than an error.
if ($PSVersionTable.PSVersion -lt [version]'7.2') { return }

# direnv keeps its list of allowed files under $HOME (or XDG_DATA_HOME and
# XDG_CACHE_HOME) and fails on every prompt when neither is set, which is the
# default on Windows. Use the profile folder, as Git for Windows does.
if ([string]::IsNullOrEmpty($env:HOME) -and ([string]::IsNullOrEmpty($env:XDG_DATA_HOME) -or [string]::IsNullOrEmpty($env:XDG_CACHE_HOME))) {
    $env:HOME = $env:USERPROFILE
}

# Point direnv at goatty's configuration, unless you keep your own direnv.toml
# or set DIRENV_CONFIG to another folder yourself (same rules as zsh/init.zsh).
$_goatty_direnv_cfg = [System.IO.Path]::GetFullPath([string]$goatty_plugin_dir)
if ([string]::IsNullOrEmpty($env:DIRENV_CONFIG) -or $env:DIRENV_CONFIG -eq $_goatty_direnv_cfg) {
    $_goatty_direnv_own = if ($env:XDG_CONFIG_HOME) { Join-Path $env:XDG_CONFIG_HOME 'direnv' } else { Join-Path (Join-Path $env:HOME '.config') 'direnv' }
    if ((Test-Path -LiteralPath (Join-Path $_goatty_direnv_own 'direnv.toml') -PathType Leaf) -or
        (Test-Path -LiteralPath (Join-Path $_goatty_direnv_own 'config.toml') -PathType Leaf)) {
        Remove-Item -Path 'Env:DIRENV_CONFIG' -ErrorAction SilentlyContinue
    } else {
        $env:DIRENV_CONFIG = $_goatty_direnv_cfg
    }
}
Remove-Variable -Name _goatty_direnv_cfg, _goatty_direnv_own -ErrorAction SilentlyContinue

# direnv runs .envrc files with bash. On Windows, `bash` on PATH is often WSL's
# launcher (C:\Windows\System32\bash.exe), which would run them inside Linux.
# Use Git for Windows' bash: <Git>\bin\bash.exe, next to <Git>\cmd\git.exe.
# The bash_path setting (DIRENV_BASH) wins.
if ($IsWindows -and [string]::IsNullOrEmpty($env:DIRENV_BASH)) {
    $_goatty_direnv_git = Get-Command -Name 'git.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($_goatty_direnv_git) {
        $_goatty_direnv_dir = Split-Path -Parent $_goatty_direnv_git.Source
        foreach ($_goatty_direnv_i in 1..3) {
            $_goatty_direnv_dir = Split-Path -Parent $_goatty_direnv_dir
            if ([string]::IsNullOrEmpty($_goatty_direnv_dir)) { break }
            $_goatty_direnv_bash = Join-Path $_goatty_direnv_dir 'bin\bash.exe'
            if (Test-Path -LiteralPath $_goatty_direnv_bash -PathType Leaf) {
                $env:DIRENV_BASH = $_goatty_direnv_bash
                break
            }
        }
    }
    Remove-Variable -Name _goatty_direnv_git, _goatty_direnv_dir, _goatty_direnv_i, _goatty_direnv_bash -ErrorAction SilentlyContinue
}

$global:_goatty_direnv_exe = (Get-Command -Name 'direnv' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source

# Apply what `direnv export pwsh` prints: the variables to set and unset for
# the current folder (nothing when nothing changed).
function global:_goatty_direnv_export {
    if ([string]::IsNullOrEmpty($global:_goatty_direnv_exe)) { return }
    $export = (& $global:_goatty_direnv_exe export pwsh) -join [Environment]::NewLine
    if ($export) {
        Invoke-Expression -Command $export
    }
}

# direnv's `direnv hook pwsh` only reacts to cd (LocationChangedAction): a
# shell started in a project, `direnv allow` and an edited .envrc would wait
# for the next cd. Like direnv's zsh hook, run it before every prompt instead,
# wrapping the current prompt (Starship or goatty's) and keeping $? and
# $LASTEXITCODE for it. The marker keeps `goatty-reload` from wrapping twice.
if (($null -eq $global:_goatty_direnv_inner_prompt) -or ($function:prompt.ToString() -notlike '*_goatty_direnv_prompt_wrapper*')) {
    $global:_goatty_direnv_inner_prompt = $function:prompt
}
function global:prompt {
    # marker: _goatty_direnv_prompt_wrapper
    $lastOk = $?
    $lastExit = $global:LASTEXITCODE
    try { _goatty_direnv_export } catch { Write-Host "direnv: $_" -ForegroundColor Red }
    $global:LASTEXITCODE = $lastExit
    $inner = $global:_goatty_direnv_inner_prompt
    if ($inner) {
        if ($lastOk) { $null = $true } else { $global:LASTEXITCODE = if (($null -ne $lastExit) -and ($lastExit -ne 0)) { $lastExit } else { 1 } }
        $out = & $inner
        $global:LASTEXITCODE = $lastExit
        return $out
    }
    return "PS $($executionContext.SessionState.Path.CurrentLocation)> "
}
