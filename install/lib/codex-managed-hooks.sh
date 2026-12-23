#!/usr/bin/env bash
# Sourced by install/dotfiles/codex-managed-hooks.sh and `dotfiles doctor` — never
# run directly.

# Codex trusts a hook from ~/.codex/hooks.json by a hash of its definition and
# the files it runs, and stops running it once either changes. Rex and herdr
# rewrite their Codex hooks when they upgrade, so their hooks kept going stale
# without a word, and herdr quietly lost the sessions it resumes. Hooks in the
# system file are managed: Codex trusts them by policy, with no hash to go
# stale. The file is root-owned, so only an admin can change what it runs.
CODEX_MANAGED_HOOKS_FILE="/etc/codex/hooks.json"

# The commands match what Rex and herdr write to ~/.codex/hooks.json, apart
# from herdr's script path, which goes through $HOME here since the file serves
# every account on the machine. Rex is macOS only, so on Omarchy
# its hook is one of those no-ops. Each one no-ops when its tool is missing.
codex_managed_hooks() {
  cat <<'JSON'
{
  "hooks": {
    "SessionStart": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "/bin/sh -c 'rex __internal session-start --agent codex 2>/dev/null || true'",
            "statusMessage": "Loading Rex terminal context",
            "timeout": 5
          }
        ]
      },
      {
        "hooks": [
          {
            "type": "command",
            "command": "/bin/sh -c 'script=\"$HOME/.codex/herdr-agent-state.sh\"; [ -f \"$script\" ] || exit 0; exec bash \"$script\" session'",
            "timeout": 10
          }
        ]
      }
    ]
  }
}
JSON
}

# Drops Rex's and herdr's own copies from ~/.codex/hooks.json, which they
# write back on install or upgrade: next to the managed ones they'd either sit
# stale or, once trusted, run each hook twice. Leaves every other hook.
codex_drop_user_copies() {
  local file="$HOME/.codex/hooks.json" tmp
  [[ -f $file ]] || return 0
  tmp=$(mktemp "${TMPDIR:-/tmp}/dotfiles-codex-hooks.XXXXXX")
  if jq '
    def ours: test("rex __internal session-start --agent codex|herdr-agent-state\\.sh");
    if (.hooks | type) == "object" then
      .hooks |= with_entries(
        .value |= (map(.hooks |= map(select((.command // "") | ours | not)))
                   | map(select((.hooks | length) > 0))))
      | .hooks |= with_entries(select((.value | length) > 0))
    else . end' "$file" >"$tmp" 2>/dev/null; then
    cmp -s "$tmp" "$file" || cat "$tmp" >"$file"
  fi
  rm -f "$tmp"
}

# Reports Rex or herdr copies left in ~/.codex/hooks.json beside the managed
# file (returns 0 with their names, 1 when clean).
codex_user_copy_hooks() {
  local file="$HOME/.codex/hooks.json" found
  [[ -f $file ]] || return 1
  found=$(jq -r '
    [
      (.hooks // {} | to_entries[]?.value[]?.hooks[]?.command // empty)
      | (if test("rex __internal session-start --agent codex") then "Rex"
         elif test("herdr-agent-state\\.sh") then "herdr"
         else empty end)
    ] | unique | join(", ")' "$file" 2>/dev/null) || return 1
  [[ -n $found ]] || return 1
  printf '%s\n' "$found"
}
