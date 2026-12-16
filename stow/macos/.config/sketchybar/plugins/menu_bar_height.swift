import AppKit
import CoreGraphics

// Print the native menu bar height in points.
//   (no args)    primary display height (used by sync_aerospace_gap.sh)
//   --notch      notched display height from safeAreaInsets.top, or 0 if none
//   --non-notch  non-notch display height from Window Server's Menubar window
let mode = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ""

func displayBounds(for screen: NSScreen) -> CGRect? {
  guard let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
    return nil
  }
  return CGDisplayBounds(num.uint32Value)
}

func menubarWindows() -> [(x: CGFloat, h: CGFloat)] {
  guard let windows = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else {
    return []
  }
  return windows.compactMap { w in
    let owner = w[kCGWindowOwnerName as String] as? String ?? ""
    let name = w[kCGWindowName as String] as? String ?? ""
    let layer = w[kCGWindowLayer as String] as? Int ?? 0
    let bounds = w[kCGWindowBounds as String] as? [String: CGFloat] ?? [:]
    let h = bounds["Height"] ?? 0
    guard owner == "Window Server", name == "Menubar",
      layer >= 23, layer <= 26, h >= 15, h <= 60 else { return nil }
    return (bounds["X"] ?? 0, h)
  }
}

let screens = NSScreen.screens
let primary = screens.first ?? NSScreen.main

if mode == "--notch" {
  let notchHeight = screens.map { $0.safeAreaInsets.top }.max() ?? 0
  print(Int(notchHeight))
  exit(0)
}

var menuBarHeight: CGFloat = 0

if mode == "--non-notch" {
  let nonNotchXs = screens
    .filter { $0.safeAreaInsets.top == 0 }
    .compactMap { displayBounds(for: $0)?.origin.x }
  let bars = menubarWindows()
  if let bar = bars.first(where: { b in nonNotchXs.contains { abs($0 - b.x) < 2 } }) {
    menuBarHeight = bar.h
  }
}

// On notched displays, safeAreaInsets.top is the exact notch and opaque menu
// bar height (e.g. 32pt), whereas Window Server's Menubar window includes an
// extra 1pt bottom hairline (33pt).
if menuBarHeight == 0, let screen = primary, screen.safeAreaInsets.top > 0 {
  menuBarHeight = screen.safeAreaInsets.top
}

// Non-notch displays when auto-hide is enabled (visibleFrame equals frame).
if menuBarHeight == 0 {
  let bars = menubarWindows()
  if let primaryBar = bars.first(where: { abs($0.x) < 2 }) ?? bars.first {
    menuBarHeight = primaryBar.h
  }
}

// Fallback to NSScreen visibleFrame delta.
if menuBarHeight == 0, let screen = primary {
  let visibleFrame = screen.visibleFrame
  let fullFrame = screen.frame
  menuBarHeight = fullFrame.height - visibleFrame.height - visibleFrame.origin.y
}

// Ultimate fallback to system default.
if menuBarHeight == 0 {
  menuBarHeight = NSStatusBar.system.thickness
}

print(Int(menuBarHeight))
