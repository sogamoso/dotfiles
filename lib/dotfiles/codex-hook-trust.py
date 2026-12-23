"""Codex hooks whose trust is out of date, for `dotfiles doctor codex`.

Asks Codex's app server (`hooks/list`) rather than reading config.toml, whose
hook trust format is undocumented. Prints two lines of "source (count)" pairs:
the hooks that still need a review in `/hooks`, then the ones re-trusted here.
Prints nothing when the server doesn't answer.

Codex's approval of a plugin hook covers a hash of every file under the
plugin's root, `.git` included (codex-rs/hooks/src/engine/plugin_fingerprint.rs),
so a `git status` run in a plugin cached as a git checkout rewrites
`.git/index` and leaves its hooks "modified" with no code changed. While a
plugin's hooks are trusted, this records a hash of its files without `.git`,
keyed by the content hash Codex approved. A hook later marked modified whose
definition is the approved one and whose files outside `.git` still match
that record is re-trusted the way `/hooks` does it, with `config/batchWrite`.
Anything else is left for a review. Nothing crosses a privilege boundary: a
process that can rewrite the plugin cache can rewrite config.toml as well.
"""

import hashlib
import json
import os
import re
import stat
import struct
import subprocess
import sys
import threading
import tomllib

home = sys.argv[1]
codex_home = os.environ.get("CODEX_HOME") or os.path.join(home, ".codex")
state_dir = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.join(home, ".local", "state"), "dotfiles")
record_path = os.path.join(state_dir, "codex-hook-sources.json")


def content_hash(root, skip_git):
    """Codex's plugin_content_hash, optionally without the root's .git."""
    digest = hashlib.sha256(b"codex-plugin-bundle-v1")
    pending = [root]
    while pending:
        path = pending.pop()
        relative = os.path.relpath(path, root) if path != root else ""
        name = os.path.basename(relative)
        if name in ("__pycache__", ".venv") or name.endswith((".pyc", ".egg-info")):
            continue
        if skip_git and relative == ".git":
            continue
        encoded = os.fsencode(relative)
        digest.update(struct.pack("<Q", len(encoded)))
        digest.update(encoded)
        info = os.lstat(path)
        if stat.S_ISDIR(info.st_mode):
            digest.update(b"directory")
            entries = sorted(os.listdir(path), key=os.fsencode)
            pending.extend(os.path.join(path, entry) for entry in reversed(entries))
        elif stat.S_ISREG(info.st_mode):
            digest.update(b"file")
            digest.update(struct.pack("<Q", info.st_size))
            with open(path, "rb") as handle:
                data = handle.read()
            if len(data) != info.st_size:
                raise OSError("file changed while hashing")
            digest.update(data)
        else:
            raise OSError("unsupported entry")
    return "sha256:" + digest.hexdigest()


def plugin_root(hook):
    """The plugin's root, from the hook file's path and its key's relative path."""
    parts = (hook.get("key") or "").rsplit(":", 3)
    relative = parts[0].split(":", 1)[1] if ":" in parts[0] else ""
    source_path = hook.get("sourcePath") or ""
    if not relative or not source_path.endswith("/" + relative):
        return None
    return source_path[: -len(relative) - 1]


class Server:
    def __init__(self):
        self.process = subprocess.Popen(["codex", "app-server"], stdin=subprocess.PIPE,
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, cwd=home)
        timer = threading.Timer(30, self.process.kill)
        timer.daemon = True
        timer.start()
        self.next_id = 0
        self.request("initialize", {"clientInfo": {"name": "dotfiles-doctor", "version": "1"}})
        self.send({"jsonrpc": "2.0", "method": "initialized"})

    def send(self, message):
        self.process.stdin.write(json.dumps(message) + "\n")
        self.process.stdin.flush()

    def request(self, method, params):
        self.next_id += 1
        self.send({"jsonrpc": "2.0", "id": self.next_id, "method": method, "params": params})
        for line in self.process.stdout:
            try:
                reply = json.loads(line)
            except ValueError:
                continue
            if isinstance(reply, dict) and reply.get("id") == self.next_id:
                if "error" in reply:
                    raise RuntimeError(reply["error"])
                return reply.get("result")
        raise RuntimeError("app server closed")


def collect(node, hooks):
    if isinstance(node, dict):
        if "trustStatus" in node:
            hooks.append(node)
        else:
            for value in node.values():
                collect(value, hooks)
    elif isinstance(node, list):
        for value in node:
            collect(value, hooks)


try:
    server = Server()
    hooks = []
    collect(server.request("hooks/list", {"cwds": [home]}), hooks)
except (OSError, RuntimeError):
    sys.exit()

try:
    with open(os.path.join(codex_home, "config.toml"), "rb") as handle:
        approved = tomllib.load(handle).get("hooks", {}).get("state", {})
except (OSError, tomllib.TOMLDecodeError):
    approved = {}
try:
    with open(record_path) as handle:
        records = json.load(handle)
except (OSError, ValueError):
    records = {}

sources = {}


def source_hash(root):
    """The plugin's files without .git, or None when it isn't a git checkout."""
    if root not in sources:
        try:
            sources[root] = content_hash(root, True) if os.path.isdir(os.path.join(root, ".git")) else None
        except OSError:
            sources[root] = None
    return sources[root]


modified, retrust = [], {}
for hook in hooks:
    # Copies Rex or herdr wrote back next to the managed ones are redundant
    if hook.get("source") == "user" and re.search(r"rex __internal session-start --agent codex|herdr-agent-state\.sh", hook.get("command") or ""):
        continue
    root = plugin_root(hook) if hook.get("source") == "plugin" else None
    current = (hook.get("currentHash") or "").split("/")
    if hook.get("trustStatus") == "trusted" and root and len(current) == 2 and source_hash(root):
        records[current[1]] = source_hash(root)
    if hook.get("trustStatus") != "modified" or not hook.get("enabled", True):
        continue
    state = approved.get(hook.get("key"), {})
    if (root and len(current) == 2 and source_hash(root)
            and state.get("trusted_hash") == current[0]
            and records.get(state.get("trusted_content_hash")) == source_hash(root)):
        retrust[hook["key"]] = hook
    else:
        modified.append(hook)

if retrust:
    try:
        server.request("config/batchWrite", {
            "edits": [{
                "keyPath": "hooks.state",
                "value": {key: {"trusted_hash": hook["currentHash"]} for key, hook in retrust.items()},
                "mergeStrategy": "upsert",
            }],
            "reloadUserConfig": True,
        })
        for hook in retrust.values():
            records[hook["currentHash"].split("/")[1]] = source_hash(plugin_root(hook))
    except (OSError, RuntimeError):
        modified.extend(retrust.values())
        retrust = {}
server.process.kill()

# Keep only the records an approval still points at
live = {state.get("trusted_content_hash") for state in approved.values() if isinstance(state, dict)}
live.update(hook["currentHash"].split("/")[1] for hook in retrust.values())
records = {content: source for content, source in records.items() if content in live}
try:
    os.makedirs(state_dir, exist_ok=True)
    temporary = record_path + ".tmp"
    with open(temporary, "w") as handle:
        json.dump(records, handle, indent=1, sort_keys=True)
    os.replace(temporary, record_path)
except OSError:
    pass


def summary(hooks):
    counts = {}
    for hook in hooks:
        source = hook.get("pluginId") or ("~/.codex/hooks.json" if hook.get("source") == "user" else hook.get("source") or "unknown")
        counts[source] = counts.get(source, 0) + 1
    return ", ".join(f"{source} ({count})" for source, count in sorted(counts.items()))


print(summary(modified))
print(summary(retrust.values()))
