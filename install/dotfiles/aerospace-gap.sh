#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

# sketchybar and the full screen desktop toggle rewrite the gaps in
# aerospace.toml, writing through the stow symlink into the tracked file. The
# filter keeps those edits out of commits (clean) and puts this Mac's gaps back
# when a pull rewrites the file (smudge); install/lib/aerospace-gap-filter.sh
# says how. Trade-off: a deliberate gap change won't stage either. Edit the
# numbers in the filter to move them.
FILTER="$REPO_DIR/install/lib/aerospace-gap-filter.sh"
git -C "$REPO_DIR" config filter.pin-aerospace-gap.clean "bash '$FILTER' clean"
git -C "$REPO_DIR" config filter.pin-aerospace-gap.smudge "bash '$FILTER' smudge"
