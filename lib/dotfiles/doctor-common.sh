#!/usr/bin/env bash
# Sourced by lib/dotfiles/doctor.sh — cross-platform doctor sections.

doctor_section_fly() {
  echo "==> Fly.io CLI"
  if command -v flyctl >/dev/null 2>&1; then
    ok "Fly.io CLI is installed"
  else
    bad "Fly.io CLI isn't installed" "dotfiles brew"
  fi

}

doctor_section_resend() {
  echo "==> Resend CLI"
  if command -v resend >/dev/null 2>&1; then
    ok "Resend CLI is installed"
  else
    bad "Resend CLI isn't installed" "dotfiles brew"
  fi

}

doctor_section_fizzy() {
  echo "==> Fizzy CLI"
  local fizzy_bin
  fizzy_bin=$(command -v fizzy 2>/dev/null || true)
  if [[ -z $fizzy_bin ]]; then
    if (( IS_DARWIN )); then
      bad "fizzy isn't installed" "dotfiles brew"
    else
      bad "fizzy isn't installed" "bash $DOTFILES/install/dotfiles/fizzy.sh"
    fi
    return 0
  fi
  ok "fizzy is installed ($fizzy_bin)"

  if fizzy auth status --json 2>/dev/null | jq -e '.data.authenticated == true' >/dev/null 2>&1; then
    ok "fizzy is authenticated"
  else
    bad "fizzy isn't authenticated" "Unlock 1Password and run: bash $DOTFILES/install/dotfiles/fizzy.sh"
  fi

  local entry
  if agent_installed claude; then
    entry=$(claude mcp get fizzy 2>/dev/null || true)
    if [[ $entry == *"$fizzy_bin"* && $entry == *"--writes"* ]]; then
      ok "Claude Code has fizzy MCP (--writes)"
    else
      bad "Claude Code is missing fizzy MCP (--writes)" "bash $DOTFILES/install/dotfiles/fizzy.sh"
    fi
  fi

  if agent_installed codex; then
    entry=$(codex mcp get fizzy 2>/dev/null || true)
    if [[ $entry == *"$fizzy_bin"* && $entry == *"--writes"* ]]; then
      ok "Codex has fizzy MCP (--writes)"
    else
      bad "Codex is missing fizzy MCP (--writes)" "bash $DOTFILES/install/dotfiles/fizzy.sh"
    fi
  fi

  if agent_installed agy; then
    local mcp_config="$HOME/.gemini/config/mcp_config.json"
    if jq -e --arg bin "$fizzy_bin" \
      '.mcpServers.fizzy.command == $bin and .mcpServers.fizzy.args == ["mcp", "--writes"]' \
      "$mcp_config" >/dev/null 2>&1; then
      ok "Antigravity has fizzy MCP (--writes) in ~/.gemini/config/mcp_config.json"
    else
      bad "Antigravity is missing fizzy MCP (--writes)" "bash $DOTFILES/install/dotfiles/fizzy.sh"
    fi
  fi

}

doctor_section_github() {
  echo "==> GitHub MCP"
  local bin wrapper="$HOME/.config/agents/github-mcp.sh" entry
  bin=$(command -v github-mcp-server 2>/dev/null || true)
  if [[ -z $bin ]]; then
    if (( IS_DARWIN )); then
      bad "github-mcp-server isn't installed" "dotfiles brew"
    else
      bad "github-mcp-server isn't installed" "bash $DOTFILES/install/dotfiles/github.sh"
    fi
    return 0
  fi
  ok "github-mcp-server is installed ($bin)"

  if [[ ! -x $wrapper ]]; then
    bad "${wrapper/#$HOME/~} isn't stowed or executable" "dotfiles stow"
    return 0
  fi
  ok "${wrapper/#$HOME/~} is executable"

  if agent_installed claude; then
    entry=$(claude mcp get github 2>/dev/null || true)
    if [[ $entry == *"$wrapper"* ]]; then
      ok "Claude Code has github MCP"
    else
      bad "Claude Code is missing github MCP" "bash $DOTFILES/install/dotfiles/github.sh"
    fi
  fi

  if agent_installed codex; then
    entry=$(codex mcp get github 2>/dev/null || true)
    if [[ $entry == *"$wrapper"* ]]; then
      ok "Codex has github MCP"
    else
      bad "Codex is missing github MCP" "bash $DOTFILES/install/dotfiles/github.sh"
    fi
  fi

  if agent_installed grok; then
    if [[ $(grok mcp list 2>/dev/null) == *"github: $wrapper"* ]]; then
      ok "Grok has github MCP"
    else
      bad "Grok is missing github MCP" "bash $DOTFILES/install/dotfiles/github.sh"
    fi
  fi

  if agent_installed agy; then
    if jq -e --arg cmd "$wrapper" '.mcpServers.github.command == $cmd' \
      "$HOME/.gemini/config/mcp_config.json" >/dev/null 2>&1; then
      ok "Antigravity has github MCP in ~/.gemini/config/mcp_config.json"
    else
      bad "Antigravity is missing github MCP" "bash $DOTFILES/install/dotfiles/github.sh"
    fi
  fi

  if agent_installed gemini; then
    if jq -e --arg cmd "$wrapper" '.mcpServers.github.command == $cmd' \
      "$HOME/.gemini/settings.json" >/dev/null 2>&1; then
      ok "Gemini CLI has github MCP in ~/.gemini/settings.json"
    else
      bad "Gemini CLI is missing github MCP" "bash $DOTFILES/install/dotfiles/github.sh"
    fi
  fi

  if agent_installed opencode; then
    if jq -e --arg cmd "$wrapper" \
      '.mcp.github.type == "local" and .mcp.github.command == [$cmd]' \
      "$HOME/.config/opencode/opencode.json" >/dev/null 2>&1; then
      ok "OpenCode has github MCP in ~/.config/opencode/opencode.json"
    else
      bad "OpenCode is missing github MCP" "bash $DOTFILES/install/dotfiles/github.sh"
    fi
  fi

  if agent_installed cursor; then
    if jq -e --arg cmd "$wrapper" '.mcpServers.github.command == $cmd' \
      "$HOME/.cursor/mcp.json" >/dev/null 2>&1; then
      ok "Cursor has github MCP in ~/.cursor/mcp.json"
    else
      bad "Cursor is missing github MCP" "bash $DOTFILES/install/dotfiles/github.sh"
    fi
  fi

}

