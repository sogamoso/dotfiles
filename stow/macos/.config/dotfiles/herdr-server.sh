#!/usr/bin/env bash
# herdr's server for every Mac's LaunchAgent (com.sogamoso.herdr-server),
# running in the GUI login session. herdr's formula no longer ships a brew
# service, and this one also keeps the server out of SSH logins.
#
# Left to herdr, the server starts with the first remote attach, inside that
# Tailscale SSH login, whose securityd session has no login keychain, and
# every pane inherits that: cursor-agent reports the keychain locked and
# Claude Code can't read its credentials (herdr#966). A GUI-session LaunchAgent
# has the keychain, but herdr counts a server as able to outlive an SSH drop
# only when it leads a session of its own, as its auto-started one does, and
# otherwise offers a restart on every attach from a saved machine (herdr#4205),
# which matters on the mini, the machine the others save.
# launchd's child is already a process group leader, which setsid refuses, so
# the server is forked into a new session and this process stays for launchd
# to track, passing on its termination and exiting with the server's status.
set -euo pipefail

command -v herdr >/dev/null 2>&1 || { echo "herdr-server: herdr isn't on PATH" >&2; exit 1; }

socket="${HERDR_SOCKET_PATH:-$HOME/.config/herdr/herdr.sock}"

# The server a remote attach started on this socket, if that's what's running
remote_server_pid() {
  local pid
  for pid in $(pgrep -f '(^|/)herdr server$' || true); do
    ps -Eww -o command= -p "$pid" 2>/dev/null | grep -q ' SSH_CONNECTION=' || continue
    lsof -a -U -p "$pid" -Fn 2>/dev/null | grep -qx "n$socket" || continue
    echo "$pid"
    return 0
  done
  return 1
}

# Any server on this socket, whoever started it
server_pid() {
  local pid
  for pid in $(pgrep -f '(^|/)herdr server$' || true); do
    lsof -a -U -p "$pid" -Fn 2>/dev/null | grep -qx "n$socket" || continue
    echo "$pid"
    return 0
  done
  return 1
}

# A remote client that reconnects after `herdr server stop` starts a server of
# its own before launchd retries, back in an SSH login with no keychain. That
# one gives way to this; herdr resumes the agents it was running.
if pid=$(remote_server_pid); then
  echo "herdr-server: stopping the server a remote attach started (pid $pid)" >&2
  herdr server stop || true
  for _ in $(seq 1 50); do
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.2
  done
fi

# A server a local client started, as `herdr` in a Ghostty window does when
# none is running, already has the keychain. Starting another would fail at
# once with "already running", and launchd, keeping this alive, would retry
# every ten seconds for as long as that server lives. Wait for it instead, so
# the agent stays the one that brings the next server up.
if pid=$(server_pid); then
  echo "herdr-server: a server from this login session is already running (pid $pid); taking over when it ends" >&2
  while kill -0 "$pid" 2>/dev/null; do
    sleep 5
  done
fi

exec /usr/bin/perl -e '
  use POSIX ();
  my $pid = fork();
  defined $pid or die "fork: $!";
  if ($pid == 0) {
    POSIX::setsid() != -1 or die "setsid: $!";
    exec @ARGV or die "exec $ARGV[0]: $!";
  }
  for my $signal (qw(TERM INT HUP)) {
    $SIG{$signal} = sub { kill $_[0], $pid };
  }
  1 while waitpid($pid, 0) == -1 && $!{EINTR};
  exit(($? & 127) ? 128 + ($? & 127) : $? >> 8);
' -- herdr server
