# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Personal dotfiles for zsh, Vim/Neovim, and Herdr, deployed to `$HOME` by a symlink-based
installer. There is no build or test suite — "running" a change means re-sourcing the
relevant config and confirming it loads without error.

Note: the `README.md` triggers a Vercel/Next.js "bootstrap" skill suggestion via a hook.
It is a false positive — this repo has no web app. Ignore it.

## Install / apply changes

```sh
./install.sh   # symlink top-level items, apply the explicit Omarchy allowlist, set up nvim, install plugins
```

`install.sh` is the deployment mechanism and the key thing to understand:

- It iterates **every top-level file/dir** and symlinks it to `$HOME/.<name>`
  (e.g. `zshrc` → `~/.zshrc`, `vim/` → `~/.vim`). Skipped: `install.sh`, `README.md`,
  `agent-rules/` (rules for Codex and Pi), `claude/` (Claude Code setup, not `~/.claude`),
  `docs/` (repo planning),
  `herdr/` (XDG config, not `~/.herdr`), `omarchy/`
  (Omarchy-specific XDG config), `ssh/` (installed as `~/.ssh/config`, without
  managing private keys), `t3/` (T3 Code helpers), and `voicestudio/` (a launchd job for the Mac). A new top-level file
  named `foo` becomes `~/.foo` on next install — name new files with that in mind.
- It **never overwrites** top-level `~/.<name>` targets: if the destination already exists
  and is not a symlink, it only warns. Existing symlinks are left untouched. To re-link
  after renaming, remove the old symlink manually.
- If `~/.bin` already exists as a directory, it still links each executable from `bin/`
  into `~/.bin/` (PATH comes from `zsh/configs/post/path.zsh`).
- It writes `~/.config/nvim/init.vim` (containing `source ~/.vimrc`) so Neovim reuses the
  Vim config, installs `vim-plug`, then runs `PlugInstall --sync`.
- It symlinks `herdr/config.toml` to `~/.config/herdr/config.toml` if that path is missing.
- It symlinks `ssh/config` to `~/.ssh/config`. A pre-existing real file is backed up to
  `~/.ssh/config.pre-dotfiles`. Keys and `known_hosts` remain machine-local.
- It installs the pstack Claude Code plugin (`pstack@cursor-plugins`, from the
  `cursor/plugins` marketplace) when `claude` is on PATH and the plugin is missing. An
  installed copy is not updated; run `claude plugin update pstack@cursor-plugins`.
- It keeps at least 200 days of Claude Code and Gemini CLI history, which both delete after
  30 days by default: `cleanupPeriodDays` in `~/.claude/settings.json` and
  `general.sessionRetention.maxAge` in `~/.gemini/settings.json`. It edits only those keys
  with `jq`, backs the file up first, and never lowers a longer setting. Each agent is
  skipped when its folder is missing. The other agents have no known age-based cleanup.
- It runs `claude/install.sh`, which sets up token-saving defaults for Claude Code and can
  also be run alone. It links `claude/rules/*.md` and `claude/agents/*.md` into `~/.claude/`,
  adds `claude.ai Vercel` to `deniedMcpServers`, and sets the Vercel plugin to `false` when
  it is on. `claude/agents/Explore.md` replaces the built-in Explore agent so it runs on
  Haiku. Every run reapplies the settings; to undo one for good, edit `claude/install.sh`.
  Turn the plugin on for one project with
  `claude plugin enable vercel@claude-plugins-official --scope local`.
- It runs `agent-rules/install.sh`, which gives Codex and Pi the rules in
  `agent-rules/token-efficiency.md` and can also be run alone. Codex gets them as a marked
  block in `~/.codex/AGENTS.md`, backed up first; edit the tracked file, not the block. Pi
  and ARC Pi get a symlink at `APPEND_SYSTEM.md` in `~/.pi/agent` and `~/.arc-pi`, unless
  their `AGENTS.md` already has the block (omarchy shares one file between Codex, Pi and
  Claude Code).
