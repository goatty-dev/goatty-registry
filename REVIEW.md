# Review checklist

Every plugin version is reviewed before it's signed into the index. The signature tells users "the goatty maintainers looked at this"; this list is what that means.

## Source and downloads

- [ ] Each asset URL is an official release of the tool's own project (not a fork, mirror or personal account).
- [ ] The sha256 matches upstream's published checksum (GitHub's per-asset `sha256:` digest or the project's checksums file), and CI's `check-downloads` passed.
- [ ] The release is at least two weeks old and not a pre-release.
- [ ] Static (musl) builds where upstream offers them; anything else is noted in a comment.
- [ ] `bin` lists only the tool's own executables; none of them shadows a common system command unless that's the point of the tool.
- [ ] `completions`, if any, is the tool's own completion generator: run it with an empty `$HOME`; it prints a function starting with `#compdef`, writes no files and needs no network.

## What it does to the shell

- [ ] Aliases that replace existing commands (`ls`, `cat`, `cd`) are behind a setting, and the help text says so.
- [ ] Environment variables are the tool's own (no `PATH`, `LD_*`, credentials, proxies).
- [ ] `zsh.init`, if any: read every line. No network access, no downloads, no `eval` of anything but the tool's own init output, no writes outside `~/.cache/goatty`, no output at startup, nothing slow at every prompt.
- [ ] `builtin` is only used for real zsh builtins. `mkdir`, `mv`, `rm` and friends are external commands (`command mkdir`); `builtin mkdir` prints `no such builtin`.
- [ ] The `[permissions]` reasons are accurate and understandable.

## Settings

- [ ] Each setting has a label and help text a newcomer understands.
- [ ] Choices are preferred over free text; free text never ends up in shell code (goatty quotes values, but the tool still has to accept them).
- [ ] Defaults are sensible; `goatty-plugin render` output was read.

## Showcase

`plugins/<id>/showcase.toml` describes; the plan decides. Review it like aliases: run the examples yourself.

- [ ] `group` fits: where would someone look for this tool?
- [ ] Output comes from really running the tool with the plugin's default settings (ideally `goatty-plugin showcase capture`), trimmed but not otherwise edited. Colors match what the tool prints.
- [ ] `does` describes, it doesn't sell: "long listing with git status", not "the best ls ever". No superlatives, no comparisons with other tools.
- [ ] No personal data in the output: user names, host names, home paths, tokens, e-mail addresses, IP addresses (other than the documentation ranges 192.0.2.0/24, 198.51.100.0/24, 203.0.113.0/24, 2001:db8::/32).
- [ ] Every command, alias and key it shows exists in the plugin's newest version with its default settings (an alias behind a setting that's off by default doesn't count).
- [ ] `goatty-plugin showcase preview` looks right.

## Publish

- [ ] `scripts/publish.sh <key>` (validate, check downloads, rebuild, sign), commit, push.
