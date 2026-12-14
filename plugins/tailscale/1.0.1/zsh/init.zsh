# Tailscale completion for goatty. Sourced in goatty shells (after compinit)
# when tailscale is installed.
#
# `tailscale completion zsh` prints a small Cobra script that asks tailscale
# itself for completions, so it's generated once, cached, and only regenerated
# when the tailscale binary is newer than the cache.
if [[ ${goatty_settings[completion]} == true ]]; then
  () {
    local cache=${XDG_CACHE_HOME:-$HOME/.cache}/goatty/tailscale-completion.zsh
    if [[ ! -s $cache || $commands[tailscale] -nt $cache ]]; then
      command mkdir -p -- ${cache:h} 2>/dev/null || return 0
      # Shells that start together (a new host's first windows) regenerate it
      # at the same time: each writes its own file and the last rename wins.
      local tmp=$cache.tmp.$$
      { tailscale completion zsh >| $tmp && command mv -f -- $tmp $cache } 2>/dev/null || command rm -f -- $tmp
      [[ -s $cache ]] || return 0
    fi
    builtin source -- $cache
  }
fi
