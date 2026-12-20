# java for goatty: points JAVA_HOME (and the JDK's bin/ on PATH) at the Java a
# project asks for in .java-version, .sdkmanrc or .tool-versions, falls back
# to the default version from the settings, and adds `jdk use` / `jdk auto`.
# The `jdk` script (on PATH) finds the JDKs; this file only switches.
# $goatty_settings values are a bool and a version string from plugin.toml.

typeset -g _goatty_java_auto=${goatty_settings[auto_switch]}
typeset -g _goatty_java_default=${goatty_settings[default_version]}
# The JAVA_HOME this plugin set (empty: the shell's own), the version it
# was asked for and why, and `jdk use`'s version for this shell.
typeset -g _goatty_java_home= _goatty_java_want=- _goatty_java_why= _goatty_java_pin=
# What the shell started with, to put back outside projects.
typeset -g _goatty_java_orig_set=${+JAVA_HOME} _goatty_java_orig=${JAVA_HOME-}
# Version → JDK folder, as `jdk home` answered in this shell.
typeset -gA _goatty_java_homes _goatty_java_warned

# The nearest version file in this folder or a parent: version in
# $reply[1], file in $reply[2]. Reads files without starting a process.
_goatty_java_project_spec() {
  local dir=$PWD f line
  while :; do
    f=$dir/.java-version
    if [[ -f $f && -r $f ]]; then
      while IFS= read -r line || [[ -n $line ]]; do
        line=${line%%\#*}
        line=${line//[[:space:]]/}
        [[ -n $line ]] && { reply=($line $f); return 0 }
      done <$f
    fi
    f=$dir/.sdkmanrc
    if [[ -f $f && -r $f ]]; then
      while IFS= read -r line || [[ -n $line ]]; do
        [[ $line =~ '^[[:space:]]*java[[:space:]]*=[[:space:]]*([^[:space:]#]+)' ]] &&
          { reply=($match[1] $f); return 0 }
      done <$f
    fi
    f=$dir/.tool-versions
    if [[ -f $f && -r $f ]]; then
      while IFS= read -r line || [[ -n $line ]]; do
        [[ $line =~ '^[[:space:]]*java[[:space:]]+([^[:space:]#]+)' ]] &&
          { reply=($match[1] $f); return 0 }
      done <$f
    fi
    [[ $dir == / || -z $dir ]] && return 1
    dir=${dir:h}
  done
}

# The JDK folder for version $1 in $REPLY (asks the jdk script once per
# version and shell).
_goatty_java_resolve() {
  REPLY=${_goatty_java_homes[$1]-}
  [[ -n $REPLY && -x $REPLY/bin/java ]] && return 0
  REPLY=$(command jdk --quiet home -- "$1" 2>/dev/null) || REPLY=
  [[ -n $REPLY ]] || return 1
  _goatty_java_homes[$1]=$REPLY
}

# Use the JDK in folder $1, or with no folder the Java the shell started with.
_goatty_java_set() {
  [[ -n $_goatty_java_home ]] && path=(${path:#$_goatty_java_home/bin})
  if [[ -n $1 ]]; then
    export JAVA_HOME=$1
    path=($1/bin $path)
    _goatty_java_home=$1
  else
    if (( _goatty_java_orig_set )); then
      export JAVA_HOME=$_goatty_java_orig
    else
      unset JAVA_HOME
    fi
    _goatty_java_home=
  fi
}

# After each cd: the project's version, else the default. Hands off while
# `jdk use` holds this shell or JAVA_HOME was changed by hand. With an
# argument (at startup) it says nothing.
_goatty_java_hook() {
  [[ -n $_goatty_java_pin ]] && return 0
  [[ -n $_goatty_java_home && ${JAVA_HOME-} != $_goatty_java_home ]] && return 0
  local spec= why= REPLY
  local -a reply
  if [[ $_goatty_java_auto == true ]] && _goatty_java_project_spec; then
    spec=$reply[1] why=$reply[2]
  elif [[ -n $_goatty_java_default ]]; then
    spec=$_goatty_java_default why=default
  fi
  _goatty_java_why=$why
  [[ $spec == $_goatty_java_want ]] && return 0
  _goatty_java_want=$spec
  if [[ -z $spec || $spec == system ]]; then
    _goatty_java_set ''
    return 0
  fi
  if _goatty_java_resolve $spec; then
    _goatty_java_set $REPLY
    return 0
  fi
  if [[ $# -eq 0 && -z ${_goatty_java_warned[$spec]-} ]]; then
    _goatty_java_warned[$spec]=1
    if [[ $why == default ]]; then
      print -ru2 -- "jdk: the default Java version, $spec, isn't installed (jdk install $spec)"
    else
      print -ru2 -- "jdk: ${why:t} asks for Java $spec, which isn't installed (jdk install $spec)"
    fi
  fi
  # Not there: the default instead, else the shell's own Java.
  if [[ $why != default && -n $_goatty_java_default ]] && _goatty_java_resolve $_goatty_java_default; then
    _goatty_java_set $REPLY
  else
    _goatty_java_set ''
  fi
}

_goatty_java_current() {
  local home=${JAVA_HOME-} ver= impl= line why
  if [[ -z $home ]]; then
    if (( $+commands[java] )); then
      print -r -- "JAVA_HOME isn't set; java on PATH is ${commands[java]:A}"
    else
      print -r -- "No Java in this shell. Install one with: jdk install"
    fi
    return 0
  fi
  if [[ -r $home/release ]]; then
    while IFS= read -r line; do
      [[ $line == JAVA_VERSION=* ]] && ver=${${line#*=}//\"/}
      [[ $line == IMPLEMENTOR=* ]] && impl=${${line#*=}//\"/}
    done <$home/release
  fi
  print -r -- "Java ${ver:-(unknown version)}${impl:+ ($impl)} in $home"
  if [[ -n $_goatty_java_pin ]]; then
    why="set with jdk use in this shell (jdk auto goes back)"
  elif [[ -n $_goatty_java_home && $home != $_goatty_java_home ]] || [[ -z $_goatty_java_home ]]; then
    if [[ -n $_goatty_java_want && $_goatty_java_want != - && $_goatty_java_want != system ]]; then
      why="the shell's own JAVA_HOME: Java $_goatty_java_want ($_goatty_java_why) isn't installed"
    else
      why="the shell's own JAVA_HOME (no project version or default applies here)"
    fi
  elif [[ $_goatty_java_why == default ]]; then
    why="the default version from the java plugin's settings ($_goatty_java_default)"
  else
    why="asked for by $_goatty_java_why ($_goatty_java_want)"
  fi
  print -r -- "  $why"
}

# `jdk use` and `jdk auto` change this shell; the rest is the jdk script.
jdk() {
  local REPLY
  case ${1-} in
    use)
      case ${2-} in
        '')
          print -ru2 -- "usage: jdk use VERSION   (21, 17.0.9, temurin-21, a JDK folder, system or auto)"
          return 2
          ;;
        auto) jdk auto; return ;;
        system)
          _goatty_java_pin=system
          _goatty_java_set ''
          ;;
        *)
          if ! _goatty_java_resolve $2; then
            command jdk home -- $2 >/dev/null
            return 1
          fi
          _goatty_java_pin=$2
          _goatty_java_set $REPLY
          ;;
      esac
      _goatty_java_current
      ;;
    auto)
      _goatty_java_pin=
      # Take over a JAVA_HOME set by hand, too.
      [[ -n ${JAVA_HOME-} && $JAVA_HOME != $_goatty_java_home ]] && _goatty_java_home=$JAVA_HOME
      _goatty_java_want=-
      _goatty_java_hook
      _goatty_java_current
      ;;
    current) _goatty_java_current ;;
    install | local | refresh | remove | uninstall)
      command jdk "$@" || return
      # A new JDK or version file: look again.
      _goatty_java_homes=() _goatty_java_warned=()
      _goatty_java_want=-
      _goatty_java_hook
      ;;
    *) command jdk "$@" ;;
  esac
}

_goatty_jdk_complete() {
  local -a cmds ids
  if (( CURRENT == 2 )); then
    cmds=(
      'list:the JDKs on this computer'
      'use:use a JDK in this shell'
      'auto:pick the JDK from version files again'
      'current:the JDK in use and why'
      'local:write .java-version in this folder'
      'install:download Eclipse Temurin'
      'remove:remove a JDK that jdk install added'
      'home:print a JDK folder'
      'which:the version this folder asks for'
      'refresh:look for JDKs again'
      'help:all commands'
    )
    _describe -t commands 'jdk command' cmds
  elif (( CURRENT == 3 )); then
    case $words[2] in
      use | home | local | remove | uninstall)
        ids=(${(f)"$(command jdk list --ids 2>/dev/null)"})
        [[ $words[2] == use ]] && ids+=(auto system)
        compadd -a ids
        ;;
      install)
        ids=(25 21 17 11 8)
        compadd -V lts -a ids
        ;;
    esac
  fi
}
(( $+functions[compdef] )) && compdef _goatty_jdk_complete jdk

if [[ $_goatty_java_auto == true ]]; then
  autoload -Uz add-zsh-hook
  add-zsh-hook chpwd _goatty_java_hook
fi
# The folder the shell starts in counts too, quietly.
_goatty_java_hook startup
