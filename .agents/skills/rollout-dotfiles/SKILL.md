---
name: rollout-dotfiles
description: Finalize a dotfiles change and roll it out across your machines (Macs today, Omarchy hosts once added) over Tailscale SSH with full verification. Use when asked to roll out or sync dotfiles across machines, Macs, laptops, or Omarchy, check fresh-machine or Omarchy impact on a dotfiles change, or finish and verify a dotfiles update on every host.
---

# Roll out dotfiles across machines

Verify a dotfiles change against every repo invariant, land it on `main`, and converge every configured machine.

## Target hosts

- **macOS (active):** `mini`, `m5`, `m3` (Tailscale SSH aliases in `~/.ssh/config`).
- **Omarchy / Linux (not yet active):** none configured today. When Omarchy hosts are added to `~/.ssh/config`, list them here and include them in Step 4 using `bash install/linux/all.sh` (or targeted `install/linux/` and `install/dotfiles/` scripts) instead of macOS-only steps.

## Steps

1. **Check the four dotfiles invariants.** Before committing, check each item that applies to your change:
   - **Fresh-machine bootstrap:** Trace how a new host picks up the change via `bootstrap` or `install/<os>/all.sh`, not only a host that already ran it.
   - **Omarchy parity:** Check whether the change needs a bash/Linux counterpart or an update in `install/lib/omarchy-candidates.sh` (per `AGENTS.md`).
   - **Doctor guard:** When adding a tool, service, symlink, or config invariant a machine depends on, add its check to `dotfiles doctor` so drift cannot stay silent.
   - **Docs and hotkeys:** Update `README.md`, `AGENTS.md`, and `docs/macos-manual-setup.md` whenever bindings, tools, or manual steps change.
2. **Validate locally.** Run `python3 .github/check.py` from the repo root. Fix every error before committing.
3. **Commit and push to `main`.** Fast-forward (`git fetch && git merge --ff-only @{u}`) without touching another session's uncommitted files. Group your edits into atomic commits (imperative subject, no Conventional Commits prefix, prose body explaining why, no trailers) and push to `origin/main`.
4. **Converge every reachable host.** For the local host run directly; for remote hosts run over Tailscale SSH (`ssh -o ConnectTimeout=10 -o BatchMode=yes <host> '<shell> -lc "..."'`):
   - Fast-forward `~/Work/sogamoso/dotfiles` with `git fetch -q && git merge --ff-only @{u}`. If a host has uncommitted changes blocking fast-forward, stop on that host and report it instead of stashing or resetting.
   - Run `dotfiles stow` (or `bash install/dotfiles/stow.sh`) if any file under `stow/` changed.
   - Run only the targeted install script(s) touched by the change (for example `bash install/dotfiles/antigravity.sh` or `bash install/dotfiles/codex.sh`), or `dotfiles reload` on macOS when a broader reload is needed.
   - Run the relevant `dotfiles doctor` section(s) on each macOS host (and platform checks on Linux hosts once configured) and read the output.
5. **Report a host table.** Show one row per target host with OS, commit SHA, applied steps, and verification result, plus any unreachable host or remaining manual step.

## Completion criterion

`python3 .github/check.py` passes, `origin/main` has the atomic commit(s), every reachable target host is fast-forwarded, converged, and verified, and any skipped host is named with the exact reason.
