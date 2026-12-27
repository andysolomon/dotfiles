#!/bin/sh

set -eu

NVIM_BIN="${NVIM_BIN:-nvim}"
REQUIRED_NVIM_VERSION="0.12.0"

version_ge() {
  awk -v have="$1" -v need="$2" '
    BEGIN {
      split(have, h, ".")
      split(need, n, ".")
      for (i = 1; i <= 3; i++) {
        hv = h[i] + 0
        nv = n[i] + 0
        if (hv > nv) exit 0
        if (hv < nv) exit 1
      }
      exit 0
    }
  '
}

require_supported_nvim() {
  if ! command -v "$NVIM_BIN" >/dev/null 2>&1; then
    cat >&2 <<'EOF'
ERROR: Neovim 0.12+ is required before installing these dotfiles plugins.

Install or upgrade Neovim first, then rerun ./install.sh.
On macOS with Homebrew:
  brew install neovim tree-sitter-cli

The Tree-sitter CLI command must be available as `tree-sitter` and report 0.26.1+.
EOF
    exit 1
  fi

  nvim_version="$("$NVIM_BIN" --version | awk 'NR == 1 { sub(/^NVIM v/, "", $2); sub(/-.*/, "", $2); print $2 }')"
  if [ -z "$nvim_version" ] || ! version_ge "$nvim_version" "$REQUIRED_NVIM_VERSION"; then
    cat >&2 <<EOF
ERROR: Neovim $REQUIRED_NVIM_VERSION or newer is required; found ${nvim_version:-unknown}.

Upgrade Neovim first, then rerun ./install.sh.
On macOS with Homebrew:
  brew update
  brew upgrade neovim
  brew install tree-sitter-cli

The Tree-sitter CLI command must be available as \`tree-sitter\` and report 0.26.1+.
EOF
    exit 1
  fi
}

require_supported_nvim

skip_top_level() {
  case "$1" in
    install.sh|README.md|agent-rules|claude|docs|herdr|omarchy|ssh|t3|voicestudio) return 0 ;;
    *) return 1 ;;
  esac
}

for name in *; do
  target="$HOME/.$name"
  if skip_top_level "$name"; then
    continue
  fi
  if [ -e "$target" ]; then
    if [ ! -L "$target" ]; then
      echo "WARNING: $target exists but is not a symlink."
    fi
  else
    echo "Creating $target"
    ln -s "$PWD/$name" "$target"
  fi
done

mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"
ssh_config="$HOME/.ssh/config"
ssh_source="$PWD/ssh/config"
if [ -L "$ssh_config" ]; then
  current="$(readlink "$ssh_config")"
  if [ "$current" != "$ssh_source" ]; then
    echo "WARNING: $ssh_config is a symlink to $current, not $ssh_source."
  fi
elif [ -e "$ssh_config" ]; then
  backup="${ssh_config}.pre-dotfiles"
  echo "Backing up $ssh_config to $backup"
  mv "$ssh_config" "$backup"
  echo "Creating $ssh_config"
  ln -s "$ssh_source" "$ssh_config"
else
  echo "Creating $ssh_config"
  ln -s "$ssh_source" "$ssh_config"
fi

install_omarchy_copy() {
  omarchy_source="$1"
  omarchy_destination="$2"

  if [ ! -e "$omarchy_destination" ] && [ ! -L "$omarchy_destination" ]; then
    echo "Creating $omarchy_destination"
    cp "$omarchy_source" "$omarchy_destination"
  elif [ -L "$omarchy_destination" ] || [ ! -f "$omarchy_destination" ] || ! cmp -s "$omarchy_source" "$omarchy_destination"; then
    omarchy_backup="$omarchy_destination.backup.$(date +%Y%m%d-%H%M%S)"
    omarchy_backup_suffix=1
    while [ -e "$omarchy_backup" ] || [ -L "$omarchy_backup" ]; do
      omarchy_backup="$omarchy_destination.backup.$(date +%Y%m%d-%H%M%S).$omarchy_backup_suffix"
      omarchy_backup_suffix=$((omarchy_backup_suffix + 1))
    done
    echo "Backing up $omarchy_destination to $omarchy_backup"
    mv "$omarchy_destination" "$omarchy_backup"
    cp "$omarchy_source" "$omarchy_destination"
  fi
}

install_omarchy_xcompose() {
  omarchy_xcompose_source="$PWD/omarchy/XCompose"
  omarchy_xcompose="$HOME/.XCompose"
  omarchy_xcompose_local="$HOME/.XCompose.local"

  if [ -e "$omarchy_xcompose_local" ] || [ -L "$omarchy_xcompose_local" ]; then
    :
  elif [ ! -e "$omarchy_xcompose" ] && [ ! -L "$omarchy_xcompose" ]; then
    echo "Creating $omarchy_xcompose_local"
    (umask 077 && : > "$omarchy_xcompose_local")
    chmod 600 "$omarchy_xcompose_local"
  elif [ -f "$omarchy_xcompose" ] && cmp -s "$omarchy_xcompose_source" "$omarchy_xcompose"; then
    echo "Creating $omarchy_xcompose_local"
    (umask 077 && : > "$omarchy_xcompose_local")
    chmod 600 "$omarchy_xcompose_local"
  else
    echo "WARNING: $omarchy_xcompose_local is absent while $omarchy_xcompose differs from the tracked wrapper; leaving $omarchy_xcompose untouched." >&2
    return 0
  fi

  install_omarchy_copy "$omarchy_xcompose_source" "$omarchy_xcompose"
}

if [ -f /etc/os-release ] && grep -q '^ID=omarchy$' /etc/os-release; then
  mkdir -p "$HOME/.config/hypr" "$HOME/.config/omarchy"
  install_omarchy_copy "$PWD/omarchy/hypr/input.lua" "$HOME/.config/hypr/input.lua"
  install_omarchy_copy "$PWD/omarchy/shell.json" "$HOME/.config/omarchy/shell.json"
  install_omarchy_xcompose
fi

# On a Mac running VoiceStudio (its launchd job exists), install the watchdog that caps
# its GPU memory and restarts it when it outgrows its memory limit. launchd does not
# expand variables, so the job is written with this checkout's absolute paths.
install_voicestudio_watchdog() {
  [ "$(uname -s)" = Darwin ] || return 0
  [ -f "$HOME/Library/LaunchAgents/sh.voicestudio.backend.plist" ] || return 0
  watchdog_label="sh.dotfiles.voicestudio-watchdog"
  watchdog_plist="$HOME/Library/LaunchAgents/$watchdog_label.plist"
  watchdog_job="$(sed -e "s#@DOTFILES@#$PWD#g" -e "s#@HOME@#$HOME#g" voicestudio/watchdog.plist)"
  mkdir -p "$HOME/Library/Logs/VoiceStudio"
  if [ -f "$watchdog_plist" ] && [ "$(cat "$watchdog_plist")" = "$watchdog_job" ] \
      && launchctl print "gui/$(id -u)/$watchdog_label" >/dev/null 2>&1; then
    return 0
  fi
  echo "Installing $watchdog_plist"
  printf '%s\n' "$watchdog_job" > "$watchdog_plist"
  launchctl bootout "gui/$(id -u)/$watchdog_label" 2>/dev/null || true
  if launchctl bootstrap "gui/$(id -u)" "$watchdog_plist"; then
    :
  else
    echo "WARNING: could not load $watchdog_plist." >&2
  fi
}

install_voicestudio_watchdog

# Keep at least AGENT_HISTORY_DAYS of Claude Code and Gemini CLI history. Both delete
# sessions after 30 days by default; 200 days is six months plus a margin. This only
# raises retention: a longer setting, or Gemini cleanup turned off, is left alone.
# Failures warn but do not abort.
AGENT_HISTORY_DAYS=200

# Apply a jq filter to a JSON settings file, backing it up first. No-op when the filter
# changes nothing. Writes through symlinks and keeps the file's mode.
update_agent_settings() {
  settings_file="$1"
  settings_filter="$2"

  if [ -s "$settings_file" ]; then
    settings_old="$(jq . "$settings_file" 2>/dev/null)" || settings_old=""
  else
    settings_old="{}"
  fi
  if [ -z "$settings_old" ] || ! settings_new="$(printf '%s\n' "$settings_old" \
      | jq --argjson days "$AGENT_HISTORY_DAYS" "$settings_filter" 2>/dev/null)"; then
    echo "WARNING: could not update $settings_file; set its history retention by hand." >&2
    return 0
  fi
  [ "$settings_new" != "$settings_old" ] || return 0

  if [ -s "$settings_file" ]; then
    settings_backup="$settings_file.backup.$(date +%Y%m%d-%H%M%S)"
    echo "Backing up $settings_file to $settings_backup"
    cp -p "$settings_file" "$settings_backup"
  fi
  echo "Keeping $AGENT_HISTORY_DAYS days of history in $settings_file"
  printf '%s\n' "$settings_new" > "$settings_file"
}

keep_agent_history() {
  [ -d "$HOME/.claude" ] || [ -d "$HOME/.gemini" ] || return 0
  if ! command -v jq >/dev/null 2>&1; then
    echo "WARNING: jq not found; Claude Code and Gemini CLI may delete history after 30 days." >&2
    return 0
  fi
  if [ -d "$HOME/.claude" ]; then
    update_agent_settings "$HOME/.claude/settings.json" '
      if (.cleanupPeriodDays // 0) < $days then .cleanupPeriodDays = $days else . end'
  fi
  # Gemini ages are <number><unit>, with units h, d, w and m (30 days).
  if [ -d "$HOME/.gemini" ]; then
    update_agent_settings "$HOME/.gemini/settings.json" '
      def age_days:
        ((. // "0d") | capture("^(?<n>[0-9]+)(?<u>[hdwm])$")) // {n: "0", u: "d"}
        | (.n | tonumber) * {h: (1 / 24), d: 1, w: 7, m: 30}[.u];
      if .general.sessionRetention.enabled == false
        or (.general.sessionRetention.maxAge | age_days) >= $days
      then . else .general.sessionRetention += {enabled: true, maxAge: "\($days)d"} end'
  fi
}

keep_agent_history

# Token-saving rules, subagent and settings for Claude Code.
if ! sh "$PWD/claude/install.sh"; then
  echo "WARNING: Claude Code setup failed." >&2
fi

# The same kind of rules for Codex and Pi.
if ! sh "$PWD/agent-rules/install.sh"; then
  echo "WARNING: Codex and Pi rules setup failed." >&2
fi

# Local fx -> T3 Code HTTP quota source (Token Pass, budget, AI Gateway credits).
if ! sh "$PWD/t3/install.sh"; then
  echo "WARNING: T3 fx quota bridge setup failed." >&2
fi

# ~/.bin is on PATH (zsh/configs/post/path.zsh). If it is already a real
# directory, the top-level loop cannot replace it with a symlink to bin/, so
# link each executable into ~/.bin the same way npxt3 was installed.
if [ -d bin ] && [ -d "$HOME/.bin" ] && [ ! -L "$HOME/.bin" ]; then
  for script in bin/*; do
    [ -f "$script" ] && [ -x "$script" ] || continue
    name="$(basename "$script")"
    target="$HOME/.bin/$name"
    if [ -e "$target" ] || [ -L "$target" ]; then
      if [ ! -L "$target" ]; then
        echo "WARNING: $target exists but is not a symlink."
      fi
    else
      echo "Creating $target"
      ln -s "$PWD/$script" "$target"
    fi
  done
fi

mkdir -p "$HOME/.config/nvim"
if [ ! -f "$HOME/.config/nvim/init.vim" ]; then
  printf 'source ~/.vimrc\n' > "$HOME/.config/nvim/init.vim"
fi

mkdir -p "$HOME/.config/herdr"
herdr_config="$HOME/.config/herdr/config.toml"
if [ -e "$herdr_config" ] || [ -L "$herdr_config" ]; then
  if [ ! -L "$herdr_config" ]; then
    echo "WARNING: $herdr_config exists but is not a symlink."
  fi
else
  echo "Creating $herdr_config"
  ln -s "$PWD/herdr/config.toml" "$herdr_config"
fi

if command -v herdr >/dev/null 2>&1; then
  for pi_agent_dir in "$HOME/.pi/agent" "$HOME/.arc-pi"; do
    if [ ! -d "$pi_agent_dir" ]; then
      continue
    fi
    if PI_CODING_AGENT_DIR="$pi_agent_dir" herdr integration install pi; then
      :
    else
      echo "WARNING: Herdr Pi integration install failed for $pi_agent_dir." >&2
    fi
  done
fi

# Install Node-based global CLIs (idempotent). Skipped if npm is unavailable;
# failures are reported but do not abort the dotfiles install.
install_node_global() {
  if ! command -v npm >/dev/null 2>&1; then
    echo "WARNING: npm not found; skipping global install of $1." >&2
    return 0
  fi
  echo "Installing global npm package: $1"
  if npm i -g "$1"; then
    :
  else
    echo "WARNING: global install of $1 failed." >&2
  fi
}

for node_pkg in vercel convex rea-agents; do
  install_node_global "$node_pkg"
done

# Install the global Vercel agent skills (idempotent). Targets Pi and Claude
# Code so they symlink from their agent skill dirs to ~/.agents/skills/.
# Skipped if npm/npx is unavailable; failures warn but do not abort.
install_vercel_agent_skills() {
  if ! command -v npm >/dev/null 2>&1; then
    echo "WARNING: npm not found; skipping Vercel agent skills install." >&2
    return 0
  fi
  echo "Installing Vercel agent skills globally via npx skills add"
  if npx --yes skills add \
      --agent pi --agent claude-code \
      -g -y \
      https://github.com/vercel-labs/agent-skills; then
    :
  else
    echo "WARNING: Vercel agent skills install failed." >&2
  fi
}

install_vercel_agent_skills

# Install the pstack plugin for Claude Code (idempotent). The Claude Code plugin
# is pstack's only supported install outside Cursor; its commands are prefixed,
# e.g. /pstack:poteto-mode. An installed copy is left alone, since the cursor
# marketplace does not auto-update: update with
# `claude plugin update pstack@cursor-plugins`. Failures warn but do not abort.
install_pstack_plugin() {
  if ! command -v claude >/dev/null 2>&1; then
    echo "WARNING: claude not found; skipping pstack plugin install." >&2
    return 0
  fi
  if claude plugin list 2>/dev/null | grep -q 'pstack@cursor-plugins'; then
    return 0
  fi
  echo "Installing the pstack Claude Code plugin"
  if claude plugin marketplace add cursor/plugins &&
      claude plugin install pstack@cursor-plugins --scope user; then
    :
  else
    echo "WARNING: pstack plugin install failed." >&2
  fi
}

install_pstack_plugin

# Install Homebrew casks (idempotent, macOS only). Skipped if brew is
# unavailable or the cask is already installed; failures warn but do not abort.
install_brew_cask() {
  if [ "$(uname -s)" != "Darwin" ]; then
    return 0
  fi
  if ! command -v brew >/dev/null 2>&1; then
    echo "WARNING: brew not found; skipping cask install of $1." >&2
    return 0
  fi
  if brew list --cask "$1" >/dev/null 2>&1; then
    return 0
  fi
  echo "Installing Homebrew cask: $1"
  if brew install --cask "$1"; then
    :
  else
    echo "WARNING: cask install of $1 failed." >&2
  fi
}

install_brew_cask grok-bot

# Install the T3 Code desktop app (idempotent). Beta is 0.1.0 and up. T3's own
# Linux installer puts a self-updating AppImage at T3_CODE_APPIMAGE; that copy
# counts as installed. Otherwise, Omarchy's pacman repo still ships the old
# Alpha build under the same package name, so Arch installs name the AUR
# package explicitly. Failures warn but do not abort.
T3_CODE_MIN_VERSION="0.1.0"
T3_CODE_APPIMAGE="$HOME/.local/share/t3code/T3-Code.AppImage"

install_t3_code() {
  case "$(uname -s)" in
    Darwin)
      # brew will not replace an app it did not install, so a hand-installed
      # copy counts as done.
      if [ ! -d "/Applications/T3 Code (Beta).app" ]; then
        install_brew_cask t3-code
      fi
      ;;
    Linux)
      if [ -x "$T3_CODE_APPIMAGE" ]; then
        return 0
      fi
      if ! command -v yay >/dev/null 2>&1; then
        if ! command -v t3code >/dev/null 2>&1; then
          echo "WARNING: yay not found; install T3 Code by hand: https://github.com/pingdotgg/t3code/blob/main/docs/user/install.md" >&2
        fi
        return 0
      fi
      t3_code_installed="$(pacman -Q t3code-bin 2>/dev/null | awk '{print $2}')"
      if [ -n "$t3_code_installed" ] && version_ge "${t3_code_installed%%-*}" "$T3_CODE_MIN_VERSION"; then
        return 0
      fi
      # Agents run inside the app, so never replace it while it is open.
      if pgrep -x t3code >/dev/null 2>&1; then
        echo "WARNING: T3 Code is running; quit it and re-run install.sh to upgrade to Beta." >&2
        return 0
      fi
      echo "Installing T3 Code from the AUR"
      if yay -S --needed --noconfirm aur/t3code-bin; then
        :
      else
        echo "WARNING: T3 Code install from the AUR failed." >&2
      fi
      ;;
  esac
}

install_t3_code

# The desktop app will not open on the T3 home the background service uses
# (`t3 up` installs t3code.service with T3CODE_HOME=~/.t3). When that service
# is installed on Linux, launch the desktop app from its own home instead and
# pair it with the service through `t3 pair`. The launcher replaces T3's own
# entry by desktop-file ID; a differing file is backed up first.
T3_CODE_DESKTOP_HOME="$HOME/.t3-desktop"

install_t3_code_desktop_launcher() {
  [ "$(uname -s)" = Linux ] || return 0
  [ -f "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/t3code.service" ] || return 0
  if [ -x "$T3_CODE_APPIMAGE" ]; then
    t3_code_bin="$T3_CODE_APPIMAGE"
  elif t3_code_bin="$(command -v t3code)"; then
    :
  else
    return 0
  fi

  t3_code_launcher="${XDG_DATA_HOME:-$HOME/.local/share}/applications/t3code.desktop"
  t3_code_launcher_tmp="$(mktemp)"
  cat > "$t3_code_launcher_tmp" <<EOF
[Desktop Entry]
Type=Application
Name=T3 Code
Comment=T3 Code desktop app, using its own T3 home beside the background service
Exec=env "T3CODE_HOME=$T3_CODE_DESKTOP_HOME" "$t3_code_bin" %U
TryExec=$t3_code_bin
Icon=t3code
StartupWMClass=com.t3tools.T3Code
Terminal=false
Categories=Development;
MimeType=x-scheme-handler/t3code;x-scheme-handler/t3code-dev;
EOF
  chmod 644 "$t3_code_launcher_tmp"
  mkdir -p "$(dirname "$t3_code_launcher")"
  install_omarchy_copy "$t3_code_launcher_tmp" "$t3_code_launcher"
  rm -f "$t3_code_launcher_tmp"
}

install_t3_code_desktop_launcher

PLUG_PATH="${XDG_DATA_HOME:-$HOME/.local/share}/nvim/site/autoload/plug.vim"

if [ ! -f "$PLUG_PATH" ]; then
  echo "Installing vim-plug to $PLUG_PATH"
  curl -fLo "$PLUG_PATH" --create-dirs \
    https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim
fi

"$NVIM_BIN" --headless -u ~/.vimrc.bundles "+PlugInstall --sync" +qa
"$NVIM_BIN" --headless -u ~/.vimrc.bundles "+lua require('nvim-treesitter').install({'javascript','jsdoc','typescript','tsx','markdown','markdown_inline'}):wait(300000)" +qa
