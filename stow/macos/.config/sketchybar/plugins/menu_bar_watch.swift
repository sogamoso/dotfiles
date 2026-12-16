import CoreGraphics
import Darwin
import Foundation

// macOS sends no notice of the auto-hidden menu bar sliding into view.
// Poll its window by ID. A hidden menu sits one bar height above its display.
let sketchybar = CommandLine.arguments[1]
let desktopMarker = CommandLine.arguments[2]
var menubarTops: [CGWindowID: Double] = [:]
var ids: [CGWindowID] = []
var revealed = false
var topmost = false
var hidden: Bool?
var lastScan: CFAbsoluteTime = 0

func activeDisplayBounds() -> [CGRect] {
  var count: UInt32 = 0
  guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
  var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
  guard CGGetActiveDisplayList(count, &displays, &count) == .success else { return [] }
  return displays.prefix(Int(count)).map { CGDisplayBounds($0) }
}

func findMenubars() -> [CGWindowID: Double] {
  guard let all = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else { return [:] }
  let displays = activeDisplayBounds()
  var result: [CGWindowID: Double] = [:]
  for w in all {
    guard w[kCGWindowOwnerName as String] as? String == "Window Server",
      w[kCGWindowName as String] as? String == "Menubar",
      let id = w[kCGWindowNumber as String] as? CGWindowID else { continue }
    let b = w[kCGWindowBounds as String] as? [String: Double]
    let x = b?["X"] ?? 0
    let y = b?["Y"] ?? 0
    let sameX = displays.filter { abs(Double($0.origin.x) - x) < 2 }
    let match = (sameX.isEmpty ? displays : sameX).min {
      abs(y - Double($0.origin.y)) < abs(y - Double($1.origin.y))
    }
    result[id] = match.map { Double($0.origin.y) } ?? 0
  }
  return result
}

// Wait until the native menu bar sits flush at the display top before hiding
// SketchyBar, and restore SketchyBar on the first pixel of slide-out, so
// wallpaper does not flash between them.
func menuState() -> (revealed: Bool, active: Bool)? {
  // A CFArray of raw window numbers, not of boxed values, is what this takes
  var raw = ids.map { UnsafeRawPointer(bitPattern: UInt($0)) }
  guard let list = CFArrayCreate(nil, &raw, raw.count, nil),
    let info = CGWindowListCreateDescriptionFromArray(list) as? [[String: Any]],
    info.count == ids.count else { return nil }
  var anyRevealed = false
  var anyActive = false
  for w in info {
    guard w[kCGWindowIsOnscreen as String] as? Bool == true else { continue }
    anyActive = true
    if let id = w[kCGWindowNumber as String] as? CGWindowID,
      let topY = menubarTops[id],
      let b = w[kCGWindowBounds as String] as? [String: Double],
      let y = b["Y"], y >= topY - 0.5 {
      anyRevealed = true
    }
  }
  return (anyRevealed, anyActive)
}

// Foundation.Process adds ~65ms of overhead per call without a run loop;
// posix_spawnp keeps each SketchyBar IPC call around 5ms.
func runSketchybar(_ args: [String]) -> Bool {
  var pid: pid_t = 0
  let cArgs = ([sketchybar] + args).map { strdup($0) } + [nil]
  defer { for ptr in cArgs { free(ptr) } }
  guard posix_spawnp(&pid, sketchybar, nil, nil, cArgs, environ) == 0 else { return false }
  var status: Int32 = 0
  while waitpid(pid, &status, 0) < 0 {
    if errno != EINTR { return false }
  }
  return (status & 0x7f) == 0 && (status >> 8) == 0
}

func updateBar(menuVisible: Bool?, fullScreen: Bool) {
  if let menuVisible { revealed = menuVisible }

  // Wait for a valid observation before covering the system menu. Setting
  // topmost even to its current value destroys every SketchyBar item window.
  let raise = !topmost && menuVisible != nil
  let hide = fullScreen || revealed
  guard raise || hidden != hide else { return }

  var args = ["--bar"]
  if raise { args.append("topmost=on") }
  args.append("hidden=\(hide ? "on" : "off")")
  guard runSketchybar(args) else { return }
  if raise { topmost = true }
  hidden = hide
}

while true {
  // Displays come and go, and the window with them, so look again now and then
  let now = CFAbsoluteTimeGetCurrent()
  if ids.isEmpty || now - lastScan >= 5.0 {
    menubarTops = findMenubars()
    ids = Array(menubarTops.keys)
    lastScan = now
  }
  let state = ids.isEmpty ? nil : menuState()
  if state == nil { ids = [] }
  updateBar(menuVisible: state?.revealed, fullScreen: FileManager.default.fileExists(atPath: desktopMarker))
  Thread.sleep(forTimeInterval: (state?.active == true || revealed) ? 0.008 : 0.04)
}
