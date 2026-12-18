#!/usr/bin/env bash
# Centre a window on the screen it's on, keeping its size, the way Omarchy
# centres the floating windows it opens. AeroSpace floats a window where the app
# put it and has no command to centre one, so its window rules run this.
#
# Modes:
#   --pop             resize to Omarchy's pop-out size (1300x900, max 90% of screen)
#   --size WxH        resize to WxH (max 90% of screen)
#   --width N         override target width (with --pop or --size)
#   --height N        override target height (with --pop or --size)
#   --clamp           keep current size unless it exceeds 90% of the target screen
#   --screen NAME     centre on the NSScreen whose localizedName matches NAME
#   --title REGEX     centre the first window whose title matches REGEX
#
# Usage:
#   centre-window.sh [--pop | --size WxH | --clamp] [--width N] [--height N] [--screen NAME] [--title REGEX] [bundle_id]
set -euo pipefail

mode="" width=1300 height=900 screen="" title_regex=""
while [[ ${1:-} == --* ]]; do
  case $1 in
    --pop)    mode="resize"; shift ;;
    --clamp)  mode="clamp"; shift ;;
    --size)
      mode="resize"
      if [[ ${2:-} =~ ^([0-9]+)x([0-9]+)$ ]]; then
        width=${BASH_REMATCH[1]}
        height=${BASH_REMATCH[2]}
      else
        echo "Invalid --size (expected WxH): ${2:-}" >&2
        exit 64
      fi
      shift 2
      ;;
    --width)  width=$2; shift 2 ;;
    --height) height=$2; shift 2 ;;
    --screen) screen=$2; shift 2 ;;
    --title)  title_regex=$2; shift 2 ;;
    *)        echo "Usage: $0 [--pop | --size WxH | --clamp] [--width N] [--height N] [--screen NAME] [--title REGEX] [bundle_id]" >&2; exit 64 ;;
  esac
done

# AppKit counts y up from the bottom of the primary screen; window positions
# count down from its top, hence the flip.
osascript -l JavaScript - "${1:-}" "$mode" "$width" "$height" "$screen" "$title_regex" <<'EOF' >/dev/null
ObjC.import("AppKit")
function run([bundleId, mode, targetWidth, targetHeight, screenName, titlePattern]) {
  const events = Application("System Events")
  const procs = bundleId
    ? events.processes.whose({ bundleIdentifier: bundleId })
    : events.processes.whose({ frontmost: true })
  const titleRe = titlePattern ? new RegExp(titlePattern) : null
  // A window just detected may not be on screen yet
  let win
  for (let i = 0; i < 20 && !win; i++) {
    if (procs.length > 0) {
      let wins = []
      try { wins = procs[0].windows() } catch (e) {}
      if (titleRe) {
        win = wins.find((w) => {
          let t = ""
          try { t = w.name() } catch (e) {}
          if (!t) { try { t = w.title() } catch (e) {} }
          return titleRe.test(String(t || ""))
        })
      } else if (wins.length > 0) {
        win = wins[0]
      }
    }
    if (!win) delay(0.05)
  }
  if (!win) return

  let targetScreen = $.NSScreen.mainScreen
  if (screenName) {
    const screens = $.NSScreen.screens
    for (let i = 0; i < screens.count; i++) {
      const s = screens.objectAtIndex(i)
      if (ObjC.unwrap(s.localizedName) === screenName) {
        targetScreen = s
        break
      }
    }
  }

  const visible = targetScreen.visibleFrame
  const primaryHeight = $.NSScreen.screens.objectAtIndex(0).frame.size.height
  const top = primaryHeight - (visible.origin.y + visible.size.height)
  const maxW = visible.size.width * 0.9
  const maxH = visible.size.height * 0.9

  if (mode === "resize") {
    win.size = [
      Math.round(Math.min(Number(targetWidth), maxW)),
      Math.round(Math.min(Number(targetHeight), maxH)),
    ]
  } else if (mode === "clamp") {
    const [curW, curH] = win.size()
    if (curW > maxW || curH > maxH) {
      win.size = [
        Math.round(Math.min(curW, maxW)),
        Math.round(Math.min(curH, maxH)),
      ]
    }
  }

  const [width, height] = win.size()
  win.position = [
    Math.round(visible.origin.x + (visible.size.width - width) / 2),
    Math.round(top + (visible.size.height - height) / 2),
  ]
}
EOF
