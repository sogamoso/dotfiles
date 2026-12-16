import CoreGraphics
import Foundation

// macOS sends no notice of the auto-hidden menu bar sliding into view.
// Poll its window by ID. A hidden menu sits one bar height above the screen.
let sketchybar = CommandLine.arguments[1]
let desktopMarker = CommandLine.arguments[2]
var ids: [CGWindowID] = []
var revealed = false
var topmost = false
var hidden: Bool?
var tick = 0

func findMenubars() -> [CGWindowID] {
  guard let all = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else { return [] }
  return all.compactMap { w in
    guard w[kCGWindowOwnerName as String] as? String == "Window Server",
      w[kCGWindowName as String] as? String == "Menubar" else { return nil }
    return w[kCGWindowNumber as String] as? CGWindowID
  }
}

func anyRevealed() -> Bool? {
  // A CFArray of raw window numbers, not of boxed values, is what this takes
  var raw = ids.map { UnsafeRawPointer(bitPattern: UInt($0)) }
  guard let list = CFArrayCreate(nil, &raw, raw.count, nil),
    let info = CGWindowListCreateDescriptionFromArray(list) as? [[String: Any]],
    info.count == ids.count else { return nil }
  return info.contains { w in
    guard let b = w[kCGWindowBounds as String] as? [String: Double],
      let y = b["Y"], let h = b["Height"] else { return false }
    return w[kCGWindowIsOnscreen as String] as? Bool == true && y > -h
  }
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
  if ids.isEmpty || tick % 50 == 0 { ids = findMenubars() }
  tick += 1
  let visible = ids.isEmpty ? nil : anyRevealed()
  if visible == nil { ids = [] }
  updateBar(menuVisible: visible, fullScreen: FileManager.default.fileExists(atPath: desktopMarker))
  Thread.sleep(forTimeInterval: 0.1)
}
