import CoreGraphics
import Foundation

// Keeps the bar above macOS's menu bar agent, whose unseen window over the
// menu bar strip swallows the first click on a bar item, and steps it down
// while the system menu bar is revealed, so the menu bar slides over it as
// before. macOS sends no notice of the reveal: the Menubar window sits one
// bar height above the screen and moves into view, so its position is polled,
// by window id, which costs next to nothing. Started by sketchybarrc.

let sketchybar = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "sketchybar"
var ids: [CGWindowID] = []
var revealed: Bool? = nil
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

func setTopmost(_ on: Bool) {
  let p = Process()
  p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
  p.arguments = [sketchybar, "--bar", "topmost=\(on ? "on" : "off")"]
  try? p.run()
  p.waitUntilExit()
}

while true {
  // Displays come and go, and the window with them, so look again now and then
  if ids.isEmpty || tick % 50 == 0 { ids = findMenubars() }
  tick += 1
  if !ids.isEmpty {
    if let now = anyRevealed() {
      if now != revealed {
        setTopmost(!now)
        revealed = now
      }
    } else {
      ids = []
    }
  }
  Thread.sleep(forTimeInterval: 0.1)
}
