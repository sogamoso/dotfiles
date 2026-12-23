#!/usr/bin/env bash
# Sourced by dotfiles — repo sync, stow, reload, update, and status.

run() { echo "==> $*"; "$@"; }

cmd_pull() {
  # A fetch and a fast-forward rather than git pull: pull.rebase makes pull a
  # rebase, which needs a clean tree, and --autostash would stash the work of an
  # agent session in this checkout, leaving it in a stash when it conflicts. A
  # fast-forward goes ahead past uncommitted changes, and refuses rather than
  # overwrite one, such as a settings.json Claude Code rewrote.
  if run git -C "$DOTFILES" fetch && run git -C "$DOTFILES" merge --ff-only '@{upstream}'; then
    return
  fi
  explain_pull_failure
  return 1
}

# `git merge --ff-only` prints the same "Not possible to fast-forward" whether you
# have local commits to push or upstream history was rewritten under you — and the
# fixes are opposites. Say which one it is and name the command that resolves it.
explain_pull_failure() {
  local upstream ahead
  upstream=$(git -C "$DOTFILES" rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null || echo "")

  if [[ -n $(git -C "$DOTFILES" status --porcelain) ]]; then
    echo "==> Uncommitted changes, which may be in the way:"
    git -C "$DOTFILES" status --short | sed 's/^/    /'
    echo "    If the error above names one, an agent session may be working on it:"
    echo "    commit it, or drop a tool's rewrite of it, then: dotfiles pull"
    return
  fi

  if [[ -z $upstream ]]; then
    echo "==> No upstream is configured for this branch"
    echo "    Set one with: git -C $DOTFILES branch --set-upstream-to=origin/main"
    return
  fi

  if ! git -C "$DOTFILES" merge-base HEAD "$upstream" >/dev/null 2>&1; then
    echo "==> $upstream shares no history with this checkout — it was rewritten"
    echo "    Discard local history: git -C $DOTFILES reset --hard $upstream"
    echo "    Or re-clone the repo for a smaller .git"
    return
  fi

  ahead=$(git -C "$DOTFILES" rev-list --count "$upstream..HEAD")
  if (( ahead > 0 )); then
    echo "==> $ahead local commit(s) are not on $upstream"
    echo "    Rebase them on top: git -C $DOTFILES pull"
    echo "    Then publish them:  git -C $DOTFILES push"
    return
  fi

  echo "==> Branch is not ahead of $upstream — see the git error above"
  echo "    Usually network or SSH auth. Retry with: dotfiles pull"
}

cmd_brew() {
  if (( ! IS_DARWIN )); then
    echo "==> Homebrew is macOS-only; skipping"
    return 0
  fi
  local bundle_failed=0
  (source "$DOTFILES/install/lib/brew-trust.sh"; brew_trust_taps "$DOTFILES/Brewfile")
  (source "$DOTFILES/install/lib/brew-stale-apps.sh"; brew_clear_stale_apps)
  # One cask failing (often one that needs sudo) shouldn't skip the firewall
  # and autoupdate steps below; report it at the end instead
  # Unattended (the daily agent), only install what's missing: upgrades are
  # brew autoupdate's job at 04:00 (without --sudo, so neither run blocks on a
  # password prompt; .pkg casks that need sudo upgrade on interactive `dotfiles brew`)
  local bundle_args=(--file="$DOTFILES/Brewfile")
  [[ -n ${DOTFILES_UNATTENDED:-} ]] && bundle_args+=(--no-upgrade)
  run brew bundle install "${bundle_args[@]}" || bundle_failed=1
  (source "$DOTFILES/install/lib/agent-copies.sh"; agent_copies_remove)
  (source "$DOTFILES/install/lib/brew-autoupdate.sh"; brew_autoupdate_ensure) ||
    echo "==> brew autoupdate start failed; continuing without daily autoupdate"
  # Allow upgraded tailscaled and mosh-server through the firewall and restart
  # a tailscaled left on its old binary; sudo only when something changed.
  # The daemon then does the same after background upgrades.
  # Checked by hand: update calls this with ||, which turns set -e off in here
  local firewall_failed=0
  run "$HOME/.config/dotfiles/firewall.sh" || firewall_failed=1
  run "$HOME/.config/dotfiles/firewall.sh" --install || firewall_failed=1
  if (( firewall_failed )); then
    echo "==> firewall step failed; see its output above"
  fi
  if (( bundle_failed )); then
    echo "==> brew bundle failed for some Brewfile entries; see its output above"
  fi
  (( bundle_failed == 0 && firewall_failed == 0 ))
}

cmd_stow() {
  run "$DOTFILES/install/dotfiles/stow.sh"
}