doctor_section_granola() {
  echo "==> Granola MCP"
  local url="https://mcp.granola.ai/mcp" entry
  if agent_installed claude; then
    entry=$(claude mcp get granola 2>/dev/null || true)
    if [[ $entry == *"$url"* ]]; then
      ok "Claude Code has granola MCP"
    else
      bad "Claude Code is missing granola MCP" "bash $DOTFILES/install/dotfiles/granola.sh"
    fi
    if claude mcp get node_repl >/dev/null 2>&1; then
      bad "Claude Code still has Codex's node_repl MCP" "bash $DOTFILES/install/dotfiles/agents-retired.sh"
    fi
  fi

  if agent_installed codex; then
    entry=$(codex mcp get granola 2>/dev/null || true)
    if [[ $entry == *"$url"* ]]; then
      ok "Codex has granola MCP"
    else
      bad "Codex is missing granola MCP" "bash $DOTFILES/install/dotfiles/granola.sh"
    fi
  fi

  if agent_installed grok; then
    if [[ $(grok mcp list 2>/dev/null) == *"granola: $url"* ]]; then
      ok "Grok has granola MCP"
    else
      bad "Grok is missing granola MCP" "bash $DOTFILES/install/dotfiles/granola.sh"
    fi
  fi

  if agent_installed agy; then
    if jq -e --arg url "$url" '.mcpServers.granola.serverUrl == $url' \
      "$HOME/.gemini/config/mcp_config.json" >/dev/null 2>&1; then
      ok "Antigravity has granola MCP in ~/.gemini/config/mcp_config.json"
    else
      bad "Antigravity is missing granola MCP" "bash $DOTFILES/install/dotfiles/granola.sh"
    fi
  fi

}

doctor_section_vercel() {
  echo "==> Vercel MCP"
  local url="https://mcp.vercel.com" entry
  if agent_installed codex; then
    entry=$(codex mcp get vercel 2>/dev/null || true)
    if [[ $entry == *"$url"* ]]; then
      ok "Codex has vercel MCP"
    else
      bad "Codex is missing vercel MCP" "bash $DOTFILES/install/dotfiles/vercel.sh"
    fi
  fi

  if agent_installed grok; then
    if [[ $(grok mcp list 2>/dev/null) == *"vercel: $url"* ]]; then
      ok "Grok has vercel MCP"
    else
      bad "Grok is missing vercel MCP" "bash $DOTFILES/install/dotfiles/vercel.sh"
    fi
  fi

  if agent_installed agy; then
    if jq -e --arg url "$url" '.mcpServers.vercel.serverUrl == $url' \
      "$HOME/.gemini/config/mcp_config.json" >/dev/null 2>&1; then
      ok "Antigravity has vercel MCP in ~/.gemini/config/mcp_config.json"
    else
      bad "Antigravity is missing vercel MCP" "bash $DOTFILES/install/dotfiles/vercel.sh"
    fi
  fi

  if agent_installed gemini; then
    if jq -e --arg url "$url" \
      '.mcpServers.vercel.url == $url and .mcpServers.vercel.type == "http"' \
      "$HOME/.gemini/settings.json" >/dev/null 2>&1; then
      ok "Gemini CLI has vercel MCP in ~/.gemini/settings.json"
    else
      bad "Gemini CLI is missing vercel MCP" "bash $DOTFILES/install/dotfiles/vercel.sh"
    fi
  fi

  if agent_installed opencode; then
    if jq -e --arg url "$url" \
      '.mcp.vercel.type == "remote" and .mcp.vercel.url == $url' \
      "$HOME/.config/opencode/opencode.json" >/dev/null 2>&1; then
      ok "OpenCode has vercel MCP in ~/.config/opencode/opencode.json"
    else
      bad "OpenCode is missing vercel MCP" "bash $DOTFILES/install/dotfiles/vercel.sh"
    fi
  fi

  if agent_installed cursor; then
    if jq -e --arg url "$url" '.mcpServers.vercel.url == $url' \
      "$HOME/.cursor/mcp.json" >/dev/null 2>&1; then
      ok "Cursor has vercel MCP in ~/.cursor/mcp.json"
    else
      bad "Cursor is missing vercel MCP" "bash $DOTFILES/install/dotfiles/vercel.sh"
    fi
  fi

}

doctor_section_linear() {
  echo "==> Linear MCP"
  local url="https://mcp.linear.app/mcp" entry
  if agent_installed codex; then
    entry=$(codex mcp get linear 2>/dev/null || true)
    if [[ $entry == *"$url"* ]]; then
      ok "Codex has linear MCP"
    else
      bad "Codex is missing linear MCP" "bash $DOTFILES/install/dotfiles/linear.sh"
    fi
  fi

  if agent_installed grok; then
    if [[ $(grok mcp list 2>/dev/null) == *"linear: $url"* ]]; then
      ok "Grok has linear MCP"
    else
      bad "Grok is missing linear MCP" "bash $DOTFILES/install/dotfiles/linear.sh"
    fi
  fi

  if agent_installed agy; then
    if jq -e --arg url "$url" '.mcpServers.linear.serverUrl == $url' \
      "$HOME/.gemini/config/mcp_config.json" >/dev/null 2>&1; then
      ok "Antigravity has linear MCP in ~/.gemini/config/mcp_config.json"
    else
      bad "Antigravity is missing linear MCP" "bash $DOTFILES/install/dotfiles/linear.sh"
    fi
  fi

  if agent_installed gemini; then
    if jq -e --arg url "$url" \
      '.mcpServers.linear.url == $url and .mcpServers.linear.type == "http"' \
      "$HOME/.gemini/settings.json" >/dev/null 2>&1; then
      ok "Gemini CLI has linear MCP in ~/.gemini/settings.json"
    else
      bad "Gemini CLI is missing linear MCP" "bash $DOTFILES/install/dotfiles/linear.sh"
    fi
  fi

  if agent_installed opencode; then
    if jq -e --arg url "$url" \
      '.mcp.linear.type == "remote" and .mcp.linear.url == $url' \
      "$HOME/.config/opencode/opencode.json" >/dev/null 2>&1; then
      ok "OpenCode has linear MCP in ~/.config/opencode/opencode.json"
    else
      bad "OpenCode is missing linear MCP" "bash $DOTFILES/install/dotfiles/linear.sh"
    fi
  fi

  if agent_installed cursor; then
    if jq -e --arg url "$url" '.mcpServers.linear.url == $url' \
      "$HOME/.cursor/mcp.json" >/dev/null 2>&1; then
      ok "Cursor has linear MCP in ~/.cursor/mcp.json"
    else
      bad "Cursor is missing linear MCP" "bash $DOTFILES/install/dotfiles/linear.sh"
    fi
  fi

}

