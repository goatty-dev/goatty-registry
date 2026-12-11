# Contributing a plugin

Thanks for adding to goatty! A good plugin makes a tool approachable: someone who has never used it should understand every setting from its label and help text.

## 1. Build it

Use the [template](https://github.com/goatty-dev/goatty-plugin-template): it has a complete, commented `plugin.toml`, a validation workflow, and a Claude Code skill that walks through creating a plugin. The format is documented in goatty's [docs/plugins.md](https://github.com/goatty-dev/goatty/blob/main/docs/plugins.md).

```sh
cargo install --git https://github.com/goatty-dev/goatty --locked goatty-plugin
goatty-plugin new mytool          # or start from the template
goatty-plugin hash <release-url>  # sha256, size, and the executables in the archive
goatty-plugin validate .
goatty-plugin render . --set some_setting=value   # what goatty would generate
goatty-plugin check-downloads .   # every asset downloads and matches
goattyd plugin install --path .   # try it in goatty (marked "local, unverified")
goatty-plugin showcase capture -- <command>   # a real example for showcase.toml (section 3)
goatty-plugin showcase preview plugins/<id>/showcase.toml
```

## 2. Rules

- **Pinned releases only.** Official release assets from the tool's own project, `https://` only, with the sha256 you computed from the download and checked against upstream's checksums (GitHub shows a `sha256:` digest per asset). Releases at least two weeks old.
- **Static builds when they exist** (`-musl` on Linux), so the program works on any distribution.
- **Shell code is the exception.** Prefer aliases, environment variables and config files: goatty generates and quotes those itself. A `zsh.init` file is for tools that need it (like `zoxide init`). It must not download anything, run at every prompt without need, write outside `~/.cache/goatty`, or print output at startup.
- **No `curl | sh`, no `sudo`, no edits to dotfiles.** goatty never touches files outside its own directories, and neither may a plugin.
- **Explain every setting** in plain words (`help`), and every powerful permission in `[permissions]`.
- **Defaults are opinionated but safe:** a fresh install should feel good without changing anything, and shouldn't surprise someone who knows the tool.
- **New versions are new directories** (`plugins/<id>/1.1.0/`). Don't edit published ones.

## 3. Showcase

`plugins/<id>/showcase.toml` is how the galleries show your plugin: the website's plugin pages (`/plugins`) and goatty's Settings → Plugins → Browse. It names the gallery section and gives 1–4 examples of using the plugin: what you type or press, what it does, and what the terminal prints back. Every new plugin should have one; without it the plugin is listed under "More tools" with no examples.

It sits next to the version directories, not inside one: it isn't versioned, so fixing an example needs no new plugin version and never changes what goatty installs. It's still reviewed and signed (the index pins its sha256). Examples go here, not in `description`.

```toml
group = "files"                  # files, git, languages, data, shell or system

[[example]]                      # 1 to 4, in order; galleries show the first one or two
type = "ll"                      # what you type (one line, ≤ 60 columns), or…
does = "long listing with each file's git status"   # a few plain words, ≤ 80 characters (optional)
output = """
<blue><b>d</b></blue><yellow>r</yellow><red>w</red>… <yellow>goat</yellow> <blue> 7 Nov 14:03</blue> <blue><b> src</b></blue>
"""                              # what the terminal prints, ≤ 8 lines of ≤ 80 columns (optional)

[[example]]
keys = "Ctrl+R"                  # …a key combination, written like Settings → Shortcuts
does = "search your whole history full-screen"

[[example]]
type = "gti status"
fails = true                     # shows the typed command as an unknown command, in red
output = "<red>zsh: command not found: gti</red>"
```

| Group | Gallery section |
| --- | --- |
| `files` | Files & search |
| `git` | Git & projects |
| `languages` | Languages |
| `data` | Data, APIs & cloud |
| `shell` | Shell helpers |
| `system` | System & network |

**Output markup.** Colors are the terminal's 16 color names, so each gallery can use its own theme: `<black> <red> <green> <yellow> <blue> <magenta> <cyan> <white>` and `<bright-…>` versions, plus `<b> <dim> <i> <u>`. Write `&lt;`, `&gt;` and `&amp;` for `<`, `>` and `&`. Tags must nest and close. Nerd Font icons are fine; tabs, control characters and raw escape codes aren't.

**Use real output.** Run the command with the plugin's default settings and let `capture` turn its colors into markup:

```sh
goatty-plugin showcase capture --type ll --does "long listing with each file's git status" \
  -- eza --long --icons=auto --group-directories-first --git
```

It runs the command on an 80-column terminal, keeps the first 8 lines, cuts longer lines, and prints a ready-to-paste `[[example]]`. Use `--type` for what the user types when the plugin's alias expands to a longer command (`goatty-plugin render` shows the expansions). Run it in a small example folder, not your own projects: it warns when the output contains your user name, home directory or host name, and those must be replaced (with something like `goat` or `demo`) before you commit. You may trim output; don't otherwise edit it. Leave `output` out for full-screen programs (`btop`, `lazygit`) and for anything that would show personal data.

Check it with `goatty-plugin showcase check plugins/<id>/showcase.toml` (CI runs the same) and look at it with `goatty-plugin showcase preview`.

## 4. Open a pull request

Add `plugins/<id>/<version>/` (and `plugins/<id>/showcase.toml`) and nothing else (don't touch `index.json` or its signature; a maintainer regenerates them). CI validates your plugin and downloads its assets. Fill in the pull request template.
