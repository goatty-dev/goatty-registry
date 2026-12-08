# direnv for goatty: loads a folder's allowed .envrc when you enter it and
# unloads it when you leave. While this runs, $goatty_plugin_dir is the folder
# holding goatty's generated direnv.toml and direnvrc.

# Point direnv at goatty's configuration, unless you keep your own direnv.toml
# (then direnv reads yours, as it would without goatty) or set DIRENV_CONFIG
# to another folder yourself. The folder's path stays the same across goatty's
# configuration updates, so one inherited from an earlier load counts as ours.
() {
  [[ -n $DIRENV_CONFIG && $DIRENV_CONFIG != $goatty_plugin_dir ]] && return
  local own=${XDG_CONFIG_HOME:-$HOME/.config}/direnv
  if [[ -f $own/direnv.toml || -f $own/config.toml ]]; then
    builtin unset DIRENV_CONFIG
  else
    builtin export DIRENV_CONFIG=$goatty_plugin_dir
  fi
}

# direnv's own hook: runs `direnv export zsh` before each prompt and after cd.
eval "$(direnv hook zsh)"
