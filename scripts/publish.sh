#!/bin/sh
# Validate every plugin, re-check every download, rebuild index.json and
# sign it. Usage: scripts/publish.sh SECRET_KEY_FILE
set -eu
key=${1:?usage: scripts/publish.sh SECRET_KEY_FILE}
cd "$(dirname "$0")/.."
# A goatty-plugin older than the newest goatty a plugin needs doesn't know
# that plugin's manifest fields (e.g. `unknown field powershell`).
need=$(grep -h '^goatty *= *">=' plugins/*/*/plugin.toml | grep -o '[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*' | sort -V | tail -n 1)
have=$(goatty-plugin --version | awk '{print $2}')
if [ -n "$need" ] && [ "$(printf '%s\n%s\n' "$need" "$have" | sort -V | head -n 1)" != "$need" ]; then
  echo "goatty-plugin $have is older than $need, which some plugins need. Update it:" >&2
  echo "  cargo install --git https://github.com/goatty-dev/goatty --locked goatty-plugin" >&2
  exit 1
fi
# An older goatty-plugin ignores showcase.toml files and would publish an
# index without them, dropping every plugin's showcase from the galleries.
if ls plugins/*/showcase.toml >/dev/null 2>&1 && ! goatty-plugin showcase --help >/dev/null 2>&1; then
  echo "goatty-plugin $have doesn't know showcase.toml files. Update it:" >&2
  echo "  cargo install --git https://github.com/goatty-dev/goatty --locked goatty-plugin" >&2
  exit 1
fi
goatty-plugin showcase check plugins/*/showcase.toml >/dev/null || { goatty-plugin showcase check plugins/*/showcase.toml; exit 1; }
for dir in plugins/*/*/; do
  goatty-plugin validate "$dir" >/dev/null || { goatty-plugin validate "$dir"; exit 1; }
done
goatty-plugin check-downloads plugins/*/*/
goatty-plugin index build
goatty-plugin index sign --key "$key"
goatty-plugin index verify
echo "Now commit index.json and index.json.sig."
