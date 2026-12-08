# pay-respects for goatty on PowerShell: defines the fix command (`f` by
# default) and the Ctrl+X Ctrl+X inline fix. $goatty_settings values are fixed
# choices validated from plugin.toml.
$_goatty_pr_name = $goatty_settings['alias']

# On goatty-reload: drop the old command when the name changed.
if ($global:_goatty_pr_alias -and $global:_goatty_pr_alias -ne $_goatty_pr_name -and
    (Test-Path -LiteralPath "Function:$($global:_goatty_pr_alias)")) {
    Remove-Item -LiteralPath "Function:$($global:_goatty_pr_alias)" -ErrorAction SilentlyContinue
}
$global:_goatty_pr_alias = $_goatty_pr_name

# --prompt-prefix: without it, pay-respects calls `prompt` each time you fix a
# command, and goatty's prompt reports to the terminal as it renders (prompt
# marks, working directory). The prefix only helps reading terminal
# multiplexer logs, which PowerShell doesn't have. Its command-not-found hook
# is commented out upstream, so --nocnf changes nothing but the output.
$_goatty_pr_file = _goatty_cached_init -Name 'pay-respects' -Extra $_goatty_pr_name -Command 'pay-respects' -Arguments @('pwsh', '--alias', $_goatty_pr_name, '--nocnf', '--prompt-prefix', '>')
$_goatty_pr_code = $null
if (-not [string]::IsNullOrEmpty($_goatty_pr_file) -and (Test-Path -LiteralPath $_goatty_pr_file)) {
    $_goatty_pr_code = [System.IO.File]::ReadAllText($_goatty_pr_file)
} elseif (-not [string]::IsNullOrEmpty($global:_goatty_init_code)) {
    $_goatty_pr_code = $global:_goatty_init_code
    $global:_goatty_init_code = $null
}
if (-not [string]::IsNullOrEmpty($_goatty_pr_code)) {
    # The inline fix is a PSReadLine key handler; without PSReadLine, skip it
    # rather than print an error at startup.
    if (-not $global:_goatty_psreadline) {
        $_goatty_pr_code = $_goatty_pr_code -replace '(?m)^Set-PSReadLineKeyHandler .*$', ''
    }
    Invoke-Expression $_goatty_pr_code
}

Remove-Variable -Name _goatty_pr_name, _goatty_pr_file, _goatty_pr_code -ErrorAction SilentlyContinue