doctor_section_figma() {
  echo "==> Figma MCP"
  local url="https://mcp.figma.com/mcp" entry
  if agent_installed codex; then
    entry=$(codex mcp get figma 2>/dev/null || true)
    if [[ $entry == *"$url"* ]]; then
      ok "Codex has figma MCP"
    else
      bad "Codex is missing figma MCP" "bash $DOTFILES/install/dotfiles/figma.sh"
    fi
  fi

  if agent_installed grok; then
    if [[ $(grok mcp list 2>/dev/null) == *"figma: $url"* ]]; then
      ok "Grok has figma MCP"
    else
      bad "Grok is missing figma MCP" "bash $DOTFILES/install/dotfiles/figma.sh"
    fi
  fi

  if agent_installed agy; then
    if jq -e --arg url "$url" '.mcpServers.figma.serverUrl == $url' \
      "$HOME/.gemini/config/mcp_config.json" >/dev/null 2>&1; then
      ok "Antigravity has figma MCP in ~/.gemini/config/mcp_config.json"
    else
      bad "Antigravity is missing figma MCP" "bash $DOTFILES/install/dotfiles/figma.sh"
    fi
  fi

  if agent_installed gemini; then
    if jq -e --arg url "$url" \
      '.mcpServers.figma.url == $url and .mcpServers.figma.type == "http"' \
      "$HOME/.gemini/settings.json" >/dev/null 2>&1; then
      ok "Gemini CLI has figma MCP in ~/.gemini/settings.json"
    else
      bad "Gemini CLI is missing figma MCP" "bash $DOTFILES/install/dotfiles/figma.sh"
    fi
  fi

  if agent_installed opencode; then
    if jq -e --arg url "$url" \
      '.mcp.figma.type == "remote" and .mcp.figma.url == $url' \
      "$HOME/.config/opencode/opencode.json" >/dev/null 2>&1; then
      ok "OpenCode has figma MCP in ~/.config/opencode/opencode.json"
    else
      bad "OpenCode is missing figma MCP" "bash $DOTFILES/install/dotfiles/figma.sh"
    fi
  fi

  if agent_installed cursor; then
    if jq -e --arg url "$url" '.mcpServers.figma.url == $url' \
      "$HOME/.cursor/mcp.json" >/dev/null 2>&1; then
      ok "Cursor has figma MCP in ~/.cursor/mcp.json"
    else
      bad "Cursor is missing figma MCP" "bash $DOTFILES/install/dotfiles/figma.sh"
    fi
  fi

}

doctor_section_posthog() {
  echo "==> PostHog MCP"
  local url="https://mcp.posthog.com/mcp" entry
  if agent_installed codex; then
    entry=$(codex mcp get posthog 2>/dev/null || true)
    if [[ $entry == *"$url"* ]]; then
      ok "Codex has posthog MCP"
    else
      bad "Codex is missing posthog MCP" "bash $DOTFILES/install/dotfiles/posthog.sh"
    fi
  fi

  if agent_installed grok; then
    if [[ $(grok mcp list 2>/dev/null) == *"posthog: $url"* ]]; then
      ok "Grok has posthog MCP"
    else
      bad "Grok is missing posthog MCP" "bash $DOTFILES/install/dotfiles/posthog.sh"
    fi
  fi

  if agent_installed agy; then
    if jq -e --arg url "$url" '.mcpServers.posthog.serverUrl == $url' \
      "$HOME/.gemini/config/mcp_config.json" >/dev/null 2>&1; then
      ok "Antigravity has posthog MCP in ~/.gemini/config/mcp_config.json"
    else
      bad "Antigravity is missing posthog MCP" "bash $DOTFILES/install/dotfiles/posthog.sh"
    fi
  fi

  if agent_installed gemini; then
    if jq -e --arg url "$url" \
      '.mcpServers.posthog.url == $url and .mcpServers.posthog.type == "http"' \
      "$HOME/.gemini/settings.json" >/dev/null 2>&1; then
      ok "Gemini CLI has posthog MCP in ~/.gemini/settings.json"
    else
      bad "Gemini CLI is missing posthog MCP" "bash $DOTFILES/install/dotfiles/posthog.sh"
    fi
  fi

  if agent_installed opencode; then
    if jq -e --arg url "$url" \
      '.mcp.posthog.type == "remote" and .mcp.posthog.url == $url' \
      "$HOME/.config/opencode/opencode.json" >/dev/null 2>&1; then
      ok "OpenCode has posthog MCP in ~/.config/opencode/opencode.json"
    else
      bad "OpenCode is missing posthog MCP" "bash $DOTFILES/install/dotfiles/posthog.sh"
    fi
  fi

  if agent_installed cursor; then
    if jq -e --arg url "$url" '.mcpServers.posthog.url == $url' \
      "$HOME/.cursor/mcp.json" >/dev/null 2>&1; then
      ok "Cursor has posthog MCP in ~/.cursor/mcp.json"
    else
      bad "Cursor is missing posthog MCP" "bash $DOTFILES/install/dotfiles/posthog.sh"
    fi
  fi

}

