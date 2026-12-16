#!/usr/bin/env bash
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
plugin_dir="$repo/stow/macos/.config/sketchybar/plugins"

test_dir=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-swift-test.XXXXXX")
cleanup() {
  for pid in "${pids[@]:-}"; do
    kill "$pid" 2>/dev/null || true
  done
  rm -rf "$test_dir"
}
pids=()
trap cleanup EXIT

# 1. Every SketchyBar Swift helper must compile cleanly with -O and -warnings-as-errors.
for src in "$plugin_dir"/*.swift; do
  name=$(basename "$src" .swift)
  swiftc -O -warnings-as-errors "$src" -o "$test_dir/$name"
done

# 2. menu_bar_height modes must exit cleanly and print integer point values.
for arg in "" "--notch" "--non-notch"; do
  if [[ -n $arg ]]; then
    out=$("$test_dir/menu_bar_height" "$arg")
  else
    out=$("$test_dir/menu_bar_height")
  fi
  [[ $out =~ ^[0-9]+$ ]] || { echo "Unexpected menu_bar_height ($arg) output: $out" >&2; exit 1; }
done

# 3. Exercise menu_bar_watch's state machine (failure retry, single topmost raise,
#    hidden toggling, and full-screen desktop precedence).
cat >"$test_dir/bar" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
if [[ -f $TESTDIR/fail ]]; then
  rm -f "$TESTDIR/fail"
  exit 1
fi
printf '%s\n' "$*" >>"$TESTDIR/calls"
MOCK
chmod +x "$test_dir/bar"

export TESTDIR="$test_dir"
: >"$test_dir/calls"
touch "$test_dir/fail"
sed '/^let kq = setupKqueue()/,$d' "$plugin_dir/menu_bar_watch.swift" >"$test_dir/scenarios.swift"
cat >>"$test_dir/scenarios.swift" <<'SWIFT'
for (menu, full) in [
  (false, false), (false, false), (true, false), (nil, false),
  (true, false), (false, false), (false, true), (true, true),
  (false, true), (false, false), (true, false), (true, true),
  (true, false), (false, false)
] as [(Bool?, Bool)] {
  updateBar(menuVisible: menu, fullScreen: full)
}
SWIFT
swiftc -O -warnings-as-errors "$test_dir/scenarios.swift" -o "$test_dir/scenarios"
"$test_dir/scenarios" "$test_dir/bar" "$test_dir/marker" 0
diff -u - "$test_dir/calls" <<'EXPECTED'
--bar topmost=on hidden=off
--bar hidden=on
--bar hidden=off
--bar hidden=on
--bar hidden=off
--bar hidden=on
--bar hidden=off
EXPECTED

# 4. Exercise kqueue SIGUSR1 wakeup (must interrupt a long sleep promptly) and
#    instant exit on parent PID death, independent of host menu-bar auto-hide.
sed '/^let kq = setupKqueue()/,$d' "$plugin_dir/menu_bar_watch.swift" >"$test_dir/kqueue_wake.swift"
cat >>"$test_dir/kqueue_wake.swift" <<'SWIFT'
let kq = setupKqueue()
print("READY")
fflush(stdout)
let t0 = CFAbsoluteTimeGetCurrent()
waitOrExit(kq: kq, seconds: 5.0)
let elapsed = CFAbsoluteTimeGetCurrent() - t0
print(String(format: "WOKE %.3f", elapsed))
if elapsed >= 2.0 { exit(1) }
SWIFT
swiftc -O -warnings-as-errors "$test_dir/kqueue_wake.swift" -o "$test_dir/kqueue_wake"
"$test_dir/kqueue_wake" "$test_dir/bar" "$test_dir/marker" 0 >"$test_dir/wake.out" &
wake_pid=$!
pids+=("$wake_pid")
for _ in $(seq 1 40); do
  grep -Fxq "READY" "$test_dir/wake.out" && break
  sleep 0.05
done
grep -Fxq "READY" "$test_dir/wake.out" || { echo "kqueue_wake did not start in time" >&2; exit 1; }
kill -USR1 "$wake_pid"
wait "$wake_pid"
grep -q '^WOKE ' "$test_dir/wake.out" || { echo "kqueue_wake did not wake on SIGUSR1" >&2; exit 1; }

sleep 30 &
dummy_parent=$!
pids+=("$dummy_parent")

"$test_dir/menu_bar_watch" "$test_dir/bar" "$test_dir/dotfiles-fullscreen-desktop" "$dummy_parent" &
watcher_pid=$!
pids+=("$watcher_pid")
sleep 0.2
kill -0 "$watcher_pid" 2>/dev/null || { echo "menu_bar_watch exited prematurely" >&2; exit 1; }

kill "$dummy_parent"
wait "$dummy_parent" 2>/dev/null || true

exited=0
for _ in $(seq 1 40); do
  if ! kill -0 "$watcher_pid" 2>/dev/null; then
    exited=1
    break
  fi
  sleep 0.05
done
(( exited == 1 )) || { echo "menu_bar_watch did not exit after its parent died" >&2; exit 1; }
wait "$watcher_pid" 2>/dev/null || true

echo 'SketchyBar Swift checks passed'
