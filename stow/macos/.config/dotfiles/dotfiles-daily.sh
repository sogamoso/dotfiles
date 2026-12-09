#!/usr/bin/env bash
# Run `dotfiles update` then `dotfiles doctor` once a day, from the
# com.sogamoso.dotfiles-daily LaunchAgent, and say how it went in a
# notification. Clicking it opens the full log.
#
# Like brew autoupdate's --ac-only, a laptop on battery is skipped; launchd runs
# a missed day on the next wake anyway. Doctor runs even when the update fails,
# since a broken update is exactly when its checks matter, so no `set -e`.
# Nothing here can answer a password prompt, so the update runs unattended:
# Homebrew only installs new Brewfile entries and leaves upgrades to brew
# autoupdate, which can prompt in a window. A step that still needs sudo fails
# rather than waits, and the notification says to run `dotfiles brew`.
set -uo pipefail

GROUP_ID="dotfiles-daily"
source "$HOME/.config/dotfiles/lib/notify.sh"

DOTFILES="${DOTFILES:-$HOME/Work/sogamoso/dotfiles}"
CLI="$HOME/.local/bin/dotfiles"
LOG="/tmp/com.sogamoso.dotfiles-daily.log"

if pmset -g batt | grep -q "Battery Power"; then
  echo "$(date '+%F %T') on battery, skipped"
  exit 0
fi

before=$(git -C "$DOTFILES" rev-parse HEAD 2>/dev/null)
{
  echo "=== $(date '+%F %T') dotfiles update"
  DOTFILES_UNATTENDED=1 "$CLI" update
} >"$LOG" 2>&1
update=$?
# What stopped the update: the pull, Homebrew and mise up each end with a
# "==> " line saying so. Read before doctor's output is appended.
failure=$(grep -E '^==> .*(failed|in the way|No upstream|rewritten|not on |not ahead)' "$LOG" | tail -1 | sed 's/^==> //; s/:$//')
after=$(git -C "$DOTFILES" rev-parse HEAD 2>/dev/null)

# Every upgrade, from mise up here and from agents-update.sh every four hours,
# leaves the previous version installed: a month of them came to 17 copies of
# Claude Code. prune keeps any version a running process or a project's config
# still uses, so an open session never loses its binary. A failed prune only
# leaves old copies behind, so it doesn't count against the run.
{
  echo
  echo "=== $(date '+%F %T') mise prune"
  mise prune --yes
} >>"$LOG" 2>&1

{
  echo
  echo "=== $(date '+%F %T') dotfiles doctor"
  "$CLI" doctor
} >>"$LOG" 2>&1
doctor=$?

pulled=0
[[ -n $before && -n $after && $before != "$after" ]] &&
  pulled=$(git -C "$DOTFILES" rev-list --count "$before..$after")
changes="No new commits"
(( pulled > 0 )) && changes="Pulled $pulled commit$( (( pulled == 1 )) || echo s)"

if (( update != 0 )); then
  notify "Dotfiles update failed" "${failure:-$changes} · click for the log" -open "file://$LOG"
elif (( doctor != 0 )); then
  # The first ✗ line names the problem; the log has the fix next to it
  problem=$(grep -m1 "✗" "$LOG" | sed 's/^ *✗ *//')
  notify "Dotfiles doctor found problems" "${problem:-See the log} · click for the log" -open "file://$LOG"
else
  notify "Dotfiles up to date" "$changes · all doctor checks passed" -open "file://$LOG"
fi

echo "$(date '+%F %T') update=$update doctor=$doctor pulled=$pulled"
