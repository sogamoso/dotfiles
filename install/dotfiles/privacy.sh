#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/../lib/log.sh"
source "$DIR/../lib/agent-installed.sh"

# Telemetry opt-outs that live in a tool's own config file rather than in the
# environment. Environment opt-outs are exported by the shell supplements,
# published to the launchd session by uidotsh-launchenv.sh for apps opened
# from the Dock, and set in Claude Code's settings.json. Each edit here sets
# one key and leaves the rest of the file to its tool. dotfiles reload runs
# this too.

log_heading "Applying telemetry opt-outs..."

# Homebrew also reads HOMEBREW_NO_ANALYTICS, but brew autoupdate runs from a
# LaunchAgent that may start before the session has it, so turn it off in
# Homebrew's own config as well.
if command -v brew >/dev/null 2>&1; then
  if [[ $(brew analytics state 2>/dev/null) != *"analytics are disabled"* ]]; then
    brew analytics off >/dev/null 2>&1 || true
    log_item "Homebrew analytics off"
  fi
fi

# Codex sends anonymous usage and health data unless [analytics] is off.
# Explicit OTLP exporters, which none of these machines set, are unaffected.
if agent_installed codex; then
  python3 - "$HOME/.codex/config.toml" <<'PY'
import os
import re
import sys
import tempfile
import tomllib

path = sys.argv[1]
try:
    current = tomllib.load(open(path, "rb")).get("analytics", {}).get("enabled")
except FileNotFoundError:
    current = None
if current is False:
    sys.exit(0)

lines = open(path).read().splitlines(keepends=True) if os.path.exists(path) else []
if lines and not lines[-1].endswith("\n"):
    lines[-1] += "\n"
line = "enabled = false\n"
start = next((i for i, l in enumerate(lines) if l.strip() == "[analytics]"), None)
if start is None:
    lines += (["\n"] if lines else []) + ["[analytics]\n", line]
else:
    end = next((i for i in range(start + 1, len(lines)) if re.match(r"\s*\[", lines[i])), len(lines))
    at = next((i for i in range(start + 1, end) if lines[i].split("=", 1)[0].strip() == "enabled"), None)
    if at is None:
        lines.insert(start + 1, line)
    else:
        lines[at] = line

os.makedirs(os.path.dirname(path), exist_ok=True)
mode = os.stat(path).st_mode & 0o777 if os.path.exists(path) else 0o600
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path))
try:
    with os.fdopen(fd, "w") as fh:
        fh.writelines(lines)
    os.chmod(tmp, mode)
    tomllib.load(open(tmp, "rb"))
    os.replace(tmp, path)
except Exception:
    os.unlink(tmp)
    raise
PY
  log_item "Codex analytics off"
fi

# Antigravity's CLI asks for task feedback unless showFeedbackSurvey is off.
# Its telemetry switch is stored with the Google account, so it isn't here.
if agent_installed agy; then
  python3 - "$HOME/.gemini/antigravity-cli/settings.json" <<'PY'
import json
import os
import sys
import tempfile

path = sys.argv[1]
config = {}
if os.path.exists(path):
    with open(path, encoding="utf-8") as fh:
        text = fh.read()
    if text.strip():
        config = json.loads(text)
if config.get("showFeedbackSurvey") is False:
    sys.exit(0)
config["showFeedbackSurvey"] = False

os.makedirs(os.path.dirname(path), exist_ok=True)
mode = os.stat(path).st_mode & 0o777 if os.path.exists(path) else 0o644
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path))
try:
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        json.dump(config, fh, indent=2, ensure_ascii=False)
        fh.write("\n")
    os.chmod(tmp, mode)
    os.replace(tmp, path)
except Exception:
    os.unlink(tmp)
    raise
PY
  log_item "Antigravity feedback survey off"
fi

log_success "Telemetry opt-outs applied"
