# uv for goatty: activates a project's .venv when you cd into it and
# deactivates it when you leave. goatty only loads this file while the
# auto_activate_venv setting is on.

# The nearest .venv/bin/activate in folder $1 or its parents, stopping below
# your home folder (a ~/.venv belongs to no project): the .venv's path in
# $REPLY. One stat per folder level.
_goatty_uv_find_venv() {
  local dir=$1
  while [[ -n $dir && $dir != / && $dir != $HOME ]]; do
    if [[ -f $dir/.venv/bin/activate ]]; then
      REPLY=$dir/.venv
      return 0
    fi
    dir=${dir:h}
  done
  return 1
}

# _goatty_uv_venv is the .venv this hook activated, _goatty_uv_env the
# VIRTUAL_ENV its activate script set. An environment you activated yourself is
# never touched; one of ours that you deactivated or replaced stays that way
# until you leave its project.
_goatty_uv_venv_hook() {
  local REPLY venv=
  _goatty_uv_find_venv $PWD && venv=$REPLY
  if [[ -n $_goatty_uv_venv ]]; then
    if [[ $VIRTUAL_ENV == $_goatty_uv_env ]]; then
      [[ $venv == $_goatty_uv_venv ]] && return 0
      (( $+functions[deactivate] )) && deactivate
    elif [[ $venv == $_goatty_uv_venv ]]; then
      return 0
    fi
    _goatty_uv_venv= _goatty_uv_env=
  fi
  [[ -n $venv && -z $VIRTUAL_ENV ]] || return 0
  # Keep activate from putting "(name)" in front of the prompt: Starship shows
  # the environment already, and restoring PS1 on deactivate would undo
  # prompt changes made in between.
  local VIRTUAL_ENV_DISABLE_PROMPT=1
  builtin source $venv/bin/activate || return 0
  _goatty_uv_venv=$venv _goatty_uv_env=$VIRTUAL_ENV
}

typeset -g _goatty_uv_venv= _goatty_uv_env=
autoload -Uz add-zsh-hook
add-zsh-hook chpwd _goatty_uv_venv_hook
# The folder the shell starts in counts too.
_goatty_uv_venv_hook
