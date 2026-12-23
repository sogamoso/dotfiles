-- Agent threads, the way T3 Code handles them and herdr's layouts lay them
-- out: a new thread picks its provider, model, effort and fast mode, gets its
-- own worktree off origin/main and a session named after its branch, and opens
-- in the review layout. Threads can be continued in a fork or handed to another
-- provider, carry a GitHub or Linear link, and get settled when done.
-- The questions are bin/thread's gum menus; the actions here ask nothing and
-- take the answers as arguments, so a script can run them the same way.
-- watch.lua does what needs a clock: resuming after usage limits and settling
-- merged threads.

local u = require("util")

-- Each provider's command is the alias the shells define (cx, cy, c), so it
-- runs with the same flags as everywhere else
local PROVIDERS = {
  { id = "claude", title = "Claude Code", bin = "claude", cmd = "cx",
    models = { "fable", "opus", "sonnet", "haiku" },
    efforts = { "low", "medium", "high", "xhigh", "max" },
    fast = true, login = "claude auth login", status = "claude auth status" },
  { id = "codex", title = "Codex", bin = "codex", cmd = "cy",
    efforts = { "low", "medium", "high", "xhigh", "max" },
    fast = true, login = "codex login", status = "codex login status" },
  { id = "antigravity", title = "Antigravity", bin = "agy", cmd = "agy --mode auto",
    models = { "gemini-4-neon", "gemini-pro-orchestrator-neon", "gemini-4-carbon", "gemini-4-hydrogen", "claude-opus-5-5" },
    efforts = { "low", "medium", "high", "xhigh" },
    login = "agy login", status = "agy usage" },
  { id = "cursor", title = "Cursor", bin = "cursor-agent", cmd = "cursor-agent --yolo --trust",
    login = "cursor-agent login", status = "cursor-agent status" },
  { id = "grok", title = "Grok Build", bin = "grok", cmd = "grok --permission-mode bypassPermissions" },
  { id = "gemini", title = "Gemini", bin = "gemini", cmd = "gemini" },
}

local function provider(id)
  for _, p in ipairs(PROVIDERS) do
    if p.id == id then return p end
  end
end

-- The provider a running agent belongs to, from the app its status names or
-- the program its resume record runs
local function provider_of(agent)
  local app = (agent.app or ""):gsub("%-code$", "")
  if app == "cursor-agent" then app = "cursor" end
  if app == "agy" or app == "antigravity-cli" then app = "antigravity" end
  return provider(app)
end

