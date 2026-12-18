#!/usr/bin/env bash
# Sourced by dotfiles — agent, omarchy, edit, refresh-config, and aerospace commands.

cmd_omarchy() {
  source "$DOTFILES/install/lib/omarchy-candidates.sh"
  case "${1:-}" in
    --list)          cmd_omarchy_list ;;
    --mark-reviewed) cmd_omarchy_mark_reviewed ;;
    --classification) cmd_omarchy_classification ;;
    "")              cmd_omarchy_review ;;
    *)               echo "Unknown option: $1" >&2; usage >&2; exit 64 ;;
  esac
}

# The default coding agent, mirroring `omarchy default agent` and omarchy-agent:
# the same names, and each agent started with the same unattended flags. Omarchy's
# per-agent accounts aren't ported. Devin and Kiro are left out until mise can
# install them on macOS (see the gaps in docs/macos-manual-setup.md).
AGENT_FILE="$HOME/.config/dotfiles/defaults/agent"

agent_name() {
  case "$1" in
    pi) echo pi ;;
    omp|oh-my-pi) echo omp ;;
    opencode|open-code) echo opencode ;;
    ori|openrouter) echo ori ;;
    claude|claude-code) echo claude ;;
    codex) echo codex ;;
    crush) echo crush ;;
    grok) echo grok ;;
    agy|antigravity|antigravity-cli|gemini|gemini-cli) echo agy ;;
    copilot|github-copilot) echo copilot ;;
    muse|muse-code|musecode) echo muse ;;
    cursor|cursor-agent) echo cursor-agent ;;
    kimi|kimi-code) echo kimi ;;
    qwen|qwen-code) echo qwen ;;
    dsh|deepseek|deepseek-harness) echo dsh ;;
    mcode|minimax-code|minimax) echo mcode ;;
    freebuff) echo freebuff ;;
    kilo|kilocode|kilo-code) echo kilo ;;
    amp|ampcode) echo amp ;;
    commandcode|command-code|cmdc) echo commandcode ;;
    *) return 1 ;;
  esac
}

# Ask which installed agent to make the default, and print it
agent_pick() {
  local agent installed=""
  for agent in claude codex opencode cursor-agent agy amp copilot crush grok kilo kimi mcode muse omp ori pi qwen dsh freebuff commandcode; do
    command -v "$agent" >/dev/null && installed+="$agent"$'\n'
  done

  # 1 when the choice is dismissed, 2 when there's nothing to choose with
  if [[ -z $installed ]]; then
    echo "No coding agent is installed" >&2
    return 2
  fi
  if ! command -v gum >/dev/null; then
    echo "gum isn't installed, so there's no picker: dotfiles agent <name> sets one" >&2
    return 2
  fi
  agent=$(printf '%s' "$installed" | gum choose --header "Default agent") || return 1
  cmd_agent "$agent" >/dev/null || return 2
  echo "$agent"
}

