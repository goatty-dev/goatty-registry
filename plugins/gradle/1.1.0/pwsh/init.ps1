# gradle for goatty on PowerShell: Tab completion for gw. Task names come
# from gw-tasks' cached list (it never waits for Gradle here: the first Tab
# in a project starts the listing, the next ones have it). The tasks of
# every subproject by full path (`:app:run`) are offered once the word
# starts with `:`.
Register-ArgumentCompleter -CommandName gw -Native -ScriptBlock {
    param($wordToComplete, $commandAst, $cursorPosition)
    if ($wordToComplete -like '-*') {
        $items = @('--offline', '--continue', '--dry-run', '--info', '--debug', '--stacktrace', '--scan',
            '--build-cache', '--configuration-cache', '--parallel', '--rerun-tasks', '--refresh-dependencies',
            '--continuous', '--exclude-task', '--tests', '--stop', '--status', '--warning-mode=all',
            '--console=plain', '--help', '--version')
        $items | Where-Object { $_ -like "$wordToComplete*" } | ForEach-Object {
            [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterName', $_)
        }
        return
    }
    $script = Get-Command -Name 'gw-tasks.ps1' -CommandType ExternalScript -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $script) { return }
    foreach ($line in @(& $script.Source --cached 2>$null)) {
        $parts = ([string]$line).Split("`t", 2)
        if ($parts[0].StartsWith(':') -and -not $wordToComplete.StartsWith(':')) { continue }
        if ($parts[0] -like "$wordToComplete*") {
            $tip = if ($parts.Length -gt 1 -and $parts[1]) { $parts[1] } else { $parts[0] }
            [System.Management.Automation.CompletionResult]::new($parts[0], $parts[0], 'ParameterValue', $tip)
        }
    }
}
