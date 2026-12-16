import AppKit
import CoreGraphics

// Get native menu bar height.
var menuBarHeight: CGFloat = 0

// Strategy 1: On notched displays, safeAreaInsets.top is the exact notch and
// opaque menu bar height (e.g. 32pt), whereas Window Server's Menubar window
// includes an extra 1pt bottom hairline (33pt) that makes SketchyBar stick out
// below the notch and native bar.
if let screen = NSScreen.screens.first ?? NSScreen.main, screen.safeAreaInsets.top > 0 {
  menuBarHeight = screen.safeAreaInsets.top
}

// Strategy 2: Look for Window Server's Menubar window (needed on non-notch
// displays when auto-hide is enabled, where visibleFrame equals frame).
if menuBarHeight == 0,
  let windows = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] {
  for w in windows {
    let owner = w[kCGWindowOwnerName as String] as? String ?? ""
    let name = w[kCGWindowName as String] as? String ?? ""
    let layer = w[kCGWindowLayer as String] as? Int ?? 0
    let bounds = w[kCGWindowBounds as String] as? [String: CGFloat] ?? [:]
    let h = bounds["Height"] ?? 0

    if owner == "Window Server" && name == "Menubar" && layer >= 23 && layer <= 26 && h >= 15 && h <= 60 {
      menuBarHeight = h
      break
    }
  }
}

// Strategy 3: Fallback - use NSScreen main menu bar height
if menuBarHeight == 0, let screen = NSScreen.screens.first ?? NSScreen.main {
  let visibleFrame = screen.visibleFrame
  let fullFrame = screen.frame
  menuBarHeight = fullFrame.height - visibleFrame.height - visibleFrame.origin.y
}

// Strategy 4: Ultimate fallback - use system default
if menuBarHeight == 0 {
  menuBarHeight = NSStatusBar.system.thickness
}

print(Int(menuBarHeight))