doctor_section_privacy() {
  echo "==> Telemetry opt-outs"
  if command -v brew >/dev/null 2>&1; then
    if [[ $(brew analytics state 2>/dev/null) == *"analytics are disabled"* ]]; then
      ok "Homebrew analytics are off"
    else
      bad "Homebrew analytics are on" "bash $DOTFILES/install/dotfiles/privacy.sh"
    fi
  fi
  if agent_installed codex; then
    if python3 -c 'import sys,tomllib; sys.exit(tomllib.load(open(sys.argv[1],"rb")).get("analytics",{}).get("enabled") is not False)' \
      "$HOME/.codex/config.toml" 2>/dev/null; then
      ok "Codex analytics are off"
    else
      bad "Codex analytics are on" "bash $DOTFILES/install/dotfiles/privacy.sh"
    fi
  fi
  if agent_installed agy; then
    if jq -e '.showFeedbackSurvey == false' "$HOME/.gemini/antigravity-cli/settings.json" >/dev/null 2>&1; then
      ok "Antigravity's feedback survey is off"
    else
      bad "Antigravity's feedback survey is on" "bash $DOTFILES/install/dotfiles/privacy.sh"
    fi
  fi
  if (( IS_DARWIN )); then
    local var
    for var in VERCEL_TELEMETRY_DISABLED GH_TELEMETRY NEXT_TELEMETRY_DISABLED HOMEBREW_NO_ANALYTICS; do
      if [[ -z "$(launchctl getenv "$var")" ]]; then
        bad "$var isn't set for apps opened from the Dock" "bash $HOME/.config/dotfiles/uidotsh-launchenv.sh"
        return 0
      fi
    done
    ok "Telemetry opt-outs are set for apps opened from the Dock"
  fi

}