agent_run() {
  local agent prompt="" pick=false clipboard=false
  local -a command

  while (( $# )); do
    case "$1" in
      --pick) pick=true; shift ;;
      --prompt) prompt=${2:?--prompt needs a value}; shift 2 ;;
      *) echo "Unexpected argument: $1" >&2; exit 64 ;;
    esac
  done

  # Agents won't remember trust for $HOME, so a launch from there, as from the
  # keybinding, starts in ~/Work, as omarchy-agent does
  [[ $PWD == "$HOME" && -d $HOME/Work ]] && cd "$HOME/Work"

  [[ -f $AGENT_FILE ]] && read -r agent <"$AGENT_FILE"
  if [[ -z ${agent:-} ]]; then
    # The keybinding passes --pick: a keypress that opens nothing explains nothing
    if $pick; then
      local picked=0
      agent=$(agent_pick) || picked=$?
      if (( picked == 1 )); then
        exit 0
      elif (( picked )); then
        # The window closes with this script, so hold it until the error is read
        read -rsn1 -p "Press any key to close" || true
        exit 1
      fi
    else
      echo "Choose a default agent with: dotfiles agent <name>" >&2
      exit 1
    fi
  fi

  case "$agent" in
    opencode) command=(opencode --auto); [[ -n $prompt ]] && command+=(--prompt "$prompt") ;;
    agy) command=(agy --dangerously-skip-permissions); [[ -n $prompt ]] && command+=(--prompt-interactive "$prompt") ;;
    copilot) command=(copilot --allow-all); [[ -n $prompt ]] && command+=(--interactive "$prompt") ;;
    crush) if [[ -n $prompt ]]; then command=(crush run "$prompt"); else command=(crush --yolo); fi ;;
    claude) command=(claude --permission-mode auto); [[ -n $prompt ]] && command+=(-- "$prompt") ;;
    grok) command=(grok --permission-mode bypassPermissions); [[ -n $prompt ]] && command+=(-- "$prompt") ;;
    codex) command=(codex --approve-for-me); [[ -n $prompt ]] && command+=(-- "$prompt") ;;
    cursor-agent) command=(cursor-agent --yolo --trust); [[ -n $prompt ]] && command+=(agent -- "$prompt") ;;
    muse) command=(muse --approval-mode never); [[ -n $prompt ]] && command+=(-- "$prompt") ;;
    omp) command=(omp --auto-approve); [[ -n $prompt ]] && command+=(-- "$prompt") ;;
    ori) command=(ori code); [[ -n $prompt ]] && command+=(--interactive --prompt "$prompt") ;;
    pi) command=(pi); [[ -n $prompt ]] && command+=("$prompt") ;;
    kimi) if [[ -n $prompt ]]; then command=(kimi --prompt "$prompt"); else command=(kimi --yolo); fi ;;
    qwen) command=(qwen --yolo); [[ -n $prompt ]] && command+=("--prompt-interactive=$prompt") ;;
    dsh) command=(env DSH_PERMISSION_MODE=danger-full-access dsh web); clipboard=true ;;
    mcode) command=(mcode); [[ -n $prompt ]] && command+=(-- "$prompt") ;;
    freebuff) command=(freebuff); clipboard=true ;;
    kilo) command=(kilo --auto); [[ -n $prompt ]] && command+=("--prompt=$prompt") ;;
    amp)
      # Amp takes its first message from piped input; a positional one exits after a turn
      if [[ -n $prompt ]]; then
        command=(bash -c 'printf "%s\n" "$1" | exec amp --dangerously-allow-all' amp "$prompt")
      else
        command=(amp --dangerously-allow-all)
      fi
      ;;
    commandcode) command=(commandcode --yolo); [[ -n $prompt ]] && command+=(-- "$prompt") ;;
    *) echo "Unsupported default agent: $agent" >&2; exit 1 ;;
  esac

  # Agents with no starting prompt get it on the clipboard instead, as Omarchy does
  if $clipboard && [[ -n $prompt ]]; then
    printf '%s' "$prompt" | pbcopy
    echo "The task is on the clipboard; paste it into $agent."
  fi

  exec "${command[@]}"
}

cmd_agent() {
  local agent
  case "${1:-}" in
    "")
      [[ -f $AGENT_FILE ]] && read -r agent <"$AGENT_FILE" && echo "$agent"
      return 0
      ;;
    run) shift; agent_run "$@" ;;
    integrate) shift; agent_integrate "$@" ;;
    *)
      if ! agent=$(agent_name "$1"); then
        echo "Unknown agent: $1" >&2
        echo "Usage: dotfiles agent <pi|omp|opencode|ori|claude|codex|crush|grok|agy|copilot|muse|cursor-agent|kimi|qwen|dsh|mcode|freebuff|kilo|amp|commandcode>" >&2
        exit 64
      fi
      if ! command -v "$agent" >/dev/null; then
        echo "$agent isn't installed: it isn't in the Brewfile or the mise agents" >&2
        exit 1
      fi
      mkdir -p "$(dirname "$AGENT_FILE")"
      echo "$agent" >"$AGENT_FILE"
      echo "Default agent: $agent"
      ;;
  esac
}

