#!/usr/bin/env bash
set -euo pipefail

# T3 Code watches and rewrites ~/.t3/userdata/settings.json on UI changes and
# stores per-machine project UUIDs and theme timestamps in it. Seed and merge
# only our portable managed keys from config/t3code/settings.json, leaving the
# file T3's own copy, the way claude-settings.sh treats Claude Code's config.
# Pass --check to exit non-zero on drift without modifying the file.
CHECK=0
if [[ ${1:-} == "--check" ]]; then
  CHECK=1
fi

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SEED="$REPO_DIR/config/t3code/settings.json"
T3CODE_HOME="${T3CODE_HOME:-$HOME/.t3}"
TARGET="$T3CODE_HOME/userdata/settings.json"

if (( ! CHECK )); then
  mkdir -p "$(dirname "$TARGET")"
fi

python3 - "$SEED" "$TARGET" "$CHECK" <<'PY'
import json
import os
import sys
import tempfile

seed_path, target_path, check_flag = sys.argv[1], sys.argv[2], sys.argv[3] == "1"
with open(seed_path, encoding="utf-8") as fh:
    seed = json.load(fh)

is_symlink = os.path.islink(target_path)
if check_flag:
    if is_symlink or not os.path.exists(target_path):
        sys.exit(1)

existing = {}
if os.path.exists(target_path):
    try:
        with open(target_path, encoding="utf-8") as fh:
            loaded = json.load(fh)
        if isinstance(loaded, dict):
            existing = loaded
    except Exception:
        if check_flag:
            sys.exit(1)
        existing = {}

# Keys whose built-in T3 default is omitted by T3's serializer on save.
DEFAULT_OMITTED = {
    "defaultRuntimeMode": "full-access",
    "ghqCloneLayout": False,
    "promptSuggestionsEnabled": True,
}

# Dict keys merged one level deep so host-local entries survive reloads.
MERGED_DICTS = ("providerInstances",)

drifted = []
merged = dict(existing)

for key, seed_val in seed.items():
    if key in MERGED_DICTS and isinstance(seed_val, dict):
        cur_map = merged.get(key)
        cur_map = dict(cur_map) if isinstance(cur_map, dict) else {}
        for inst_id, inst_cfg in seed_val.items():
            cur_inst = cur_map.get(inst_id)
            if isinstance(inst_cfg, dict):
                next_inst = dict(cur_inst) if isinstance(cur_inst, dict) else {}
                next_inst.update(inst_cfg)
                if cur_inst != next_inst:
                    drifted.append(f"{key}.{inst_id}")
                cur_map[inst_id] = next_inst
            else:
                if cur_inst != inst_cfg:
                    drifted.append(f"{key}.{inst_id}")
                cur_map[inst_id] = inst_cfg
        merged[key] = cur_map
    elif key in DEFAULT_OMITTED and seed_val == DEFAULT_OMITTED[key]:
        # Absent and explicit default are equivalent to T3; avoid fighting its serializer.
        if existing.get(key, DEFAULT_OMITTED[key]) != seed_val:
            drifted.append(key)
            merged[key] = seed_val
    else:
        if existing.get(key) != seed_val:
            drifted.append(key)
        merged[key] = seed_val

if check_flag:
    if drifted:
        print(", ".join(drifted))
        sys.exit(1)
    sys.exit(0)

if not is_symlink and os.path.exists(target_path) and not drifted:
    sys.exit(0)

if is_symlink:
    os.unlink(target_path)

mode = 0o644
if os.path.exists(target_path):
    mode = (os.stat(target_path).st_mode & 0o777) or 0o644

fd, tmp = tempfile.mkstemp(dir=os.path.dirname(target_path) or ".", prefix=".settings.json.", suffix=".tmp")
try:
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        json.dump(merged, fh, indent=2, ensure_ascii=False)
        fh.write("\n")
        fh.flush()
        os.fsync(fh.fileno())
    os.chmod(tmp, mode)
    os.replace(tmp, target_path)
except Exception:
    os.unlink(tmp)
    raise
PY
