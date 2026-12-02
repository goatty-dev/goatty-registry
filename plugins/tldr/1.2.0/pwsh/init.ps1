# tldr for goatty on PowerShell: Alt+T adds `tldr ` in front of the current
# command line (or removes it when already present) and keeps the cursor at
# the same spot.
if (-not $global:_goatty_psreadline) { return }

$_goatty_tldr_handler = {
    param($key, $arg)
    $line = $null
    $cursor = $null
    [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)
    if ($null -eq $line) { $line = '' }
    if ($null -eq $cursor) { $cursor = 0 }

    if ($line.StartsWith('tldr ', [System.StringComparison]::Ordinal)) {
        $newLine = $line.Substring(5)
        $newCursor = if ($cursor -gt 5) { $cursor - 5 } else { 0 }
    } elseif ($line -ceq 'tldr') {
        $newLine = ''
        $newCursor = 0
    } else {
        $newLine = 'tldr ' + $line
        $newCursor = $cursor + 5
    }
    [Microsoft.PowerShell.PSConsoleReadLine]::Replace(0, $line.Length, $newLine)
    [Microsoft.PowerShell.PSConsoleReadLine]::SetCursorPosition($newCursor)
}

Set-PSReadLineKeyHandler -Chord 'Alt+t' -BriefDescription 'Toggle tldr prefix' -ScriptBlock $_goatty_tldr_handler -ErrorAction SilentlyContinue
Set-PSReadLineKeyHandler -Chord 'Alt+T' -BriefDescription 'Toggle tldr prefix' -ScriptBlock $_goatty_tldr_handler -ErrorAction SilentlyContinue
Remove-Variable -Name _goatty_tldr_handler -ErrorAction SilentlyContinue
