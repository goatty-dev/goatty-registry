# gradle for goatty: Tab completion for gw. Task names come from gw-tasks'
# cached list (it never waits for Gradle here: the first Tab in a project
# starts the listing, the next ones have it). The tasks of every subproject
# by full path (`:app:run`) are offered once the word starts with `:`.

_goatty_gw_complete() {
  local -a opts tasks lines
  local line name
  if [[ $PREFIX == -* ]]; then
    opts=(
      '--offline:build without the network'
      '--continue:keep going after a task fails'
      '--dry-run:show the tasks without running them'
      '--info:more log output'
      '--debug:debug log output'
      '--stacktrace:print the stack trace of errors'
      '--scan:publish a build scan'
      '--build-cache:use the build cache'
      '--configuration-cache:use the configuration cache'
      '--parallel:build projects in parallel'
      '--rerun-tasks:ignore up-to-date checks'
      '--refresh-dependencies:check for newer dependency versions'
      '--continuous:rebuild when files change'
      '--exclude-task:skip a task'
      '--tests:run only matching tests'
      '--stop:stop the Gradle daemons'
      '--status:show the Gradle daemons'
      '--warning-mode=all:show every deprecation warning'
      '--console=plain:plain output'
      '--help:Gradle help'
      '--version:Gradle and JVM versions'
    )
    _describe -t options 'Gradle option' opts
    return
  fi
  lines=(${(f)"$(command gw-tasks --cached 2>/dev/null)"})
  for line in $lines; do
    name=${line%%$'\t'*}
    [[ $name == :* && $PREFIX != :* ]] && continue
    tasks+=("${name//:/\\:}:${line#*$'\t'}")
  done
  (( $#tasks )) && _describe -t tasks 'Gradle task' tasks
}
(( $+functions[compdef] )) && compdef _goatty_gw_complete gw
