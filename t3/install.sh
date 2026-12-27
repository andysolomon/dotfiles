#!/bin/sh

# Install the local fx -> T3 Code HTTP quota bridge (idempotent). Run by the
# top-level install.sh, and safe to run alone. Skips machines without both `fx`
# and `~/.t3/userdata`. Failures warn but do not abort.

set -eu

script_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
source_script="$repo_root/bin/fx-quota-bridge"
installed_script="$HOME/.local/libexec/fx-quota-bridge"
t3_home="${T3CODE_HOME:-$HOME/.t3}"
t3_settings="$t3_home/userdata/settings.json"
quota_url="${FX_QUOTA_URL:-http://127.0.0.1:8784/quota}"
quota_source_id="fx-vercel"
quota_source_label="fx"

find_fx_bin() {
  if [ -n "${FX_BIN:-}" ] && [ -x "$FX_BIN" ]; then
    printf '%s\n' "$FX_BIN"
    return 0
  fi
  if fx_found="$(command -v fx 2>/dev/null)" && [ -x "$fx_found" ]; then
    printf '%s\n' "$fx_found"
    return 0
  fi
  for candidate in "$HOME/.local/bin/fx" /opt/homebrew/bin/fx /usr/local/bin/fx; do
    if [ -x "$candidate" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

[ -d "$t3_home/userdata" ] || exit 0
fx_bin="$(find_fx_bin)" || exit 0
[ -f "$source_script" ] || {
  echo "WARNING: $source_script missing; skipping fx-quota-bridge install." >&2
  exit 0
}

mkdir -p "$(dirname "$installed_script")"
script_changed=0
if [ ! -f "$installed_script" ] || ! cmp -s "$source_script" "$installed_script"; then
  echo "Installing $installed_script"
  cp "$source_script" "$installed_script"
  chmod 755 "$installed_script"
  script_changed=1
fi

install_launchd_service() {
  label="sh.dotfiles.fx-quota-bridge"
  plist="$HOME/Library/LaunchAgents/$label.plist"
  rendered="$(sed \
    -e "s#@SCRIPT@#$installed_script#g" \
    -e "s#@HOME@#$HOME#g" \
    -e "s#@FX_BIN@#$fx_bin#g" \
    "$script_dir/fx-quota-bridge.plist")"
  mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
  if [ "$script_changed" -eq 0 ] && [ -f "$plist" ] && [ "$(cat "$plist")" = "$rendered" ] \
      && launchctl print "gui/$(id -u)/$label" >/dev/null 2>&1; then
    return 0
  fi
  echo "Installing $plist"
  printf '%s\n' "$rendered" > "$plist"
  launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
  # bootout returns before the old job is gone, and bootstrap fails until it is.
  tries=0
  until launchctl bootstrap "gui/$(id -u)" "$plist" 2>/dev/null; do
    tries=$((tries + 1))
    if [ "$tries" -ge 10 ]; then
      echo "WARNING: could not load $plist." >&2
      return 0
    fi
    sleep 1
  done
}

install_systemd_service() {
  unit_dir="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
  unit="$unit_dir/fx-quota-bridge.service"
  rendered="$(sed \
    -e "s#@SCRIPT@#$installed_script#g" \
    -e "s#@HOME@#$HOME#g" \
    -e "s#@FX_BIN@#$fx_bin#g" \
    "$script_dir/fx-quota-bridge.service")"
  mkdir -p "$unit_dir"
  unit_changed=0
  if [ ! -f "$unit" ] || [ "$(cat "$unit")" != "$rendered" ]; then
    echo "Installing $unit"
    printf '%s\n' "$rendered" > "$unit"
    unit_changed=1
  fi
  if ! command -v systemctl >/dev/null 2>&1; then
    echo "WARNING: systemctl not found; start $installed_script manually." >&2
    return 0
  fi
  if [ "$unit_changed" -eq 1 ]; then
    systemctl --user daemon-reload || echo "WARNING: systemctl --user daemon-reload failed." >&2
  fi
  if [ "$script_changed" -eq 1 ] || [ "$unit_changed" -eq 1 ]; then
    systemctl --user enable --now fx-quota-bridge.service \
      && systemctl --user restart fx-quota-bridge.service \
      || echo "WARNING: could not start fx-quota-bridge.service." >&2
  elif ! systemctl --user is-active --quiet fx-quota-bridge.service; then
    systemctl --user enable --now fx-quota-bridge.service \
      || echo "WARNING: could not start fx-quota-bridge.service." >&2
  fi
}

case "$(uname -s)" in
  Darwin) install_launchd_service ;;
  Linux) install_systemd_service ;;
esac

register_t3_quota_source() {
  if ! command -v jq >/dev/null 2>&1; then
    echo "WARNING: jq not found; add HTTP quota source $quota_url in T3 Code settings by hand." >&2
    return 0
  fi
  if [ -s "$t3_settings" ]; then
    old="$(jq . "$t3_settings" 2>/dev/null)" || old=""
  else
    old="{}"
  fi
  if [ -z "$old" ] || ! new="$(printf '%s\n' "$old" | jq \
      --arg id "$quota_source_id" \
      --arg label "$quota_source_label" \
      --arg url "$quota_url" '
      if (.usageLimitSources[$id] // null) != null then
        .
      else
        .usageLimitSources = ((.usageLimitSources // {}) + {
          ($id): {
            kind: "http",
            label: $label,
            url: $url,
            managementKey: "",
            enabled: true
          }
        })
      end
    ' 2>/dev/null)"; then
    echo "WARNING: could not update $t3_settings; add HTTP quota source $quota_url by hand." >&2
    return 0
  fi
  [ "$new" != "$old" ] || return 0

  if [ -s "$t3_settings" ]; then
    backup="$t3_settings.backup.$(date +%Y%m%d-%H%M%S)"
    echo "Backing up $t3_settings to $backup"
    cp -p "$t3_settings" "$backup"
  fi
  echo "Registering $quota_source_id HTTP quota source in $t3_settings"
  tmp="$(mktemp "$t3_home/userdata/settings.json.tmp.XXXXXX")"
  chmod 600 "$tmp"
  printf '%s\n' "$new" > "$tmp"
  mv "$tmp" "$t3_settings"
}

register_t3_quota_source
