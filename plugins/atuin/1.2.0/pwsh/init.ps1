# Atuin for goatty: records commands and binds its search in PowerShell.
# $goatty_settings values are fixed bools validated from plugin.toml.
if (-not $global:_goatty_psreadline) { return }

if (Get-Module -Name Atuin -ErrorAction SilentlyContinue) {
    Remove-Module -Name Atuin -Force -ErrorAction SilentlyContinue
}

$_goatty_atuin_flags = New-Object System.Collections.Generic.List[string]
$_goatty_atuin_flags.Add('init')
$_goatty_atuin_flags.Add('powershell')
if ($goatty_settings['ctrl_r'] -ne 'true') { $_goatty_atuin_flags.Add('--disable-ctrl-r') }
if ($goatty_settings['up_arrow'] -ne 'true') { $_goatty_atuin_flags.Add('--disable-up-arrow') }
$_goatty_atuin_flags.Add('--disable-ai')

$_goatty_atuin_extra = "$($goatty_settings['ctrl_r'])|$($goatty_settings['up_arrow'])"
$_goatty_atuin_file = _goatty_cached_init -Name 'atuin' -Extra $_goatty_atuin_extra -Command 'atuin' -Arguments $_goatty_atuin_flags.ToArray()
if (-not [string]::IsNullOrEmpty($_goatty_atuin_file) -and (Test-Path -LiteralPath $_goatty_atuin_file)) {
    . $_goatty_atuin_file
} elseif (-not [string]::IsNullOrEmpty($global:_goatty_init_code)) {
    Invoke-Expression $global:_goatty_init_code
    $global:_goatty_init_code = $null
}

Remove-Variable -Name _goatty_atuin_flags, _goatty_atuin_extra, _goatty_atuin_file -ErrorAction SilentlyContinue
