#!/usr/bin/env bash
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
timeout_bin=$(command -v timeout) || {
  echo 'timeout is required for the AeroSpace watchdog test' >&2
  exit 1
}

test_dir=$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-watch-test.XXXXXX")
trap 'rm -rf "$test_dir"' EXIT
mkdir -p "$test_dir/bin" "$test_dir/AeroSpace.app" "$test_dir/tmp" "$test_dir/home/.config/dotfiles/lib"
touch "$test_dir/aerospace.sock"

# Run a copy with isolated app and socket paths and prepend mocks after the helper sets PATH.
# shellcheck disable=SC2016
sed '/^export PATH=/a\
export PATH="$AEROSPACE_TEST_DIR/bin:$PATH"\
kill() { "$AEROSPACE_TEST_DIR/bin/kill" "$@"; }
s|/Applications/AeroSpace.app|"$AEROSPACE_TEST_DIR/AeroSpace.app"|g
s|^SOCKET=.*|SOCKET="$AEROSPACE_TEST_DIR/aerospace.sock"|' \
  "$repo/stow/macos/.config/dotfiles/aerospace-manage.sh" >"$test_dir/manage.sh"

export AEROSPACE_TEST_DIR="$test_dir"
export AEROSPACE_TEST_LOG="$test_dir/calls"
export AEROSPACE_TEST_FORMAT=$'%{window-id}\t%{workspace}\t%{window-layout}\t%{workspace-root-container-layout}\t%{workspace-is-focused}'

cat >"$test_dir/home/.config/dotfiles/lib/notify.sh" <<'MOCK'
notify() {
  printf 'notify %s\n' "$1" >>"$AEROSPACE_TEST_LOG"
}
MOCK

cat >"$test_dir/bin/mock" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail

name=${0##*/}
case "$name" in
  pgrep)
    [[ -s $AEROSPACE_TEST_DIR/pid ]] || exit 1
    if [[ $1 != *q* ]]; then
      cat "$AEROSPACE_TEST_DIR/pid"
    fi
    ;;
  ps)
    echo 01:00
    ;;
  ioreg)
    if [[ $AEROSPACE_TEST_MODE == "locked" ]]; then
      echo '"CGSSessionScreenIsLocked"=Yes'
      # Emit >128KB after the match to catch pipefail SIGPIPE regressions.
      printf '%0*d\n' 131072 0
    fi
    ;;
  *)
    printf '%s %s\n' "$name" "$*" >>"$AEROSPACE_TEST_LOG"
    ;;
esac

case "$name" in
  osascript)
    [[ $AEROSPACE_TEST_MODE != "stuck-quit" ]] || exit 1
    : >"$AEROSPACE_TEST_DIR/pid"
    ;;
  kill)
    [[ $3 == "$(cat "$AEROSPACE_TEST_DIR/pid")" ]] || exit 1
    : >"$AEROSPACE_TEST_DIR/pid"
    ;;
  open)
    echo 99999993 >"$AEROSPACE_TEST_DIR/pid"
    touch "$AEROSPACE_TEST_DIR/reopened"
    ;;
  sample)
    [[ $4 == "-file" ]] || exit 1
    printf 'Sample of AeroSpace PID %s\n' "$1" >"$5"
    ;;
  aerospace)
    if [[ ! -f $AEROSPACE_TEST_DIR/reopened ]]; then
      case "$AEROSPACE_TEST_MODE" in
        hang) exec /bin/sleep 60 ;;
        timeout|stuck-quit) exit 124 ;;
        error) exit 1 ;;
      esac
    fi
    case "$1" in
      list-workspaces)
        if [[ $AEROSPACE_TEST_MODE == "empty-focused" ]]; then
          echo 3
        else
          echo 2
        fi
        ;;
      list-windows)
        case "$4" in
          "$AEROSPACE_TEST_FORMAT")
            case "$AEROSPACE_TEST_MODE" in
              empty-focused)
                printf '101\t1\ttiling\th_tiles\tfalse\n102\t2\tfloating\tv_accordion\tfalse\n'
                ;;
              partial)
                printf '101\t1\ttiling\th_tiles\ttrue\n102\t2\n'
                ;;
              *)
                printf '101\t1\ttiling\th_tiles\tfalse\n102\t2\tfloating\tv_accordion\ttrue\n'
                ;;
            esac
            ;;
          '%{window-id}') printf '101\n102\n' ;;
          *) exit 1 ;;
        esac
        ;;
    esac
    ;;
esac
MOCK

chmod +x "$test_dir/bin/mock"
for command_name in aerospace ioreg kill open osascript pgrep pkill ps sample sketchybar; do
  ln -s mock "$test_dir/bin/$command_name"
done
ln -s "$test_dir/bin/mock" "$test_dir/home/.config/dotfiles/window-pop.sh"
ln -s "$timeout_bin" "$test_dir/bin/timeout"

state_dir="$test_dir/tmp/dotfiles-aerospace"
snapshot="$state_dir/layout.tsv"

fail() {
  printf '%s\n' "$1" >&2
  cat "$AEROSPACE_TEST_LOG" >&2
  exit 1
}

manage() {
  AEROSPACE_TEST_MODE="$1" HOME="$test_dir/home" TMPDIR="$test_dir/tmp" \
    "$timeout_bin" -k 1 12 bash "$test_dir/manage.sh" "$2" || fail "$2 failed in $1 mode"
}

watch() {
  manage "$1" watch
}

