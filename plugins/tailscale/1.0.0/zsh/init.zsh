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
      command mkdir -p -- ${cache:h} || return 0
      tailscale completion zsh >| $cache.tmp 2>/dev/null && command mv -f -- $cache.tmp $cache || { command rm -f -- $cache.tmp; return 0 }
    fi
    builtin source -- $cache
  }
fi
