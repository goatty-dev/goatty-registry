# Yazi shell wrapper for goatty on PowerShell: `y` launches Yazi and changes
# your shell's working directory to where you navigated when you quit with `q`
# (press `Q` to quit without changing directory).
function global:y {
    $tmp = [System.IO.Path]::GetTempFileName()
    $rc = 0
    try {
        $cwdFile = "--cwd-file=$tmp"
        & yazi @args $cwdFile
        $rc = $LASTEXITCODE
        if (Test-Path -LiteralPath $tmp -PathType Leaf) {
            $cwd = ([System.IO.File]::ReadAllText($tmp, [System.Text.Encoding]::UTF8)).Trim()
            if (-not [string]::IsNullOrEmpty($cwd)) {
                $fullCwd = [System.IO.Path]::GetFullPath($cwd)
                if (($fullCwd -ne $PWD.ProviderPath) -and (Test-Path -LiteralPath $fullCwd -PathType Container)) {
                    Set-Location -LiteralPath $fullCwd
                }
            }
        }
    } finally {
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
    }
    $global:LASTEXITCODE = $rc
}