-- Antigravity's models come from `agy models` (`<slug>\t<label>`). Strip the
-- trailing effort suffix so base slugs pair cleanly with `--effort`, falling
-- back to the provider's static list when offline.
local function agy_models(fallback)
  local r = u.sh("agy models", { timeout = 15 })
  local out, seen = {}, {}
  if r.ok then
    for line in (r.stdout or ""):gmatch("[^\n]+") do
      local slug = line:match("^([a-z0-9][a-z0-9._-]+)\t")
      if slug then
        local base = slug:gsub("%-[a-z]+$", function(sfx)
          if sfx == "-none" or sfx == "-low" or sfx == "-medium" or sfx == "-high" or sfx == "-xhigh" or sfx == "-max" then
            return ""
          end
          return sfx
        end)
        if not seen[base] then
          seen[base] = true
          out[#out + 1] = base
        end
      end
    end
  end
  if #out > 0 then return out end
  return fallback or {}
end

-- Codex's models come from its own cache, which it refreshes from the API, so
-- the list never goes stale here
local function codex_models()
  local f = io.open(u.home .. "/.codex/models_cache.json", "r")
  if not f then return {} end
  local data = rex.json.decode(f:read("*a")) or {}
  f:close()
  local out = {}
  for _, m in ipairs(data.models or {}) do
    local slug = m.slug or m.id
    if slug and not slug:find("review") then out[#out + 1] = slug end
  end
  return out
end

-- The shell line that starts an agent. Flags go after the alias, which ends in
-- the real program. A task is the agent's first prompt.
local function agent_line(p, o)
  local parts = { p.cmd }
  if p.id == "claude" then
    if o.model then parts[#parts + 1] = "--model " .. u.quote(o.model) end
    if o.effort then parts[#parts + 1] = "--effort " .. u.quote(o.effort) end
    if o.fast then parts[#parts + 1] = "--settings " .. u.quote('{"fastMode":true}') end
    if o.name then parts[#parts + 1] = "-n " .. u.quote(o.name) end
    if o.task then parts[#parts + 1] = "-- " .. u.quote(o.task) end
  elseif p.id == "codex" then
    if o.model then parts[#parts + 1] = "-m " .. u.quote(o.model) end
    if o.effort then parts[#parts + 1] = "-c " .. u.quote("model_reasoning_effort=" .. o.effort) end
    if o.fast then parts[#parts + 1] = "-c " .. u.quote('service_tier="priority"') end
    if o.task then parts[#parts + 1] = "-- " .. u.quote(o.task) end
  elseif p.id == "antigravity" then
    if o.model then parts[#parts + 1] = "--model " .. u.quote(o.model) end
    if o.effort and not (o.model and o.model:find("orchestrator")) then
      parts[#parts + 1] = "--effort " .. u.quote(o.effort)
    end
    if o.task then parts[#parts + 1] = "--prompt-interactive " .. u.quote(o.task) end
  elseif p.id == "cursor" then
    if o.task then parts[#parts + 1] = "agent -- " .. u.quote(o.task) end
  elseif p.id == "gemini" then
    if o.task then parts[#parts + 1] = "--prompt-interactive " .. u.quote(o.task) end
  elseif o.task then
    parts[#parts + 1] = u.quote(o.task)
  end
  return table.concat(parts, " ")
end

-- A pane running a login shell, which types `line` once it starts, so aliases
-- work and the shell is still there when the program exits
local function pane(cwd, line, label)
  return rex.layout.block{
    flavor = u.shell,
    label = label,
    options = { cwd = cwd, initial_input = line and (line .. "\n") or nil },
  }
end

-- herdr's review layout: agent in the left 60%, hunk diff watch in the top 60%
-- of the right side, a terminal below it. Only a thread's own tabs use it, so
-- the agent ending cleanly closes the tab (dotfiles_agent_done); a failed one
-- leaves it open on the error.
local function review_layout(cwd, line)
  return rex.layout.horizontal(0.6,
    pane(cwd, line .. ' && rex do dotfiles_agent_done block="$REX_BLOCK"', "agent"),
    rex.layout.vertical(0.6, pane(cwd, "hunk diff --watch", "diff"), pane(cwd)))
end

local function fail(msg) error(msg, 0) end

-- "" and "default" leave a choice to the provider
local function chosen(v)
  if v == nil or v == "" or v == "default" then return nil end
  return v
end

-- The menus are gum, in a floating pane of the window the key was pressed in:
-- bin/thread asks, then runs the same action with its answers as arguments.
-- An action reached without them, from a key or the palette, opens its menu.
local MENU = u.home .. "/.config/rex/bin/thread"

local function open_menu(ctx, flow)
  if not ctx.session_id then fail("Open it from a Rex pane") end
  local cwd = ctx.block_id and u.pwd(ctx.session_id, ctx.block_id) or u.home
  u.attach(ctx.session_id)
  local r, err = rex.call("session.new_layer", {
    session_id = ctx.session_id, bounds = { 0.15, 0.12, 0.7, 0.66 }, focus = true,
    layout = { block = { flavor = u.shell, label = "thread", options = {
      command = { MENU, flow }, cwd = cwd,
      env = {
        REX_THREAD_SESSION = ctx.session_id,
        REX_THREAD_BLOCK = ctx.block_id or false,
        REX_THREAD_CLIENT = ctx.client_id or false,
      },
    } } },
  })
  if not r then fail("Couldn't open the menu: " .. tostring(err)) end
end

-- The repo the focused pane is in: its main checkout, even from a worktree
local function repo_of(dir)
  if not dir then return nil end
  local r = u.sh("git -C " .. u.quote(dir) .. " rev-parse --path-format=absolute --git-common-dir")
  if not r.ok then return nil end
  return (r.stdout:gsub("/%.git/?$", ""))
end

-- A GitHub or Linear link, read for the branch it names and the task it sets
local function parse_link(link)
  if not link or link == "" then return nil end
  local kind, n = link:match("github%.com/[^/]+/[^/]+/(%a+)/(%d+)")
  if kind == "pull" then return { url = link, kind = "pr", number = n, branch = nil } end
  if kind == "issues" then return { url = link, kind = "issue", number = n, branch = "issue-" .. n } end
  local id = link:match("linear%.app/[^/]+/issue/(%u+%-%d+)")
  if id then return { url = link, kind = "linear", id = id, branch = id:lower() } end
  return { url = link, kind = "link" }
end

-- The first <prefix>-<n> that isn't a branch in the repo yet
local function free_branch(repo, prefix)
  local n = 1
  while u.sh("git -C " .. u.quote(repo) .. " show-ref --verify --quiet refs/heads/" .. prefix .. "-" .. n).ok do
    n = n + 1
  end
  return prefix .. "-" .. n
end

-- Default branch on origin, falling back to main
local function default_branch(repo)
  local r = u.sh("git -C " .. u.quote(repo) .. " symbolic-ref --quiet --short refs/remotes/origin/HEAD")
  if r.ok and r.stdout ~= "" then
    local base = r.stdout:gsub("^origin/", "")
    if base ~= "" then return base end
  end
  return "main"
end

-- A worktree off origin's default branch, or a pull request's own branch, where
-- herdr and tmux put theirs, set up by the same hook herdr runs: mise trusted
-- and the main checkout's env files copied in
local function make_worktree(repo, branch, link)
  local q = u.quote
  local dir = u.home .. "/.herdr/worktrees/" .. repo:match("([^/]+)$") .. "/" .. branch:gsub("/", "-")
  local steps
  if link and link.kind == "pr" then
    steps = "git -C " .. q(repo) .. " fetch --quiet origin pull/" .. link.number .. "/head:" .. q(branch) ..
      " && git -C " .. q(repo) .. " worktree add --quiet " .. q(dir) .. " " .. q(branch)
  else
    local base = default_branch(repo)
    steps = "git -C " .. q(repo) .. " fetch --quiet origin " .. q(base) .. " && " ..
      "if git -C " .. q(repo) .. " show-ref --verify --quiet refs/heads/" .. q(branch) .. "; then " ..
      "git -C " .. q(repo) .. " worktree add --quiet " .. q(dir) .. " " .. q(branch) .. "; else " ..
      "git -C " .. q(repo) .. " worktree add --quiet -b " .. q(branch) .. " " .. q(dir) .. " origin/" .. q(base) .. "; fi"
  end
  local r = u.sh(steps)
  if not r.ok then fail("git worktree failed: " .. (r.stderr or "")) end
  u.sh(q(u.dotfiles .. "/herdr-plugins/worktrees/created.sh"), {
    env = { HERDR_PLUGIN_EVENT_JSON = rex.json.encode({ data = { worktree = { path = dir } } }) },
  })
  return dir
end

-- Opens a session for a thread and shows it in the app
local function open_session(label, window_label, layout, client)
  local s, err = rex.call("session.create", {
    label = label,
    initial_windows = { { window_label = window_label, layout = layout } },
  })
  if not s then fail("Couldn't create the session: " .. tostring(err)) end
  u.app("session.select", { session_id = s.session_id }, client)
  return s.session_id
end

local function remember(session_id, info)
  local threads = u.read_state("threads")
  threads[session_id] = info
  u.write_state("threads", threads)
end

-- The provider, model, effort and fast mode in `args`, remembered for the
-- next thread, which lists them first and prefix+a reuses
local function choices(args)
  local p = provider(args.provider)
  if not p then fail("Unknown provider: " .. tostring(args.provider)) end
  local o = {
    provider = p.id, model = chosen(args.model), effort = chosen(args.effort),
    fast = (p.fast and args.fast == true) or nil,
  }
  u.write_state("last", { provider = o.provider, model = o.model, effort = o.effort, fast = o.fast })
  return p, o
end

-- The installed providers, one login shell for all of them
local function installed()
  local bins = {}
  for _, p in ipairs(PROVIDERS) do bins[#bins + 1] = u.quote(p.bin) end
  local r = u.sh("for b in " .. table.concat(bins, " ") .. "; do command -v \"$b\" >/dev/null && echo \"$b\"; done")
  local have = {}
  for b in (r.stdout or ""):gmatch("[^\n]+") do have[b] = true end
  local out = {}
  for _, p in ipairs(PROVIDERS) do
    if have[p.bin] then out[#out + 1] = p end
  end
  return out
end

-- A new thread, the way T3 Code starts one, from the answers the menu gave.
-- With `quick`, the last choices on a fresh worktree, like herdr's prefix+a.
local function new_thread(ctx, args)
  local here = args.dir or (ctx.session_id and ctx.block_id and u.pwd(ctx.session_id, ctx.block_id)) or u.home
  local repo = repo_of(here)
  local link = parse_link(chosen(args.link))
  local p, o
  if args.quick then
    local last = u.read_state("last")
    p = provider(last.provider) or provider("claude")
    o = { model = last.model, effort = last.effort, fast = last.fast }
  else
    p, o = choices(args)
    o.task = chosen(args.task)
  end

  local branch, dir = nil, here
  local where = args.where or (repo and "worktree" or "here")
  if repo and where == "worktree" then
    branch = chosen(args.branch) or (link and link.branch)
    if link and link.kind == "pr" then branch = "pr-" .. link.number end
    branch = branch or free_branch(repo, p.id)
    dir = make_worktree(repo, branch, link)
  end

  local label = branch or (dir:match("([^/]+)$") or "agent")
  o.name = label
  local line = agent_line(p, o)
  local sid = open_session(label, label, review_layout(dir, line), args.client)
  remember(sid, {
    provider = p.id, model = o.model, effort = o.effort, fast = o.fast,
    repo = repo, branch = branch, worktree = branch and dir or nil,
    link = link and link.url or nil, created = os.time(),
  })
  return { session_id = sid, branch = branch, dir = dir, command = line }
end

local THREAD_ARGS = {
  provider = "string?", model = "string?", effort = "string?", fast = "boolean?",
  link = "string?", task = "string?", where = "string?", branch = "string?",
  dir = "string?", client = "string?",
}

rex.action{
  name = "dotfiles_new_agent", title = "New Agent Thread…", category = "Agents",
  keywords = "thread provider model effort fast worktree t3",
  args = THREAD_ARGS,
  run = function(ctx, args)
    if not args.provider then return open_menu(ctx, "new") end
    return new_thread(ctx, args)
  end,
}

rex.action{
  name = "dotfiles_quick_agent", title = "New Agent on a Worktree", category = "Agents",
  description = "The last provider and model used, on a fresh worktree off origin/main, nothing asked (hrw)",
  args = { dir = "string?", client = "string?" },
  run = function(ctx, args) return new_thread(ctx, { quick = true, dir = args.dir, client = args.client }) end,
}

rex.action{
  name = "dotfiles_agent_from_link", title = "New Agent from a Link…", category = "Agents",
  keywords = "pull request issue linear github",
  args = THREAD_ARGS,
  run = function(ctx, args)
    if not (args.provider and chosen(args.link)) then return open_menu(ctx, "link") end
    return new_thread(ctx, args)
  end,
}

-- What the menus list: the providers with the last choices, the running
-- agents, each provider's sign-in and usage, or a thread's own record
rex.action{
  name = "dotfiles_thread_data", title = "Thread Menu Data", category = "Agents",
  args = { what = "string", session = "string?" },
  run = function(_, args)
    if args.what == "providers" then
      local out = {}
      for _, p in ipairs(installed()) do
        local models = p.models
        if p.id == "codex" then models = codex_models() end
        if p.id == "antigravity" then models = agy_models(p.models) end
        out[#out + 1] = {
          id = p.id, title = p.title, cmd = p.cmd, models = models or {},
          efforts = p.efforts or {}, fast = p.fast or false,
        }
      end
      return { last = u.read_state("last"), providers = out }
    elseif args.what == "agents" then
      local out, tabs = {}, {}
      for _, a in ipairs(u.agents()) do
        local p = provider_of(a)
        if not tabs[a.session_id] then
          tabs[a.session_id] = {}
          local view = rex.call("session.view", { session_id = a.session_id }) or {}
          for _, w in ipairs(view.windows or {}) do tabs[a.session_id][w.window_id] = w.label end
        end
        out[#out + 1] = {
          session_id = a.session_id, session_label = a.session_label, window_id = a.window_id,
          window_label = tabs[a.session_id][a.window_id],
          block_id = a.block_id, app = a.app, state = a.state,
          cwd = a.resume and a.resume.cwd or nil,
          can_fork = (a.resume and a.resume.command and p and (p.id == "claude" or p.id == "codex")) and true or false,
        }
      end
      return { agents = out }
    elseif args.what == "status" then
      local out = {}
      for _, p in ipairs(installed()) do
        local signed_in, check, status_out
        if p.status then
          local r = u.sh(p.status, { timeout = 15 })
          status_out = r.ok and r.stdout or nil
          local text = (r.stdout .. " " .. (r.stderr or "")):lower()
          if r.ok == nil then
            check = "status check didn't answer"
          elseif r.ok and not text:find("not logged in", 1, true) and not text:find('"loggedin": false', 1, true) then
            signed_in = true
          else
            signed_in = false
          end
        end
        local collector = p.id == "antigravity" and "agy" or p.id
        local usage = u.sh("OMARCHY_PATH=$HOME/.local/share/omarchy /opt/homebrew/bin/python3 " ..
          "$HOME/.local/share/omarchy/bin/omarchy-agent-usage-" .. collector, { timeout = 20 })
        local data = usage.ok and rex.json.decode(usage.stdout)
        local bits = {}
        for _, l in ipairs(data and data.limits or {}) do
          bits[#bits + 1] = l.label .. " " .. math.floor((l.percent or 0) * 100 + 0.5) .. "%"
        end
        if #bits == 0 and p.id == "antigravity" and status_out then
          for line in status_out:gmatch("[^\n]+") do
            local group, label, pct = line:match("^([^\t]+)\t([^\t]+)\t(%d+%%)")
            if group and label and pct then
              local short = label:gsub(" Limit Remaining$", "")
              bits[#bits + 1] = group:gsub(" Models$", "") .. " " .. short .. " " .. pct .. " left"
            end
          end
        end
        out[#out + 1] = {
          id = p.id, title = p.title, signed_in = signed_in, check = check, can_login = p.login ~= nil,
          usage = table.concat(bits, " · "),
        }
      end
      return { providers = out }
    elseif args.what == "thread" then
      return u.read_state("threads")[args.session or ""] or {}
    end
    fail("Unknown: " .. tostring(args.what))
  end,
}

-- The review layout around the focused pane, which runs the agent (hrl)
rex.action{
  name = "dotfiles_review_layout", title = "Review Layout Here", category = "Layouts",
  args = { agent = "string?" },
  run = function(ctx, args)
    local cwd = u.pwd(ctx.session_id, ctx.block_id)
    local last = u.read_state("last")
    local line = args.agent or agent_line(provider(last.provider) or provider("claude"), last)
    rex.session.new_split{
      anchor_id = ctx.block_id, direction = "horizontal", side = "after", ratio = 0.6,
      layout = rex.layout.vertical(0.6, pane(cwd, "hunk diff --watch", "diff"), pane(cwd)),
    }
    u.block_call(ctx.session_id, ctx.block_id, "write", { data = line .. "\n" })
  end,
}

-- Omarchy's dev layout around the focused pane: editor here, agent in a 30%
-- column on the right, terminal strip along the bottom (hdl)
rex.action{
  name = "dotfiles_dev_layout", title = "Dev Layout Here", category = "Layouts",
  args = { agent = "string?" },
  run = function(ctx, args)
    local cwd = u.pwd(ctx.session_id, ctx.block_id)
    local last = u.read_state("last")
    local line = args.agent or agent_line(provider(last.provider) or provider("claude"), last)
    rex.session.new_split{
      anchor_id = ctx.block_id, direction = "vertical", side = "after", ratio = 0.85, layout = pane(cwd),
    }
    rex.session.new_split{
      anchor_id = ctx.block_id, direction = "horizontal", side = "after", ratio = 0.7,
      layout = pane(cwd, line, "agent"),
    }
    u.block_call(ctx.session_id, ctx.block_id, "write", { data = "${EDITOR:-nvim} .\n" })
  end,
}

local function find_agent(block_id)
  for _, a in ipairs(u.agents()) do
    if a.block_id == block_id then return a end
  end
end

local function go_to(a, client)
  u.attach(a.session_id)
  if a.block_id then rex.call("session.focus_block", { session_id = a.session_id, block_id = a.block_id }) end
  u.app("session.select", { session_id = a.session_id, window_id = a.window_id }, client)
end

rex.action{
  name = "dotfiles_go_to_agent", title = "Go to Agent…", category = "Agents",
  args = { session = "string?", window = "string?", block = "string?", client = "string?" },
  run = function(ctx, args)
    if not args.session then return open_menu(ctx, "go") end
    go_to({ session_id = args.session, window_id = args.window, block_id = args.block }, args.client)
  end,
}

-- The agent waiting on you longest: blocked first, then finished
rex.action{
  name = "dotfiles_latest_attention", title = "Go to Agent Needing Attention", category = "Agents",
  run = function(ctx)
    local rank = { blocked = 1, error = 2, done = 3 }
    local best
    for _, a in ipairs(u.agents()) do
      if rank[a.state] and (best == nil or rank[a.state] < rank[best.state] or
        (rank[a.state] == rank[best.state] and (a.updated_at or "") > (best.updated_at or ""))) then
        best = a
      end
    end
    if not best then fail("No agent is waiting on you") end
    go_to(best, ctx.client_id)
  end,
}

-- Continue from an existing thread in a new tab beside it: a fork of the same
-- conversation, or a hand-off of its transcript to the provider in `args`
local function continue_in_tab(source, line, label, client)
  local cwd = (source.resume and source.resume.cwd) or u.pwd(source.session_id, source.block_id)
  u.attach(source.session_id)
  local w = rex.call("session.new_window", {
    session_id = source.session_id, window_label = label, layout = review_layout(cwd, line),
  })
  u.app("session.select", { session_id = source.session_id, window_id = w and w.window_id }, client)
end

local function continue_from(args)
  local a = find_agent(args.block)
  if not a then fail("No agent in that pane") end
  if args.mode == "fork" then
    local p = provider_of(a)
    local cmd = a.resume and a.resume.command
    if not (p and cmd) then fail("This agent has no conversation to fork") end
    local argv = {}
    for i, w in ipairs(cmd) do argv[i] = w end
    if p.id == "claude" then
      argv[#argv + 1] = "--fork-session"
    elseif p.id == "codex" and argv[2] == "resume" then
      argv[2] = "fork"
    else
      fail("Forking works for Claude Code and Codex")
    end
    local q = {}
    for i, w in ipairs(argv) do q[i] = u.quote(w) end
    local line = table.concat(q, " ")
    continue_in_tab(a, line, "fork", args.client)
    return { command = line }
  end
  local transcript = u.block_call(a.session_id, a.block_id, "format", { format = "text", trim = true, unwrap = true })
  u.sh("mkdir -p " .. u.quote(u.state_dir .. "/handoffs"))
  local path = u.state_dir .. "/handoffs/" .. os.date("%Y%m%d-%H%M%S") .. ".txt"
  local f = io.open(path, "w")
  f:write(transcript and transcript.content or "")
  f:close()
  local p, o = choices(args)
  o.task = "Continue the work in the conversation transcript at " .. path ..
    ". Read it first, then pick up where it left off."
  local line = agent_line(p, o)
  continue_in_tab(a, line, p.id, args.client)
  return { command = line, transcript = path }
end

local CONTINUE_ARGS = {
  session = "string?", block = "string?", mode = "string?", provider = "string?",
  model = "string?", effort = "string?", fast = "boolean?", client = "string?",
}

rex.action{
  name = "dotfiles_continue_from", title = "Continue from Thread…", category = "Agents",
  keywords = "fork handoff resume link",
  args = CONTINUE_ARGS,
  run = function(ctx, args)
    if not (args.block and args.mode) or (args.mode == "handoff" and not args.provider) then
      return open_menu(ctx, "continue")
    end
    return continue_from(args)
  end,
}

-- Switch provider mid thread: the focused agent's transcript goes to the one
-- picked, in a new tab of the same session
rex.action{
  name = "dotfiles_switch_provider", title = "Switch Provider…", category = "Agents",
  args = CONTINUE_ARGS,
  run = function(ctx, args)
    if not (args.block and args.provider) then
      if not find_agent(ctx.block_id) then fail("Focus an agent's pane first") end
      return open_menu(ctx, "switch")
    end
    args.mode = "handoff"
    return continue_from(args)
  end,
}

-- A thread's GitHub or Linear link
rex.action{
  name = "dotfiles_link", title = "Link Issue or Pull Request…", category = "Agents",
  args = { session = "string?", link = "string?" },
  run = function(ctx, args)
    if args.link == nil then return open_menu(ctx, "attach-link") end
    local sid = args.session or ctx.session_id
    local threads = u.read_state("threads")
    local t = threads[sid] or {}
    t.link = chosen(args.link)
    threads[sid] = t
    u.write_state("threads", threads)
  end,
}

local function resolve_link(ctx)
  local t = u.read_state("threads")[ctx.session_id] or {}
  local url = t.link
  if not url then
    -- The branch's own pull request, as herdr's prefix+shift+b/u open it
    local dir = ctx.block_id and u.pwd(ctx.session_id, ctx.block_id) or nil
    local r = dir and u.sh("cd " .. u.quote(dir) .. " && gh pr view --json url -q .url")
    url = r and r.ok and r.stdout ~= "" and r.stdout or nil
  end
  if not url then fail("No link, and this branch has no pull request") end
  return url
end

rex.action{
  name = "dotfiles_open_link", title = "Open Linked Issue or Pull Request", category = "Agents",
  run = function(ctx)
    local url = resolve_link(ctx)
    u.app("client.url.open", { url = url }, ctx.client_id)
  end,
}

-- Matches herdr's prefix+shift+u: open the linked pull request or issue in
-- terminal-browser in a right split beside the focused pane (Ctrl+Q closes it),
-- falling back to the default browser when terminal-browser isn't installed.
rex.action{
  name = "dotfiles_open_link_browser", title = "Open Link in Terminal Browser", category = "Agents",
  run = function(ctx)
    local url = resolve_link(ctx)
    local check = u.sh("command -v terminal-browser || { [ -x \"$HOME/.local/bin/terminal-browser\" ] && echo \"$HOME/.local/bin/terminal-browser\"; }")
    local browser = check.ok and check.stdout ~= "" and check.stdout or nil
    if browser and ctx.block_id then
      local cwd = u.pwd(ctx.session_id, ctx.block_id) or u.home
      rex.session.new_split{
        anchor_id = ctx.block_id, direction = "horizontal", side = "after", ratio = 0.5,
        layout = pane(cwd, "exec " .. u.quote(browser) .. " open " .. u.quote(url), "browser"),
      }
      return
    end
    u.app("client.url.open", { url = url }, ctx.client_id)
  end,
}

-- Every provider, whether it's signed in, and its usage from Omarchy's
-- collectors; with `provider`, a tab that signs it in
rex.action{
  name = "dotfiles_providers", title = "Providers…", category = "Agents",
  keywords = "login auth sign in usage limits",
  args = { provider = "string?", session = "string?", client = "string?" },
  run = function(ctx, args)
    if not args.provider then return open_menu(ctx, "providers") end
    local p = provider(args.provider)
    if not (p and p.login) then fail("No sign-in command for " .. tostring(args.provider)) end
    local sid = args.session or ctx.session_id
    u.attach(sid)
    local w = rex.call("session.new_window", { session_id = sid, window_label = "login", layout = pane(u.home, p.login) })
    u.app("session.select", { session_id = sid, window_id = w and w.window_id }, args.client)
  end,
}

-- Settled: renamed with a check, moved to the bottom and folded, the way T3
-- Code archives a thread. The worktree stays until the thread is finished.
local function settle(session_id, client)
  u.attach(session_id)
  local list = rex.call("session.list") or { sessions = {} }
  for _, s in ipairs(list.sessions or {}) do
    if s.session_id == session_id and not (s.label or ""):find("^✓ ") then
      rex.call("session.set_label", { session_id = session_id, label = "✓ " .. (s.label or "") })
    end
  end
  rex.call("session.move", { session_id = session_id })
  u.app("session.collapse", { session_id = session_id }, client)
end

-- A thread's agent exited cleanly, so its tab closes. The thread's last tab
-- keeps its diff and shell instead, with the thread settled: an empty session
-- would leave nowhere to run Finish from, and the worktree behind.
rex.action{
  name = "dotfiles_agent_done", title = "Close a Finished Agent's Tab", category = "Agents",
  args = { block = "string" },
  run = function(ctx, args)
    for _, s in ipairs((rex.call("session.list") or {}).sessions or {}) do
      u.attach(s.session_id)
      local blocks = rex.call("session.list_blocks", { session_id = s.session_id }) or {}
      for _, b in ipairs(blocks.blocks or {}) do
        if b.block_id == args.block then
          local view = rex.call("session.view", { session_id = s.session_id }) or {}
          if #(view.windows or {}) > 1 then
            rex.call("session.close_window", { session_id = s.session_id, window_id = b.window_id })
            return { closed = "tab" }
          end
          -- Closing the pane ends the `rex do` that called this, so it goes last
          settle(s.session_id, ctx.client_id)
          rex.call("block.close", { session_id = s.session_id, block_id = b.block_id })
          return { closed = "pane", settled = true }
        end
      end
    end
    fail("No pane " .. tostring(args.block))
  end,
}

rex.action{
  name = "dotfiles_settle", title = "Settle Thread", category = "Agents",
  run = function(ctx) settle(ctx.session_id, ctx.client_id) end,
}

-- Snooze the focused agent until its provider's limit resets; watch.lua sends
-- it `continue` then
rex.action{
  name = "dotfiles_snooze", title = "Snooze Until Limits Reset", category = "Agents",
  run = function(ctx)
    local snoozes = u.read_state("snoozes")
    snoozes[ctx.block_id] = { session_id = ctx.session_id, manual = true, at = os.time() }
    u.write_state("snoozes", snoozes)
  end,
}

-- Finish a thread: remove its worktree and branch and close its session (hrd).
-- Only with `confirm`, which the menu's question sets.
rex.action{
  name = "dotfiles_finish_agent", title = "Finish Thread…", category = "Agents",
  args = { session = "string?", confirm = "boolean?" },
  run = function(ctx, args)
    local sid = args.session or ctx.session_id
    local threads = u.read_state("threads")
    local t = threads[sid]
    if not (t and t.worktree) then fail("This session isn't a thread with a worktree") end
    if args.confirm ~= true then return open_menu(ctx, "finish") end
    local q = u.quote
    u.sh("git -C " .. q(t.worktree) .. " checkout --quiet --detach && " ..
      "git -C " .. q(t.repo) .. " branch --quiet -D " .. q(t.branch) .. "; " ..
      "git -C " .. q(t.repo) .. " worktree remove --force " .. q(t.worktree))
    threads[sid] = nil
    u.write_state("threads", threads)
    u.attach(sid)
    rex.call("session.destroy", { session_id = sid })
    return { removed = t.worktree, branch = t.branch }
  end,
}

-- herdr's prefix+shift+1-9: the nth session
rex.action{
  name = "dotfiles_go_to_session", title = "Go to Session", category = "Agents",
  args = { index = "integer" },
  run = function(ctx, args)
    local list = rex.call("session.list") or { sessions = {} }
    local s = (list.sessions or {})[args.index]
    if s then u.app("session.select", { session_id = s.session_id }, ctx.client_id) end
  end,
}

return { settle = settle, PROVIDERS = PROVIDERS }
