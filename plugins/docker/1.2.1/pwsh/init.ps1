# Docker completion and piped helpers for goatty on PowerShell.
# Loads cached `docker completion powershell` output and defines `dsa` / `dxa`.
if ($goatty_settings['completion'] -eq 'true') {
    $_goatty_docker_file = _goatty_cached_init -Name 'docker-completion' -Extra 'v1' -Command 'docker' -Arguments @('completion', 'powershell')
    if (-not [string]::IsNullOrEmpty($_goatty_docker_file) -and (Test-Path -LiteralPath $_goatty_docker_file)) {
        . $_goatty_docker_file
    } elseif (-not [string]::IsNullOrEmpty($global:_goatty_init_code)) {
        Invoke-Expression $global:_goatty_init_code
        $global:_goatty_init_code = $null
    }
    Remove-Variable -Name _goatty_docker_file -ErrorAction SilentlyContinue
}

if ($goatty_settings['aliases'] -eq 'true') {
    function global:dsa {
        $ids = @(docker ps -q | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        if ($ids.Count -gt 0) { & docker stop @ids }
    }
    function global:dxa {
        $ids = @(docker ps -aq | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        if ($ids.Count -gt 0) { & docker rm @ids }
    }
}
