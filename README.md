# Dotfiles

Personal dotfiles managed with [GNU Stow](https://www.gnu.org/software/stow/).

## Installation

```
curl -fsSL https://dotfiles.sogamo.so/install | bash
```

Safe to run multiple times. The bootstrap script is idempotent.

## Stow directory

Each folder under `stow/` is a stow package. Running `stow --target $HOME --restow <package>` symlinks its contents into `$HOME`.

```
stow/
  agents/                  # Shared AGENTS.md and Claude Code, Codex, and Grok entry points
  claude/                  # Claude Code settings, keybindings, and status line
  editorconfig/            # .editorconfig
  git/                     # .gitconfig, global .gitignore, SSH allowed signers
  herdr/                   # Third-party herdr plugin config and the pull request status scripts (herdr's own config is per OS)
  linux/                   # Omarchy-only configs (stowed only on Linux)
  macos/                   # macOS-only configs (stowed only on Darwin)
  mise/                    # mise config (node + ruby via latest); the macOS agents and tools are in macos/.config/mise/conf.d
  nvim/                    # Neovim plugin overrides
  ruby/                    # .gemrc, .irbrc, .default-gems
  ssh/                     # SSH client config
  zsh/                     # .zshrc, .zprofile, the zsh port of Omarchy's shell, supplement + per-tool aliases (macOS; bash twin lives in linux/)
```

### How it works

`bootstrap` runs two phases:

1. **OS setup** — dispatches by `uname -s`. Each OS's `all.sh` stows the packages (`install/dotfiles/stow.sh`) as soon as the tools it needs are installed.
2. **Dotfiles** (`install/dotfiles/all.sh`) — cross-platform setup for the agents, skills and herdr.

On macOS it then runs `dotfiles doctor` to list what's left to do by hand, and on both it drops into a fresh login shell — zsh on macOS, bash on Omarchy.

## Skills

Claude Code and Codex both read `<skills-dir>/<name>/SKILL.md`, so each skill is
linked into `~/.claude/skills` and `~/.codex/skills` from a single source and the
two agents stay in step by construction. Skills are deliberately not a stow
package: stow lands a package in one place, and these need two.

`install/dotfiles/skills.sh` handles three sources, in this order:

| Source | Holds | How |
| --- | --- | --- |
| `stubs/` in sogamoso/uidotsh-archive | The `ui`, `brand-kit` and `markup-from-image` stubs | linked |
| [sogamoso/skills](https://github.com/sogamoso/skills) | Personal skills | plugin, in Codex only: Claude Code syncs it from the claude.ai account |
| [sendasorg/cheque](https://github.com/sendasorg/cheque) | cheque: delivering approved Linear issues through Pstack | plugin, for the user in both agents |

All three are cloned over HTTPS (authenticated through `gh`), so an
unsigned-in GitHub CLI skips them with a warning rather than failing the run.
A plugin source is registered from its repo's https URL, not its checkout, so
each agent fetches its own copy and the skills land on a machine that cloned
nothing. Reading them needs no SSH agent. The clone is there because it's a repo to
work in, not because the plugin depends on it.

Antigravity reads none of those: `install/dotfiles/antigravity.sh` declares its
plugins by path in `~/.gemini/config/plugins.json`, which only Antigravity
reads, so nothing loads twice, and links that file into each T3 Code Antigravity
profile (matching T3's own `mcp_config.json` link). It gets sogamoso/skills from
its checkout and [pstack](https://github.com/cursor/plugins/tree/main/pstack)
from a sparse checkout of `cursor/plugins` in `~/.local/share/dotfiles/`, loaded
whole so `/poteto-mode` reaches its playbooks, `worker.md` and sibling
`principle-*` skills, which stay explicit-only. A generated `pstack-agents`
plugin carries `poteto-agent` without the Cursor model slug that makes
Antigravity skip it, plus a one-line rule pointing at our Antigravity harness
adapter (`pstack-antigravity.md`) so Cursor tool, model and path names map
cleanly without relying on a third-party fork. The four-hourly plugin update
pulls the checkout. cheque and the ui.sh stubs stay out: cheque supports Claude
Code and Codex only, and the stubs need the ui.sh MCP server, which isn't
registered in Antigravity.

A source that ships plugin manifests for **both** agents — `.claude-plugin/` and
`.agents/plugins/` — is installed as a plugin instead of linked. Plugins
namespace their skills and each agent updates them natively, which is strictly
better than symlinks. A source packaged for one agent only stays linked, so the
two agents don't end up calling the same skill by different names. The packaging
decides the mechanism, not a list in the script.

The ui.sh stubs live in the private archive repo, not here: they're what ui.sh's
installer scaffolds, and its license forbids redistributing that, so they can't
sit in this public repo. The same repo keeps dated snapshots of the full paid
skills in case the subscription lapses.

`skills.sh` switches between the two by itself. Each run makes an MCP handshake
with ui.sh using the license token (no skill is fetched). If ui.sh accepts it, the
stubs are linked and fetch the current skills. If it refuses it (HTTP 401 or 403,
meaning the subscription ended or the token changed), the archive's `restore.py`
builds offline copies from the latest snapshot into its `local/` folder and those
are linked instead, with a notification. Once ui.sh accepts the token again, the
next run deletes `local/` and goes back to the stubs. If access can't be checked
(no token yet, no network, ui.sh down), it keeps whichever is in place.
`uidotsh.sh` runs before `skills.sh` so the token exists for that check.

They stay linked deliberately, rather than packaged as a plugin. Their names collide with nothing, and
there is nothing to update — each is seven lines whose only job is to fetch the
real instructions over MCP. More to the point, ui.sh writes real `SKILL.md`
files into the skills directory itself, so these have to be locally
authoritative: linking lets a rerun reassert the checkout, where a plugin
fetched from a URL would leave the local file and the pushed one disagreeing.
Links remain the right route for anything locally owned and locally rewritten.

Both agents discover skills exactly one level deep, so every link is flat however
the source is organized — categories are free on the source side and invisible on
the agent side. Directories starting with `_` or `.` are scaffolding and are
ignored. Links this repo made and no longer produces are pruned, so renames and
deletions don't leave strays behind.

The three ui.sh skills are stubs that fetch their real instructions over MCP, so
they only work where `uidotsh.sh` has registered that server. It registers with
both agents; Codex reads the bearer token from `$UIDOTSH_TOKEN`, which the shell
supplements export from `~/.local/state/dotfiles/uidotsh.env`.

Codex started from ChatGPT.app inherits the launchd session environment rather
than a shell's, so on macOS the `com.sogamoso.uidotsh-token` agent republishes
the token there at login. That makes it readable by every GUI process in the
session via `launchctl getenv`, which is wider than the 0600 file it comes from —
fine for a personal ui.sh token, not a pattern to reuse for anything with a
larger blast radius.

## CLI

A `dotfiles` command is installed to `~/.local/bin/dotfiles` for day-to-day maintenance:

| Command | Action |
|---|---|
| `dotfiles update` | Pull, sync Brewfile, restow, reload services, update every installed mise tool (`mise up`, as `omarchy update` does), then run `dotfiles doctor`. Also runs daily at 10:30, followed by `mise prune` (which clears the old versions each upgrade leaves, keeping any still running or pinned by a project) and `dotfiles doctor`, from the `com.sogamoso.dotfiles-daily` agent (skipped on battery). That run only installs new Brewfile entries and leaves upgrades to brew autoupdate, which can ask for a password; a notification gives the result and opens the log at `/tmp/com.sogamoso.dotfiles-daily.log` |
| `dotfiles pull` | Fetch and fast-forward only (`git merge --ff-only`, never `git pull`'s rebase), refusing when local commits or a rewritten upstream are in the way |
| `dotfiles brew` | Sync Brewfile via `brew bundle`, keep brew autoupdate current |
| `dotfiles stow` | Re-stow all packages |
| `dotfiles reload` | Re-stow, ensure the per-machine git signing key and `allowed_signers`, reapply the git filters, merge Claude Code's settings (`claude-settings.sh`) and Grok's theme and auto mode (when installed), relink skills, move Omarchy's agent usage collectors to their pinned commit, reload SketchyBar, sync the AeroSpace gap and reload AeroSpace, restart a stale herdr server, relink the herdr plugins and integrations, save the other Macs as herdr machines, pick T3 Code's theme, pick the Herdr app's theme if it's open, rebuild Neovim.app, install any missing app Homebrew has no cask for |
| `dotfiles status` | Branch, ahead/behind, dirty files |
| `dotfiles doctor [--list \| <section>...]` | Check this machine's setup (cross-platform checks on Linux/Omarchy, plus macOS checks on Darwin) and print the fix for anything wrong. Pass `--list` to list section names or pass specific section names (e.g. `dotfiles doctor homebrew aerospace`) for a targeted check. Also runs at the end of bootstrap and of `dotfiles update` |
| `dotfiles omarchy-downstream-candidates` | Review what changed in Omarchy since the last review and which of it to port, in a session with the default agent (`dotfiles agent`), following the `omarchy-downstream` skill in `.agents/skills/`. `--list` prints the raw changes: new and removed key bindings, commits touching what the macOS side ports, files added or removed outside the areas set aside as Linux-only, new migrations that mention something used here, other commits whose title mentions something used here, any Omarchy area not yet classified as ported or skipped, and any listed area Omarchy no longer has. `--classification` prints only those last two checks, and exits 1 when either finds something. `--mark-reviewed` records the review in `.omarchy-reviewed` |
| `dotfiles agent [<name> \| run [--pick] [--prompt <text>]]` | Show or set the default coding agent, like Omarchy's `omarchy default agent`, with the same names (`gemini` picks Antigravity, `cursor` the Cursor CLI). `run` launches it with Omarchy's flags for that agent, as the `a` alias does; `--pick` asks for one when none is set, which is how `Option + Shift + Ctrl + A` opens it. The herdr layouts use it when no agent is given |
| `dotfiles aerospace {restart \| upgrade \| snapshot \| restore}` | Save or restore window placements and workspace focus. Restart and upgrade use the last good snapshot if AeroSpace hangs, then flatten and balance each workspace. Upgrade temporarily unpins the AeroSpace cask and pins it again afterwards |
| `dotfiles edit` | Open the repo in `$VISUAL` |
| `dotfiles refresh-config <path>` | Replace a config the install copied into `~/.config`, such as `btop/btop.conf`, with the repo's current version from `config/`, as Omarchy's `omarchy-refresh-config` does. Those copies belong to their app after the first install, so a change to the repo's version reaches a Mac only through this. Backs up the existing copy as `<file>.bak.<timestamp>` and shows the difference |

Set `$DOTFILES` to override the repo location (default: `~/Work/sogamoso/dotfiles`). Work lives in `~/Work`, as on Omarchy, with `~/Work/tries` for `try`.

The `com.sogamoso.aerospace-watch` LaunchAgent checks AeroSpace every 15 seconds
while the screen is unlocked, refreshing the full window layout once a minute
and probing liveness lightly in between. It restarts AeroSpace after an
unexpected exit or two consecutive 3-second timeouts from the same process. Before recovering a hang, it saves a process
sample in `$TMPDIR/dotfiles-aerospace/last-hang.txt`. Automatic recovery pauses
after three attempts in five minutes. Run `dotfiles aerospace restart` to
recover manually.

### Dotfiles setup

The dotfiles setup (`install/dotfiles/all.sh`) runs these scripts in order:

| Script | What it does |
|--------|-------------|
| `hushlogin.sh` | Suppresses "Last login" terminal message |
| `git-signing.sh` | Generates a per-machine passphrase-less SSH signing key (`~/.ssh/id_ed25519_git_signing`), sets `gh` `git_protocol` to `https`, registers the signing key on GitHub via `gh` (signing in when run interactively, with `admin:ssh_signing_key` and the token kept in `~/.config/gh/hosts.yml` rather than the keychain, which SSH sessions can't open), and builds `~/.local/state/dotfiles/allowed_signers` from historical keys plus every GitHub signing key |
| `coderabbit.sh` | Configures git filter to strip Coderabbit config from `.gitconfig` |
| `aerospace-gap.sh` | Configures git filter to pin the sketchybar-rewritten `outer.top` gap |
| `claude-code.sh` | Seeds/merges `~/.claude/settings.json` from `config/claude/settings.json`, installs Claude Code marketplaces and plugins, and configures claude-hud |
| `codex.sh` | Makes auto-review Codex's default approval mode in `~/.codex/config.toml`, and installs the third-party Codex marketplaces and plugins |
| `opencode.sh` | Sets OpenCode to follow the terminal theme and leave updates to mise, as Omarchy does, without stowing a config that holds secrets |
| `grok.sh` | Sets Grok to follow the terminal theme, and its default permission mode to auto, in `~/.grok/config.toml`, and leaves the rest of that file to Grok |
| `github.sh` | Registers the official [GitHub MCP server](https://github.com/github/github-mcp-server) (`github-mcp-server stdio`, wrapped by `~/.config/agents/github-mcp.sh` so it reads `gh`'s token at launch with no secret in any MCP config) with Claude Code, Codex, Grok, Antigravity, Gemini CLI, OpenCode and Cursor. `dotfiles reload` runs it too |
| `granola.sh` | Registers the [Granola](https://granola.ai) MCP server with Claude Code, Codex, Grok and Antigravity; sign in once per machine from each agent (`/mcp` in Claude Code, `codex mcp login granola`, `grok mcp login granola`). `dotfiles reload` runs it too |
| `vercel.sh` | Registers the [Vercel](https://vercel.com/docs/agent-resources/vercel-mcp) MCP server (`https://mcp.vercel.com`) with Codex, Grok, Antigravity, Gemini CLI, OpenCode and Cursor (Claude Code uses the synced `claude.ai Vercel` connector); sign in once per machine per agent (`codex mcp login vercel`, `grok mcp login vercel`, `/mcp` in Gemini CLI). `dotfiles reload` runs it too |
| `linear.sh` | Registers the [Linear](https://linear.app/docs/mcp) MCP server (`https://mcp.linear.app/mcp`) with Codex, Grok, Antigravity, Gemini CLI, OpenCode and Cursor (Claude Code uses the synced `claude.ai Linear` connector); sign in once per machine per agent (`codex mcp login linear`, `grok mcp login linear`, `/mcp` in Gemini CLI, `opencode mcp auth linear`). `dotfiles reload` runs it too |
| `figma.sh` | Registers the [Figma](https://developers.figma.com/docs/figma-mcp-server/) MCP server (`https://mcp.figma.com/mcp`) with Figma-allowlisted coding agents: Codex, Gemini CLI and Cursor (Claude Code uses the synced `claude.ai Figma` connector; unlisted clients like T3 Code, Grok, Antigravity and OpenCode are skipped because Figma's OAuth DCR allowlist rejects them); sign in once per machine per agent (`codex mcp login figma`, `/mcp` in Gemini CLI). `dotfiles reload` runs it too |
| `posthog.sh` | Registers the [PostHog](https://posthog.com/docs/model-context-protocol) MCP server (`https://mcp.posthog.com/mcp`) with Codex, Grok, Antigravity, Gemini CLI, OpenCode and Cursor (Claude Code uses the synced `claude.ai PostHog` connector); sign in once per machine per agent (`codex mcp login posthog`, `grok mcp login posthog`, `opencode mcp auth posthog`, `/mcp` in Gemini CLI). `dotfiles reload` runs it too |
| `privacy.sh` | Turns off telemetry kept in a tool's own config: Homebrew analytics, Codex's `[analytics]`, and Antigravity's feedback survey. The environment opt-outs (Vercel CLI, GitHub CLI, Next.js, Homebrew, Claude Code's survey and error reporting) are in the shell supplements, `uidotsh-launchenv.sh` and `config/claude/settings.json`. `dotfiles reload` runs it too |
| `agents-retired.sh` | Removes the plugins, marketplaces and MCP servers retired from each coding agent, so every machine drops them on its next `dotfiles reload` as well as at bootstrap |
| `uidotsh.sh` | Registers the [ui.sh](https://ui.sh) MCP server with Claude Code and Codex, and caches its token where the shells can export it |
| `skills.sh` | Installs the agent skills, as plugins where a source is packaged for them and linked into `~/.claude/skills` and `~/.codex/skills` otherwise — see [Skills](#skills) |
| `herdr-plugins.sh` | Installs the pinned third-party herdr plugins and links the ones in `herdr-plugins/` — see [herdr plugins](#herdr-plugins) |
| `herdr-integrations.sh` | Installs herdr's integrations for Claude Code, Codex, Cursor and Grok, so a restart resumes their conversations; `dotfiles agent integrate` runs it for the agents mise just installed — see [herdr plugins](#herdr-plugins) |
| `t3-code.sh` | Installs [T3 Code](#t3-code) the way Omarchy does, plus its standalone `t3` CLI and background service on every host |
| `herdr-machines.sh` | Saves the other Macs (the mini, the M5 and M3 MacBooks) as herdr machines on every host, so their workspaces and agents show in the same herdr window, and in the Herdr app's core too where the app is installed, so its sidebar shows them as well |

## Cross-platform design

The stow packages under `stow/` are cross-platform by default.

Two patterns keep configs portable:

- **Git**: `.gitconfig` uses `[include] path = ~/.config/git/config.macos`. Git silently ignores the include if the file doesn't exist (i.e. on Linux).
- **Shell**: `supplement.zsh` conditionally sources `supplement.macos.zsh` only if the file is readable. On Linux, the macOS stow package won't be installed so the file won't exist.
- **Shells differ by OS**: macOS runs zsh, Omarchy runs bash. The `zsh` package is stowed only on Darwin; its bash counterpart ships in the `linux` package. See AGENTS.md for the rule that keeps the two in sync.

### macOS

Heavily inspired by [Omarchy](https://github.com/basecamp/omarchy), with its shell, tmux and starship configs ported from Omarchy's own: zsh files in `stow/zsh/.config/zsh/omarchy/` mirror its `default/bash`. Works on a fresh macOS install with no prior tooling. The installer bootstraps everything from scratch — editor, packages, and dotfile symlinks.

The macOS setup (`install/macos/all.sh`) runs these scripts in order:

| Script | What it does |
|--------|-------------|
| `xcode.sh` | Checks for Xcode Command Line Tools, opens installer if missing, then exits for rerun after install |
| `lazyvim.sh` | Installs the [LazyVim](https://www.lazyvim.org) starter into `~/.config/nvim` if missing, before stow links the repo's plugins into it |
| `security.sh` | Turns off Remote Login (SSH goes through Tailscale SSH), hardens sshd, enables the firewall |
| `brew.sh` | Installs all packages from `Brewfile` |
| `onepassword.sh` | Opens 1Password for sign-in and SSH agent setup |
| `../dotfiles/stow.sh` | Stows the cross-platform packages plus `zsh` and `macos` into `$HOME` |
| `~/.config/dotfiles/firewall.sh` | Lets the current `tailscaled` and `mosh-server` through the macOS firewall and restarts a `tailscaled` left on an old binary. Upgrades re-block them, so `--install` adds a root LaunchDaemon (`com.sogamoso.firewall-sync`) that does this after every Homebrew upgrade, running a root-owned copy from `/usr/local/libexec/dotfiles`. A daily user-level `--check` (`com.sogamoso.firewall-check`) notifies if that ever fails |
| `preferences.sh` | macOS system defaults: dark mode, scrolling not natural, 24-hour clock, key repeat, the system keyboard shortcuts, an auto-hidden menu bar with trimmed controls, an emptied Dock on the right that auto-hides, a screen saver after 5 minutes with an immediate password, display sleep after 30. Laptops wake at 08:00 on weekdays and get the work-hours agents (kept awake during work hours, put to sleep at 19:00 on weekdays if idle); the Mac mini never sleeps and restarts after a power failure. It quits and reopens CleanShot, LanguageTool and Superwhisper to write their settings (Superwhisper also gets Filesync, so modes and vocabulary follow the license between Macs), then loads the LaunchAgents |
| `pwas.sh` | Opens the Chrome PWAs not yet installed, listed in `install/lib/pwas.sh` (Audible, Gmail, Google Calendar, Grok, X) |
| `mailto.sh` | Builds the Gmail `mailto:` handler and sets it as the system default |
| `sketchybar.sh` | Configures SketchyBar status bar |
| `tailscale.sh` | Starts Tailscale and turns on Tailscale SSH, waiting up to 5 minutes for the browser sign-in on a new machine |
| `aerospace.sh` | Starts AeroSpace on the first bootstrap, and prints the workspace layout |
| `raycast.sh` | Launches Raycast and lists the settings to make by hand: the launcher hotkey and the script command directory |
| `neovim.sh` | Builds `~/Applications/Neovim.app`, which opens files in Neovim in a new Rex tab, and makes it the default for text and code file types (via `duti`) |
| `terminal.sh` | Has Ghostty run double-clicked `.command` and `.tool` scripts and Unix executables, which open in Terminal.app otherwise (via `duti`). Rex is the default terminal, but it opens a script it's handed without running it, so this stays Ghostty's. `.sh` files stay with Neovim, and `ssh://` and `x-man-page://` links with Terminal.app, since Ghostty doesn't take them |
| `herdr-app.sh` | Finishes the [Herdr app](#herdr-app) the Brewfile's cask installs: herdr-core through Herdr's own installer when there's none, the settings the terminal herdr and Ghostty already answer (telemetry off, sounds off, dark appearance, Ghostty's font), then the Tokyo Night theme picked through the running app, which bootstrap opens first |
| `apps.sh` | Installs apps Homebrew has no cask for (Wabi, Hark, Rex, Cue), checking the download's Developer ID |
| `rex.sh` | Gives Rex Ghostty's look: the Tokyo Night theme from `config/rex/tokyo-night.json` and JetBrains Mono Nerd Font, written to its preferences. Waits until Rex has been opened once, since `dotfiles reload` runs it again, and leaves Rex alone if its preferences aren't in the form it expects. With Rex open it also reloads the config, applies `look.lua`'s settings and loads the [Rex threads](#rex-threads) watcher |
| `login-items.sh` | Adds the apps in `install/lib/login-items.sh` to the login items, leaving any others alone |
| `manual_steps.sh` | Opens the manual setup guide, first run only |

#### Workspace layout

| Workspace | Purpose | Apps |
|---|---|---|
| 1 | Browse | Chrome |
| 2 | Dev | Rex |
| 3 | Chat | Slack, WhatsApp, Discord |
| 4 | Mail & calendar | Gmail, Google Calendar |
| 5 | AI | Claude, ChatGPT, Grok |
| 6 | Fizzy | Fizzy |
| 7–9 | Misc | Anything |
| 10 | Scratchpad | Temporary windows (`Option + S`) |

#### Status bar

SketchyBar, configured in [`stow/macos/.config/sketchybar/`](stow/macos/.config/sketchybar/). The left side holds the launcher anchor and workspace indicators, the right side holds status items. Several stay hidden until they have something to report, so the bar is quiet when everything is normal.

Move the pointer to the top edge to reveal the macOS menu bar. SketchyBar hides until the menu closes, keeping its item windows intact. Full screen desktop keeps the bar hidden until you toggle it off.

| Item | Shows | Visible |
|---|---|---|
| Workspaces 1–9 | Focused workspace; click to switch, scroll to step through them as Option + Tab does | Always |
| Clock | Date and time (centered when an external display is attached); click opens Google Calendar, right-click switches format | Always |
| Weather | Conditions and temperature from wttr.in, beside the clock; click opens the forecast, right-click notifies the full reading, middle-click refreshes | Once a fetch succeeds |
| CPU, Wi-Fi | System state | Always |
| Bluetooth | Off, or a device connected | Unless it's on with nothing connected |
| Input source | Active keyboard layout; click switches it | While more than one is enabled |
| Volume | Output volume; click opens Sound settings, right-click mutes, scroll changes it | Always |
| Battery | Charge, plus time remaining under 20%; click opens Battery settings, right-click toggles the percentage | While discharging or charging |
| Mic | Microphone is muted; click toggles | While muted |
| Timers | A Raycast timer is running or ringing, with the count when there are several; click opens Manage Timers | While one runs |
| Stay awake | A caffeinate assertion is held (workhours or manual) | While held |
| Agents | Usage for every agent Omarchy's own collectors cover, run from a pinned Omarchy checkout (Claude Code, Codex, Cursor and Grok here), plus Gemini CLI (signed in with Google; an API key shows with no meters); the icon turns red once any limit reaches 90%. Click shows what today's and the week's tokens add up to, then each agent's plan, limits, balance and time until reset; right-click starts Claude Code in `~/Work` with auto-approval, middle-click checks again | Always |
| Dotfiles update | Commits behind origin; click runs `dotfiles update` | While behind |

#### Hotkeys

Follows [Omarchy](https://github.com/basecamp/omarchy)'s Hyprland keybinding model on macOS.

| Physical key | macOS sends | Role | Omarchy equivalent |
|---|---|---|---|
| Option | Alt/Option | Window management | Super |
| Command | Cmd | App shortcuts + tmux | Alt |

##### Cheatsheets

Each opens in a window of its own over whatever is on screen, whatever app has focus: the arrows scroll it, `/` searches, and `Esc` closes it. It's a small Ghostty window, floated and centred by AeroSpace. tmux's has no hotkey, since Rex took its chord; run Cheatsheet - tmux from Raycast's search. Every cheatsheet is also a Raycast script command, for finding one by name.

| Hotkey | Cheatsheet |
|---|---|
| `Option + K` | Hotkeys |
| `Option + Cmd + K` | Rex |
| `Option + Ctrl + K` | herdr |
| `Option + Shift + K` | Neovim |
| `Option + Ctrl + Shift + K` | Zed |

##### Navigating

| Hotkey | Action |
|---|---|
| `Option + Space` | Raycast launcher |
| `Option + Escape` | Apple menu |
| `Option + 1-9` | Switch to workspace 1–9 |
| `Option + S` | Switch to scratchpad (workspace 10) |
| `Option + Tab` | Next workspace |
| `Option + Shift + Tab` | Previous workspace |
| `Option + Ctrl + Tab` | Switch to former workspace |
| `Option + arrows` | Focus window left/right/up/down |
| `Option + Ctrl + arrows` | Swap window with its neighbour |
| `Option + Ctrl + Shift + arrows` | Move window to the monitor in that direction |
| `Option + Shift + 1-9` | Move window to workspace and follow |
| `Option + Shift + S` | Move window to scratchpad (workspace 10) and follow |
| `Option + Shift + Cmd + 1-9` | Move window to workspace without following |
| `Option + Shift + Cmd + S` | Move window to scratchpad without following |
| `Option + W` | Close focused window |
| `Option + Q` | Close focused window (second chord, as in Omarchy) |
| `Option + M` | Minimize window to the Dock |
| `Ctrl + Cmd + Del` | Close all windows, jump to workspace 1. Del is forward delete: `Fn + Delete` on a Mac keyboard |
| `Option + F` | Full screen (macOS native: hides the bar, own Space). Window keys pressed while in it leave full screen first, then act |
| `Option + Cmd + F` | Full width: fill the workspace, keep the bar |
| `Option + Ctrl + Cmd + F` | Full screen desktop: hide the bar and drop window gaps (toggle) |
| `Option + T` | Toggle floating/tiling |
| `Option + O` | Pop window out: float, centre and pin it to every workspace (toggle). 1Password and Granola are always pinned |
| `Option + J` | Toggle split direction |
| `Option + L` | Toggle layout |
| `Option + Cmd + L` | Toggle layout (Omarchy's reverse cycle; same toggle with two layouts) |
| `Option + - / =` | Resize width |
| `Option + Shift + - / =` | Resize height |
| `Option + B` | Balance window sizes |

##### Launching apps

| Hotkey | Action |
|---|---|
| `Option + Enter` | Open or focus Rex |
| `Option + Grave` | Quick terminal: Ghostty's drop-down console, under Esc (toggle). A fresh console starts the default agent (`dotfiles agent`) in `~/Work`, as Omarchy's Quake console does; when the agent exits the console closes, and the next toggle starts another |
| `Option + Shift + Enter` | New Chrome window |
| `Option + Shift + N` | Neovim in a new Rex tab |
| `Option + Shift + C` | Open Google Calendar |
| `Option + Shift + E` | Open Gmail |
| `Option + Shift + G` | Open WhatsApp |
| `Option + Shift + M` | Open Spotify |
| `Option + Shift + O` | Open Obsidian |
| `Option + Shift + F` | Open Finder |
| `Option + Shift + /` | 1Password Quick Access (1Password's own shortcut, set in its settings) |
| `Option + Shift + A` | Open Claude |
| `Option + Shift + Y` | Open YouTube in Chrome |
| `Option + P` | Pop the playing video out into picture-in-picture, or put it back (Chrome's Picture-in-Picture extension, set to global in its shortcuts) |
| `Option + Shift + B` | New Chrome window |
| `Option + Shift + W` | Open Typora |
| `Option + Shift + X` | Open X |
| `Option + Shift + Q` | Calculator |
| `Option + Shift + Cmd + X` | New X post |
| `Option + Shift + Cmd + A` | Open ChatGPT |
| `Option + Shift + Cmd + B` | Chrome incognito |
| `Option + Shift + Ctrl + A` | Default coding agent in a new Rex tab, from `~/Work`; asks for one if none is set |
| `Option + Cmd + Enter` | tmux session in a new Rex tab |

##### System controls

| Hotkey | Action |
|---|---|
| `Option + Ctrl + L` | Lock screen |
| `Option + Ctrl + A` | Sound preferences |
| `Option + Ctrl + B` | Bluetooth preferences |
| `Option + Ctrl + N` | Wi-Fi preferences |
| `Option + Ctrl + D` | Displays preferences |
| `Option + Ctrl + P` | Battery preferences (Energy on a desktop Mac) |
| `Option + Shift + T` | btop in a new Rex tab |
| `Option + Ctrl + S` | LocalSend: share files with Omarchy and phones |
| `Option + Ctrl + V` | Clipboard history (Raycast) |
| `Option + Ctrl + E` | Emoji picker (Raycast) |
| `Option + Ctrl + Cmd + D` | My Schedule (Raycast) |
| `Right ⌘` | Dictation: hold to talk (Granola Voice Typing, needs a connection) |
| `Cmd + Space` | Dictation: hands-free, press to start and again to stop (Granola; Omarchy: Alt + Space) |
| `Option + Ctrl + X` | Offline dictation: start and stop (Superwhisper, local models; open it first, it isn't a login item) |
| `Option + I` | Switch input language |
| `Option + Shift + I` | Switch input language back |
| `Mic Mute (F18)` | Toggle microphone mute (Lofree mic-mute key; dead on built-in keyboard) |

##### Status notifications

| Hotkey | Action |
|---|---|
| `Option + Ctrl + Cmd + T` | Time, date, ISO week (notification) |
| `Option + Ctrl + Cmd + B` | Battery level + state (notification) |
| `Option + Ctrl + Cmd + W` | Weather from wttr.in (notification) |
| `Option + Ctrl + Cmd + E` | World clock: Panama City, Tegucigalpa, Mexico City, San Francisco, New York (notification) |

##### Secure Input

While macOS Secure Input is active no other app can read key events, so every
AeroSpace hotkey goes dead and AeroSpace shows its "cannot respond to keyboard
shortcuts" panel. Run **Secure Input** from Raycast (or
`~/.config/dotfiles/secure-input.sh` in a terminal) to name the app holding it
— usually a focused password field, Terminal's Secure Keyboard Entry, or the
lock screen. Quitting or defocusing that app is the only fix; nothing can
release it from outside.

It has no hotkey on purpose: AeroSpace reads keys through an event tap, which
is exactly what Secure Input blocks, so a binding would be dead when needed.
The Raycast launcher still opens, because Raycast registers `Option + Space`
itself rather than through AeroSpace.

| Hotkey | Action |
|---|---|
| `Raycast → Secure Input` | Name the app holding Secure Input |

##### Capture

| Hotkey | Action |
|---|---|
| `Option + Ctrl + C` | CleanShot all-in-one |
| `Cmd + Shift + 3` | CleanShot capture fullscreen |
| `Cmd + Shift + 4` | CleanShot capture area |
| `Cmd + Shift + 5` | CleanShot all-in-one |
| `Cmd + Shift + 6` | CleanShot OCR text extraction |

##### Reminders

Omarchy's reminders, as timers from Raycast's Timers extension (ThatNerd). A timer rings until dismissed.

| Hotkey | Action |
|---|---|
| `Option + Ctrl + R` | Start a timer (asks for the duration and a name) |
| `Option + Ctrl + Cmd + R` | Manage timers: list, rename, stop |
| `Option + Ctrl + Shift + R` | Dismiss a ringing timer |

##### Notifications

| Hotkey | Action |
|---|---|
| `Option + ,` | Toggle Notification Center |
| `Option + Shift + Cmd + ,` | Toggle Notification Center |
| `Option + Ctrl + ,` | Toggle Do Not Disturb |

##### Ghostty

| Hotkey | Action |
|---|---|
| `Cmd + T` | New window |
| `Ctrl + Shift + E` | Split down |
| `Ctrl + Shift + O` | Split right |
| `Ctrl + Shift + T` | New tab |
| `Ctrl + Shift + 1-9` | Go to tab 1–9 |
| `Ctrl + Shift + Left/Right` | Previous / next tab |
| `Ctrl + Cmd + arrows` | Navigate tmux panes |
| `Ctrl + Cmd + Shift + arrows` | Resize tmux panes |

#### Rex

The default terminal: [Rex](https://www.superlogical.com/rex), Superlogical's terminal and session multiplexer, set up to work like herdr and to handle agent threads the way T3 Code does. The config is Lua, in [`stow/macos/.config/rex/`](stow/macos/.config/rex): `keys.lua` carries herdr's keymap, `threads.lua` the thread actions, `look.lua` the app settings and `watch.lua` the background watcher. Rex doesn't watch the file: `rex config reload` picks up a change, and `rex keymap` shows what each key does and which line bound it. Every action below is also in Rex's command palette (`Cmd + Shift + P`) under Agents or Layouts.

The keys are herdr's: the same `Ctrl + Space` prefix and the same direct `Command` chords, so a key means the same in Rex as in herdr in Ghostty. Four of them replace Rex defaults. `Cmd + Left/Right` no longer go to the start and end of the line (`Ctrl + A / E` still do). `Cmd + Up/Down` no longer jump between prompts, which moves to `Option + Cmd + Up/Down`, so those two no longer focus the pane above or below (`Ctrl + Cmd + arrows` do). `Cmd + Shift + Left/Right` no longer split left and right (`Cmd + D` still splits right). AeroSpace takes two Rex defaults before Rex sees them, `Option + Cmd + Enter` (float pane) and `Option + Cmd + F` (tab filter), so both moved behind the prefix. `Cmd + 1-9` keep Rex's tabs, as in the Herdr app.

| Hotkey | Action |
|---|---|
| `prefix + v / -` | Split pane right / down |
| `Ctrl + Cmd + arrows` | Focus pane |
| `Ctrl + Cmd + Shift + arrows` | Resize pane |
| `prefix + z / x` | Zoom / close pane |
| `prefix + r` | Resize mode: arrows or `h j k l`, `Enter` leaves |
| `prefix + [` | Copy mode (`v` select, `y` copy) |
| `prefix + c` | New tab |
| `prefix + 1-9`, `Cmd + 1-9` | Switch tab |
| `Cmd + Left/Right` | Previous / next tab (also `prefix + p / n`) |
| `Cmd + Shift + Left/Right` | Move tab left / right |
| `Cmd + Up/Down` | Previous / next session (`prefix + Shift + P/N`) |
| `prefix + Shift + 1-9` | Switch to session 1–9 |
| `Option + Cmd + Up/Down` | Previous / next prompt |
| `prefix + w / b` | Session picker / toggle sidebar |
| `prefix + Shift + F` | Float pane |
| `prefix + /` | Filter tabs |
| `prefix + ?` | Command palette |
| `prefix + Ctrl + Space` | Send `Ctrl + Space` to the terminal |

The rest are Rex's own defaults, from its [Mac Actions reference](https://www.superlogical.com/rex/docs/reference/mac-actions).

##### Sessions and tabs

| Hotkey | Action |
|---|---|
| `Cmd + Shift + P` | Command palette |
| `Cmd + N` | New session |
| `Option + Cmd + N` | New session on another host |
| `Cmd + K` | Change session |
| `Cmd + Shift + T` | Reopen what was just closed |
| `Cmd + T` | New tab |
| `Option + Cmd + W` | Close tab |
| `Cmd + 1-9` | Go to tab |
| `Cmd + Shift + [ / ]` | Previous / next tab |
| `Ctrl + Shift + Up/Down` | Move tab backward / forward |
| `Option + Cmd + U` | Mark tab as unread |
| `Cmd + Shift + N` | New window |

##### Panes

| Hotkey | Action |
|---|---|
| `Cmd + D` | Split right |
| `Cmd + Shift + D` | Split down |
| `Cmd + Shift + Up/Down` | Split up / down |
| `Cmd + Enter` | Split where it fits best |
| `Option + Cmd + Left/Right` | Focus pane left / right |
| `Cmd + [ / ]` | Previous / next pane |
| `Option + Cmd + [ / ]` | Navigate back / forward |
| `Option + Cmd + Shift + arrows` | Move pane |
| `Cmd + Shift + Enter` | Zoom pane |
| `Cmd + W` | Close pane |
| `Cmd + P` | Go to anything |
| `Cmd + Shift + G` | Go to directory |
| `Ctrl + Cmd + I` | Insert a path |
| `Cmd + Y` | Quick Look |

##### Scrollback and copy mode

| Hotkey | Action |
|---|---|
| `Cmd + Home/End` | Scroll to top / bottom |
| `Cmd + F` | Find (`Cmd + G` next) |
| `Cmd + Shift + C` | Copy mode (`v` select, `y` copy, `/` search, `q` quit) |

##### View

| Hotkey | Action |
|---|---|
| `Cmd + /` | Toggle sidebar |
| `Cmd + .` | Toggle activity |
| `Cmd + = / - / 0` | Font size up / down / reset |
| `Cmd + Shift + S` | Toggle toolbar layout |
| `Ctrl + Cmd + F` | Full screen |
| `Cmd + ,` | Settings |

##### Rex threads

A thread is an agent in a session of its own, named after its branch. Rex shows each agent's state (working, blocked, done, failed) on its tab, in the activity view and in the Dock badge, and brings Claude Code and Codex conversations back after a restart through its own resume rules. Each thread's provider, branch, worktree and link are kept in `~/.local/state/dotfiles/rex/threads.json`. When a thread's agent exits cleanly, its tab closes, diff and terminal with it; a fork's or handoff's tab goes the same way. The thread's last tab keeps its diff and terminal instead, and the thread is settled, so Finish can still remove the worktree. An agent that exits with an error leaves its tab open on the message.

In more detail: a new thread asks for the provider, model, effort and fast mode (the last choices first), an optional GitHub or Linear link and a task, then opens a new worktree off `origin/main`, or this checkout, in the review layout. From a link, a pull request keeps its own branch and an issue names one. Continuing forks the conversation (Claude Code, Codex) or hands its transcript to another provider, in a new tab beside it. Go to the agent waiting on you picks blocked agents first, then finished ones. Open finds the branch's own pull request when nothing is linked. Providers shows whether each is signed in and how much of its limits is used, and picking one opens a tab that signs it in. Settling puts a check in front of the session's name, moves it to the bottom and folds it. A snoozed agent is sent `continue` when its limit resets. Finish asks first, then deletes the branch, removes the worktree and closes the session. In resize mode, `Shift` takes bigger steps, `=` balances the panes, and `Escape` leaves too.

| Hotkey | Action |
|---|---|
| `prefix + Shift + A` | New thread: pick provider, model, link and task |
| `prefix + a` | New thread, last choices, nothing asked (`hrw`) |
| `prefix + u` | New thread from a pull request or issue link |
| `prefix + k` | Continue a thread: fork it or hand it over |
| `prefix + m` | Switch this agent's provider, in a new tab |
| `prefix + l` | Link an issue or pull request to this thread |
| `prefix + Shift + B` | Open the linked issue or pull request |
| `prefix + g` | Go to an agent, from every session |
| `prefix + o` | Go to the agent waiting on you |
| `prefix + .` | Providers: sign-in, usage and limits |
| `prefix + s` | Settle: mark done, move to the bottom, fold |
| `prefix + Shift + S` | Snooze until the limit resets, then continue |
| `prefix + f` | Finish: remove branch, worktree, session (`hrd`) |

The questions are [gum](https://github.com/charmbracelet/gum) menus, the same prompts Omarchy's scripts use, in a floating pane over the tab the key was pressed in: [`bin/thread`](stow/macos/.config/rex/bin/thread) asks, then runs the action with the answers as arguments. `Escape` closes the menu at any question. The actions themselves ask nothing, so the same thing can be scripted without the menu, as in `rex do dotfiles_new_agent provider=claude model=sonnet effort=low dir=$PWD`; reached from a key or the palette without its answers, an action opens its menu instead. The result, such as the new thread's session, opens in the app whose key opened the menu, or in this Mac's app when a script ran the action.

Model and effort are passed as each CLI takes them (`--model` and `--effort` for Claude Code, `-m` and `model_reasoning_effort` for Codex), and Codex's models come from its own cache, so the list stays current. Fast mode is `fastMode` in Claude Code's settings and the `priority` service tier in Codex. Claude Code's own suggested next prompt is its `promptSuggestionEnabled` setting. Worktrees go where herdr and tmux put theirs, under `~/.herdr/worktrees`, and get the herdr worktrees plugin's setup: mise trusted and the main checkout's env files copied in.

The layouts herdr's shell functions build are actions here: Review Layout Here (`hrl`: agent in the left 60%, hunk in the top 60% of the right side, a terminal below) and Dev Layout Here (`hdl`: editor, agent in a 30% column, terminal strip along the bottom), each around the focused pane, from the palette or `rex do dotfiles_review_layout`.

`watch.lua` runs from the `com.sogamoso.rex-watch` LaunchAgent and does what needs a clock. An agent stopped by a usage limit is snoozed: its tab shows `zz` and the time the limit resets, read from Omarchy's usage collectors, and at that time it's sent `continue`. Claude Code agents that say they'll continue on their own are left to it, and a woken agent is only snoozed again once it reports another stop. Every five minutes a thread whose branch's pull request has merged is settled. With Rex closed the watcher exits and launchd starts it again a minute later.

`look.lua` sets the app's look closer to herdr's: tabs down the left like herdr's sidebar, compact panes with headers on hover, inactive panes dimmed, sounds off, and a hint for the key after the prefix. They're app settings rather than config, so `install/macos/rex.sh` applies them when Rex is open, and Apply Dotfiles Look does it from the palette.

#### tmux

Prefix is `Ctrl + Space`.

| Hotkey | Action |
|---|---|
| `prefix + h / v` | Split horizontal / vertical |
| `prefix + x / k` | Kill pane / window |
| `prefix + c` | New window |
| `prefix + r / R` | Rename window / session |
| `prefix + [` | Copy mode (`v` select, `y` copy) |
| `Cmd + 1-9` | Switch window |
| `Cmd + Left/Right` | Previous / next window |
| `Cmd + Up/Down` | Previous / next session |

##### tmux layouts

Shell functions that build a whole tmux layout in one command. They run inside a tmux pane. The `td*` and `tsl` ones are Omarchy's, from the port in [`stow/zsh/.config/zsh/omarchy/fns/tmux.zsh`](stow/zsh/.config/zsh/omarchy/fns/tmux.zsh). The `tr*` ones are the tmux twins of the herdr review layouts, from the same [`layouts.zsh`](stow/zsh/.config/zsh/aliases/layouts.zsh).

| Command | Layout |
|---|---|
| `tdl <agent> [<agent2>]` | Editor left, agent in a 30% column right, terminal strip along the bottom; a second agent splits the agent column. `ic`, `ix` and `icx` start it with OpenCode, Claude Code, or both |
| `tds` | 2×2: editor, hunk diff watch, terminal, opencode |
| `tdlm <agent> [<agent2>]` | One `tdl` window per subdirectory of the current directory, with the session renamed after it; the current window takes the first |
| `tsl <count> <command>` | Tile into a grid and run the same command in every pane |
| `trl [<agent>]` | Review layout: agent in the left 60%, hunk diff watch in the top 60% of the right side, terminal below it |
| `trlm [<agent>]` | One window per subdirectory, each running `trl`; the current window takes the first |
| `trw [<name>] [<agent>] [<task>]` | New agent on its own worktree off `origin/main`, in a new window running `trl`, with branches named and tasks passed as in `hrw`. Checkouts go under `~/.herdr/worktrees`, where herdr would put them |
| `trd` | Finish the agent in this window: confirm, delete its branch, remove its worktree and close the window |

#### herdr

Agent multiplexer. Prefix is `Ctrl + Space`; the Command-key chords replicate the tmux-style navigation (`Cmd + arrows` for tabs and workspaces), except `Cmd + digits`, which jump to agents. Config lives in [`stow/macos/.config/herdr/config.toml`](stow/macos/.config/herdr/config.toml).

| Hotkey | Action |
|---|---|
| `prefix + v / -` | Split pane right / down |
| `Ctrl + Cmd + arrows` | Focus pane |
| `Ctrl + Cmd + Shift + arrows` | Resize pane |
| `prefix + z / x` | Zoom / close pane |
| `prefix + r / [` | Resize mode / copy mode (`v` select, `y` copy) |
| `prefix + c` | New tab |
| `Cmd + 1-9` | Jump to agent 1–9, in workspace order; on Omarchy `Alt + 1-9` |
| `prefix + 1-9` | Switch tab |
| `Cmd + Left/Right` | Previous / next tab |
| `Cmd + Shift + Left/Right` | Move tab left / right |
| `Cmd + Up/Down` | Previous / next workspace (also `prefix + Shift + P/N`) |
| `prefix + w / b` | Workspace picker / toggle sidebar |
| `prefix + q / ?` | Detach / show all bindings |
| `prefix + a` | New agent on its own worktree (`hrw`) for the focused pane's repo |
| `prefix + Shift + A` | New agent on a task: pick the agent, type the task and an optional branch (`hra`) |
| `prefix + f` | Finish the focused agent: confirm, then delete its branch and worktree (`hrd`) |
| `prefix + u` | Paste a pull request, an issue or a branch and get a worktree with an agent on it ([worktree plugin](#herdr-plugins)) |
| `Ctrl + click` a pull request link | The same, for that pull request, from a pane in its repo ([worktree plugin](#herdr-plugins)) |
| `prefix + Shift + U` | Open the focused branch's pull request in terminal-browser, in a pane split off the focused one; `Ctrl + Q` closes both. A toast says when there's none ([pull request status](#pull-request-status)) |
| `prefix + Shift + B` | Open the focused branch's pull request in the default browser, where GitHub has a session; a tab each when the branch has several ([pull request status](#pull-request-status)) |
| `prefix + o` | Jump to the agent that last raised a notification, the latest one waiting on you (herdr default) |
| `prefix + Shift + 1-9` | Switch to workspace 1–9, and so to an agent, since each agent has its own (herdr default) |

##### Herdr app

Herdr's desktop app, kept beside the terminal herdr the way Omarchy keeps it (its _Install > AI_ entry): spaces, tabs and panes of terminals and agents that keep running in herdr-core when the window closes. The two Herdrs don't share agents. The Brewfile's `herdr-app` cask installs the app and `install/macos/herdr-app.sh` finishes it: herdr-core, which the cask leaves out, comes from Herdr's own installer (checked against the release's SHA-256 and Herdr's code signature, into `~/.local/bin`, self-updating from then on), On every Mac, herdr-core starts from a LaunchAgent of its own, `com.sogamoso.herdr-core`, for the reason the terminal herdr's server does: each Mac saves the others, so left to Herdr a Mac's core would start with the first connection from another one, inside that SSH login, and no terminal could reach the login keychain. Stopping the core is enough to lose that race, since the other Macs reconnect within seconds, so the fix stops it and starts the agent in one line, `hc server stop && launchctl kickstart -k gui/$(id -u)/com.sogamoso.herdr-core`, with no `hc` call in between, which would start it too. `hc server restart` and `hc update` keep the core's environment, SSH's included, so neither moves a core started over SSH back to the login session, and `hc update` run over SSH leaves one there. hc starts the core through a one-shot launchd job and returns, so the agent runs once per login; `dotfiles doctor` checks the running core's launch context on every Mac. Each Mac saves the others in its core through `herdr-machines.sh`, as it does in the terminal herdr, which installs herdr-core on one that has none. `settings.json` gets the answers the terminal herdr and Ghostty already give (usage telemetry off as terminal-browser's is, sounds off as the herdr config has them, the dark appearance the theme is rendered for, Ghostty's `JetBrainsMono Nerd Font` at 12, since starship and eza draw Nerd Font glyphs) with the rest of that file, Herdr's whole-window zoom included, left to Herdr, and the theme is picked through the running window, since that's the only way Herdr takes one. `dotfiles doctor` checks all of it. The theme, in `stow/macos/.config/herdr-app/themes/omarchy.json`, is Omarchy's `herdr-app.json.tpl` rendered for Tokyo Night, so it carries Omarchy's name in Herdr's picker, as Claude Code's does.

The keymap, `stow/macos/.config/herdr-app/keys.json`, is Herdr's whole macOS default with the terminal herdr's direct keys on top, as Omarchy's `default/herdr-app/keys.json` is for Linux. It has to be the whole file: Herdr stops adding new default shortcuts to a keys file it didn't write, so after a Herdr update diff its `defaults/keys.macos.json` against ours. Not carried over, as on Omarchy: the `Ctrl + Space` prefix keys (the app sends a plain Ctrl key straight to the terminal), pane resize and moving a tab one step (no app command for either), and `Cmd + 1-9` to an agent (the app jumps to an agent by id only, so the digits keep Herdr's tabs). `Cmd + Left/Right` take the tabs, as they do in the terminal herdr, so in the app they no longer move to the start and end of the line.

| Hotkey | Action |
|---|---|
| `Cmd + Left/Right` | Previous / next tab (Herdr's own `Cmd + Shift + [ / ]` too) |
| `Cmd + Up/Down` | Previous / next space (Herdr's own `Cmd + Option + [ / ]` too) |
| `Ctrl + Cmd + arrows` | Focus pane (Herdr's own `Cmd + Option + arrows` too) |
| `Cmd + 1-9` | Switch tab (Herdr default) |
| `Ctrl + 1-9` | Switch space (Herdr default) |
| `Cmd + [ / ]` | Previous / next agent (Herdr default) |
| `Cmd + D / Cmd + Shift + D` | Split pane right / down (Herdr default) |
| `Cmd + Shift + W` | Close pane (Herdr default) |
| `Cmd + Shift + Enter` | Zoom pane (Herdr default) |
| `Cmd + T / W` | New / close tab (Herdr default) |
| `Cmd + N` | New space (Herdr default) |
| `Cmd + B` | Toggle sidebar (Herdr default) |
| `Cmd + Shift + P` | Command palette (Herdr default) |
| `Cmd + /` | All bindings (Herdr default) |

##### herdr layouts

Shell functions that build a whole herdr layout in one command. They run inside a herdr pane. The `hd*` and `hsl` ones are ported from Omarchy and live in [`stow/zsh/.config/zsh/aliases/herdr.zsh`](stow/zsh/.config/zsh/aliases/herdr.zsh). The `hr*` review layouts are this repo's own, so they ship for both shells in [`stow/zsh/.config/zsh/aliases/layouts.zsh`](stow/zsh/.config/zsh/aliases/layouts.zsh) and its bash twin. With no agent given they run the default agent through `a` when one is set (`omarchy default agent` on Omarchy, `dotfiles agent` on macOS), and `cx` otherwise.

| Command | Layout |
|---|---|
| `hdl <agent> [<agent2>]` | Editor left, agent in a 30% column right, terminal strip along the bottom |
| `hds` | 2×2: editor, hunk diff watch, terminal, opencode |
| `hdlm <agent> [<agent2>]` | One `hdl` tab per subdirectory of the current directory |
| `hsl <count> <command>` | Tile into a grid and run the same command in every pane |
| `hrl [<agent>]` | Review layout: agent in the left 60%, hunk diff watch in the top 60% of the right side, terminal below it |
| `hrlm [<agent>]` | One workspace per subdirectory, each with a single `hrl` tab; the current workspace takes the first |
| `hrw [<name>] [<agent>] [<task>]` | New agent on its own worktree off `origin/main`: a worktree workspace, grouped under the repo, running `hrl`, with the mise config trusted. Without a name the branch is named after the harness: `claude-1` for `cx`, `codex-1` for `cy`, `opencode-1` for `c`, `cursor-1`, `gemini-1`, any agent Omarchy's `omarchy default agent` offers, or `agent-1` for anything else. A task becomes the agent's first prompt. Also on `prefix + a` |
| `hra` | Ask for the agent, task and branch, then run `hrw`. Also on `prefix + Shift + A` |
| `hrd` | Finish the agent whose workspace this is: confirm, delete its branch, remove its worktree and close the workspace, like Omarchy's `gd`. Also on `prefix + f` |

##### herdr plugins

Four plugins, set up on both Macs and Omarchy by `install/dotfiles/herdr-plugins.sh` and again on every `dotfiles reload`. `dotfiles doctor` checks all four.

[mkdir700/herdr-plugin-worktree](https://github.com/mkdir700/herdr-plugin-worktree) creates a worktree from a pull request, an issue or a branch and starts an agent on it, as Paseo and Conductor do. `prefix + u` opens its prompt. It's third-party code that launches agents, so it's pinned to a commit that was read first, in `install/lib/herdr-plugins.sh`; bump the pin only after reading what changed. Its config, in the `herdr` stow package, starts the agents through `cx` and `cy`, so they run with the same flags as everywhere else, rather than the `--dangerously-skip-permissions` its example config would set up. It needs `node` and a signed-in `gh`. It opens a fork's pull request like any other, agent included, so open those with care: our plugin below holds back what it can.

The worktrees plugin in [`herdr-plugins/`](herdr-plugins) fills in what that one leaves out, and is linked from this checkout. Every new worktree, whether `hrw`, the worktree plugin or herdr's sidebar made it, gets its mise config trusted and a copy of the main checkout's env files (`.env`, `.env.local` and the like, up to three levels deep, `node_modules` skipped), which git leaves out of a fresh worktree. Files the worktree already has are left alone. A checkout whose commit isn't on `origin` or another local branch, such as a fork's pull request, gets neither. A `Ctrl + click` on a GitHub pull request link in a pane of that repo opens the worktree plugin's prompt and answers it with the link and the default agent, except for a fork's pull request, where it stops at the agent question for you to answer or cancel.

The hunk plugin in [`herdr-plugins/`](herdr-plugins) brings hunk back after a herdr server restart, which herdr itself leaves out: it restores the layout and the agents, and every other pane comes back as an empty shell, so the diff of every review layout was gone. A `hunk` function in both shells' alias files keeps a marker named after its pane in `~/.local/state/dotfiles/hunk-panes/` while hunk runs, with the command line, and removes it when hunk exits. A restart takes hunk and its shell down together, so the marker outlives them, and the plugin's startup hook, which herdr runs once the restored session is up, types the command back into each marked pane once its shell is at a prompt. A pane that's gone loses its marker; one busy with anything else is left alone. Only hunk started from a shell with the function is covered, which includes the layouts and `herdr pane run`.

[qu8n/herdr-automatic-rename](https://github.com/qu8n/herdr-automatic-rename) names each tab after its foreground program, as tmux's `automatic-rename` does: `zsh` at a prompt, `tail` or `npm` while one runs, and an agent's task once it reports one. Tabs and workspaces get their `1`–`9` jump number in front, as in `[2] nvim`. Its shell hook, sourced from both supplements, renames the tab as each command starts and ends. Its config in the `herdr` stow package leaves out the directory and branch it would put in front, since the sidebar already shows both. A tab you rename by hand keeps that name until the plugin's `reset` action hands it back. It's pinned and read like the worktree plugin, and needs `jq`.

herdr's own integrations for Claude Code, Codex, Cursor and Grok come from `install/dotfiles/herdr-integrations.sh`, on every host and again on every `dotfiles reload`, and whenever mise installs or upgrades one of those agents, through the `postinstall` hook in the macOS mise config that runs `dotfiles agent integrate`, as Omarchy's mise hook does; `dotfiles doctor` checks each is current. Each adds a session start hook that tells herdr which conversation a pane holds. herdr already sees the agents without them, by reading their screens, but only with them does a herdr restart, a reboot included, bring each conversation back in its pane rather than an empty shell. It brings back the conversation, not the work in flight: tell the agent to carry on. Claude Code's hook sits in `config/claude/settings.json` (merged into `~/.claude/settings.json` by `claude-settings.sh`) under `$HOME`, since the installer would write this machine's absolute path into it and add it again on every run; the script takes only the hook script from the installer. Codex asks once to approve its new hook.

Every Mac saves the others as herdr machines through `install/dotfiles/herdr-machines.sh`, by their `~/.ssh/config` hosts (`mini`, `m5` and `m3`, listed in `install/lib/herdr-plugins.sh`, which also lists the names each was saved under before, for the script to replace), so their workspaces and agents show in the same herdr window. Long-running agents go on the mini, and keep running while a laptop sleeps or is off. Saving needs SSH to the other Mac to get through without a prompt, and an asleep laptop doesn't answer, so when it can't, the script says so and `herdr machine add <host>` finishes it from a terminal. `dotfiles doctor` flags a machine that's missing. Every Mac runs its server from a LaunchAgent of its own, `com.sogamoso.herdr-server`, which `preferences.sh` loads: herdr's formula no longer ships a brew service, and `preferences.sh` removes the one it used to. On the mini it matters for a second reason, since herdr 0.9.5 won't save a machine whose server launchd runs directly ([herdr#4205](https://github.com/herdrdev/herdr/issues/4205)): `herdr-server.sh` forks the server into a session of its own, as herdr's auto-start does, which satisfies that check. The agent also keeps the server in each Mac's login session. Left to herdr, it would start with the first remote attach, inside that SSH login, and no pane could reach the login keychain, so Cursor's agent reported it locked and Claude Code couldn't read its credentials ([herdr#966](https://github.com/herdrdev/herdr/issues/966)). `herdr server stop` gets a fresh server from launchd. A remote client that reconnects in the meantime starts a server of its own first, so the script stops one that carries an SSH connection and takes its place; herdr resumes the agents that were running. A server a local client started, as `herdr` in a Ghostty window does when none is running, already has the keychain, so the script waits for that one to end rather than fail against it, which had launchd retrying every ten seconds for as long as it lived. doctor checks that the agent is loaded and the old brew service is gone, and the server's launch context. It also flags a server older than the installed herdr: a `brew upgrade` deletes the binary the server was started from, macOS can no longer identify the server as the process responsible for its panes, and every TCC-gated call from a pane, such as the login items' System Events query, is refused without a prompt, whatever Automation shows. `dotfiles reload` restarts the server only on a protocol change, since a restart ends every pane, so this one is left to `launchctl kickstart -k gui/$(id -u)/com.sogamoso.herdr-server`.

##### Pull request status

An agent whose branch has an open pull request shows it in the sidebar's agent panel, under its name, as in `PR #12 (passed)` with the pull request's link on the next line, so it appears only on the tab of the session that opened it. It follows the branch the pane has checked out, so a pull request the agent opened from an earlier branch drops off the row once it moves on. A branch with several open pull requests, one per base, lists them all, newest first, and takes the colour of the worst: `PR #12 (passed), PR #15 (running: review)` in orange. Green `passed` means checks are green, it's mergeable and nothing is asked of it: ready to merge. Orange `running` means checks are still running, it's waiting on review, or it's a draft. Red `blocked` means a check failed, it conflicts, changes were requested, or it's behind its base.

`pr-status.sh`, in the `herdr` stow package, works this out every 30 seconds from one `gh pr list` per repo and reports it as each agent pane's `$pr` and `$pr_url` tokens. The same pass gives every agent in a worktree a `$repo` token, shown in front of the agent's name as in `dotfiles · claude`, since the agent panel, unlike the spaces panel above it, doesn't nest worktree sessions under their repo. The tab bar's status area runs it, as its timer; it prints nothing, so the status area stays empty. The sidebar rows and their colours are in the herdr config. herdr's sidebar can't make the link clickable, and clips it to the sidebar's width (`ui.sidebar_max_width` raises that), so it opens by key: `prefix + Shift + B` in the default browser, where GitHub has your session, and `prefix + Shift + U` in [terminal-browser](https://github.com/zenbu-labs/terminal-browser), a Chromium that draws in the terminal, in a pane the script splits off the focused one, half the width; `Ctrl + Q` quits it and closes the pane. Both keys run detached, and a branch with no pull request gets a herdr toast. terminal-browser draws in a herdr pane, so the script has to make one: a popup has none, and herdr's temporary command pane is zoomed, which a Kitty graphics pane paints blank on macOS with Ghostty, as does one the size of a whole tab ([herdr#3877](https://github.com/herdrdev/herdr/issues/3877)), so the script unzooms the tab first and keeps the split to half. Don't zoom the browser pane. It draws through the Kitty graphics protocol, which herdr passes on, so it needs a terminal that speaks it, such as Ghostty; Alacritty doesn't. macOS installs it from its Homebrew cask, Omarchy through `install/linux/terminal-browser.sh`, and where it's missing the default browser opens the pull request instead. Its usage telemetry, on by default, is turned off: `TERMINAL_BROWSER_NO_TELEMETRY=1` is set by both shells' supplement. Everything here works the same on Omarchy.

#### T3 Code

[T3 Code](https://t3.codes) is the GUI for driving the coding agents, beside herdr. It's installed the way Omarchy installs it (its _Install > AI_ entry): on Omarchy by Omarchy's own `omarchy-install-ai-t3-code`, on macOS by the Brewfile's `t3-code` cask, with Omarchy's palette published into T3's state dir and selected. On macOS that palette is `config/t3code/omarchy.json`, Omarchy's `t3code.json.tpl` rendered for Tokyo Night as the Herdr app's is, and copied into `~/.t3/userdata/themes` rather than stowed, since T3 ignores a theme file that is a symlink.

One departure, on every host: the standalone `t3` CLI from T3's own installer, and the background service it installs (`com.t3tools.t3code.service` on macOS, a systemd user service on Omarchy). Closing the app's last window stops the app's own server; the service keeps each machine's agents reachable with the app closed. It shares `~/.t3` with the app, and the CLI's `~/.local/bin/t3` replaces the link Omarchy points at the app's launcher, which T3's installer treats as its own. The service runs its own runtime under `~/.t3/runtime` and keeps the PATH it was installed with, so `install/dotfiles/t3-code.sh` installs it from a fresh login shell, where `~/.zprofile` puts Homebrew and the mise shims the agents run through. The app's update button updates the service too; `t3 update` does it from a terminal.

Every machine is reachable both ways, with the server listening on `127.0.0.1` only. Over the tailnet through Tailscale Serve, which the server sets up itself on every start (`T3CODE_TAILSCALE_SERVE=true` in `~/.t3/service.env`), at `https://<machine>.<tailnet>.ts.net`. T3's LAN mode stays off (`T3CODE_LAN=false`): it reaches the tailnet too, but by listening on every network the machine joins, a café's Wi-Fi included, with a pairing code as the only lock. The script writes both lines itself rather than through `t3 up`, since `t3 up` restarts the service unasked without a terminal and stops running agent turns: a new service starts with them, a running one takes them at its next restart. And through T3 Connect, whose tunnel reaches the server on `127.0.0.1` through Homebrew's `cloudflared`, which the service starts (hence its Brewfile entry), T3's relay, which needs one sign-in to a T3 account per machine: the script runs `t3 up --connect` when it has a terminal, and only says so otherwise. Only one server can serve a T3 home, so the app's own server is off (`"localEnvironmentEnabled": false` in `~/.t3/userdata/desktop-settings.json`, Settings → Environments → Local environment) and the app works through the service, paired with it once per machine ([manual setup](docs/macos-manual-setup.md#17-connect-t3-code)). `dotfiles doctor` checks the CLI, the service, both routes, the app's pairing and the theme.

#### Manual setup guide

For the manual setup guide including Privacy & Security settings, Raycast, and Tokyo Night theming: [`docs/macos-manual-setup.md`](docs/macos-manual-setup.md).

### Linux (Omarchy)

Targets [Omarchy](https://github.com/omacom/omarchy) 4 "Quattro". Omarchy owns the
desktop: its Quickshell bar, `omarchy menu`, themes, and bash alias/function layer
are used as shipped. These dotfiles only add the deltas.

The macOS side was modelled on Omarchy to begin with, so most of it needs no
translation — workspaces 1–10, tiling, the scratchpad, terminal and browser
bindings all already match upstream.

The Linux setup (`install/linux/all.sh`) runs these scripts in order:

| Script | What it does |
|--------|-------------|
| `../dotfiles/stow.sh` | Stows the cross-platform packages plus `linux`, taking `~/.config/hypr/bindings.lua` over from `/etc/skel` |
| `bashrc.sh` | Appends the personal supplement source to `.bashrc` |
| `terminal.sh` | Makes Ghostty the default terminal, in place of Omarchy's foot, through `omarchy-default-terminal`, which installs it if missing and writes `~/.config/xdg-terminals.list` |
| `herdr-keys.sh` | Adds the agent keys (`prefix + a`, `prefix + Shift + A`, `prefix + f`), the worktree plugin's `prefix + u` and the [pull request status](#pull-request-status) (its timer in the tab bar, the agent rows, `prefix + Shift + U`, `prefix + Shift + B`) to Omarchy's herdr config |
| `terminal-browser.sh` | Installs [terminal-browser](https://github.com/zenbu-labs/terminal-browser) for the pull request popup, which macOS gets from its Homebrew cask: the pinned release, checked against the cask's sha256, linked into `~/.local/bin`. Bump the version and both sums together, from the cask |

#### What gets customized

| Area | Approach |
|---|---|
| Keybindings | `~/.config/hypr/bindings.lua` — only the app deltas, via `o.rebind` / `o.bind` |
| Shell | `~/.config/bash/supplement.bash` plus per-tool aliases, sourced from Omarchy's own bashrc slot |
| Theme | Stock `tokyo-night`; Omarchy already ships it and the colors match |
| Terminal | Ghostty, as on macOS, instead of Omarchy's default foot. Set with Omarchy's own `omarchy-default-terminal`, so Super + Return and every other terminal launch follow it; its config is Omarchy's |
| Bar, menu, notifications | Omarchy stock — nothing ported |
| Agent permissions | Departs from Omarchy on purpose. Omarchy picks the mode in its launchers only (`claude --permission-mode auto`, `codex --approve-for-me` and the like, in `omarchy-agent` and the `cx` alias), so an agent started any other way, such as herdr resuming one after a restart, asks before every action. Here each agent defaults to it in its own config as well: `defaultMode = "auto"` in the stowed Claude Code settings, auto-review for Codex and `permission_mode = "auto"` for Grok, set by their scripts. The launcher flags still match Omarchy's |
| herdr | Omarchy's config, plus the agent and plugin keys and the pull request status added by an Omarchy `post-update.d` hook, so they come back if an update replaces the file. The status script's timer joins Omarchy's own `tab_bar_right` line; the hook warns if that line changes. The keys match the macOS ones. The [herdr plugins](#herdr-plugins) and the `herdr` stow package are the same as on macOS |

#### Binding deltas

Everything else matches Omarchy's defaults.

| Binding | Omarchy default | Here |
|---|---|---|
| `Super + Shift + A` | ChatGPT | Claude |
| `Super + Shift + Alt + A` | Grok | ChatGPT |
| `Super + Shift + C` | HEY calendar | Google Calendar |
| `Super + Shift + E` | HEY email | Gmail |
| `Super + Shift + Alt + E` | HEY new email | Gmail compose |
| `Super + Shift + G` | Signal | WhatsApp |

#### What is deliberately not ported

- **`herdr.zsh`** — Omarchy ships `default/bash/fns/herdr` natively. The zsh file is a hand-port for macOS; re-porting it would shadow the real thing.
- **Typora** — `Super + Shift + W` keeps Omarchy's Omawrite. Typora is a macOS habit, not a reason to add a package here.
- **sketchybar plugins and Raycast script commands** — Omarchy's bar and `omarchy menu` already cover reminders, the keybinding cheatsheet, and system toggles.
- **ghostty, btop, git, lazygit configs** — Omarchy ships its own and rewrites them on every theme switch. Stowing the macOS versions would fight its theming.
- **The herdr config** — Omarchy ships its own, following the terminal's palette, and only `omarchy-refresh-herdr` replaces it. Only the agent keys are added to it (see above).
