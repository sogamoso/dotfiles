-- Agent threads, the way T3 Code handles them and herdr's layouts lay them
-- out: a new thread picks its provider, model, effort and fast mode, gets its
-- own worktree off origin/main and a session named after its branch, and opens
-- in the review layout. Threads can be continued in a fork or handed to another
-- provider, carry a GitHub or Linear link, and get settled when done.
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
  { id = "opencode", title = "OpenCode", bin = "opencode", cmd = "c",
    login = "opencode auth login", status = "opencode auth list" },
  { id = "cursor", title = "Cursor", bin = "cursor-agent", cmd = "cursor-agent",
    login = "cursor-agent login", status = "cursor-agent status" },
  { id = "grok", title = "Grok", bin = "grok", cmd = "grok" },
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
  return provider(app)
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
  elseif p.id == "opencode" then
    if o.task then parts[#parts + 1] = "--prompt " .. u.quote(o.task) end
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
-- of the right side, a terminal below it
local function review_layout(cwd, line)
  return rex.layout.horizontal(0.6,
    pane(cwd, line, "agent"),
    rex.layout.vertical(0.6, pane(cwd, "hunk diff --watch", "diff"), pane(cwd)))
end

local function fail(msg) error(msg, 0) end

local function pick(title, items, extra)
  local opts = extra or {}
  opts.title, opts.items = title, items
  local id, why = rex.ui.pick(opts)
  if id == nil then fail(why == "cancelled" and "Cancelled" or ("No answer: " .. tostring(why))) end
  return id
end

local function input(title, placeholder, value)
  local text, why = rex.ui.input{ title = title, placeholder = placeholder, value = value }
  if text == nil then fail(why == "cancelled" and "Cancelled" or ("No answer: " .. tostring(why))) end
  return text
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

-- A worktree off origin/main, or a pull request's own branch, where herdr and
-- tmux put theirs, set up by the same hook herdr runs: mise trusted and the main
-- checkout's env files copied in
local function make_worktree(repo, branch, link)
  local q = u.quote
  local dir = u.home .. "/.herdr/worktrees/" .. repo:match("([^/]+)$") .. "/" .. branch:gsub("/", "-")
  local steps
  if link and link.kind == "pr" then
    steps = "git -C " .. q(repo) .. " fetch --quiet origin pull/" .. link.number .. "/head:" .. q(branch) ..
      " && git -C " .. q(repo) .. " worktree add --quiet " .. q(dir) .. " " .. q(branch)
  else
    steps = "git -C " .. q(repo) .. " fetch --quiet origin main && " ..
      "if git -C " .. q(repo) .. " show-ref --verify --quiet refs/heads/" .. q(branch) .. "; then " ..
      "git -C " .. q(repo) .. " worktree add --quiet " .. q(dir) .. " " .. q(branch) .. "; else " ..
      "git -C " .. q(repo) .. " worktree add --quiet -b " .. q(branch) .. " " .. q(dir) .. " origin/main; fi"
  end
  local r = u.sh(steps)
  if not r.ok then fail("git worktree failed: " .. (r.stderr or "")) end
  u.sh(q(u.dotfiles .. "/herdr-plugins/worktrees/created.sh"), {
    env = { HERDR_PLUGIN_EVENT_JSON = rex.json.encode({ data = { worktree = { path = dir } } }) },
  })
  return dir
end

-- Opens a session for a thread and shows it
local function open_session(label, window_label, layout)
  local s, err = rex.call("session.create", {
    label = label,
    initial_windows = { { window_label = window_label, layout = layout } },
  })
  if not s then fail("Couldn't create the session: " .. tostring(err)) end
  rex.client.queue("session.select", { session_id = s.session_id })
  return s.session_id
end

local function remember(session_id, info)
  local threads = u.read_state("threads")
  threads[session_id] = info
  u.write_state("threads", threads)
end

-- Every choice a new thread asks for, the previous answers first
local function choose_agent(defaults)
  local last = u.read_state("last")
  local items = {}
  for _, p in ipairs(PROVIDERS) do
    if u.has(p.bin) then
      local item = { id = p.id, title = p.title, subtitle = p.cmd }
      if p.id == (defaults.provider or last.provider) then table.insert(items, 1, item) else items[#items + 1] = item end
    end
  end
  local p = provider(pick("Provider", items))

  local o = { provider = p.id }
  local models = p.models
  if p.id == "codex" then models = codex_models() end
  if models and #models > 0 then
    local mi = { { id = "default", title = "Default", subtitle = "The provider's own setting" } }
    for _, m in ipairs(models) do
      local item = { id = m, title = m }
      if last.provider == p.id and last.model == m then table.insert(mi, 1, item) else mi[#mi + 1] = item end
    end
    local m = pick("Model", mi)
    if m ~= "default" then o.model = m end
  end
  if p.efforts then
    local ei = { { id = "default", title = "Default", subtitle = "The provider's own setting" } }
    for _, e in ipairs(p.efforts) do
      local item = { id = e, title = e }
      if last.provider == p.id and last.effort == e then table.insert(ei, 1, item) else ei[#ei + 1] = item end
    end
    local e = pick("Effort", ei)
    if e ~= "default" then o.effort = e end
  end
  if p.fast then
    local fi = { { id = "off", title = "Standard speed" }, { id = "on", title = "Fast mode" } }
    if last.provider == p.id and last.fast then fi = { fi[2], fi[1] } end
    o.fast = pick("Fast mode", fi) == "on"
  end
  u.write_state("last", o)
  return p, o
end

-- A new thread, the way T3 Code starts one. With `quick`, the default agent
-- on a fresh worktree with nothing asked, like herdr's prefix+a.
local function new_thread(ctx, args)
  args = args or {}
  local here = ctx.session_id and ctx.block_id and u.pwd(ctx.session_id, ctx.block_id) or u.home
  local repo = repo_of(here)
  local p, o
  local link = parse_link(args.link)

  if args.quick then
    local last = u.read_state("last")
    p = provider(last.provider or "claude")
    o = last
  else
    p, o = choose_agent({})
    if not args.link then
      link = parse_link(input("Link", "A GitHub or Linear issue or pull request (optional)"))
    end
    local task = input("Task", "The agent's first prompt (blank to start without one)",
      link and ("Work on " .. link.url) or nil)
    if task ~= "" then o.task = task end
  end

  local branch, dir = nil, here
  if repo then
    local where = args.quick and "worktree" or pick("Where", {
      { id = "worktree", title = "New worktree off origin/main", subtitle = repo },
      { id = "here", title = "This checkout", subtitle = here },
    })
    if where == "worktree" then
      branch = (link and link.branch) or nil
      if link and link.kind == "pr" then branch = "pr-" .. link.number end
      if not args.quick and not (link and link.kind == "pr") then
        local typed = input("Branch", "Blank for " .. (branch or (p.id .. "-<n>")))
        if typed ~= "" then branch = typed end
      end
      branch = branch or free_branch(repo, p.id)
      dir = make_worktree(repo, branch, link)
    end
  end

  local label = branch or (dir:match("([^/]+)$") or "agent")
  o.name = label
  local sid = open_session(label, label, review_layout(dir, agent_line(p, o)))
  remember(sid, {
    provider = p.id, model = o.model, effort = o.effort, fast = o.fast,
    repo = repo, branch = branch, worktree = branch and dir or nil,
    link = link and link.url or nil, created = os.time(),
  })
  return { session_id = sid, branch = branch }
end

rex.action{
  name = "dotfiles_new_agent", title = "New Agent Thread…", category = "Agents",
  keywords = "thread provider model effort fast worktree t3",
  args = { link = "string?" },
  run = function(ctx, args) return new_thread(ctx, args) end,
}

rex.action{
  name = "dotfiles_quick_agent", title = "New Agent on a Worktree", category = "Agents",
  description = "The last provider and model used, on a fresh worktree off origin/main, nothing asked (hrw)",
  run = function(ctx) return new_thread(ctx, { quick = true }) end,
}

rex.action{
  name = "dotfiles_agent_from_link", title = "New Agent from a Link…", category = "Agents",
  keywords = "pull request issue linear github",
  run = function(ctx)
    local link = input("Link", "A GitHub pull request or issue, or a Linear issue")
    if link == "" then fail("No link") end
    return new_thread(ctx, { link = link })
  end,
}

-- The review layout around the focused pane, which runs the agent (hrl)
rex.action{
  name = "dotfiles_review_layout", title = "Review Layout Here", category = "Layouts",
  args = { agent = "string?" },
  run = function(ctx, args)
    local cwd = u.pwd(ctx.session_id, ctx.block_id)
    local last = u.read_state("last")
    local line = args.agent or agent_line(provider(last.provider or "claude"), last)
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
    local line = args.agent or agent_line(provider(last.provider or "claude"), last)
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

-- Pick an agent pane from every session, by state and where it is
local function pick_agent(title)
  local agents = u.agents()
  if #agents == 0 then fail("No agents running") end
  local items = {}
  for i, a in ipairs(agents) do
    items[#items + 1] = {
      id = tostring(i), title = (a.session_label or "?") .. " · " .. (a.app or "agent"),
      subtitle = a.resume and a.resume.cwd or nil, detail = a.state,
    }
  end
  return agents[tonumber(pick(title, items))]
end

local function go_to(a)
  rex.client.queue("session.select", { session_id = a.session_id, window_id = a.window_id })
end

rex.action{
  name = "dotfiles_go_to_agent", title = "Go to Agent…", category = "Agents",
  run = function() go_to(pick_agent("Agent")) end,
}

-- The agent waiting on you longest: blocked first, then finished
rex.action{
  name = "dotfiles_latest_attention", title = "Go to Agent Needing Attention", category = "Agents",
  run = function()
    local rank = { blocked = 1, error = 2, done = 3 }
    local best
    for _, a in ipairs(u.agents()) do
      if rank[a.state] and (best == nil or rank[a.state] < rank[best.state] or
        (rank[a.state] == rank[best.state] and (a.updated_at or "") > (best.updated_at or ""))) then
        best = a
      end
    end
    if not best then fail("No agent is waiting on you") end
    go_to(best)
  end,
}

-- Continue from an existing thread: a fork of the same conversation, or a
-- hand-off of its transcript to another provider, in a new tab beside it
local function handoff(source, target_provider_id)
  local transcript = u.block_call(source.session_id, source.block_id, "format", { format = "text", trim = true, unwrap = true })
  u.sh("mkdir -p " .. u.quote(u.state_dir .. "/handoffs"))
  local path = u.state_dir .. "/handoffs/" .. os.date("%Y%m%d-%H%M%S") .. ".txt"
  local f = io.open(path, "w")
  f:write(transcript and transcript.content or "")
  f:close()
  local p, o = choose_agent({ provider = target_provider_id })
  o.task = "Continue the work in the conversation transcript at " .. path ..
    ". Read it first, then pick up where it left off."
  return p, o
end

local function continue_in_tab(source, line, label)
  local cwd = (source.resume and source.resume.cwd) or u.pwd(source.session_id, source.block_id)
  u.attach(source.session_id)
  rex.call("session.new_window", {
    session_id = source.session_id, window_label = label, layout = review_layout(cwd, line),
  })
  go_to(source)
end

rex.action{
  name = "dotfiles_continue_from", title = "Continue from Thread…", category = "Agents",
  keywords = "fork handoff resume link",
  run = function()
    local a = pick_agent("Continue from")
    local p = provider_of(a)
    local cmd = a.resume and a.resume.command
    local how = pick("How", {
      { id = "fork", title = "Fork the conversation", subtitle = "Same provider, its full history" },
      { id = "handoff", title = "Hand off to a provider", subtitle = "A new agent reads its transcript" },
    })
    if how == "fork" then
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
      continue_in_tab(a, table.concat(q, " "), "fork")
    else
      local tp, o = handoff(a, nil)
      continue_in_tab(a, agent_line(tp, o), tp.id)
    end
  end,
}

-- Switch provider mid thread: the focused agent's transcript goes to the one
-- you pick, in a new tab of the same session
rex.action{
  name = "dotfiles_switch_provider", title = "Switch Provider…", category = "Agents",
  run = function(ctx)
    local here
    for _, a in ipairs(u.agents()) do
      if a.block_id == ctx.block_id then here = a end
    end
    if not here then fail("Focus an agent's pane first") end
    local tp, o = handoff(here, nil)
    continue_in_tab(here, agent_line(tp, o), tp.id)
  end,
}

-- A thread's GitHub or Linear link
rex.action{
  name = "dotfiles_link", title = "Link Issue or Pull Request…", category = "Agents",
  run = function(ctx)
    local threads = u.read_state("threads")
    local t = threads[ctx.session_id] or {}
    t.link = input("Link", "A GitHub or Linear issue or pull request", t.link)
    threads[ctx.session_id] = t
    u.write_state("threads", threads)
  end,
}

rex.action{
  name = "dotfiles_open_link", title = "Open Linked Issue or Pull Request", category = "Agents",
  run = function(ctx)
    local t = u.read_state("threads")[ctx.session_id] or {}
    local url = t.link
    if not url then
      -- The branch's own pull request, as herdr's prefix+shift+b opens it
      local dir = u.pwd(ctx.session_id, ctx.block_id)
      local r = dir and u.sh("cd " .. u.quote(dir) .. " && gh pr view --json url -q .url")
      url = r and r.ok and r.stdout ~= "" and r.stdout or nil
    end
    if not url then fail("No link, and this branch has no pull request") end
    rex.client.queue("client.url.open", { url = url })
  end,
}

-- Every provider, whether it's signed in, and its usage from Omarchy's
-- collectors; picking one that isn't opens a tab that signs it in
rex.action{
  name = "dotfiles_providers", title = "Providers…", category = "Agents",
  keywords = "login auth sign in usage limits",
  run = function()
    local items = {}
    for _, p in ipairs(PROVIDERS) do
      if u.has(p.bin) then
        local detail = "unknown"
        if p.status then
          local r = u.sh(p.status, { timeout = 15 })
          local out = (r.stdout .. " " .. (r.stderr or "")):lower()
          if not r.ok or out:find("not logged in") or out:find('"loggedin": false') then
            detail = "sign in"
          else
            detail = "signed in"
          end
        end
        local usage = u.sh("OMARCHY_PATH=$HOME/.local/share/omarchy /opt/homebrew/bin/python3 " ..
          "$HOME/.local/share/omarchy/bin/omarchy-agent-usage-" .. p.id, { timeout = 20 })
        local sub
        local data = usage.ok and rex.json.decode(usage.stdout)
        if data and data.limits then
          local bits = {}
          for _, l in ipairs(data.limits) do
            bits[#bits + 1] = l.label .. " " .. math.floor((l.percent or 0) * 100 + 0.5) .. "%"
          end
          sub = table.concat(bits, " · ")
        end
        items[#items + 1] = { id = p.id, title = p.title, subtitle = sub, detail = detail }
      end
    end
    local p = provider(pick("Providers", items))
    if p.login then
      rex.session.new_window{ window_label = "login", layout = pane(u.home, p.login) }
    end
  end,
}

-- Settled: renamed with a check, moved to the bottom and folded, the way T3
-- Code archives a thread. The worktree stays until the thread is finished.
local function settle(session_id)
  local list = rex.call("session.list") or { sessions = {} }
  for _, s in ipairs(list.sessions or {}) do
    if s.session_id == session_id and not (s.label or ""):find("^✓ ") then
      u.attach(session_id)
      rex.call("session.set_label", { session_id = session_id, label = "✓ " .. (s.label or "") })
    end
  end
  rex.call("session.move", { session_id = session_id })
end

rex.action{
  name = "dotfiles_settle", title = "Settle Thread", category = "Agents",
  run = function(ctx)
    settle(ctx.session_id)
    rex.client.queue("session.collapse", { session_id = ctx.session_id })
  end,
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

-- Finish a thread: remove its worktree and branch and close its session (hrd)
rex.action{
  name = "dotfiles_finish_agent", title = "Finish Thread…", category = "Agents",
  run = function(ctx)
    local threads = u.read_state("threads")
    local t = threads[ctx.session_id]
    if not (t and t.worktree) then fail("This session isn't a thread with a worktree") end
    local ok = pick("Remove the " .. (t.branch or "detached") .. " worktree and delete its branch?", {
      { id = "no", title = "Keep it" }, { id = "yes", title = "Remove and close the session" },
    })
    if ok ~= "yes" then return end
    local q = u.quote
    u.sh("git -C " .. q(t.worktree) .. " checkout --quiet --detach && " ..
      "git -C " .. q(t.repo) .. " branch --quiet -D " .. q(t.branch) .. "; " ..
      "git -C " .. q(t.repo) .. " worktree remove --force " .. q(t.worktree))
    threads[ctx.session_id] = nil
    u.write_state("threads", threads)
    rex.call("session.destroy", { session_id = ctx.session_id })
  end,
}

-- herdr's prefix+shift+1-9: the nth session
rex.action{
  name = "dotfiles_go_to_session", title = "Go to Session", category = "Agents",
  args = { index = "integer" },
  run = function(_, args)
    local list = rex.call("session.list") or { sessions = {} }
    local s = (list.sessions or {})[args.index]
    if s then rex.client.queue("session.select", { session_id = s.session_id }) end
  end,
}

return { settle = settle, PROVIDERS = PROVIDERS }