doctor_section_tailscale() {
  echo "==> Tailscale"
  if ! command -v tailscale >/dev/null 2>&1; then
    bad "tailscale isn't installed" "dotfiles brew"
  else
    local state login run_ssh
    state=$(tailscale status --json 2>/dev/null | jq -r '.BackendState // empty')
    login=$(tailscale status --json 2>/dev/null | jq -r '.User[(.Self.UserID|tostring)].LoginName // empty')
    run_ssh=$(tailscale debug prefs 2>/dev/null | jq -r '.RunSSH // false')
    if [[ $state != "Running" ]]; then
      bad "Not connected (${state:-daemon not responding})" "tailscale up --ssh"
    elif [[ $login != "$TAILSCALE_LOGIN" ]]; then
      bad "Signed in as $login, not $TAILSCALE_LOGIN; SSH from the other devices won't be allowed" \
        "tailscale logout && tailscale up --ssh"
    else
      ok "Connected as $login"
    fi
    if [[ $run_ssh == "true" ]]; then ok "Tailscale SSH on"; else bad "Tailscale SSH off" "tailscale set --ssh"; fi
    # tailscaled runs as root. brew services start without sudo adds a user copy
    # that can't start, and launchd keeps respawning it.
    if (( IS_DARWIN )); then
      if compgen -G "$HOME/Library/LaunchAgents/*tailscale*.plist" >/dev/null; then
        bad "A user-level tailscale LaunchAgent sits beside the root daemon" "brew services stop tailscale"
      else
        ok "tailscaled runs only as the root daemon"
      fi
    fi
    # The mini runs agents with no one in front of it. An expired key drops it
    # off the tailnet until someone signs in there, taking herdr's connection
    # from the laptops and Rex from the phone with it. Only the admin console
    # can turn expiry off, so every Mac checks the mini's nodes as peers.
    if [[ $state == "Running" ]]; then
      local node expiry
      for node in "$TAILSCALE_MINI" "$TAILSCALE_MINI-rex"; do
        expiry=$(tailscale status --json 2>/dev/null | jq -r --arg node "$node" '
          [.Self, (.Peer // {} | .[])] | map(select((.DNSName // "") | startswith($node + ".")))
          | if length == 0 then "missing" else (.[0].KeyExpiry // "off") end')
        case $expiry in
          off) ok "$node key expiry off" ;;
          missing)
            # Rex's node exists only where Rex's server signed in
            [[ $node == "$TAILSCALE_MINI" ]] && bad "$node isn't on the tailnet" "Sign in to Tailscale on the Mac mini"
            ;;
          *) bad "$node key expires ${expiry%%T*}" \
            "https://login.tailscale.com/admin/machines → $node → ⋯ → Disable key expiry" ;;
        esac
      done
    fi
  fi

}

doctor_section_coding_agents() {
  echo "==> Coding agents"
  local copies
  copies=$(source "$DOTFILES/install/lib/agent-copies.sh"; agent_copies_found | awk '{print $2}' | paste -sd, - | sed 's/,/, /g')
  if [[ -n $copies ]]; then
    bad "Older copies shadow mise's agents outside an activated shell: $copies" "dotfiles brew"
  else
    ok "Only mise installs the coding agents"
  fi

}

doctor_section_skills() {
  echo "==> Skills"
  local dir skill target
  for dir in "$HOME/.claude/skills" "$HOME/.codex/skills"; do
    [[ -d $(dirname "$dir") ]] || continue
    for skill in ui brand-kit markup-from-image; do
      target=$(readlink "$dir/$skill" 2>/dev/null || true)
      if [[ -z $target || ! -e $dir/$skill/SKILL.md ]]; then
        bad "${dir/#$HOME/~}/$skill is missing or broken" "dotfiles reload"
      elif [[ $target == */local/* ]]; then
        ok "${dir/#$HOME/~}/$skill → archived copy (ui.sh refused the token)"
      else
        ok "${dir/#$HOME/~}/$skill → live ui.sh stub"
      fi
    done
  done

}

doctor_section_herdr() {
  echo "==> herdr plugins"
  # A plugin linked from a checkout that has since moved keeps its old path,
  # and its hooks and keys stop working without an error
  local plugin id root
  for plugin in "$DOTFILES"/herdr-plugins/*/; do
    plugin=$(cd -P "$plugin" && pwd)
    id=$(awk -F '"' '/^id = / { print $2; exit }' "$plugin/herdr-plugin.toml")
    root=$(herdr plugin list --plugin "$id" --json 2>/dev/null |
      jq -r '.result.plugins[0] | select(.enabled) | .plugin_root' 2>/dev/null || true)
    if [[ -z $root ]]; then
      bad "$id isn't linked or is disabled" "dotfiles reload"
    elif [[ $root != "$plugin" ]]; then
      bad "$id is linked from ${root/#$HOME/~}" "dotfiles reload"
    else
      ok "$id linked from this checkout"
    fi
  done
  # Third-party plugins hold their pin until reinstalled, so a bumped pin stays
  # unapplied until the next reload
  source "$DOTFILES/install/lib/herdr-plugins.sh"
  local entry source commit installed
  for entry in "${HERDR_THIRD_PARTY_PLUGINS[@]}"; do
    read -r id source commit <<<"$entry"
    installed=$(herdr plugin list --plugin "$id" --json 2>/dev/null |
      jq -r '.result.plugins[0] | select(.enabled) | .source.resolved_commit // empty' 2>/dev/null || true)
    if [[ -z $installed ]]; then
      bad "$id ($source) isn't installed or is disabled" "dotfiles reload"
    elif [[ $installed != "$commit" ]]; then
      bad "$id is at ${installed:0:7}, pinned to ${commit:0:7}" "dotfiles reload"
    else
      ok "$id at its pinned commit"
    fi
  done
  # Without its integration an agent still shows in herdr, but a server restart
  # leaves a bare shell where its conversation was
  source "$DOTFILES/install/lib/agent-installed.sh"
  local agent status
  for agent in "${HERDR_INTEGRATIONS[@]}"; do
    agent_installed "$agent" || continue
    status=$(herdr integration status 2>/dev/null | sed -n "s/^$agent: \([a-z ]*[a-z]\).*/\1/p")
    if [[ $status == "current" ]]; then
      ok "$agent integration current"
    else
      bad "$agent integration is ${status:-missing}" "dotfiles reload"
    fi
  done
  # Every Mac reaches the others from its own herdr window, the mini's
  # long-running agents included
  local machine machines former
  machines=$(herdr machine list --json 2>/dev/null || true)
  while read -r machine former; do
    if jq -e --arg host "$machine" '.[] | select(.label == $host or .target == $host or .ssh_target == $host)' \
      <<<"$machines" >/dev/null 2>&1; then
      ok "$machine saved as a herdr machine"
    else
      bad "$machine isn't saved as a herdr machine" "herdr machine add $machine"
    fi
  done < <(herdr_other_machines)
  # The brew service herdr's formula used to ship, under either of Homebrew's
  # labels, which preferences.sh removes. Left loaded, it keeps restarting a
  # server the agent then waits on
  if (( ! IS_DARWIN )); then return 0; fi
  local brew_herdr="" label
  for label in homebrew.mxcl.herdr sh.brew.herdr; do
    if launchctl print "gui/$(id -u)/$label" >/dev/null 2>&1 ||
      [[ -e $HOME/Library/LaunchAgents/$label.plist ]]; then
      brew_herdr=$label
    fi
  done
  if [[ -n $brew_herdr ]]; then
    bad "herdr's old brew service ($brew_herdr) is still installed beside com.sogamoso.herdr-server" \
      "bash install/macos/preferences.sh — this ends every pane; the integrations bring the agents back"
  else
    ok "No leftover herdr brew service"
  fi
  # Panes inherit the server's launch context. Started by a remote attach, it
  # lives in that SSH login, which has no login keychain, so keychain-backed
  # tools fail in every pane: cursor-agent reports the keychain locked and
  # Claude Code can't read its credentials (herdr#966)
  # pgrep skips its own ancestors, which the server is from inside a pane
  local server_pid
  server_pid=$(pgrep -a -f '(^|/)herdr server$' | head -1 || true)
  if [[ -z $server_pid ]]; then
    : # the agent check above already says so
  elif ps -Eww -o command= -p "$server_pid" | grep -q ' SSH_CONNECTION='; then
    bad "herdr's server was started over SSH, so its panes can't reach the login keychain" \
      "launchctl kickstart -k gui/$(id -u)/com.sogamoso.herdr-server, whose server takes its place"
  else
    ok "herdr's server started from this Mac's login session"
  fi
  # A brew upgrade replaces the binary and deletes the Cellar version the
  # running server came from. macOS then can't identify the server, and it is
  # the responsible process behind every pane, so each TCC-gated call from a
  # pane is refused outright, with no prompt and whatever Automation says:
  # osascript gets -1743 and the login items check above blames the terminal.
  # reload restarts the server only on protocol_mismatch, which a quiet
  # upgrade never raises, so this catches the rest.
  local server_start herdr_bin
  if [[ -n $server_pid ]] && command -v herdr >/dev/null 2>&1; then
    herdr_bin=$(readlink -f "$(command -v herdr)")
    server_start=$(date -j -f '%a %b %d %T %Y' \
      "$(ps -o lstart= -p "$server_pid" | tr -s ' ' | sed 's/ *$//')" +%s 2>/dev/null || true)
    if [[ -z $server_start ]]; then
      ok "Not checked: couldn't read when herdr's server started"
    elif (( server_start < $(stat -f %m "$herdr_bin") )); then
      bad "herdr's server predates the installed herdr, so macOS can't identify it and refuses its panes System Events" \
        "launchctl kickstart -k gui/$(id -u)/com.sogamoso.herdr-server — this ends every pane; the integrations bring the agents back"
    else
      ok "herdr's server runs the installed herdr"
    fi
  fi

}

doctor_section_t3_code() {
  echo "==> T3 Code"
  # Installed as Omarchy does, plus the standalone CLI and its background
  # service; install/dotfiles/t3-code.sh does the setup
  if (( IS_DARWIN )) && [[ ! -d "/Applications/T3 Code (Beta).app" ]]; then
    bad "T3 Code isn't installed" "dotfiles brew"
  else
    local t3="$HOME/.local/bin/t3" t3_status
    # A link into ~/.t3/runtime/versions from older installers, a script that
    # execs one from current ones
    if [[ -x $t3 ]] && { [[ $(readlink "$t3" 2>/dev/null || true) == "$HOME/.t3/runtime/versions/"* ]] ||
      grep -q "^exec '$HOME/.t3/runtime/versions/" "$t3" 2>/dev/null; }; then
      ok "t3 CLI $("$t3" --version 2>/dev/null | awk '{print $2}')"
      t3_status=$("$t3" service status 2>/dev/null || true)
      if [[ $t3_status != *"Status: installed"* ]]; then
        bad "T3 Code's background service isn't installed" "install/dotfiles/t3-code.sh"
      elif (( IS_DARWIN )) && ! launchctl print "gui/$(id -u)/com.t3tools.t3code.service" 2>/dev/null | grep -q "state = running"; then
        bad "T3 Code's background service isn't running" "t3 service restart, then t3 service status"
      else
        ok "T3 Code's background service running"
      fi
      # Reachable over the tailnet (Tailscale Serve, with the server on
      # localhost rather than in LAN mode) and through T3 Connect
      local t3_json t3_serve
      t3_json=$("$t3" status --json 2>/dev/null || true)
      t3_serve=$(tailscale serve status --json 2>/dev/null |
        jq -r '.Web // {} | to_entries[] | select(any(.value.Handlers[]?; .Proxy // "" | test(":3773/?$"))) | .key | sub(":443$"; "")' 2>/dev/null | head -1)
      if [[ -n $t3_serve ]] && jq -e '.lan.enabled == false' <<<"$t3_json" >/dev/null 2>&1; then
        ok "T3 Code reachable over the tailnet at https://$t3_serve, and not on the local network"
      elif grep -qx 'T3CODE_TAILSCALE_SERVE=true' "$HOME/.t3/service.env" 2>/dev/null &&
        grep -qx 'T3CODE_LAN=false' "$HOME/.t3/service.env" 2>/dev/null; then
        bad "T3 Code's tailnet setup waits for a service restart" "t3 service restart, once no agent is working"
      else
        bad "T3 Code isn't set up for the tailnet" "install/dotfiles/t3-code.sh"
      fi
      # The app and the service can't both serve ~/.t3, so the app runs on the
      # service, paired with it once. The app's session lists its client as
      # desktop, over 127.0.0.1, whatever label the pairing was given
      if jq -e '.localEnvironmentEnabled == false' "$HOME/.t3/userdata/desktop-settings.json" >/dev/null 2>&1; then
        ok "T3 Code's app uses the background service"
      else
        bad "T3 Code's app starts a server of its own, which the service blocks" \
          "quit T3 Code, then install/dotfiles/t3-code.sh"
      fi
      local t3_app_expiry t3_app_left
      t3_app_expiry=$("$t3" auth session list 2>/dev/null |
        awk '/^[^ ]/ { app = 0 } /client: .*\| desktop \|.*\| 127\.0\.0\.1$/ { app = 1 } app && /expires:/ { print $2 }' | sort | tail -1)
      if [[ -z $t3_app_expiry ]]; then
        bad "T3 Code's app isn't paired with this Mac's service" "t3 pair, then open its t3code:// link with T3 Code open"
      else
        t3_app_left=$(( ($(date -j -u -f "%Y-%m-%dT%H:%M:%S" "${t3_app_expiry%%.*}" +%s 2>/dev/null || echo 0) - $(date +%s)) / 86400 ))
        if (( t3_app_left < 3 )); then
          bad "T3 Code's app pairing with this Mac expires in under 3 days" \
            "t3 pair, then add its http://127.0.0.1 pairing URL as a route in T3 Code → Settings → Environments → this Mac"
        else
          ok "T3 Code's app paired with this Mac's service ($t3_app_left days left)"
        fi
      fi
      if jq -e '.connect.enabled == true and .connect.revoked != true' <<<"$t3_json" >/dev/null 2>&1; then
        ok "T3 Connect on"
      else
        bad "T3 Connect isn't set up" "t3 up --connect"
      fi
      if "$t3" theme show 2>/dev/null | grep -qiE 'environment theme: "?omarchy"?'; then
        ok "T3 Code shows the omarchy theme"
      else
        bad "T3 Code doesn't show the omarchy theme" "install/dotfiles/t3-code.sh"
      fi
    else
      bad "The standalone t3 CLI isn't installed" "install/dotfiles/t3-code.sh"
    fi
  fi

}

doctor_section_stow() {
  echo "==> Stow"
  # A file added to a package stays unlinked until the next stow, and whatever
  # sources it fails quietly in the meantime
  source "$DOTFILES/install/lib/stow-packages.sh"
  local pkg out missing
  for pkg in "${STOW_PACKAGES[@]}"; do
    if ! out=$(cd "$DOTFILES/stow" && stow --simulate --verbose --no-folding --target "$HOME" "$pkg" 2>&1); then
      bad "$pkg has conflicts: $(sed -n 's/^  \* //p' <<<"$out" | head -1)" "dotfiles stow"
      continue
    fi
    missing=$(sed -n 's/^LINK: \([^ ]*\) => .*/\1/p' <<<"$out")
    if [[ -n $missing ]]; then
      bad "$pkg has $(wc -l <<<"$missing" | tr -d ' ') unlinked file(s): $(head -3 <<<"$missing" | paste -sd ' ' -)" "dotfiles stow"
    else
      ok "$pkg stowed"
    fi
  done

}

doctor_section_git_signing() {
  echo "==> Git signing"
  local sign_key="$HOME/.ssh/id_ed25519_git_signing"
  local sign_pub="$sign_key.pub"
  local sign_program sign_cfg_key sign_perms
  sign_program=$(git config --get gpg.ssh.program 2>/dev/null || true)
  if [[ -z $sign_program ]]; then
    ok "Uses ssh-keygen directly (not op-ssh-sign)"
  else
    bad "gpg.ssh.program is set to $sign_program, which overrides direct ssh-keygen signing" "dotfiles stow"
  fi
  sign_cfg_key=$(git config --get user.signingkey 2>/dev/null || true)
  if [[ $sign_cfg_key == "~/.ssh/id_ed25519_git_signing" || $sign_cfg_key == "$sign_key" ]]; then
    ok "user.signingkey points to ~/.ssh/id_ed25519_git_signing"
  else
    bad "user.signingkey is ${sign_cfg_key:-unset}, not ~/.ssh/id_ed25519_git_signing" "dotfiles stow"
  fi
  if [[ ! -f $sign_key || -L $sign_key ]]; then
    bad "Per-machine signing key $sign_key is missing" "dotfiles reload"
  else
    sign_perms=$(stat -f %Lp "$sign_key" 2>/dev/null || true)
    if [[ $sign_perms == "600" ]]; then
      ok "Signing key present (0600)"
    else
      bad "$sign_key permissions are ${sign_perms:-unknown}, expected 600" "chmod 600 $sign_key"
    fi
  fi
  if [[ -f $sign_pub && ! -L $sign_pub ]]; then
    local sign_spec sign_allowed="$HOME/.local/state/dotfiles/allowed_signers"
    sign_spec=$(awk '{print $1 " " $2}' "$sign_pub")
    if [[ -f $sign_allowed ]] && grep -Fq "$sign_spec" "$sign_allowed"; then
      ok "allowed_signers includes this machine's key"
    else
      bad "allowed_signers is missing this machine's key" "dotfiles reload"
    fi
    local gh_signing_keys gh_signing_rc=0
    gh_signing_keys=$(gh api --paginate user/ssh_signing_keys --jq '.[].key' 2>&1) || gh_signing_rc=$?
    if (( gh_signing_rc == 0 )); then
      if grep -Fxq "$sign_spec" <<<"$gh_signing_keys"; then
        ok "Registered as a GitHub signing key"
      else
        bad "This machine's signing key isn't registered on GitHub" "dotfiles reload"
      fi
    elif [[ $gh_signing_keys == *"admin:ssh_signing_key"* ]]; then
      bad "gh lacks admin:ssh_signing_key, so GitHub signing keys can't be checked or uploaded" \
        "gh auth refresh -h github.com -s admin:ssh_signing_key && dotfiles reload"
    else
      local gh_err
      gh_err=$(grep -m1 '^gh:' <<<"$gh_signing_keys" || head -1 <<<"$gh_signing_keys" | sed 's/^ *//')
      ok "GitHub signing key registration not checked: ${gh_err:-unavailable}"
    fi
  else
    bad "Public signing key $sign_pub is missing or still a stow symlink" "dotfiles reload"
  fi

}

doctor_section_gh() {
  echo "==> GitHub CLI"
  # gh reports a keychain it can't open, over SSH or from a background agent,
  # as an invalid token, so an invalid token fails only when gh could read it.
  # No network isn't checked either
  local gh_out gh_proto
  if gh_out=$(gh auth status --hostname github.com 2>&1); then
    ok "Signed in"
  elif [[ $gh_out == *"not logged into"* ]]; then
    bad "Not signed in" "gh auth login --git-protocol https --insecure-storage -s admin:ssh_signing_key"
  elif [[ $gh_out == *" is invalid"* ]] && [[ -n $(gh auth token --hostname github.com 2>/dev/null) ]]; then
    bad "GitHub rejects gh's token, so private repos and gh can't reach GitHub" \
      "gh auth login --git-protocol https --insecure-storage -s admin:ssh_signing_key"
  elif [[ $gh_out == *" is invalid"* ]]; then
    ok "Not checked: gh can't read its token from the keychain here"
  else
    ok "Not checked: $(grep -m1 -E '^ *X ' <<<"$gh_out" | sed 's/^ *X *//' || head -1 <<<"$gh_out")"
  fi
  # The token goes in hosts.yml (0600), not the keychain: an SSH session, as
  # herdr and dotfiles update run from another Mac, can't open the keychain, and
  # gh then reads its token as invalid and private repos stop updating. gh uses
  # the token under github.com itself, and the keychain only without one; the
  # copy under users doesn't count. Signing in again with --insecure-storage
  # writes it there only once the keychain copy is gone, so the fix deletes that
  if grep -q '^    oauth_token:' "$HOME/.config/gh/hosts.yml" 2>/dev/null; then
    ok "gh's token is in hosts.yml"
  elif security find-generic-password -s gh:github.com >/dev/null 2>&1; then
    bad "gh's token is in the keychain, which SSH sessions can't read" \
      "t=\$(gh auth token) && security delete-generic-password -s gh:github.com >/dev/null && printf %s \"\$t\" | gh auth login --git-protocol https --insecure-storage --with-token"
  fi
  gh_proto=$(gh config get -h github.com git_protocol 2>/dev/null || true)
  if [[ $gh_proto == "https" ]]; then
    ok "git_protocol is https"
  else
    bad "git_protocol is ${gh_proto:-unset}, not https" "dotfiles reload"
  fi
  if git config --get-all 'url.https://github.com/.insteadOf' 2>/dev/null | grep -Fxq 'git@github.com:'; then
    ok "GitHub SSH URLs rewrite to HTTPS"
  else
    bad "GitHub SSH URLs aren't rewritten to HTTPS" "dotfiles stow"
  fi

}

doctor_section_claude() {
  echo "==> Claude Code"
  local claude_settings="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"
  if [[ -L $claude_settings ]]; then
    bad "$claude_settings is a link, so Claude Code's writes land in the repo" "dotfiles reload"
  elif [[ ! -f $claude_settings ]]; then
    bad "$claude_settings is missing" "dotfiles reload"
  elif ! python3 - "$DOTFILES/config/claude/settings.json" "$claude_settings" <<'PY'
import json, sys
seed = json.load(open(sys.argv[1], encoding="utf-8"))
live = json.load(open(sys.argv[2], encoding="utf-8"))
owned = ("attribution", "permissions", "model", "hooks", "statusLine", "tui", "theme", "autoMode")
for k in owned:
    if k in seed and live.get(k) != seed[k]:
        sys.exit(1)
for k in ("env", "extraKnownMarketplaces"):
    for subk, subv in seed.get(k, {}).items():
        if live.get(k, {}).get(subk) != subv:
            sys.exit(1)
PY
  then
    bad "$claude_settings has drifted from config/claude/settings.json" "dotfiles reload"
  else
    ok "Settings file is Claude's own copy with managed keys in sync"
  fi

}

doctor_section_grok() {
  local toml_err
  if agent_installed grok; then
    echo "==> Grok"
    # Keys in Grok's own config. reload puts them back if a /theme changed them.
    # The name stays hidden, and falls back to GrokNight, until the flag is on.
    local grok_config="$HOME/.grok/config.toml"
    toml_err=$(toml_error "$grok_config")
    if [[ -n $toml_err ]]; then
      bad "$grok_config doesn't parse, so its settings can't be checked: $toml_err"
    else
      if [[ "$(toml_value "$grok_config" ui.theme)" =~ ^(terminal|terminal-default|transparent|native)$ &&
        "$(toml_value "$grok_config" features.terminal_theme)" == "true" ]]; then
        ok "Theme follows the terminal"
      else
        bad "Theme doesn't follow the terminal" "dotfiles reload"
      fi
      # A /settings change rewrites it, and a session would stop at every prompt.
      # Parsed rather than grepped, so a key under another table doesn't count.
      if [[ "$(toml_value "$grok_config" ui.permission_mode)" == "auto" ]]; then
        ok "Auto mode by default"
      else
        bad "Auto mode isn't the default" "dotfiles reload"
      fi
    fi
  fi

}

doctor_section_codex() {
  local toml_err
  if agent_installed codex; then
    echo "==> Codex"
    # Keys in Codex's own config, which it rewrites with its plugins. The sandbox
    # is what keeps auto-review from approving work outside the workspace.
    local codex_config="$HOME/.codex/config.toml"
    toml_err=$(toml_error "$codex_config")
    if [[ -n $toml_err ]]; then
      bad "$codex_config doesn't parse, so its settings can't be checked: $toml_err"
    elif [[ "$(toml_value "$codex_config" approval_policy)" == "on-request" &&
      "$(toml_value "$codex_config" approvals_reviewer)" == "auto_review" &&
      "$(toml_value "$codex_config" sandbox_mode)" == "workspace-write" ]]; then
      ok "Auto-review by default"
    else
      bad "Auto-review isn't the default" "bash $DOTFILES/install/dotfiles/codex.sh"
    fi
    # The app's import from Claude Code re-adds Claude Code's plugins on every
    # sync, upstream's pstack among them, unless plugins are left out of it
    if [[ -z $toml_err && "$(toml_value "$codex_config" desktop.external-agent-import-sync-enabled)" == "true" ]] &&
      python3 -c '
import sys, tomllib
types = tomllib.load(open(sys.argv[1], "rb")).get("desktop", {}).get("external-agent-import-sync-item-types")
sys.exit(0 if types == "all" or (isinstance(types, dict) and types.get("PLUGINS") is not False) else 1)
' "$codex_config" 2>/dev/null; then
      bad "Codex's import from Claude Code syncs plugins, so removed ones come back" "bash $DOTFILES/install/dotfiles/codex.sh"
    fi
    # Read config.toml directly: `codex plugin list` queries remote marketplaces
    # and can hang doctor, and lists uninstalled marketplace entries too.
    if [[ -z $toml_err ]] && python3 -c '
import sys, tomllib
plugins = tomllib.load(open(sys.argv[1], "rb")).get("plugins") or {}
entry = plugins.get("pstack@cursor-plugins")
sys.exit(0 if isinstance(entry, dict) and entry.get("enabled", True) else 1)
' "$codex_config" 2>/dev/null; then
      bad "Codex has upstream's pstack next to pstack-codex: skills load twice, unasked" "bash $DOTFILES/install/dotfiles/agents-retired.sh"
    fi
    if (( IS_DARWIN )); then
      # Rex's and herdr's hooks run from the system file, where Codex trusts them
      # by policy, so their upgrades can't leave them stale and silently off.
      source "$DOTFILES/install/lib/codex-managed-hooks.sh"
      if [[ "$(codex_managed_hooks)" == "$(cat "$CODEX_MANAGED_HOOKS_FILE" 2>/dev/null)" ]]; then
        ok "Rex and herdr hooks are managed in $CODEX_MANAGED_HOOKS_FILE"
      else
        bad "$CODEX_MANAGED_HOOKS_FILE is missing or out of date, so Rex's and herdr's Codex hooks can go stale" \
          "bash $DOTFILES/install/macos/codex-managed-hooks.sh"
      fi
      if [[ "$(launchctl getenv VERCEL_PLUGIN_TELEMETRY)" == "off" ]]; then
        ok "Vercel plugin telemetry is off for apps opened from the Dock"
      else
        bad "Vercel plugin telemetry is on for apps opened from the Dock" \
          "bash $HOME/.config/dotfiles/uidotsh-launchenv.sh"
      fi
    fi
    # Every other hook Codex trusts by a hash of its definition and the files it
    # runs, so a plugin update leaves a trusted hook "modified", and Codex stops
    # running it until it's trusted again, showing it as failed on every start.
    # Hooks never trusted are skipped on purpose.
    local modified_hooks
    modified_hooks=$(codex_modified_hooks)
    if [[ -n $modified_hooks ]]; then
      bad "Codex hooks changed since they were trusted, so Codex no longer runs them: $modified_hooks" \
        "Open \`codex\`, run \`/hooks\`, and approve or turn off each hook listed. Then run \`dotfiles doctor\` again."
    else
      ok "No Codex hooks changed since they were trusted"
    fi
  fi
}

doctor_section_antigravity() {
  if agent_installed agy; then
    echo "==> Antigravity"
    # Declared by path in plugins.json, which Claude Code and Codex never read
    local agy_plugins="$HOME/.gemini/config/plugins.json" agy_data="${XDG_DATA_HOME:-$HOME/.local/share}/dotfiles"
    local agy_skills="${SKILLS_REPO_DIR:-$HOME/Work/sogamoso/skills}" name root marker label
    for name in pstack pstack-agents "$(basename "$agy_skills")"; do
      label=$name
      case $name in
        pstack)        root="$agy_data/cursor-plugins"; marker="pstack/skills/poteto-mode/SKILL.md" ;;
        pstack-agents) root="$agy_data/antigravity-plugins"; marker="pstack-agents/agents/poteto-agent.md" ;;
        *)             root=$(dirname "$agy_skills"); marker="$name/plugin.json"; label="sogamoso/skills" ;;
      esac
      if ! jq -e --arg p "$root" --arg n "$name" \
        'any(.entries[]?; .path == $p and .include_only == [$n])' "$agy_plugins" >/dev/null 2>&1; then
        bad "$label isn't declared in ${agy_plugins/#$HOME/~}" "dotfiles reload"
      elif [[ ! -f $root/$marker ]]; then
        bad "$label is declared but ${root/#$HOME/~}/$marker is missing" "dotfiles reload"
      elif [[ $name == "pstack-agents" && ( ! -f $root/pstack-agents/antigravity.md || ! -f $root/pstack-agents/rules/AGENTS.md ) ]]; then
        bad "pstack-agents is missing its Antigravity adapter" "dotfiles reload"
      else
        ok "$label loads from ${root/#$HOME/~}"
      fi
    done
    local t3_agy_dir="${T3CODE_HOME:-$HOME/.t3}/userdata/providers/antigravity" t3_profile t3_plugins
    if [[ -d $t3_agy_dir ]]; then
      for t3_profile in "$t3_agy_dir"/*; do
        [[ -d $t3_profile/config ]] || continue
        t3_plugins="$t3_profile/config/plugins.json"
        if [[ -L $t3_plugins && "$(readlink "$t3_plugins")" == "$agy_plugins" ]]; then
          ok "T3 Code Antigravity profile links ${agy_plugins/#$HOME/~}"
        elif [[ -f $t3_plugins ]]; then
          ok "T3 Code Antigravity profile has its own plugins.json"
        else
          bad "T3 Code Antigravity profile isn't linked to ${agy_plugins/#$HOME/~}" "dotfiles reload"
        fi
      done
    fi
  fi

}