cmd_reload() {
  cmd_stow
  # Ensure this machine has its own passphrase-less SSH signing key and an
  # up-to-date merged allowed_signers file. Instant and idempotent.
  run "$DOTFILES/install/dotfiles/git-signing.sh"
  # Git filters live in .git/config, which no pull updates, so a changed filter
  # would otherwise only reach this checkout on the next bootstrap. Both scripts
  # just run `git config`, so rerunning them is instant and idempotent.
  local filter
  local filters=(coderabbit)
  (( IS_DARWIN )) && filters=(aerospace-gap coderabbit)
  for filter in "${filters[@]}"; do
    run "$DOTFILES/install/dotfiles/$filter.sh"
  done
  # Claude Code and Grok own their settings files, so restowing doesn't sync them.
  run "$DOTFILES/install/dotfiles/claude-settings.sh"
  run "$DOTFILES/install/dotfiles/grok.sh"
  # Skills are linked, not stowed, so restowing doesn't pick up a new one, a
  # renamed category, or a dropped one. Cheap when nothing changed.
  local skills="$DOTFILES/install/dotfiles/skills.sh"
  [[ -x $skills ]] && run "$skills"
  # Antigravity's plugins.json names checkouts by absolute path, so it's
  # written per machine rather than stowed
  run "$DOTFILES/install/dotfiles/antigravity.sh"
  # MCP servers and retired plugins, so every machine converges on the repo
  # without a bootstrap. Both are local and quick; installs stay in bootstrap.
  run "$DOTFILES/install/dotfiles/mcp.sh"
  run "$DOTFILES/install/dotfiles/agents-retired.sh"
  run "$DOTFILES/install/dotfiles/privacy.sh"
  # The login agent publishes the session environment only at login, so a
  # value added to it (such as the Vercel telemetry opt-out) would otherwise
  # wait for the next restart. Apps already open keep their old environment.
  if (( IS_DARWIN )); then
    local label
    for label in com.sogamoso.uidotsh-token com.sogamoso.workhours.caffeinate-run com.sogamoso.workhours.caffeinate-watch com.sogamoso.workhours.sleep-if-idle; do
      launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
    done
    launchctl unsetenv UIDOTSH_TOKEN 2>/dev/null || true
    if [[ -f "$HOME/Library/LaunchAgents/com.sogamoso.session-env.plist" ]] &&
      ! launchctl print "gui/$(id -u)/com.sogamoso.session-env" >/dev/null 2>&1; then
      launchctl enable "gui/$(id -u)/com.sogamoso.session-env" 2>/dev/null || true
      launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/com.sogamoso.session-env.plist" 2>/dev/null || true
    fi
    run "$HOME/.config/dotfiles/session-env.sh"
  fi
  if command -v sketchybar >/dev/null 2>&1; then
    # The agents widget's collectors come from a pinned Omarchy checkout, which
    # a bumped pin moves only when this runs
    run "$DOTFILES/install/macos/omarchy-agents.sh"
    # Clear the markers that stop sketchybarrc retrying Swift helper builds, so
    # a repaired toolchain gets picked up here rather than staying failed.
    rm -f "$HOME"/.cache/sketchybar/*.failed
    run sketchybar --reload
  fi
  if command -v aerospace >/dev/null 2>&1; then
    local gap_sync="$HOME/.config/sketchybar/plugins/sync_aerospace_gap.sh"
    [[ -x $gap_sync ]] && run "$gap_sync"
    run timeout -k 1 3 aerospace reload-config
  fi
  # herdr's server keeps running the old binary after an upgrade, which leaves
  # the CLI failing with protocol_mismatch until the service is restarted.
  # Restarting exits pane processes, so only do it once that has actually
  # happened rather than on every reload. An upgrade that keeps the protocol
  # still leaves the server on a deleted binary, which costs its panes every
  # TCC grant; doctor flags that one and leaves the restart to you.
  if command -v herdr >/dev/null 2>&1; then
    if herdr tab list 2>&1 | grep -q protocol_mismatch; then
      run launchctl kickstart -k "gui/$(id -u)/com.sogamoso.herdr-server"
    fi
    # After the restart, so the link reaches a server that speaks its protocol
    run "$DOTFILES/install/dotfiles/herdr-plugins.sh"
    run "$DOTFILES/install/dotfiles/herdr-integrations.sh"
    run "$DOTFILES/install/dotfiles/herdr-machines.sh"
  fi
  # btop's config is a copy btop owns, seeded only when missing
  if [[ "$(uname -s)" == "Darwin" && -x "$DOTFILES/install/macos/btop.sh" ]]; then
    run "$DOTFILES/install/macos/btop.sh"
  fi
  if [[ "$(uname -s)" == "Darwin" && -x "$DOTFILES/install/macos/neovim.sh" ]]; then
    run "$DOTFILES/install/macos/neovim.sh"
  fi
  # Apps with no cask, otherwise installed only by bootstrap. Instant once
  # they're in place, and a failed download only warns.
  if [[ "$(uname -s)" == "Darwin" && -x "$DOTFILES/install/macos/apps.sh" ]]; then
    run "$DOTFILES/install/macos/apps.sh"
  fi
  # Rex's theme and font are keys in its preferences, which only exist once
  # Rex has been opened, so bootstrap alone can miss them
  if [[ "$(uname -s)" == "Darwin" && -x "$DOTFILES/install/macos/rex.sh" ]]; then
    run "$DOTFILES/install/macos/rex.sh"
  fi
  # The Herdr app's theme, picked through its window, so only while it's open
  # Picks T3 Code's theme again, and installs its CLI or service if either went missing
  run "$DOTFILES/install/dotfiles/t3-code.sh"
  if (( IS_DARWIN )) && [[ -x "$DOTFILES/install/macos/herdr-app.sh" ]]; then
    run "$DOTFILES/install/macos/herdr-app.sh"
  fi
  if (( ! IS_DARWIN )); then
    local omarchy_script
    for omarchy_script in bashrc.sh herdr-keys.sh; do
      [[ -x "$DOTFILES/install/omarchy/$omarchy_script" ]] && run "$DOTFILES/install/omarchy/$omarchy_script"
    done
  fi
}

cmd_update() {
  local before=""
  if [[ -z ${DOTFILES_PULLED:-} ]]; then
    before=$(git -C "$DOTFILES" rev-parse HEAD)
    cmd_pull
  fi
  # Bash parsed this script's functions before the pull, so a pull that changed
  # them would run the rest of the update on the old version
  if [[ -n $before ]] && ! git -C "$DOTFILES" diff --quiet "$before" HEAD -- stow/dotfiles/.local/bin/dotfiles lib/dotfiles; then
    echo "==> The dotfiles CLI changed; continuing the update with the new version"
    DOTFILES="$DOTFILES" DOTFILES_PULLED=1 exec "$DOTFILES/stow/dotfiles/.local/bin/dotfiles" update
  fi
  # A cask that needs sudo fails brew without a terminal, as in the daily
  # agent's run; the restow and reloads still apply, and the failure is
  # reported at the end
  local brew_failed=0
  if (( IS_DARWIN )); then
    cmd_brew || brew_failed=1
  fi
  # In a subshell with set -e of its own, so the first failing step stops the
  # reload, as it would on its own, without ending the update before mise up
  # and the summary. Under || or if, set -e would be off for the whole reload.
  local reload_failed=0
  set +e
  (set -e; cmd_reload)
  reload_failed=$?
  set -e
  # Every installed mise tool, as omarchy update does: an update is a request
  # for current versions, so mise's cooldown on new releases is skipped, the
  # same call the mup alias makes. Tools never run stay uninstalled.
  local mise_failed=0
  MISE_MINIMUM_RELEASE_AGE=0 run mise up || mise_failed=1
  # A manual update ends with the checks the daily run makes. That run calls
  # doctor itself, to report the update and the checks apart.
  local doctor_failed=0
  if [[ -z ${DOTFILES_UNATTENDED:-} ]]; then
    cmd_doctor || doctor_failed=1
  fi
  if (( brew_failed )); then
    echo "==> Homebrew step failed; run dotfiles brew in a terminal to finish it"
    return 1
  fi
  if (( reload_failed )); then
    echo "==> dotfiles reload failed; see its output above"
    return 1
  fi
  if (( mise_failed )); then
    echo "==> mise up failed; see its output above"
    return 1
  fi
  return "$doctor_failed"
}

cmd_status() {
  cd "$DOTFILES"
  echo "==> Repo: $DOTFILES"
  echo "==> Branch: $(git rev-parse --abbrev-ref HEAD)"
  git fetch --quiet origin 2>/dev/null || true
  local upstream ahead behind
  upstream=$(git rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null || echo "")
  if [[ -n $upstream ]]; then
    ahead=$(git rev-list --count "$upstream..HEAD" 2>/dev/null || echo "?")
    behind=$(git rev-list --count "HEAD..$upstream" 2>/dev/null || echo "?")
    echo "==> Vs $upstream: $ahead ahead, $behind behind"
  fi
  # A clean filter's command lives in .git/config, which is never cloned, so a
  # machine that hasn't bootstrapped shows filtered files as dirty for no
  # visible reason. Name the missing ones instead.
  local missing=()
  while IFS= read -r name; do
    git config --get "filter.$name.clean" >/dev/null || missing+=("$name")
  done < <(sed -n 's/.*filter=\([A-Za-z0-9_-]*\).*/\1/p' .gitattributes | sort -u)
  if (( ${#missing[@]} )); then
    echo "==> Missing git filters: ${missing[*]}"
    echo "    Run dotfiles reload to configure them"
  fi

  # Links from a previous checkout location survive a move and silently stop
  # working — see install/lib/stow-orphans.sh. Naming them beats hunting for a
  # config that stopped applying for no visible reason.
  local orphans
  orphans=$(source "$DOTFILES/install/lib/stow-orphans.sh"; stow_orphans "$DOTFILES/stow" | wc -l | tr -d ' ')
  if (( orphans > 0 )); then
    echo "==> Orphaned symlinks: $orphans"
    echo "    Run dotfiles stow to clear them"
  fi

  echo "==> Working tree:"
  git status --short
}
