"""Runs Omarchy's Antigravity collector with macOS's keychain and launcher guards.

Omarchy's collector reads agy's sign-in from Linux's Secret Service via
`secret-tool lookup service gemini username antigravity`, suppresses browser
sign-in tabs by stubbing `xdg-open` in a temporary PATH directory, and looks
up `agy` on PATH. On macOS:

- agy stores that same JSON in the login keychain under service "gemini",
  account "antigravity", wrapped by go-keyring as `go-keyring-base64:...`
  (and `security -w` hex-encodes values with newlines or non-ASCII bytes).
- Browser opens go through `open`, not `xdg-open`.
- `~/.local/share/mise/shims/agy` is a lazy shim that would download
  antigravity-cli in the background if run while only Antigravity.app is
  installed, so `find_command("agy")` skips the shims directory and asks
  `mise which agy` offline instead, the way Omarchy's Codex collector does.

This patches those three calls in this process only and runs the collector
unchanged, so it follows Omarchy's updates.

Usage: agy-collector.py <omarchy-agent-usage-agy> [collector flags...]
"""

import base64
import os
import runpy
import subprocess
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.environ["OMARCHY_PATH"], "shell", "plugins", "agents"))
import collectors  # noqa: E402

orig_check_output = subprocess.check_output
orig_run = subprocess.run
orig_find_command = collectors.find_command


def keychain_login():
  raw = orig_check_output(
    ["/usr/bin/security", "find-generic-password", "-s", "gemini", "-a", "antigravity", "-w"],
    text=True, stderr=subprocess.DEVNULL, timeout=5,
  ).strip()
  if raw and len(raw) % 2 == 0 and all(c in "0123456789abcdefABCDEF" for c in raw):
    try:
      raw = bytes.fromhex(raw).decode("utf-8").strip()
    except ValueError:
      pass
  if raw.startswith("go-keyring-base64:"):
    raw = base64.b64decode(raw.split(":", 1)[1]).decode("utf-8")
  return raw


def check_output(cmd, *args, **kwargs):
  if (
    isinstance(cmd, (list, tuple))
    and len(cmd) >= 6
    and cmd[0] == "secret-tool"
    and cmd[1:6] == ["lookup", "service", "gemini", "username", "antigravity"]
  ):
    return keychain_login()
  return orig_check_output(cmd, *args, **kwargs)


def run(cmd, *args, **kwargs):
  # Mirror Omarchy's xdg-open stub with macOS's `open` in the same temp dir.
  env = kwargs.get("env")
  if isinstance(cmd, (list, tuple)) and cmd and Path(str(cmd[0])).name == "agy" and isinstance(env, dict):
    first = (env.get("PATH") or "").split(os.pathsep, 1)[0]
    if first and Path(first, "xdg-open").is_symlink() and not Path(first, "open").exists():
      try:
        (Path(first) / "open").symlink_to("/usr/bin/true")
      except OSError:
        pass
  return orig_run(cmd, *args, **kwargs)


def find_command(name):
  if name != "agy":
    return orig_find_command(name)
  env = collectors.runtime_env()
  data_home = env.get("MISE_DATA_DIR") or os.path.join(
    env.get("XDG_DATA_HOME") or os.path.join(str(Path.home()), ".local", "share"), "mise"
  )
  shims = os.path.abspath(os.path.join(data_home, "shims"))
  for directory in env.get("PATH", "").split(os.pathsep):
    if not directory or os.path.abspath(directory) == shims:
      continue
    candidate = os.path.join(directory, "agy")
    if os.path.isfile(candidate) and os.access(candidate, os.X_OK):
      return candidate
  mise = orig_find_command("mise")
  if mise:
    try:
      out = orig_run(
        [mise, "which", "agy"],
        capture_output=True, text=True, env={**env, "MISE_OFFLINE": "1"}, timeout=10,
      )
      resolved = out.stdout.strip()
      if out.returncode == 0 and resolved and os.path.isfile(resolved) and os.path.dirname(os.path.abspath(resolved)) != shims:
        return resolved
    except Exception:
      pass
  return None


subprocess.check_output = check_output
subprocess.run = run
collectors.find_command = find_command

collector = sys.argv[1]
sys.argv = [collector, *sys.argv[2:]]
runpy.run_path(collector, run_name="__main__")
