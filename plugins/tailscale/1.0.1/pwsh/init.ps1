# Tailscale completion for goatty's managed PowerShell. Dot-sourced in goatty
# shells when tailscale is installed.
#
# `tailscale completion powershell` prints a small Cobra script that asks
# tailscale itself for completions. goatty's _goatty_cached_init caches it and
# regenerates it when tailscale.exe or PowerShell changes.
if ($goatty_settings['completion'] -eq 'true' -and (Get-Command -Name '_goatty_cached_init' -CommandType Function -ErrorAction SilentlyContinue)) {
    $_goatty_ts_file = _goatty_cached_init -Name 'tailscale-completion' -Extra '' -Command 'tailscale' -Arguments @('completion', 'powershell')
    if (-not [string]::IsNullOrEmpty($_goatty_ts_file) -and (Test-Path -LiteralPath $_goatty_ts_file)) {
        . $_goatty_ts_file
    }
    Remove-Variable -Name _goatty_ts_file -ErrorAction SilentlyContinue
}
