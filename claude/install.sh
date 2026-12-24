#!/bin/sh

# Install the Claude Code token-saving setup into ~/.claude (idempotent). Run by the
# top-level install.sh, and safe to run alone:
# - links rules/*.md and agents/*.md, so they apply in every project
# - blocks the claude.ai Vercel connector, whose tool list loads into every session
# - turns off the Vercel plugin globally, since its hooks slow every Bash call
# Failures warn but do not abort.

set -eu

[ -d "$HOME/.claude" ] || exit 0
source_dir="$(cd "$(dirname "$0")" && pwd)"

for kind in rules agents; do
  mkdir -p "$HOME/.claude/$kind"
  for file in "$source_dir/$kind"/*.md; do
    target="$HOME/.claude/$kind/$(basename "$file")"
    if [ -L "$target" ]; then
      if [ "$(readlink "$target")" != "$file" ]; then
        echo "WARNING: $target is a symlink to $(readlink "$target"), not $file." >&2
      fi
    elif [ -e "$target" ]; then
      echo "WARNING: $target exists but is not a symlink." >&2
    else
      echo "Creating $target"
      ln -s "$file" "$target"
    fi
  done
done

if ! command -v jq >/dev/null 2>&1; then
  echo "WARNING: jq not found; leaving the Vercel connector and plugin as they are." >&2
  exit 0
fi

settings="$HOME/.claude/settings.json"
if [ -s "$settings" ]; then
  old="$(jq . "$settings" 2>/dev/null)" || old=""
else
  old="{}"
fi
if [ -z "$old" ] || ! new="$(printf '%s\n' "$old" | jq '
    {serverName: "claude.ai Vercel"} as $server
    | if ((.deniedMcpServers // []) | index([$server])) then .
      else .deniedMcpServers = (.deniedMcpServers // []) + [$server] end
    | if .enabledPlugins["vercel@claude-plugins-official"] == true
      then .enabledPlugins["vercel@claude-plugins-official"] = false else . end' 2>/dev/null)"; then
  echo "WARNING: could not update $settings; block the Vercel connector by hand." >&2
  exit 0
fi
[ "$new" != "$old" ] || exit 0

if [ -s "$settings" ]; then
  backup="$settings.backup.$(date +%Y%m%d-%H%M%S)"
  echo "Backing up $settings to $backup"
  cp -p "$settings" "$backup"
fi
echo "Turning off the Vercel connector and plugin in $settings"
printf '%s\n' "$new" > "$settings"
