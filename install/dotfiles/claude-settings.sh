#!/usr/bin/env bash
set -euo pipefail

# Claude Code rewrites ~/.claude/settings.json on plugin changes and UI toggles.
# Keeping it stowed as a symlink sent every runtime rewrite straight into this
# repo and dirtied checkouts on every machine. Seed and merge our managed keys
# from config/claude/settings.json instead, leaving the file Claude's, the way
# grok.sh and herdr-app.sh treat their configs.
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SEED="$REPO_DIR/config/claude/settings.json"
CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
TARGET="$CLAUDE_DIR/settings.json"

mkdir -p "$CLAUDE_DIR"

python3 - "$SEED" "$TARGET" <<'PY'
import json
import os
import sys
import tempfile

seed_path, target_path = sys.argv[1], sys.argv[2]
with open(seed_path, encoding="utf-8") as fh:
    seed = json.load(fh)

is_symlink = os.path.islink(target_path)
existing = {}
if os.path.exists(target_path):
    try:
        with open(target_path, encoding="utf-8") as fh:
            loaded = json.load(fh)
        if isinstance(loaded, dict):
            existing = loaded
    except Exception:
        existing = {}

merged = dict(existing)

# Keys whose values we own completely.
OWNED_KEYS = (
    "attribution",
    "permissions",
    "model",
    "hooks",
    "statusLine",
    "tui",
    "skipDangerousModePermissionPrompt",
    "theme",
    "inputNeededNotifEnabled",
    "agentPushNotifEnabled",
    "autoMode",
    "deniedMcpServers",
)
for key in OWNED_KEYS:
    if key in seed:
        merged[key] = seed[key]

# Dict keys where we ensure our entries are present without dropping host-local ones.
for key in ("env", "extraKnownMarketplaces"):
    if isinstance(seed.get(key), dict):
        cur = merged.get(key)
        cur = dict(cur) if isinstance(cur, dict) else {}
        cur.update(seed[key])
        merged[key] = cur

# Plugin states: seed false entries are enforced (explicit disables); seed true
# entries act as defaults on fresh machines so `claude plugin uninstall` stays
# authoritative on existing ones.
if isinstance(seed.get("enabledPlugins"), dict):
    cur = merged.get("enabledPlugins")
    cur = dict(cur) if isinstance(cur, dict) else {}
    for plugin, enabled in seed["enabledPlugins"].items():
        if enabled is False:
            cur[plugin] = False
        elif not existing:
            cur.setdefault(plugin, enabled)
    merged["enabledPlugins"] = cur

# Keep seed key order first (env at top, matching Claude Code's serializer),
# followed by any extra keys Claude Code wrote.
ordered = {}
for key in seed:
    if key in merged:
        ordered[key] = merged[key]
for key, value in merged.items():
    if key not in ordered:
        ordered[key] = value

if not is_symlink and os.path.exists(target_path) and existing == ordered:
    sys.exit(0)

if is_symlink:
    os.unlink(target_path)

mode = 0o644
if os.path.exists(target_path):
    mode = (os.stat(target_path).st_mode & 0o777) or 0o644

fd, tmp = tempfile.mkstemp(dir=os.path.dirname(target_path) or ".")
try:
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        json.dump(ordered, fh, indent=2, ensure_ascii=False)
        fh.write("\n")
    os.chmod(tmp, mode)
    os.replace(tmp, target_path)
except Exception:
    os.unlink(tmp)
    raise
PY
