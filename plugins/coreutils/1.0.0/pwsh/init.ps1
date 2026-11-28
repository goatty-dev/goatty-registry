# Coreutils for goatty on PowerShell: exposes selected Unix commands over
# Windows / PowerShell built-ins using PowerShell aliases to the applet .exe
# files so binary pipeline streaming stays intact.
$_goatty_cu_dir = $null
if (-not [string]::IsNullOrEmpty($global:_goatty_bin) -and (Test-Path -LiteralPath (Join-Path $global:_goatty_bin 'grep.exe') -PathType Leaf)) {
    $_goatty_cu_dir = $global:_goatty_bin
} else {
    $_goatty_cu_cmd = Get-Command -Name 'coreutils' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($_goatty_cu_cmd -and $_goatty_cu_cmd.Source) {
        $_goatty_cu_parent = Split-Path -Parent $_goatty_cu_cmd.Source
        $_goatty_cu_bin = Join-Path $_goatty_cu_parent 'bin'
        if (Test-Path -LiteralPath (Join-Path $_goatty_cu_bin 'grep.exe') -PathType Leaf) {
            $_goatty_cu_dir = $_goatty_cu_bin
        } elseif (Test-Path -LiteralPath (Join-Path $_goatty_cu_parent 'grep.exe') -PathType Leaf) {
            $_goatty_cu_dir = $_goatty_cu_parent
        }
        Remove-Variable -Name _goatty_cu_parent, _goatty_cu_bin -ErrorAction SilentlyContinue
    }
    Remove-Variable -Name _goatty_cu_cmd -ErrorAction SilentlyContinue
}

if (-not [string]::IsNullOrEmpty($_goatty_cu_dir)) {
    $_goatty_cu_groups = @(
        @('replace_find_hostname', @('find', 'hostname')),
        @('replace_text_aliases',  @('sort', 'tee')),
        @('replace_file_aliases',  @('cp', 'mv', 'rm', 'mkdir', 'rmdir', 'pwd')),
        @('replace_ls_cat',        @('ls', 'cat')),
        @('replace_shell_aliases', @('echo', 'sleep', 'date'))
    )
    foreach ($_g in $_goatty_cu_groups) {
        if ($goatty_settings[$_g[0]] -eq 'true') {
            foreach ($_n in $_g[1]) {
                $_exe = Join-Path $_goatty_cu_dir "$_n.exe"
                if (Test-Path -LiteralPath $_exe -PathType Leaf) {
                    Set-Alias -Name $_n -Value $_exe -Scope Global -Force -ErrorAction SilentlyContinue
                }
            }
        }
    }
    Remove-Variable -Name _goatty_cu_groups, _g, _n, _exe -ErrorAction SilentlyContinue
}

Remove-Variable -Name _goatty_cu_dir -ErrorAction SilentlyContinue
