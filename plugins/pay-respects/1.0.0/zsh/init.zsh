# pay-respects for goatty: defines the fix command (`f` by default) and the
# Ctrl+X Ctrl+X inline fix. While this runs, $goatty_settings holds this
# plugin's settings; the choices are fixed in plugin.toml.
() {
  local -a flags=(--alias "${goatty_settings[alias]}")
  [[ ${goatty_settings[command_not_found]} == true ]] || flags+=(--nocnf)
  eval "$(pay-respects zsh $flags)"
}
