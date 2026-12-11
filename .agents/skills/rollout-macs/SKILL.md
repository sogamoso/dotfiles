---
name: rollout-macs
description: Finalize a dotfiles change and roll it out across all three Macs (mini, m5, m3) over Tailscale SSH with full verification. Use when asked to roll out or sync dotfiles across machines or laptops, check fresh-machine or Omarchy impact on a dotfiles change, or finish and verify a dotfiles update on every Mac.
---

# Roll out dotfiles across Macs

Verify a dotfiles change against every repo invariant, land it on `main`, and converge `mini`, `m5`, and `m3`.

## Steps

1. **Check the four dotfiles invariants.** Before committing, check each item that applies to your change:
   - **Fresh-machine bootstrap:** Trace how a new host picks up the change via `bootstrap` or `install/<os>/all.sh`, not only a host that already ran it.
   - **Omarchy parity:** Check whether the change needs a bash/Linux counterpart or an update in `install/lib/omarchy-candidates.sh` (per `AGENTS.md`).
   - **Doctor guard:** When adding a tool, service, symlink, or config invariant a machine depends on, add its check to `dotfiles doctor` so drift cannot stay silent.
   - **Docs and hotkeys:** Update `README.md`, `AGENTS.md`, and `docs/macos-manual-setup.md` whenever bindings, tools, or manual steps change.
2. **Validate locally.** Run `python3 .github/check.py` from the repo root. Fix every error before committing.
3. **Commit and push to `main`.** Fast-forward (`git fetch && git merge --ff-only @{u}`) without touching another session's uncommitted files. Group your edits into atomic commits (imperative subject, no Conventional Commits prefix, prose body explaining why, no trailers) and push to `origin/main`.
4. **Converge every reachable Mac (`mini`, `m5`, `m3`).** For the local host run directly; for remote hosts run over Tailscale SSH (`ssh -o ConnectTimeout=10 -o BatchMode=yes <host> 'zsh -lc "..."'`):
   - Fast-forward `~/Work/sogamoso/dotfiles` with `git fetch -q && git merge --ff-only @{u}`. If a host has uncommitted changes blocking fast-forward, stop on that host and report it instead of stashing or resetting.
   - Run `dotfiles stow` if any file under `stow/` changed.
   - Run only the targeted install script(s) touched by the change (for example `bash install/dotfiles/antigravity.sh` or `bash install/dotfiles/codex.sh`), or `dotfiles reload` when broader macOS reload is needed.
   - Run the relevant `dotfiles doctor` section(s) on each host and read the output.
5. **Report a three-host table.** Show one row per Mac (`mini`, `m5`, `m3`) with commit SHA, applied steps, and doctor result, plus any unreachable host or remaining manual step.

## Completion criterion

`python3 .github/check.py` passes, `origin/main` has the atomic commit(s), every reachable Mac is fast-forwarded, converged, and verified with `dotfiles doctor`, and any skipped host is named with the exact reason.
