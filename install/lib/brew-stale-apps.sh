#!/usr/bin/env bash
# Repairs or clears app bundles left behind in the Caskroom by interrupted
# upgrades.
#
# A cask's Caskroom entry for an installed app is a symlink to
# /Applications. When an upgrade is cut short (Homebrew autoupdate running
# while the app is open, a sudo timeout, or an app that updated itself
# mid-move), Homebrew can leave a real copy of the app there instead. Every
# later upgrade then moves /Applications' copy back into the Caskroom to
# uninstall it, finds that path taken and fails with "It seems there is already
# an App at ...".
#
# Two cases:
# - /Applications/<App>.app is intact (has Contents/Info.plist): the Caskroom
#   copy is stale, so it goes to the Trash, recoverable, rather than deleted.
# - /Applications/<App>.app was emptied by Homebrew's upgrade backup (Ventura+
#   removes only the bundle's contents to preserve macOS app data) and the
#   Caskroom holds an intact copy: restore it in place and relink Caskroom so
#   both the app and the next brew upgrade work again.
#
# Guarded against active Homebrew runs so we never race an upgrade in flight.
# Sourced by install/macos/brew.sh and by `dotfiles brew`, before `brew bundle`.

brew_clear_stale_apps() {
  local prefix lsregister stamp app name parent
  prefix=$(brew --prefix)
  lsregister="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
  stamp=$(date +%s)

  if pgrep -f '[H]omebrew/brew\.rb' >/dev/null 2>&1; then
    echo "==> Skipping Caskroom app check: Homebrew is currently running"
    return 0
  fi

  # -type d excludes the normal symlinks; -prune skips nested Helper.app bundles.
  # Depth 3-4 covers both Caskroom/<cask>/<ver>/<App>.app and nested archives
  # like Caskroom/<cask>/<ver>/<dir>/<App>.app.
  while IFS= read -r -d '' app; do
    name=${app##*/}
    [[ -d "/Applications/$name" ]] || continue

    if [[ ! -f "/Applications/$name/Contents/Info.plist" ]]; then
      if [[ -z $(ls -A "/Applications/$name" 2>/dev/null) && -f "$app/Contents/Info.plist" ]]; then
        if mv "$app/Contents" "/Applications/$name/Contents"; then
          rmdir "$app" 2>/dev/null || true
          if [[ $app == *.upgrading/* ]]; then
            parent=$(dirname "$app")
            rmdir "$parent" 2>/dev/null || true
            [[ $parent != *.upgrading ]] && rmdir "$(dirname "$parent")" 2>/dev/null || true
          else
            ln -sfn "/Applications/$name" "$app"
          fi
          touch "/Applications/$name" 2>/dev/null || true
          [[ -x $lsregister ]] && "$lsregister" -f "/Applications/$name" >/dev/null 2>&1 || true
          echo "==> Restored empty /Applications/$name from $app"
        else
          echo "==> Couldn't restore /Applications/$name from $app"
        fi
      else
        echo "==> /Applications/$name looks incomplete; leaving $app untouched"
      fi
      continue
    fi

    # Callers run under set -e, and a failed move must not skip what follows
    # brew bundle (the firewall steps, in `dotfiles brew`)
    if mv "$app" "$HOME/.Trash/${name%.app} (Caskroom $stamp).app"; then
      echo "==> Moved a stale $app to the Trash"
      if [[ $app == *.upgrading/* ]]; then
        parent=$(dirname "$app")
        rmdir "$parent" 2>/dev/null || true
        [[ $parent != *.upgrading ]] && rmdir "$(dirname "$parent")" 2>/dev/null || true
      fi
    else
      echo "==> Couldn't move a stale $app to the Trash; its cask may fail to upgrade"
    fi
  done < <(find "$prefix/Caskroom" -mindepth 3 -maxdepth 4 -type d -name '*.app' -prune -print0 2>/dev/null)
  return 0
}
