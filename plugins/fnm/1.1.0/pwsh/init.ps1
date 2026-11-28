# fnm for goatty on PowerShell: puts the active Node.js version on PATH and
# optionally switches versions automatically when changing directories.
# $goatty_settings values are fixed choices/bools validated from plugin.toml.
$_goatty_fnm_flags = New-Object System.Collections.Generic.List[string]
$_goatty_fnm_flags.Add('env')
$_goatty_fnm_flags.Add('--shell')
$_goatty_fnm_flags.Add('powershell')
$_goatty_fnm_flags.Add("--version-file-strategy=$($goatty_settings['version_file_strategy'])")
$_goatty_fnm_flags.Add("--resolve-engines=$($goatty_settings['resolve_engines'])")
if ($goatty_settings['corepack_enabled'] -eq 'true') {
    $_goatty_fnm_flags.Add('--corepack-enabled')
}
$_goatty_fnm_env = (& fnm @($_goatty_fnm_flags.ToArray())) -join "`n"
if (-not [string]::IsNullOrWhiteSpace($_goatty_fnm_env)) {
    Invoke-Expression $_goatty_fnm_env
}
Remove-Variable -Name _goatty_fnm_flags, _goatty_fnm_env -ErrorAction SilentlyContinue

# Update flag unconditionally so `goatty-reload` reflects turning use_on_cd off.
$global:_goatty_fnm_use_on_cd = ($goatty_settings['use_on_cd'] -eq 'true')

# Install our own cd hook instead of passing --use-on-cd to fnm. fnm's hook for
# the "recursive" strategy runs `fnm use` on every cd, which outside a project
# falls back to `default` and prompts to install "default" when none exists yet
# (goatty-registry#15). This hook only runs `fnm use` when it has something to
# switch to.
if ($global:_goatty_fnm_use_on_cd) {
    $global:_goatty_fnm_strategy = $goatty_settings['version_file_strategy']
    $global:_goatty_fnm_resolve_engines = $goatty_settings['resolve_engines']

    function global:_goatty_fnm_has_version_file([string]$dir) {
        if ([string]::IsNullOrEmpty($dir)) { return $false }
        if ((Test-Path -LiteralPath (Join-Path $dir '.node-version') -PathType Leaf) -or
            (Test-Path -LiteralPath (Join-Path $dir '.nvmrc') -PathType Leaf)) {
            return $true
        }
        if ($global:_goatty_fnm_resolve_engines -eq 'true') {
            $pkg = Join-Path $dir 'package.json'
            if (Test-Path -LiteralPath $pkg -PathType Leaf) {
                try {
                    $raw = [System.IO.File]::ReadAllText($pkg)
                    if ($raw -match '"engines"\s*:\s*\{[^}]*"node"\s*:\s*"') {
                        return $true
                    }
                } catch {}
            }
        }
        return $false
    }

    # `fnm default system` writes a junction pointing to fnm's sentinel path;
    # a dangling junction to a removed version should not count as a default.
    function global:_goatty_fnm_has_default {
        if ([string]::IsNullOrEmpty($env:FNM_DIR)) { return $false }
        $link = Join-Path (Join-Path $env:FNM_DIR 'aliases') 'default'
        $item = Get-Item -LiteralPath $link -Force -ErrorAction SilentlyContinue
        if (-not $item) { return $false }
        if ($item.Target) {
            $t = ([string](@($item.Target)[0])).Replace('/', '\').TrimEnd('\')
            if ($t -ieq 'Z:\_fnm_\Nothing\Should\Be\Here\installation') {
                return $true
            }
        }
        return (Test-Path -LiteralPath $link -PathType Container)
    }

    function global:_goatty_fnm_autoload_hook([bool]$Quiet = $false) {
        if (-not $global:_goatty_fnm_use_on_cd) { return }
        $loc = $ExecutionContext.SessionState.Path.CurrentLocation
        if ($loc.Provider.Name -ne 'FileSystem') { return }
        $cwd = $loc.ProviderPath
        if ($global:_goatty_fnm_strategy -eq 'local') {
            if (-not (_goatty_fnm_has_version_file $cwd)) { return }
        } elseif (-not (_goatty_fnm_has_default)) {
            $dir = $cwd
            $found = $false
            while (-not [string]::IsNullOrEmpty($dir)) {
                if (_goatty_fnm_has_version_file $dir) {
                    $found = $true
                    break
                }
                $parent = [System.IO.Directory]::GetParent($dir)
                if ($null -eq $parent) { break }
                $dir = $parent.FullName
            }
            if (-not $found) { return }
        }
        if ($Quiet) {
            try {
                $null = $null | & fnm use --silent-if-unchanged --log-level=quiet *>$null
            } catch {}
        } else {
            & fnm use --silent-if-unchanged
        }
    }

    if ($PSVersionTable.PSVersion.Major -ge 7) {
        if (-not $global:_goatty_fnm_lca_hooked) {
            $global:_goatty_fnm_lca_hooked = $true
            $_goatty_fnm_handler = [System.EventHandler[System.Management.Automation.LocationChangedEventArgs]] {
                param($sender, $eventArgs)
                if ($global:_goatty_fnm_use_on_cd) {
                    _goatty_fnm_autoload_hook
                }
            }
            $_goatty_fnm_ic = $ExecutionContext.SessionState.InvokeCommand
            if ($_goatty_fnm_ic.LocationChangedAction) {
                $_goatty_fnm_ic.LocationChangedAction = [System.Delegate]::Combine($_goatty_fnm_ic.LocationChangedAction, $_goatty_fnm_handler)
            } else {
                $_goatty_fnm_ic.LocationChangedAction = $_goatty_fnm_handler
            }
            Remove-Variable -Name _goatty_fnm_handler, _goatty_fnm_ic -ErrorAction SilentlyContinue
        }
    } else {
        # Windows PowerShell 5.1 has no LocationChangedAction; check in prompt without clobbering $LASTEXITCODE.
        $global:_goatty_fnm_oldpwd = $ExecutionContext.SessionState.Path.CurrentLocation.ProviderPath
        if (($null -eq $global:_goatty_fnm_inner_prompt) -or ($function:prompt.ToString() -notlike '*_goatty_fnm_prompt_wrapper*')) {
            $global:_goatty_fnm_inner_prompt = $function:prompt
        }
        function global:prompt {
            # marker: _goatty_fnm_prompt_wrapper
            $lastOk = $?
            $lastExit = $global:LASTEXITCODE
            if ($global:_goatty_fnm_use_on_cd) {
                $loc = $ExecutionContext.SessionState.Path.CurrentLocation
                if ($loc.Provider.Name -eq 'FileSystem') {
                    $cwd = $loc.ProviderPath
                    if ($cwd -ne $global:_goatty_fnm_oldpwd) {
                        $global:_goatty_fnm_oldpwd = $cwd
                        _goatty_fnm_autoload_hook
                    }
                }
            }
            $inner = $global:_goatty_fnm_inner_prompt
            $global:LASTEXITCODE = $lastExit
            if ($inner) {
                if ($lastOk) { $null = $true } else { $global:LASTEXITCODE = if ($null -ne $lastExit -and $lastExit -ne 0) { $lastExit } else { 1 } }
                $out = & $inner
                $global:LASTEXITCODE = $lastExit
                return $out
            }
            return "PS $($executionContext.SessionState.Path.CurrentLocation)> "
        }
    }

    _goatty_fnm_autoload_hook -Quiet $true
}
