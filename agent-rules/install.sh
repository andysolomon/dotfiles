#!/bin/sh

# Give Codex and Pi the rules in token-efficiency.md (idempotent). Run by the top-level
# install.sh, and safe to run alone. Claude Code gets its own rules from claude/.
# - Codex cannot load extra files, so the rules go in a marked block in
#   ~/.codex/AGENTS.md. Text outside the block is never changed.
# - Pi and ARC Pi append APPEND_SYSTEM.md to their system prompt, so it is linked there.
# Failures warn but do not abort.

set -eu

rules="$(cd "$(dirname "$0")" && pwd)/token-efficiency.md"
start="<!-- dotfiles:token-efficiency:start -->"
end="<!-- dotfiles:token-efficiency:end -->"

install_codex_rules() {
  [ -d "$HOME/.codex" ] || return 0
  agents="$HOME/.codex/AGENTS.md"
  if [ -s "$HOME/.codex/AGENTS.override.md" ]; then
    echo "WARNING: ~/.codex/AGENTS.override.md hides $agents from Codex." >&2
  fi

  old=""
  [ ! -f "$agents" ] || old="$(cat "$agents")"
  starts="$(printf '%s\n' "$old" | grep -cxF -- "$start" || true)"
  ends="$(printf '%s\n' "$old" | grep -cxF -- "$end" || true)"
  block="$(printf '%s\n' "$start"; cat "$rules"; printf '%s\n' "$end")"
  if [ "$starts$ends" = 00 ]; then
    if [ -n "$old" ]; then
      new="$(printf '%s\n\n%s\n' "$old" "$block")"
    else
      new="$block"
    fi
  elif [ "$starts$ends" = 11 ] && new="$(printf '%s\n' "$old" | awk \
      -v start="$start" -v end="$end" -v rules="$rules" '
        $0 == start { print; while ((getline line < rules) > 0) print line; skip = 1; next }
        $0 == end { if (!skip) exit 1; skip = 0 }
        !skip { print }
        END { if (skip) exit 1 }')"; then
    :
  else
    echo "WARNING: the token-efficiency markers in $agents are damaged; leaving it alone." >&2
    return 0
  fi
  [ "$new" != "$old" ] || return 0

  if [ -s "$agents" ]; then
    backup="$agents.backup.$(date +%Y%m%d-%H%M%S)"
    echo "Backing up $agents to $backup"
    cp -p "$agents" "$backup"
  fi
  echo "Adding token-efficiency rules to $agents"
  printf '%s\n' "$new" > "$agents"
}

install_pi_rules() {
  for pi_dir in "$HOME/.pi/agent" "$HOME/.arc-pi"; do
    [ -d "$pi_dir" ] || continue
    target="$pi_dir/APPEND_SYSTEM.md"
    if [ -L "$target" ]; then
      if [ "$(readlink "$target")" != "$rules" ]; then
        echo "WARNING: $target is a symlink to $(readlink "$target"), not $rules." >&2
      fi
    elif [ -e "$target" ]; then
      echo "WARNING: $target exists but is not a symlink." >&2
    # Some machines share one AGENTS.md between Codex and Pi, which already has the rules.
    elif [ -f "$pi_dir/AGENTS.md" ] && grep -qxF -- "$start" "$pi_dir/AGENTS.md"; then
      :
    else
      echo "Creating $target"
      ln -s "$rules" "$target"
    fi
  done
}

install_codex_rules
install_pi_rules
