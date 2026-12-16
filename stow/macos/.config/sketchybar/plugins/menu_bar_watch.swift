import CoreGraphics
import Darwin
import Foundation

// macOS sends no notice of the auto-hidden menu bar sliding into view.
// Poll its window by ID. A hidden menu sits one bar height above its display.
let sketchybar = CommandLine.arguments[1]
let desktopMarker = CommandLine.arguments[2]
let parentPid: pid_t = CommandLine.arguments.count > 3 ? (pid_t(CommandLine.arguments[3]) ?? 0) : 0
let _ = signal(SIGUSR1, SIG_IGN)
var cachedDisplays: [CGRect] = []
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

func findMenubars(displays: [CGRect]) -> [CGWindowID: Double] {
  guard let all = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else { return [:] }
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

func screenLocked() -> Bool {
  (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
}

func cursorNearTopEdge(displays: [CGRect]) -> Bool {
  guard let loc = CGEvent(source: nil)?.location else { return false }
  if displays.isEmpty { return loc.y <= 48 }
  return displays.contains { d in
    loc.x >= d.minX && loc.x <= d.maxX && loc.y >= d.minY - 8 && loc.y <= d.minY + 48
  }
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

func setupKqueue() -> Int32 {
  let kq = kqueue()
  guard kq >= 0 else { return -1 }

  // Wake immediately when fullscreen-desktop.sh toggles the desktop marker.
  var sigEv = kevent(
    ident: UInt(SIGUSR1),
    filter: Int16(EVFILT_SIGNAL),
    flags: UInt16(EV_ADD | EV_CLEAR),
    fflags: 0,
    data: 0,
    udata: nil
  )
  _ = kevent(kq, &sigEv, 1, nil, 0, nil)

  // Exit immediately if the SketchyBar process we watch goes away.
  if parentPid > 0 {
    var procEv = kevent(
      ident: UInt(parentPid),
      filter: Int16(EVFILT_PROC),
      flags: UInt16(EV_ADD | EV_ONESHOT),
      fflags: UInt32(NOTE_EXIT),
      data: 0,
      udata: nil
    )
    if kevent(kq, &procEv, 1, nil, 0, nil) < 0 && errno == ESRCH {
      exit(0)
    }
  }
  return kq
}

func waitOrExit(kq: Int32, seconds: Double) {
  if kq < 0 {
    if parentPid > 0 && kill(parentPid, 0) != 0 && errno == ESRCH { exit(0) }
    Thread.sleep(forTimeInterval: seconds)
    return
  }
  var ts = timespec(
    tv_sec: Int(seconds),
    tv_nsec: Int((seconds - Double(Int(seconds))) * 1_000_000_000)
  )
  var ev = kevent()
  let n = kevent(kq, nil, 0, &ev, 1, &ts)
  if n > 0 && ev.filter == Int16(EVFILT_PROC) {
    exit(0)
  }
}

let kq = setupKqueue()

while true {
  let fullScreen = FileManager.default.fileExists(atPath: desktopMarker)
  if topmost && screenLocked() {
    updateBar(menuVisible: nil, fullScreen: fullScreen)
    waitOrExit(kq: kq, seconds: 1.0)
    continue
  }

  // Displays come and go, and the window with them, so look again now and then
  let now = CFAbsoluteTimeGetCurrent()
  if ids.isEmpty || now - lastScan >= 5.0 {
    cachedDisplays = activeDisplayBounds()
    menubarTops = findMenubars(displays: cachedDisplays)
    ids = Array(menubarTops.keys)
    lastScan = now
  }
  let state = ids.isEmpty ? nil : menuState()
  if state == nil { ids = [] }
  updateBar(menuVisible: state?.revealed, fullScreen: fullScreen)

  let interval: Double
  if state?.active == true || revealed {
    interval = 0.008
  } else if cursorNearTopEdge(displays: cachedDisplays) {
    interval = 0.02
  } else {
    interval = 0.25
  }
  waitOrExit(kq: kq, seconds: interval)
}
