#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/log.sh"
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/agent-installed.sh"
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib/link-skills.sh"

OWN_URL="https://github.com/sogamoso/skills.git"
# Not SKILLS_DIR — that name is read by the skills repo's own install.sh as the
# symlink *target*, and would send skills into this checkout instead of ~/.claude/skills.
OWN_DIR="${SKILLS_REPO_DIR:-$HOME/Work/sogamoso/skills}"

SENDAS_PLUGINS_URL="https://github.com/sendasorg/plugins.git"
SENDAS_SKILLS_URL="https://github.com/sendasorg/skills.git"
SENDAS_PLUGINS_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/dotfiles/sendasorg-plugins"

# The ui.sh stubs live in a private repo: the ui.sh license forbids
# redistributing what it scaffolds, and this one is public.
UIDOTSH_URL="https://github.com/sogamoso/uidotsh-archive.git"
UIDOTSH_DIR="${UIDOTSH_ARCHIVE_DIR:-$HOME/Work/sogamoso/uidotsh-archive}"

# All three repos authenticate over HTTPS via gh, so an unsigned-in GitHub CLI
# or locked keychain is a failure mode: GIT_TERMINAL_PROMPT=0 turns it into a
# fast failure instead of a bootstrap-blocking credential prompt.
export GIT_TERMINAL_PROMPT=0

log_heading "Installing agent skills..."

# Prefer the plugin route when the source supports it on both agents; fall back
# to linking otherwise. The packaging decides the mechanism, so a source that
# ships a Codex plugin later switches over on the next run without an edit here.
add_source() {
  local repo_dir=$1 link_dir=$2 label=$3 url=${4:-} agents=${5:-}
  install_skill_plugin "$repo_dir" "$label" "$url" "$agents" && return 0
  link_skills "$link_dir" "$label"
}

# Keep a checkout current, or report why it isn't usable. Never fatal: skills
# are additive, and a locked keychain shouldn't cost the rest of bootstrap.
sync_checkout() {
  local url=$1 dir=$2 label=$3
  if [[ -d "$dir/.git" ]]; then
    git -C "$dir" pull --quiet --ff-only 2>/dev/null ||
      log_warn "$label: couldn't update $dir, using the existing checkout"
    return 0
  fi
  mkdir -p "$(dirname "$dir")"
  if git clone --quiet "$url" "$dir" 2>/dev/null; then
    log_item "$label: cloned into $dir"
    return 0
  fi
  log_warn "$label: couldn't clone $url, skipping"
  log_item "Sign in with gh auth login, then rerun bootstrap"
  return 1
}

# Build offline copies from the private archive's latest snapshot into local/
# and link those. The ui.sh subscription ended, so stubs and the MCP server are
# retired; restore.py rewrites uidotsh:// links to bundled reference files.
if sync_checkout "$UIDOTSH_URL" "$UIDOTSH_DIR" "uidotsh-archive"; then
  local_dir="$UIDOTSH_DIR/local"
  if [[ ! -d $local_dir ]]; then
    if python3 "$UIDOTSH_DIR/restore.py" >/dev/null; then
      log_item "uidotsh-archive: built offline skills"
    else
      log_warn "uidotsh-archive: building offline skills failed, skipping"
    fi
  fi
  if [[ -d $local_dir ]]; then
    link_skills "$local_dir" "ui.sh (archived)"
  fi
fi

# Cloned because it's a repo you work in; the plugin itself comes from the URL,
# so the skills still land on a machine where the clone was skipped. Codex and
# Grok only: Claude Code gets this plugin by syncing it from the claude.ai
# account it's installed on (a CLI install next to that loads every skill
# twice), and Grok doesn't inherit claude.ai synced plugins. Antigravity loads
# it from this checkout, declared by antigravity.sh.
if sync_checkout "$OWN_URL" "$OWN_DIR" "sogamoso/skills"; then
  add_source "$OWN_DIR" "$OWN_DIR" "sogamoso/skills" "$OWN_URL" "codex grok"
  # Git won't enable a versioned hooks directory on its own, and the hook is
  # what enforces the repo's checks and version bumps.
  git -C "$OWN_DIR" config core.hooksPath .githooks
fi

# The plugin was renamed from sogamoso to sogamoso-skills; drop the old install
# so Codex doesn't load every skill twice and Claude doesn't keep a dead entry.
# Claude Code also drops the CLI install of the new name, which the copy synced
# from claude.ai replaces.
if command -v claude &>/dev/null; then
  claude plugin uninstall sogamoso@sogamoso >/dev/null 2>&1 || true
  claude plugin uninstall sogamoso-skills@sogamoso >/dev/null 2>&1 || true