# herdr installs an integration into the agent's existing config directory, so
# an agent gets its hook on its first use at the earliest, and a newer hook
# only when the integration is installed again. mise runs this as its
# postinstall hook (the macOS mise conf.d's omarchy.toml), as Omarchy's
# omarchy-agent-integrate-herdr runs, naming the tools it just installed in
# MISE_INSTALLED_TOOLS; the four hourly agent upgrades reach it too. Named
# agents are herdr's targets. Never fails: the agent should still start.
agent_integrate() {
  local agents=("$@") tool target
  if (( ${#agents[@]} == 0 )); then
    source "$DOTFILES/install/lib/herdr-plugins.sh"
    while IFS= read -r tool; do
      target=$(herdr_integration_for_tool "$tool")
      [[ -n $target ]] && agents+=("$target")
    done < <(jq -r '.[].name' <<<"${MISE_INSTALLED_TOOLS:-[]}" 2>/dev/null)
    (( ${#agents[@]} )) || return 0
  fi
  command -v herdr >/dev/null || return 0
  # herdr reports to stdout, which from the hook would land on the agent's
  # first screen
  bash "$DOTFILES/install/dotfiles/herdr-integrations.sh" "${agents[@]}" >&2 || true
}

cmd_edit() {
  ${VISUAL:-nvim} "$DOTFILES"
}

# omarchy-refresh-config for the seeds in config/: the copy in ~/.config is
# the app's own after the first install, so a seed change only reaches a
# machine through this.
cmd_refresh_config() {
  local config_file=${1:-}
  if [[ -z $config_file ]]; then
    echo "Usage: dotfiles refresh-config <path under ~/.config>, e.g. btop/btop.conf" >&2
    echo "Seeds: $(cd "$DOTFILES/config" && find . -type f | sed 's|^\./||' | sort | tr '\n' ' ')" >&2
    return 64
  fi

  local seed="$DOTFILES/config/$config_file"
  local target="$HOME/.config/$config_file"
  local backup
  backup="$target.bak.$(date +%s)"

  if [[ ! -f $seed ]]; then
    echo "Not a seed in $DOTFILES/config: $config_file" >&2
    return 1
  fi

  mkdir -p "$(dirname "$target")"
  # A leftover stow link would take the copy through to the repo
  [[ -L $target ]] && rm "$target"

  if [[ -f $target ]]; then
    cp -f "$target" "$backup"
    cp -f "$seed" "$target"
    if cmp -s "$target" "$backup"; then
      rm "$backup"
      echo "$target already matches the repo"
    else
      echo "Replaced $target with the repo's version. Backup: $backup"
      echo "Changes (- yours, + the repo's):"
      diff -u "$backup" "$target" || true
    fi
  else
    cp "$seed" "$target"
    echo "Copied the repo's version to $target"
  fi
}

cmd_aerospace() {
  if (( ! IS_DARWIN )); then
    echo "AeroSpace is macOS-only" >&2
    return 1
  fi
  local helper="$HOME/.config/dotfiles/aerospace-manage.sh"
  if [[ ! -x $helper ]]; then
    echo "Missing $helper — run: dotfiles stow" >&2
    return 1
  fi
  case "${1:-}" in
    restart|upgrade|snapshot|restore) "$helper" "$@" ;;
    *)
      echo "Usage: dotfiles aerospace {restart | upgrade | snapshot | restore}" >&2
      return 64
      ;;
  esac
}

repos_manifest() {
  local candidate
  for candidate in \
    "${DOTFILES_REPOS_MANIFEST:-}" \
    "$HOME/Work/sogamoso/personal-os/repos.txt" \
    "$HOME/.config/dotfiles/repos.txt"; do
    [[ -n $candidate && -f $candidate ]] && { echo "$candidate"; return 0; }
  done
  return 1
}

cmd_repos() {
  local action="${1:-status}" manifest rel url dest actual issues=0 cloned=0
  case "$action" in
    status|sync) ;;
    *)
      echo "Usage: dotfiles repos [status | sync]" >&2
      return 64
      ;;
  esac

  if ! manifest=$(repos_manifest); then
    echo "No repos manifest found (set DOTFILES_REPOS_MANIFEST or add ~/Work/sogamoso/personal-os/repos.txt)" >&2
    return 1
  fi

  while read -r rel url _; do
    [[ -z $rel || $rel == "#"* ]] && continue
    [[ -z $url ]] && url="https://github.com/$rel.git"
    dest="$HOME/Work/$rel"
    if [[ -d $dest/.git || -f $dest/.git ]]; then
      actual=$(git -C "$dest" remote get-url origin 2>/dev/null || true)
      if [[ ${actual%.git} != "${url%.git}" ]]; then
        echo "MISMATCH $rel: origin is ${actual:-<none>}, expected $url"
        issues=$((issues + 1))
      elif [[ $action == "status" ]]; then
        echo "OK       $rel"
      fi
    elif [[ $action == "sync" ]]; then
      mkdir -p "$(dirname "$dest")"
      git clone "$url" "$dest"
      cloned=$((cloned + 1))
    else
      echo "MISSING  $rel ($url)"
      issues=$((issues + 1))
    fi
  done <"$manifest"

  if [[ $action == "sync" ]]; then
    echo "Repos synced ($cloned cloned, $issues remote mismatch(es))"
  fi
  (( issues == 0 ))
}
