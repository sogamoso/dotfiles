#!/usr/bin/env bash
set -euo pipefail

# Apps opened from the Dock (such as the Codex app) inherit the launchd GUI
# session environment rather than a shell's, so the shell supplements never reach
# them. Publish telemetry opt-outs into the session at login instead.
launchctl setenv VERCEL_PLUGIN_TELEMETRY off
launchctl setenv VERCEL_TELEMETRY_DISABLED 1
launchctl setenv GH_TELEMETRY 0
launchctl setenv NEXT_TELEMETRY_DISABLED 1
launchctl setenv HOMEBREW_NO_ANALYTICS 1