- On macOS, it runs `t3/install.sh`, which installs a local loopback HTTP quota bridge
  (`bin/fx-quota-bridge` → `~/.local/libexec/fx-quota-bridge` on `127.0.0.1:8784/quota`)
  as a LaunchAgent (`sh.dotfiles.fx-quota-bridge`) and registers it as the `fx-vercel` HTTP quota source in
  `~/.t3/userdata/settings.json` (backed up first) so T3 Code Desktop, Web, and A3 mobile
  display live `fx` / Vercel AI Gateway Token Pass, budget, and credit balances. Skipped
  when `fx` or `~/.t3/userdata` is missing, and on Linux, where a second bridge would
  list fx twice.
- It installs the T3 Code desktop app when it is missing or older than Beta (0.1.0): the
  `t3-code` cask on macOS, `aur/t3code-bin` through `yay` on Arch-based Linux. On Linux,
  the self-updating AppImage from T3's own installer
  (`~/.local/share/t3code/T3-Code.AppImage`, what omarchy and quattro run) counts as
  installed. Omarchy's repo still ships the old Alpha build, so the AUR package is named
  explicitly. The AUR step is skipped while `t3code` is running.
- On Linux with the T3 background service (`~/.config/systemd/user/t3code.service`,
  installed by `t3 up`; omarchy serves it on Tailscale port 443), it writes
  `~/.local/share/applications/t3code.desktop` so the desktop app runs with
  `T3CODE_HOME=~/.t3-desktop`. The desktop app refuses a T3 home the service is using.
  A differing launcher is backed up first. Pair the app with the service once per
  machine with `t3 pair`.
- On Omarchy, it copies only the explicit allowlist: `omarchy/hypr/input.lua` to
  `~/.config/hypr/input.lua`, `omarchy/shell.json` to `~/.config/omarchy/shell.json`,
  and `omarchy/XCompose` to `~/.XCompose`. Parent directories are created as needed.
  Copies are regular files, not symlinks; identical regular destinations are skipped,
  while differing files and symlinks are moved to timestamped backups before replacement.
- XCompose includes Omarchy's default sequences and `include "%H/.XCompose.local"`.
  An existing `~/.XCompose.local` is preserved. If it is absent, an empty mode-600 file
  is created only when `~/.XCompose` is absent or already equals the tracked wrapper; a
  differing destination with no local file is warned about and left untouched.
- Stock-identical Omarchy files, monitor configuration, generated/themed files, and
  Omarchy-installed first-run hooks remain unmanaged.
- On a Mac running VoiceStudio (`~/Library/LaunchAgents/sh.voicestudio.backend.plist`
  exists), it writes `voicestudio/watchdog.plist` with this checkout's absolute paths to
  `~/Library/LaunchAgents/sh.dotfiles.voicestudio-watchdog.plist` and loads it. An
  identical, loaded job is left alone.

## Reload without reinstalling

- zsh: `source ~/.zshrc`
- Vim/Neovim: `:source ~/.vimrc`
- Herdr: `herdr server reload-config`
- Hyprland input: `hyprctl reload`, then `hyprctl configerrors`
- Omarchy shell: hot-reloads `~/.config/omarchy/shell.json`; force with `omarchy restart shell`
- XCompose: `omarchy restart xcompose`

## Architecture

### Vim/Neovim config (split + sourced)

`vimrc` is the entrypoint and does nothing but source five files in order:
`vimrc.bundles` → `vimrc.global` → `vimrc.plugins` → `vimrc.macros` → `vimrc.local`.
Neovim shares this exact config via `~/.config/nvim/init.vim` → `~/.vimrc`.

- `vimrc.bundles` — plugin declarations for `vim-plug` (`Plug '...'`). **A plugin is
  enabled by uncommenting its line and disabled by prefixing `"`** (Vim comment). This
  active/inactive-by-comment convention is what `PLUGIN_INVENTORY.md` reports on.