fi
if command -v codex &>/dev/null; then
  codex plugin remove sogamoso@sogamoso >/dev/null 2>&1 || true
fi

# Sendas org plugins from the central sendasorg/plugins marketplace.
# - Claude Code gets cheque@sendasorg (sendasorg-skills@synced already arrives
#   from claude.ai, so installing sendasorg-skills@sendasorg there would load
#   every skill twice; impeccable stays repo-scoped in frontend repos).
# - Codex gets cheque@sendasorg and sendasorg-skills@sendasorg from the
#   sendasorg marketplace (re-pointing any old local/skills marketplace).
# - Grok inherits cheque from Claude Code and installs sendasorg-skills
#   directly via `grok plugin install --trust`.
# - Antigravity reads sendasorg-skills's pinned tag from $SENDAS_PLUGINS_DIR in
#   antigravity-plugins.sh.
sync_checkout "$SENDAS_PLUGINS_URL" "$SENDAS_PLUGINS_DIR" "sendasorg/plugins" || true

if agent_installed claude; then
  claude plugin marketplace add sendasorg/plugins >/dev/null 2>&1 || true
  if claude plugin install cheque@sendasorg --scope user >/dev/null 2>&1; then
    log_item "sendasorg/plugins: cheque@sendasorg installed in Claude Code"
  else
    log_warn "sendasorg/plugins: couldn't install cheque@sendasorg in Claude Code"
  fi
fi

if agent_installed codex; then
  codex_config="$HOME/.codex/config.toml"
  codex_sendas_src=$(python3 - "$codex_config" <<'PY' 2>/dev/null || true
import sys, tomllib
try:
    data = tomllib.load(open(sys.argv[1], "rb"))
except Exception:
    sys.exit(0)
m = (data.get("marketplaces") or {}).get("sendasorg") or {}
print(m.get("source", ""))
PY
  )
  codex_sendas_ok=1
  if [[ $codex_sendas_src != "$SENDAS_PLUGINS_URL" ]]; then
    [[ -n $codex_sendas_src ]] && codex plugin marketplace remove sendasorg >/dev/null 2>&1 || true
    if ! codex plugin marketplace add "$SENDAS_PLUGINS_URL" >/dev/null 2>&1; then
      log_warn "sendasorg/plugins: couldn't register sendasorg marketplace in Codex"
      codex_sendas_ok=0
    fi
  fi
  if (( codex_sendas_ok )); then
    for plugin in cheque@sendasorg sendasorg-skills@sendasorg; do
      if codex plugin add "$plugin" >/dev/null 2>&1; then
        log_item "sendasorg/plugins: $plugin installed in Codex"
      else
        log_warn "sendasorg/plugins: couldn't install $plugin in Codex"
      fi
    done
  fi
fi

if agent_installed grok; then
  if [[ $(grok plugin list 2>/dev/null || true) == *": sendasorg-skills "* ]]; then
    log_item "sendasorg/skills: sendasorg-skills installed in Grok"
  elif grok plugin install --trust "$SENDAS_SKILLS_URL" >/dev/null 2>&1; then
    log_item "sendasorg/skills: sendasorg-skills installed in Grok"
  else
    log_warn "sendasorg/skills: couldn't install sendasorg-skills in Grok"
  fi
fi

# cheque was sogamoso/stroppers, plugin stroppers@stroppers. Drop that user
# install and its marketplace so the same skills don't load twice under two
# names, and so the four-hourly plugin refresh (agents-update.sh) doesn't keep
# failing on a repo that has moved. A repository that still installs stroppers
# per project re-adds the marketplace from its own settings when opened.
if command -v claude &>/dev/null; then
  claude plugin uninstall stroppers@stroppers --scope user >/dev/null 2>&1 || true
  claude plugin marketplace remove stroppers >/dev/null 2>&1 || true
fi
if command -v codex &>/dev/null; then
  codex plugin remove stroppers@stroppers >/dev/null 2>&1 || true
  codex plugin marketplace remove stroppers >/dev/null 2>&1 || true
fi

prune_skill_links "$UIDOTSH_DIR/stubs" "$UIDOTSH_DIR/local" "$OWN_DIR"

log_success "Agent skills installed"