assert_no_recovery() {
  if grep -qE '^(sample|osascript|open|kill|pkill) ' "$AEROSPACE_TEST_LOG"; then
    fail "$1"
  fi
}

age_snapshot() {
  python3 -c 'import os, sys, time; t = time.time() - 90; os.utime(sys.argv[1], (t, t))' "$snapshot"
}

echo 99999991 >"$test_dir/pid"
: >"$AEROSPACE_TEST_LOG"
watch locked
[[ ! -s $AEROSPACE_TEST_LOG ]] || fail 'Locked watch must not probe AeroSpace'

: >"$AEROSPACE_TEST_LOG"
watch healthy
printf 'aerospace list-windows --all --format %s\n' "$AEROSPACE_TEST_FORMAT" >"$test_dir/expected-calls"
diff -u "$test_dir/expected-calls" "$AEROSPACE_TEST_LOG" || fail 'Initial watch must take a full layout snapshot'
printf 'FOCUSED\t2\nWIN\t101\t1\ttiling\th_tiles\nWIN\t102\t2\tfloating\tv_accordion\n' >"$test_dir/expected-layout"
diff -u "$test_dir/expected-layout" "$snapshot"

: >"$AEROSPACE_TEST_LOG"
watch healthy
printf 'aerospace list-workspaces --focused\n' >"$test_dir/expected-probe"
diff -u "$test_dir/expected-probe" "$AEROSPACE_TEST_LOG" || fail 'Fresh snapshot watch must use the lightweight focused-workspace probe'

age_snapshot
: >"$AEROSPACE_TEST_LOG"
watch empty-focused
echo 'aerospace list-workspaces --focused' >>"$test_dir/expected-calls"
diff -u "$test_dir/expected-calls" "$AEROSPACE_TEST_LOG" || fail 'An empty focused workspace requires one extra query'
sed '1s/2$/3/' "$test_dir/expected-layout" >"$test_dir/expected-empty-focused"
diff -u "$test_dir/expected-empty-focused" "$snapshot"
age_snapshot
watch partial
diff -u "$test_dir/expected-empty-focused" "$snapshot" || fail 'Malformed window data changed the saved layout'
age_snapshot
watch healthy

watch hang
assert_no_recovery 'One hung probe restarted AeroSpace'
watch healthy
watch timeout
assert_no_recovery 'A healthy probe did not clear the timeout streak'
echo 99999992 >"$test_dir/pid"
watch timeout
assert_no_recovery 'A timeout for the previous PID counted against the current PID'
watch error
watch error
assert_no_recovery 'Immediate CLI errors triggered recovery'

watch healthy
echo "99999992 $(($(date +%s) - 90))" >"$state_dir/watchdog-timeout"
watch timeout
assert_no_recovery 'Recovery ran before the second timeout'
watch hang
awk '/^(sample|osascript|open) / {print $1, $2}' "$AEROSPACE_TEST_LOG" >"$test_dir/recovery"
printf 'sample 99999992\nosascript -e\nopen -a\n' >"$test_dir/expected-recovery"
diff -u "$test_dir/expected-recovery" "$test_dir/recovery"
grep -Fxq 'aerospace move-node-to-workspace --window-id 102 2' "$AEROSPACE_TEST_LOG" || fail 'Recovery did not restore window placement'
[[ $(grep '^aerospace workspace ' "$AEROSPACE_TEST_LOG" | tail -1) == "aerospace workspace 2" ]] ||
  fail 'Recovery did not restore workspace focus'
grep -Fxq 'notify AeroSpace recovered' "$AEROSPACE_TEST_LOG" || fail 'Recovery did not finish'
[[ -s $state_dir/last-hang.txt ]] || fail 'Recovery did not retain its hang sample'
[[ ! -e $test_dir/aerospace.sock ]] || fail 'Recovery did not clear the stale socket'
diff -u "$test_dir/expected-layout" "$snapshot"

# A manual restart must also get past an unresponsive snapshot and failed quit.
rm -f "$test_dir/reopened"
: >"$AEROSPACE_TEST_LOG"
manage stuck-quit restart
grep -Fxq 'kill -s TERM 99999993' "$AEROSPACE_TEST_LOG" || fail 'Manual restart did not target the stuck server'
grep -Fxq 'aerospace workspace 2' "$AEROSPACE_TEST_LOG" || fail 'Manual restart lost the saved layout'
diff -u "$test_dir/expected-layout" "$snapshot"

# Seed one expired restart and two recent ones, then consume the third slot.
now=$(date +%s)
printf '%s\n' "$((now - 301))" "$now" "$now" >"$state_dir/watchdog-restarts"
: >"$test_dir/pid"
: >"$AEROSPACE_TEST_LOG"
watch healthy
grep -q '^open ' "$AEROSPACE_TEST_LOG" || fail 'The expired restart counted against the restart limit'
: >"$test_dir/pid"
: >"$AEROSPACE_TEST_LOG"
watch healthy
rm -f "$test_dir/reopened"
echo 99999993 >"$test_dir/pid"
watch timeout
watch timeout
assert_no_recovery 'The watchdog restarted AeroSpace after reaching its restart limit'
[[ -f $state_dir/watchdog-paused ]] || fail 'The watchdog did not record its pause'
[[ $(grep -c '^notify ' "$AEROSPACE_TEST_LOG") == 1 ]] || fail 'The watchdog did not announce its pause exactly once'

echo 'AeroSpace watchdog scenarios passed'