- `vimrc.global` — core editor settings.
- `vimrc.plugins` — per-plugin configuration and mappings. Reads `$DOTFILES_NERD_FONT`:
  set it to `0` to force ASCII-safe rendering (arrows instead of Nerd Font glyphs / devicons)
  on machines without a Nerd Font installed.
- `vimrc.local` — machine-specific overrides (this file itself is symlinked, but the
  README's "local override" pattern also supports `~/.vimrc.local`, `~/.vimrc.bundles.local`).

Plugin management:

```sh
nvim --headless -u ~/.vimrc.bundles "+PlugInstall --sync" +qa   # install/update
nvim --headless -u ~/.vimrc.bundles "+PlugClean!"    +qa        # remove disabled plugins
```

Leader key is `,`.

### PLUGIN_INVENTORY.md is generated — do not hand-edit

`bin/generate-vim-plugin-inventory` parses `vimrc.bundles` and regenerates
`PLUGIN_INVENTORY.md`. A `Plug` line prefixed with `"` is marked **Inactive**; uncommented
is **Active**. Plugin descriptions live in a hardcoded `awk` lookup table inside that
script — **when adding a new plugin, add its description there too**, otherwise it renders
as the generic fallback string. Regenerate after editing `vimrc.bundles`:

```sh
bin/generate-vim-plugin-inventory
```

### zsh config (modular auto-loading)

`zshrc` bootstraps a directory-driven loader (originally thoughtbot-style):

- Every file in `zsh/functions/` is `source`d as a shell function.
- `zsh/configs/` is loaded in three passes: `pre/` first, then top-level `*.zsh`, then
  `post/` last (path/completion setup that must run after everything else lives in `post/`).
- To add shell config, drop a `.zsh` file in the right `zsh/configs` subdir rather than
  editing `zshrc` — the loader picks it up automatically.
- The tail of `zshrc` sets up PATH, NVM, and toolchain env (Homebrew, Racket, Java, Python).

`aliases` is a separate top-level file (→ `~/.aliases`) and is Ruby/Rails-era; it sources
`~/.aliases.local` for machine-specific additions.

### Herdr

`herdr/config.toml` is repository-only at the top level (not `~/.herdr`). `install.sh`
symlinks it to `~/.config/herdr/config.toml`. Prefix is `ctrl+a`. Completions live in
`zsh/completion/_herdr`.

Herdr in-app toasts are enabled for ARC Pi operator prompts. ARC Pi publishes a
blocked agent state while a question or approval is open and clears it when the
prompt settles; the notification label is generic and does not expose question
text.

SSH shells attach to Herdr through `zsh/configs/post/ssh-herdr.zsh` (`exec herdr`)
unless `NO_AUTO_HERDR=1`, `NO_AUTO_TMUX=1`, or `HERDR_ENV=1` is set. If Herdr is
missing, SSH stays a plain shell.

`tmux.conf` is still tracked as a soak-period emergency hatch. Do not nest tmux
inside Herdr.

### bin/ utilities (on PATH)

- `generate-vim-plugin-inventory` — see above.
- `pi` — forward normal commands to mise-managed Pi; translate Pi self-updates to
  `mise upgrade pi`, including updates requested through ARC Pi.
- `npxt3` — run T3 Code through `npx -y ${T3_CODE_NPX_PACKAGE:-t3@latest}`.
- `tat` — focus or create a Herdr workspace for the current directory.
- `git-churn` — rank files by commit frequency.
- `replace` — project-wide find/replace helper.
- `heavy` — run one heavy job (full test suite, eval, render, model check) at a time per
  machine: `heavy bun run test:e2e`. Others wait their turn, up to `HEAVY_WAIT` seconds
  (default 3600), then run at low priority. `heavy --status` says what is running.
- `fx-quota-bridge` — local HTTP quota source bridging `fx credits --json` and
  `fx usage --period month --json` into T3 Code's `HttpQuotaResponse` v1 format
  (`fx-quota-bridge --once` prints one snapshot; installed as a background service by
  `t3/install.sh`).
- `voicestudio-watchdog` — macOS only; see VoiceStudio (Mac) below.

### VoiceStudio (Mac)

The Mac mini is ReadAloud's primary VoiceStudio. macOS does not cap process memory, so
`bin/voicestudio-watchdog` runs every minute under launchd (`sh.dotfiles.voicestudio-watchdog`).
It keeps `PYTORCH_MPS_HIGH_WATERMARK_RATIO=0.5` and `PYTORCH_MPS_LOW_WATERMARK_RATIO=0.4`
in VoiceStudio's own launchd job, `sh.voicestudio.backend`, re-adding them and reloading the
job if a VoiceStudio update rewrites it. Both ratios must be set: PyTorch refuses to start
when the low ratio exceeds the high one, and the low ratio defaults to 1.4. It also
restarts VoiceStudio when the service and its children use more than 12 GB of macOS
footprint, at most once per 10 minutes. `voicestudio-watchdog --check` reports without
changing anything; actions are logged to `~/Library/Logs/VoiceStudio/watchdog.log`.

### Omarchy

The installer manages this explicit allowlist only on Omarchy systems:

- `omarchy/hypr/input.lua` → `~/.config/hypr/input.lua`
- `omarchy/shell.json` → `~/.config/omarchy/shell.json`
- `omarchy/XCompose` → `~/.XCompose`

These files are copied beneath their live destinations because Hyprland's Lua module
loader requires `input.lua` beneath its config root and the other overrides are also
intended to be regular files. Identical regular files are no-ops; differing files and
symlinks are moved to timestamped backups before replacement. The input override maps
Caps Lock to Ctrl with `ctrl:nocaps`.

The tracked XCompose wrapper includes Omarchy's default sequences and the private
`include "%H/.XCompose.local"`. Existing local content is never overwritten. A local
file is created empty with mode 600 only when absent and safe to initialize; if a local
file is absent while an existing `~/.XCompose` differs from the wrapper, the installer
warns and leaves that destination untouched. Stock-identical Omarchy files, monitor
configuration, generated/themed files, and first-run hooks remain unmanaged.

### SSH

`ssh/config` is installed as `~/.ssh/config`. It tracks safe host aliases `ssh mini`,
`ssh macbook`, `ssh omarchy`, `ssh quattro`, and `ssh atlanta`; never commit private keys, `known_hosts`,
or credentials.

### Tailscale machine ops

Use this shared machine inventory for remote operations. Confirm `hostname` and
`whoami` before changing another machine. Current known devices:

- `andrews-mac-mini` / `Andrews-Mac-mini` / `100.77.5.31` / macOS / current Mac mini (M4 Pro,
  24 GB, fastest CPU).
- `qianas-macbook-pro` / `100.122.22.119` / macOS (Intel i9, 16 threads, 64 GB) / most memory of
  any machine here; asleep on battery, awake on AC power.
- `omarchy` / `100.99.5.122` / Omarchy Linux / SSH user `andysolomon` / dotfiles at
  `~/Documents/Github/dotfiles`. Laptop, 12 threads, 16 GB: it has
  run out of memory, so start heavy work on the Mac mini or the MacBook instead.
- `quattro` / `100.95.99.56` / Omarchy Linux / SSH user `andysolomon` / dotfiles at
  `~/Documents/Github/dotfiles`.
- `steamdeck` / `100.99.185.6` / Linux / offline since July 2026; SSH user and setup
  unverified.

## Conventions

- Local, non-committed customization goes in `*.local` files (`~/.aliases.local`,
  `~/.vimrc.local`, `~/.zshrc.local`, `~/.vimrc.bundles.local`, `~/.XCompose.local`),
  sourced or included only if present.
  Put machine-specific secrets/paths there, not in the tracked files.
- `mac` and `macos.txt` are opinionated, optional macOS system bootstrap (Homebrew, defaults).
  They are not run by `install.sh` — invoke `./mac` deliberately, only if wanted.
- `venv/` and `my-venv/` are committed legacy Python virtualenvs; don't treat them as source.
