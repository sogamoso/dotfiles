import CoreGraphics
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

// Wait until the native menu bar covers the strip before hiding SketchyBar, and
// restore SketchyBar the moment the menu starts sliding away, so wallpaper does
// not flash between them.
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
      let y = b["Y"], y >= topY - 3 {
      anyRevealed = true
    }
  }
  return (anyRevealed, anyActive)
}

func updateBar(menuVisible: Bool?, fullScreen: Bool) {
  if let menuVisible { revealed = menuVisible }

  // Wait for a valid observation before covering the system menu. Setting
  // topmost even to its current value destroys every SketchyBar item window.
  let raise = !topmost && menuVisible != nil
  let hide = fullScreen || revealed
  guard raise || hidden != hide else { return }

  let p = Process()
  p.executableURL = URL(fileURLWithPath: sketchybar)
  var args = ["--bar"]
  if raise { args.append("topmost=on") }
  args.append("hidden=\(hide ? "on" : "off")")
  p.arguments = args
  do { try p.run() } catch { return }
  p.waitUntilExit()
  guard p.terminationStatus == 0 else { return }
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
  Thread.sleep(forTimeInterval: (state?.active == true || revealed) ? 0.016 : 0.04)
}
