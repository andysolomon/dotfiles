# Dotfiles

Personal shell, editor, and Herdr configuration with a bootstrap installer.

## Contents

- [What this repo manages](#what-this-repo-manages)
- [Requirements](#requirements)
- [Install](#install)
- [How install works](#how-install-works)
- [Pi updates](#pi-updates)
- [Neovim and Vim](#neovim-and-vim)
- [Plugin management](#plugin-management)
- [Key mappings and usage](#key-mappings-and-usage)
- [Herdr](#herdr)
- [tmux (emergency hatch)](#tmux-emergency-hatch)
- [Omarchy configuration](#omarchy-configuration)
- [Tailscale machine workflow](#tailscale-machine-workflow)
- [Local machine overrides](#local-machine-overrides)
- [Releases](#releases)
- [Troubleshooting](#troubleshooting)
- [Optional macOS bootstrap](#optional-macos-bootstrap)

## What this repo manages

- `zshrc` and `zsh/`: shell options, prompt, completions, and shell helpers.
- `aliases`: command aliases for git/workflow shortcuts.
- `vimrc*` and `vim/`: Vim + Neovim settings and plugin config.
- `tmux.conf` and `.tmux/`: leftover tmux config kept only as a soak-period emergency hatch; daily multiplexing is Herdr.
- `bin/`: utility scripts (`git-churn`, `heavy`, `replace`, `tat`, etc).
- `ssh/config`: tracked host aliases; installed as `~/.ssh/config` without managing private keys.
- `docs/`: repository planning and decision records; it is intentionally not linked into `$HOME`.
- `herdr/`: Herdr config; `install.sh` links `herdr/config.toml` to `~/.config/herdr/config.toml` instead of `~/.herdr`.
- `omarchy/`: an explicit allowlist of Omarchy user overrides copied on Omarchy systems:
  - `hypr/input.lua` → `~/.config/hypr/input.lua`
  - `shell.json` → `~/.config/omarchy/shell.json`
  - `XCompose` → `~/.XCompose`, with private rules included from `~/.XCompose.local`

## Requirements

- macOS or Linux
- `zsh`
- `git`
- `curl`
- Neovim 0.12+
- Tree-sitter CLI 0.26.1+ (`tree-sitter --version`), `tar`, and a C compiler
- NVM with an active default Node for global editor tools
- `typescript@5.9.3`, `typescript-language-server`, `prettier`, and `eslint` installed with npm under the active NVM default

Set login shell to zsh if needed:

```sh
chsh -s /bin/zsh
```

## Install

```sh
git clone <your-repo-url> ~/dotfiles
cd ~/dotfiles
./install.sh
```

## How install works

`install.sh` performs these steps:

1. Fails before any home, plugin, or parser mutation unless `nvim` is available and reports 0.12+.
1. Symlinks each top-level repo item to `$HOME` as a dotfile.
1. Skips `install.sh`, `README.md`, `agent-rules/`, `claude/`, the repository-only `docs/` planning directory, `herdr/`, `omarchy/`, `ssh/`, and `voicestudio/` from generic top-level symlinking.
1. Warns (does not overwrite) if a destination exists and is not a symlink.
1. Symlinks `ssh/config` to `~/.ssh/config`. If a real file is already there, it is moved to `~/.ssh/config.pre-dotfiles` first. Private keys remain unmanaged.
1. On Omarchy, copies only the explicit allowlist: `omarchy/hypr/input.lua` to `~/.config/hypr/input.lua`, `omarchy/shell.json` to `~/.config/omarchy/shell.json`, and `omarchy/XCompose` to `~/.XCompose`. Parent directories are created as needed. Identical regular files are skipped; differing files and symlinks are moved to timestamped backups before replacement.
1. For XCompose, preserves any existing `~/.XCompose.local`. If it is absent, an empty mode-600 file is created only when `~/.XCompose` is absent or already equals the tracked wrapper. If an existing `~/.XCompose` differs while the local file is absent, the installer warns and leaves it untouched.
1. On a Mac running VoiceStudio (`~/Library/LaunchAgents/sh.voicestudio.backend.plist` exists), installs `voicestudio/watchdog.plist` as `~/Library/LaunchAgents/sh.dotfiles.voicestudio-watchdog.plist`, with this checkout's paths filled in, and loads it. See [VoiceStudio memory watchdog](#voicestudio-memory-watchdog).
1. Keeps at least 200 days of Claude Code and Gemini CLI history (both delete sessions after 30 days by default) by raising `cleanupPeriodDays` in `~/.claude/settings.json` and `general.sessionRetention.maxAge` in `~/.gemini/settings.json`. Other settings are kept, a changed file is backed up first, and a longer retention is never lowered. An agent whose folder is missing is skipped. Needs `jq`; failures warn without aborting.
1. Runs `claude/install.sh` when `~/.claude` exists, to cut Claude Code's token use. It links `claude/rules/` and `claude/agents/` into `~/.claude/`, which includes an `Explore` agent that runs on Haiku. In `~/.claude/settings.json` it blocks the `claude.ai Vercel` connector and turns off the Vercel plugin, after backing the file up. To use the plugin in one project, run `claude plugin enable vercel@claude-plugins-official --scope local` there. The script can be run alone.
1. Runs `agent-rules/install.sh` to give Codex and Pi short token-saving rules from `agent-rules/token-efficiency.md`. Codex gets a marked block in `~/.codex/AGENTS.md`, which is backed up first and otherwise unchanged. Pi and ARC Pi get a linked `APPEND_SYSTEM.md`. An agent whose folder is missing is skipped. The script can be run alone.
1. If `~/.bin` is already a real directory (not a symlink to `bin/`), links each executable from `bin/` into `~/.bin/` so `tat` and the other PATH utilities resolve.
1. Creates `~/.config/nvim/init.vim` (if missing) with `source ~/.vimrc`.
1. Symlinks `herdr/config.toml` to `~/.config/herdr/config.toml` if that path is missing.
1. If `herdr` is available, installs the official Pi integration separately for each existing `~/.pi/agent` and `~/.arc-pi` directory; missing directories are skipped and failures warn without stopping the installer.
1. Installs `vim-plug` for Neovim into:
   - `${XDG_DATA_HOME:-$HOME/.local/share}/nvim/site/autoload/plug.vim`
1. Runs plugin install:
   - `nvim --headless -u ~/.vimrc.bundles "+PlugInstall --sync" +qa`
1. Installs the bounded Tree-sitter parser set:
   - `javascript`, `jsdoc`, `typescript`, `tsx`, `markdown`, and `markdown_inline`
1. Installs a small set of Node-based global CLIs with `npm i -g` (currently `vercel`, `convex`, and `rea-agents`). Skipped if `npm` is missing; failures warn without aborting the installer.
1. Installs the global Vercel agent skills via `npx --yes skills add --agent pi --agent claude-code -g -y https://github.com/vercel-labs/agent-skills`. The skills land in `~/.agents/skills/` and are symlinked into `~/.pi/agent/skills/` and `~/.claude/skills/`. Skipped if `npm` is missing; failures warn without aborting.
1. On macOS, installs the Grok Bot desktop app with `brew install --cask grok-bot`. Skipped if `brew` is missing or the cask is already installed; failures warn without aborting.
1. Installs the T3 Code desktop app if it is missing or older than Beta (0.1.0). macOS uses `brew install --cask t3-code`, skipped when `/Applications/T3 Code (Beta).app` exists. On Linux, the self-updating AppImage from T3's own installer (`~/.local/share/t3code/T3-Code.AppImage`) counts as installed. Otherwise Arch-based Linux, including Omarchy, uses `yay -S --needed --noconfirm aur/t3code-bin`, because Omarchy's own repo still ships the old Alpha build. The AUR step is skipped while the app is running, so open agent sessions are not interrupted. Without `yay`, it warns if the app is missing. Failures warn without aborting.
1. On Linux machines with the T3 Code background service (`~/.config/systemd/user/t3code.service`), writes `~/.local/share/applications/t3code.desktop` so the desktop app runs with `T3CODE_HOME=~/.t3-desktop`. A differing launcher is moved to a timestamped backup first. See [T3 Code](#t3-code).

`install.sh` does not install or upgrade Homebrew itself or the broader npm package set; it only installs the named global CLIs, skills, and desktop apps listed above.

## VoiceStudio memory watchdog

macOS does not cap a process's memory, so a VoiceStudio that keeps growing would push
the Mac into swap instead of being stopped. [`bin/voicestudio-watchdog`](bin/voicestudio-watchdog)
runs every minute under launchd and:

- caps PyTorch's GPU memory in VoiceStudio's launchd job with
  `PYTORCH_MPS_HIGH_WATERMARK_RATIO=0.5` and `PYTORCH_MPS_LOW_WATERMARK_RATIO=0.4`
  (half of the GPU's recommended working set: 10 GB on the M4 Pro mini). A request over the
  cap fails rather than swapping. PyTorch refuses to start when the low ratio is above the
  high one, so both are set. If a VoiceStudio update rewrites the job, the next run puts
  them back and reloads it.
- restarts VoiceStudio (`launchctl kickstart -k`) when it and its child processes, such as
  the OmniVoice sidecar, use more than 12 GB of memory, measured as macOS footprint. At most
  one restart per 10 minutes.

```sh
voicestudio-watchdog --check                # what it sees and would do; changes nothing
tail ~/Library/Logs/VoiceStudio/watchdog.log # actions it has taken
```

`VOICESTUDIO_MEMORY_LIMIT_MB`, `VOICESTUDIO_MPS_HIGH_WATERMARK` and
`VOICESTUDIO_MPS_LOW_WATERMARK` override the defaults.

## Pi updates

Pi is installed and versioned by mise, so its bundled executable cannot update
itself directly. The tracked [`bin/pi`](bin/pi) launcher translates self-update
requests to mise while preserving Pi's normal package and model commands:

```sh
pi update          # update mise-managed Pi
arc-pi update      # same update through the ARC Pi launcher
pi update --models # refresh Pi's model catalogs
```

Both `pi` and `arc-pi` resolve this launcher through `~/.bin` in login zsh shells.

## Neovim and Vim

This repo uses a classic Vim-style config layout:

- `vimrc` is the main entrypoint and sources:
  - `~/.vimrc.bundles`
  - `~/.vimrc.global`
  - `~/.vimrc.plugins`
  - `~/.vimrc.macros`
  - `~/.vimrc.local`

Neovim compatibility is handled via `~/.config/nvim/init.vim` sourcing `~/.vimrc`.

### Neovim-first

This config targets **Neovim 0.12+**. It declares Neovim-only plugins such as
`nvim-lspconfig`, `nvim-treesitter`, `conform.nvim`, `nvim-lint`, and
`render-markdown.nvim`, and `install.sh` bootstraps `vim-plug` only into
Neovim's autoload path. Plain `vim` is not a supported plugin-install fallback.

To avoid that, `vim` and `vi` are aliased to `nvim` (see [`aliases`](aliases)).
If you deliberately want plain Vim behavior, use it without this Neovim plugin stack.

### TypeScript, TSX, JavaScript, and JSX

The TypeScript editor path is external-tool first:

See the [Neovim TypeScript cheatsheet](docs/NVIM_TYPESCRIPT_CHEATSHEET.md) for
the exact mappings, save policy, health checks, and troubleshooting reference.

```sh
brew install neovim tree-sitter-cli
nvm install 24
nvm alias default 24
npm install -g typescript@5.9.3 typescript-language-server prettier eslint
```

Homebrew's CLI formula is `tree-sitter-cli`; the command it installs is
`tree-sitter`. The required command contract is `tree-sitter --version` reporting
0.26.1 or newer.

Run these checks in a login zsh so NVM's default Node is on `PATH`:

```sh
zsh -lic 'nvim --version | head -n1'
zsh -lic 'tree-sitter --version'
zsh -lic 'nvm --version && node --version'
zsh -lic 'command -v typescript-language-server && typescript-language-server --version'
zsh -lic 'tsc --version && prettier --version && eslint --version'
zsh -lic 'nvim --headless -u ~/.vimrc +qa'
zsh -lic 'bin/check-nvim-typescript-support'
```

`ts_ls` launches `typescript-language-server --stdio`. A raw `tsserver` binary is
not an LSP server and is not enough for Neovim semantic support. The global
fallback is pinned to TypeScript 5.9.3 because npm's TypeScript 7 package does not
ship `lib/tsserver.js` and is rejected by `typescript-language-server` 5.3.0.
Project-local TypeScript, Prettier, and ESLint are preferred when present. Global
Prettier and ESLint are explicit fallbacks only; save-time formatting and linting
require project-local tools.

On the supported Macs, use the same login-shell flow:

```sh
ssh mini 'export NO_AUTO_TMUX=1; cd ~/dotfiles && zsh -lic "bin/check-nvim-typescript-support"'
ssh macbook 'export NO_AUTO_TMUX=1; cd ~/dotfiles && zsh -lic "bin/check-nvim-typescript-support"'
```

Do not run the remote command until you intend to verify that machine; these checks
read editor state and may install parsers only through `./install.sh`.

### Leader key

Leader is comma:

```vim
let mapleader = ","
```

## Plugin management

Plugins are managed with `vim-plug` in [`vimrc.bundles`](vimrc.bundles) via `Plug` entries.

Install/update plugins:

```sh
nvim --headless -u ~/.vimrc.bundles "+PlugInstall --sync" +qa
```

Clean removed plugins:

```sh
nvim --headless -u ~/.vimrc.bundles "+PlugClean!" +qa
```

### Notable enabled plugins

- `scrooloose/nerdtree` (file explorer)
- `ryanoasis/vim-devicons` (icons)
- `scrooloose/nerdcommenter` (comment toggling)
- `junegunn/limelight.vim` (focus mode)
- `airblade/vim-gitgutter`
- `itchyny/lightline.vim`
- `github/copilot.vim`
- `neovim/nvim-lspconfig`
- `nvim-treesitter/nvim-treesitter`
- `stevearc/conform.nvim`
- `mfussenegger/nvim-lint`

## Key mappings and usage

### NERDTree

- `Ctrl+t`: toggle NERDTree
- `,n`: reveal current file in tree
- Opens automatically on startup (`autocmd vimenter * NERDTree`)

Bookmarks:

- `NERDTreeShowBookmarks = 1` means bookmarks section is visible.
- Bookmarks are quick named shortcuts to frequently used paths.

### Comment toggle

- `,/` in normal mode: toggle comment on current line
- `,/` in visual mode: toggle comments on selection

Configured using:

```vim
call nerdcommenter#Comment('n', 'toggle')
call nerdcommenter#Comment('x', 'toggle')
```

### Limelight

- `Ctrl+l`: Limelight focus mode mapping
- `Ctrl+l l`: toggle `:Limelight!!`

### Markdown preview

In a Markdown buffer:

- `,mp`: open a rendered preview beside the editor (`:RenderMarkdown preview`)
- `,mr`: toggle in-buffer Markdown rendering (`:RenderMarkdown toggle`)

From the shell, `md README.md` pages a Glow preview. `md` with no arguments
opens Glow's interactive TUI in the current directory.

### General navigation

- `,,`: switch to last file
- `Ctrl+h/j/k/l`: window navigation
- `<leader>w`: save
- `<leader>x`: save and quit
- `<leader>q`: quit

## Herdr

Herdr is the terminal multiplexer. Config is tracked as
[`herdr/config.toml`](herdr/config.toml) and installed to
`~/.config/herdr/config.toml`. The top-level `herdr/` directory is not
symlinked to `~/.herdr`.

Prefix is `Ctrl+a`. Detach with `Ctrl+a q`. Reload a running server with
`herdr server reload-config` or `Ctrl+a Shift+r` (`Ctrl+a r` is resize mode).
A prefix change may need `herdr server stop` followed by `herdr` rather than
reload alone. Last pane is `Ctrl+a ;` because `Ctrl+a Ctrl+a` sends a literal
prefix.

`tat` focuses an existing workspace for `$PWD` (pane cwd or basename label) or
creates one. One default session per machine; use workspaces for projects.

Herdr automatically snapshots workspace, tab, and pane topology. Native
agent-session resume requires current official integrations. This config enables
it with `resume_agents_on_restore = true`. Normal Pi uses `~/.pi/agent`; ARC Pi
uses `~/.arc-pi`. After the first installation, already-running Pi panes need
`/reload` before they can use the integration. Diagnose an installation with
`herdr integration status`.

ARC Pi publishes a blocked agent state while an operator question or approval is
open. Herdr renders that state as an in-app toast (`[ui.toast] delivery =
"herdr"`) and clears it when the prompt is answered, cancelled, or fails. The
notification uses a generic label and never includes the question text.

zsh completion is generated into [`zsh/completion/_herdr`](zsh/completion/_herdr)
(`herdr completion zsh`). Re-source `~/.zshrc` (or open a new shell) after install.

Interactive SSH shells attach to the host's Herdr session via
[`zsh/configs/post/ssh-herdr.zsh`](zsh/configs/post/ssh-herdr.zsh) (`exec herdr`).
Skipped when `NO_AUTO_HERDR=1`, `NO_AUTO_TMUX=1`, or when the shell is already
inside Herdr (`HERDR_ENV=1`). If Herdr is not installed, SSH stays a plain
shell. Bypass for one session with:

```sh
ssh -t mini 'NO_AUTO_HERDR=1 exec zsh -l'
```

Optional local thin client (does not replace SSH auto-attach):

```sh
herdr --remote andrews-mac-mini
herdr --remote qianas-macbook-pro
```

## tmux (emergency hatch)

`tmux.conf` remains in the repo until the Herdr-only soak is done. Do not nest
tmux inside Herdr. To roll back to tmux, check out the last commit that treated
tmux as daily config and run `tmux source-file ~/.tmux.conf`. Leave the Homebrew
`tmux` formula installed.

## Tailscale machine workflow

Use this inventory when operating across the Tailscale-connected machines. Confirm
`hostname` and `whoami` before making changes on a remote machine.

Current devices:

- `andrews-mac-mini` / `100.77.5.31` / macOS / user `andrewsolomon` / `~/dotfiles`
- `qianas-macbook-pro` / `100.122.22.119` / macOS (Intel) / user `andrewsolomon` / `~/dotfiles`
- `omarchy` / `100.99.5.122` / Omarchy Linux / user `andysolomon` / `~/Documents/Github/dotfiles`
- `quattro` / `100.95.99.56` / Omarchy Linux / user `andysolomon` / `~/Documents/Github/dotfiles`
- `steamdeck` / `100.99.185.6` / Linux / offline since July 2026; SSH user and setup unverified

Common SSH targets:

```sh
ssh mini
ssh macbook
ssh omarchy
ssh quattro
```

These aliases are defined in [`ssh/config`](ssh/config) and use the local
`~/.ssh/id_ed25519` key. `mini` connects to `andrews-mac-mini`; `macbook`
connects to `qianas-macbook-pro`. `omarchy` and `quattro` connect as
`andysolomon`. The first connection to a machine asks you to accept its host key.

To apply these dotfiles on another machine:

```sh
cd ~/dotfiles   # ~/Documents/Github/dotfiles on omarchy and quattro
git pull --ff-only
./install.sh
herdr server reload-config
```

### T3 Code

`install.sh` installs the T3 Code desktop app. If the `t3` command is missing,
add it from **Settings → About** in the app.

To run T3 Code without installing it:

```sh
npxt3
```

This wraps the T3 Code no-install command:

```sh
npx -y t3@latest
```

T3 Code publishes no `t3` executable for Intel Macs, so use the desktop app on
`qianas-macbook-pro`.

Override the npm package if needed:

```sh
T3_CODE_NPX_PACKAGE='actual-package@latest' npxt3
```

On omarchy, the T3 Code background service (`t3 up`, unit `t3code.service`)
serves `~/.t3` on port 3773, which Tailscale Serve publishes on port 443. The
desktop app refuses to open a T3 home the service is using ("This T3 home is
unavailable"), so `install.sh` points the desktop launcher at `~/.t3-desktop`
on any Linux machine with that unit. To reach the service's projects and
threads from the desktop app, pair it once per machine:

```sh
t3 pair --label "$(hostname) desktop"
```

Paste the token into the desktop app within five minutes. The app rewrites its
hidden `t3code://` handler (`com.t3tools.T3Code.desktop`) on every start, so a
link that cold-starts the app still opens `~/.t3` and shows the error; open
the app from the launcher first. If the service is uninstalled later, restore
the `t3code.desktop.backup.*` file beside the generated launcher so the
desktop app uses `~/.t3` again.

## Omarchy configuration

The installer manages only this Omarchy allowlist:

- `omarchy/hypr/input.lua` → `~/.config/hypr/input.lua`
- `omarchy/shell.json` → `~/.config/omarchy/shell.json`
- `omarchy/XCompose` → `~/.XCompose`

These are regular copies, not symlinks. Identical regular destinations are left
alone. A differing file or any symlink is moved to a timestamped backup before the
tracked copy replaces it. The tracked input override maps Caps Lock to an additional
Ctrl key with `kb_options = "ctrl:nocaps"`.

`XCompose` includes Omarchy's default compose sequences and the private local file
with `include "%H/.XCompose.local"`. Existing local content is never overwritten.
When that file is absent, the installer creates an empty mode-600 local file only if
the destination is absent or already the tracked wrapper. If an existing destination
differs while the local file is absent, it warns and leaves the destination untouched.

Stock-identical Omarchy files, monitor configuration, generated/themed files, and
Omarchy-installed first-run hooks remain unmanaged so Omarchy continues to own them.

Apply repository updates with `./install.sh`. Hyprland applies input changes
automatically; force a reload and validate it with:

```sh
hyprctl reload
hyprctl configerrors
```

The Omarchy shell hot-reloads `shell.json`; use `omarchy restart shell` to force a
reload. Apply XCompose changes with `omarchy restart xcompose`.

## Local machine overrides

Use local files for machine-specific customization:

- `~/.aliases.local`
- `~/.vimrc.bundles.local`
- `~/.vimrc.local`
- `~/.zshrc.local` — sourced last by `zshrc`, so it can override anything above; put
  secrets and per-host tool setup here.
- `~/.XCompose.local` — private XCompose rules included by the tracked Omarchy
  wrapper; it is never tracked or overwritten by this repository.

These are sourced conditionally if present.

Shell config under `zsh/configs/` (prompt, keybindings, history, aliases, …) is loaded
automatically by `zshrc` via `_load_settings`; drop a new `*.zsh` file in the right
subdirectory rather than editing `zshrc`. The top-level `aliases` file is loaded through
`zsh/configs/aliases.zsh`.

## Releases

This repo uses Conventional Commits + `semantic-release` for automated semantic versioning.

### Commit format

Use Conventional Commit types in commit subjects:

- `feat:` -> minor release
- `fix:` -> patch release
- `BREAKING CHANGE:` in body/footer (or `!`) -> major release
- `chore:`, `docs:`, `refactor:`, etc. -> usually no release unless configured otherwise

### Release flow

- Releases run automatically on pushes to `main` via GitHub Actions.
- `semantic-release` calculates the next version from commit history.
- It creates/updates `CHANGELOG.md`, creates a Git tag, and publishes a GitHub Release.

## Troubleshooting

### Neovim opens but your config/plugins are missing

Check these files exist and are linked:

```sh
ls -la ~/.vimrc ~/.vimrc.bundles ~/.config/nvim/init.vim
```

`~/.config/nvim/init.vim` should contain:

```vim
source ~/.vimrc
```

Then resync plugins:

```sh
nvim --headless -u ~/.vimrc.bundles "+PlugInstall --sync" +qa
```

### NERDTree icons show squares/garbled glyphs

Install a Nerd Font and set it in your terminal profile.

Example on macOS (Homebrew):

```sh
brew install --cask font-jetbrains-mono-nerd-font
```

This repo also has a fallback in [`vimrc.plugins`](vimrc.plugins):

- default: Nerd Font icons enabled
- set `DOTFILES_NERD_FONT=0` to force ASCII-safe arrows and disable devicons

### `:NERDTree` command not found

- Ensure `nerdtree` is enabled in [`vimrc.bundles`](vimrc.bundles).
- Run plugin sync (`PlugInstall`).
- Restart Neovim or run:

```vim
:source ~/.vimrc
```

### TypeScript LSP does not attach

- Confirm Neovim is 0.12+ and `typescript-language-server` is on Neovim's `PATH`:
  `zsh -lic 'nvim --version | head -n1; command -v typescript-language-server'`.
- Open a file under a pinned `ts_ls` root: the nearest package-manager
  lockfile or `.git` directory, with Neovim's process cwd as the fallback. Then
  run `:LspInfo`.
- `:checkhealth vim.lsp` reports Neovim LSP health. `:LspTypescriptSourceAction`
  and `:LspTypescriptGoToSourceDefinition` are only useful after `ts_ls` attaches.

### Tree-sitter parsers are missing

Run:

```sh
zsh -lic 'tree-sitter --version'
zsh -lic 'nvim --headless -u ~/.vimrc.bundles "+lua require(\"nvim-treesitter\").install({\"javascript\",\"jsdoc\",\"typescript\",\"tsx\",\"markdown\",\"markdown_inline\"}):wait(300000)" +qa'
```

### Prettier or ESLint does not run automatically

- Save-time Prettier requires a project-local executable at
  `node_modules/.bin/prettier`.
- Save-time ESLint requires both `node_modules/.bin/eslint` and a discoverable
  `eslint.config.*`, `.eslintrc*`, or `package.json` `eslintConfig`.
- `,fm` may fall back to global `prettier`; `,ll` may fall back to global `eslint`
  or report that local ESLint has no config.
- In untrusted checkouts, run `:DotfilesTypeScriptLintDisable` before saving.

### Herdr keybindings not applying

Ensure config is linked:

```sh
ln -s ~/dotfiles/herdr/config.toml ~/.config/herdr/config.toml
```

Reload:

```sh
herdr server reload-config
```

A prefix change may require restarting the server (`herdr server stop`, then
`herdr`) rather than reload alone.

If interactive SSH does not attach Herdr, confirm `herdr` is on PATH or at
`~/.local/bin/herdr`. Missing Herdr now leaves a plain shell instead of falling
back to tmux.

## Optional macOS bootstrap

`./mac` is a larger machine bootstrap for Homebrew and related tools.

Use it only if you want those opinionated system-level changes.
