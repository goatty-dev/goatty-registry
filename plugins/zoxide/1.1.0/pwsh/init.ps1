# zoxide for goatty on PowerShell: defines the jump commands and directory hook.
# Clear env vars when disabled so `goatty-reload` applies the change, and reset
# `__zoxide_hooked` when prompt was replaced on reload so zoxide re-wraps cleanly.
if ($goatty_settings['echo'] -ne 'true') {
    Remove-Item -Path 'Env:_ZO_ECHO' -ErrorAction SilentlyContinue
}
if ($goatty_settings['resolve_symlinks'] -ne 'true') {
    Remove-Item -Path 'Env:_ZO_RESOLVE_SYMLINKS' -ErrorAction SilentlyContinue
}
if (($null -eq $function:prompt) -or ($function:prompt.ToString() -notlike '*__zoxide_hook*')) {
    $global:__zoxide_hooked = 0
}

$_goatty_zo_cmd = $goatty_settings['command']
$_goatty_zo_hook = $goatty_settings['hook']
$_goatty_zo_extra = "$_goatty_zo_cmd|$_goatty_zo_hook|$($goatty_settings['echo'])|$($goatty_settings['resolve_symlinks'])"
$_goatty_zo_file = _goatty_cached_init -Name 'zoxide' -Extra $_goatty_zo_extra -Command 'zoxide' -Arguments @('init', 'powershell', '--cmd', $_goatty_zo_cmd, '--hook', $_goatty_zo_hook)
if (-not [string]::IsNullOrEmpty($_goatty_zo_file) -and (Test-Path -LiteralPath $_goatty_zo_file)) {
    . $_goatty_zo_file
} elseif (-not [string]::IsNullOrEmpty($global:_goatty_init_code)) {
    Invoke-Expression $global:_goatty_init_code
    $global:_goatty_init_code = $null
}

Remove-Variable -Name _goatty_zo_cmd, _goatty_zo_hook, _goatty_zo_extra, _goatty_zo_file -ErrorAction SilentlyContinue
