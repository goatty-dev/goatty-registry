# goatty plugin registry

The official registry of [goatty](https://github.com/goatty-dev/goatty) plugins. goatty reads it to offer plugins in **Settings → Plugins** and in `goattyd plugin search`.

A plugin is a reviewed, declarative `plugin.toml`: which program to download (pinned by sha256), which settings goatty shows for it (with explanations), and how those settings reach the tool (aliases, environment variables, a generated config file, or a small reviewed zsh file). goatty installs into its own directory, never system-wide, and never with sudo.

| Plugin | What it does | Installs | Shell code |
|---|---|---|---|
| [eza](plugins/eza) | A modern `ls`: colors, icons, git status, tree view | eza 0.23.5 | – |
| [zoxide](plugins/zoxide) | Jump to directories you use often (`z proj`) | zoxide 0.10.0 | `zoxide init zsh` |
| [bat](plugins/bat) | `cat` with syntax highlighting, line numbers, git changes | bat 0.26.1 | – |
| [ripgrep](plugins/ripgrep) | Fast recursive text search (`rg`); adds `rgi` for case-insensitive searches | ripgrep 15.2.0 | – |
| [fd](plugins/fd) | Fast file and directory search, with hidden-file and symlink settings | fd 10.5.0 | – |
| [lazygit](plugins/lazygit) | Keyboard-driven Git interface (`lg`) | lazygit 0.66.2 | – |
| [delta](plugins/delta) | Syntax-highlighted Git diffs; optional Git pager setting | delta 0.20.1 | – |
| [htop](plugins/htop) | Adds `ht` shortcut for an existing htop installation | – (uses yours) | – |
| [btop](plugins/btop) | Interactive CPU, memory, disk, and network monitor | btop 1.4.8 | – |
| [dust](plugins/dust) | Visual disk usage by directory | dust 1.2.6 | – |
| [procs](plugins/procs) | Adds `psx` for your installed procs process viewer; leaves `ps` unchanged | – (uses yours) | – |
| [Fastfetch](plugins/fastfetch) | System details summary (`sysinfo`) | Fastfetch 2.70.0 | – |
| [tldr](plugins/tldr) | Short command examples (`tldr`), `Alt+T` prefix shortcut, optional `man` alias | tealdeer 1.9.1 | `Alt+T` ZLE widget |
| [micro](plugins/micro) | Friendly terminal editor with goatty theme colors, optional `nano` alias, `$EDITOR`, and `sudoedit` (`se`) | micro 2.0.15 | clipboard check + optional `se` |
| [docker](plugins/docker) | Tab completion and short aliases for your Docker CLI | – (uses yours) | cached `docker completion zsh` |
| [Tailscale](plugins/tailscale) | Tab completion, short aliases (`tss`, `tsip`, …) and machine pickers for your Tailscale CLI | – (uses yours) | cached `tailscale completion zsh` |
| [atuin](plugins/atuin) | Shell history in a database: full-screen search on Ctrl+R, optional sync between machines | Atuin 18.24.2 | `atuin init zsh` |
| [Java](plugins/java) | JAVA_HOME follows each project's `.java-version` / `.sdkmanrc` / `.tool-versions`; `jdk use`, `jdk local`, `jdk install` (Temurin) | – (finds your JDKs; `jdk install` downloads Temurin) | cd hook + `jdk` function |
| [Gradle](plugins/gradle) | `gw` runs the nearest `./gradlew` from any subfolder; task picker with every subproject's tasks (`:app:run`), Tab completion, short aliases (`gwb`, `gwt`, …) | – (uses the project's wrapper) | Tab completion for `gw` |
| [Exit Vim](plugins/exit-vim) | Palette commands to exit Vim (and save, undo, find, replace…), only while Vim or Neovim runs | – (types keys into your Vim) | – |

## Layout

```
registry.toml                 name, trusted signing keys, yanked versions
plugins/<id>/<version>/       one plugin version: plugin.toml (+ zsh/ files)
plugins/<id>/showcase.toml    how the galleries show it: section and examples (not versioned, see CONTRIBUTING.md#3-showcase)
index.json                    generated: every plugin version and the sha256 of each of its files
index.json.sig                Ed25519 signature over index.json, made offline by a maintainer
```

Published versions are never edited. A change is a new version directory.

## How goatty trusts this

1. goatty ships the registry's public key (`registry.toml` → `keys`).
2. It downloads this repository's `main` branch as a tarball and checks `index.json.sig` against that key. A bad or missing signature, or an index older than one it has seen (`sequence`), is refused.
3. `index.json` pins every file of every plugin by sha256, showcases included. Files not in the signed index are ignored.
4. Each `plugin.toml` pins every download by sha256. goatty checks it before unpacking anything.
5. Before installing, goatty shows the user what the plugin will do: downloads, programs on `PATH`, aliases, environment variables, and the full text of any shell code. The user approves that exact plan; if anything changes in between, the install is refused.

A signature proves where a plugin came from and that nobody changed it. It doesn't make a program harmless: plugins run with the user's permissions. That's why every plugin is reviewed ([REVIEW.md](REVIEW.md)) and why goatty asks first.

## Adding a plugin

Start from the [plugin template](https://github.com/goatty-dev/goatty-plugin-template), then follow [CONTRIBUTING.md](CONTRIBUTING.md). In short: put your plugin in `plugins/<id>/<version>/`, run `goatty-plugin validate` and `goatty-plugin check-downloads`, open a pull request. A maintainer reviews it, rebuilds and signs the index.

## Maintainers: publishing

```sh
cargo install --git https://github.com/goatty-dev/goatty --locked goatty-plugin
scripts/publish.sh ~/.local/share/goatty-registry-keys/official-1.key
git commit -am "Publish index #N" && git push
```

`publish.sh` validates every plugin, re-downloads every asset to check its checksum, rebuilds `index.json` (the `sequence` goes up when plugins changed), and signs it. The secret key stays offline; CI only verifies.

**Key rotation:** add the new public key to `registry.toml` and to goatty (`OFFICIAL_KEYS`), release goatty, sign with the new key once enough users have that release, then remove the old key from both.

## License

The manifests and shell files in this repository are MIT OR Apache-2.0, like goatty. The tools they install keep their own licenses (each manifest's `license`).
