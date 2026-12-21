# gw: run Gradle the way the project wants it (goatty's gradle plugin, Windows).
#
# Runs the nearest gradlew.bat in this folder or a parent, so `gw build`
# works from any subproject (it builds the project of the folder you're in)
# and from folders inside one, like src\ (it builds the project they belong
# to). Without a wrapper it runs gradle from PATH. GW_DEFAULT_ARGS holds the
# options from the plugin's settings (fixed choices, like --console=plain),
# put before your own arguments.
$userArgs = @($args)

# The nearest project folder (one with a build or settings file) and the
# nearest gradlew.bat, walking up from here.
$here = (Get-Location).ProviderPath
$dir = $here
$project = $null
$wrapper = $null
while ($dir) {
    if (-not $project) {
        foreach ($f in 'build.gradle.kts', 'build.gradle', 'settings.gradle.kts', 'settings.gradle') {
            if (Test-Path -LiteralPath (Join-Path $dir $f) -PathType Leaf) { $project = $dir; break }
        }
    }
    $w = Join-Path $dir 'gradlew.bat'
    if (Test-Path -LiteralPath $w -PathType Leaf) { $wrapper = $w; break }
    $parent = [IO.Directory]::GetParent($dir)
    if ($null -eq $parent) { break }
    $dir = $parent.FullName
}

$all = New-Object System.Collections.Generic.List[string]
if ($env:GW_DEFAULT_ARGS) {
    foreach ($a in ($env:GW_DEFAULT_ARGS -split '\s+')) { if ($a) { $all.Add($a) } }
}
# From a folder inside a project (src\main\java), Gradle would refuse to
# run: point it at the project with -p. Not when you passed -p yourself.
if ($project -and $project -ne $here -and -not ($userArgs | Where-Object { $_ -in '-p', '--project-dir' -or "$_" -like '--project-dir=*' })) {
    $all.Add('-p')
    $all.Add($project)
}
foreach ($a in $userArgs) { $all.Add([string]$a) }

if ($wrapper) {
    & $wrapper @($all.ToArray())
    exit $LASTEXITCODE
}

$gradle = Get-Command -Name 'gradle' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if ($gradle) {
    [Console]::Error.WriteLine("gw: no gradlew.bat here or in a parent folder; using $($gradle.Source)")
    & $gradle.Source @($all.ToArray())
    exit $LASTEXITCODE
}

[Console]::Error.WriteLine("gw: no gradlew.bat in $here or a parent folder, and gradle isn't installed.")
[Console]::Error.WriteLine('    In a Gradle project, run gw from its folder. To start one, install Gradle')
[Console]::Error.WriteLine('    (winget install Gradle.Gradle, or Scoop) and run: gradle init')
exit 127
