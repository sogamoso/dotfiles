-- Helpers shared by threads.lua and watch.lua. Works both in the config file's
-- actions and in a script run with `rex do`.

local M = {}

M.terminal = "com.superlogical.terminal"
M.shell = "com.superlogical.terminal.shell"
M.home = os.getenv("HOME")
M.state_dir = M.home .. "/.local/state/dotfiles/rex"
M.dotfiles = os.getenv("DOTFILES") or (M.home .. "/Work/sogamoso/dotfiles")

-- Single-quoted for a POSIX shell
function M.quote(s)
  return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

-- Runs a command line in a login shell, so PATH has Homebrew and the mise
-- shims the agents run through, as ~/.zprofile sets it. Rex's own environment
-- is the app's, which launchd starts without either.
function M.sh(line, opts)
  opts = opts or {}
  local r = rex.exec({ "/bin/zsh", "-lc", line }, opts)
  if r == nil then return { ok = false, stdout = "", stderr = "zsh didn't run" } end
  r.stdout = (r.stdout or ""):gsub("%s+$", "")
  return r
end

function M.has(bin)
  return M.sh("command -v " .. M.quote(bin) .. " >/dev/null").ok
end

-- Calls on another session need the connection attached to it first
function M.attach(session_id)
  rex.call("session.attach", { session_id = session_id })
end

function M.block_call(session_id, block_id, method, args)
  M.attach(session_id)
  return rex.call("block.method", {
    session_id = session_id, block_id = block_id, method = method, args = args or {},
  })
end

-- A terminal's working directory: the one its shell last reported, else its
-- foreground program's, which every terminal has
function M.pwd(session_id, block_id)
  local r = M.block_call(session_id, block_id, "pwd")
  local url = r and (r.pwd or r.url)
  if type(url) == "string" and url ~= "" then
    local path = url:gsub("^file://[^/]*", "")
    return (path:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
  end
  local p = M.block_call(session_id, block_id, "process")
  return p and p.foreground and p.foreground.cwd
end

-- The last lines of a terminal's screen, as plain text
function M.tail(session_id, block_id, lines)
  local r = M.block_call(session_id, block_id, "format", { format = "text", trim = true, unwrap = true })
  local text = r and r.content or ""
  local all = {}
  for line in text:gmatch("[^\n]+") do all[#all + 1] = line end
  local out = {}
  for i = math.max(1, #all - (lines or 20) + 1), #all do out[#out + 1] = all[i] end
  return table.concat(out, "\n")
end

-- Every agent pane on this server: one entry per pane that holds a program
-- status record or a resume record, with its session and state
function M.agents()
  local list = {}
  local sessions = rex.call("session.list") or { sessions = {} }
  for si, s in ipairs(sessions.sessions or {}) do
    M.attach(s.session_id)
    local blocks = rex.call("session.list_blocks", { session_id = s.session_id }) or {}
    for _, b in ipairs(blocks.blocks or {}) do
      if b.creator_name == M.terminal and b.placement == "placed" then
        local st = rex.call("block.method", { session_id = s.session_id, block_id = b.block_id, method = "program_status" }) or {}
        local rr = rex.call("block.method", { session_id = s.session_id, block_id = b.block_id, method = "program_resume_records" }) or {}
        local status, resume
        for _, r in ipairs(st.records or {}) do
          if r.app or r.effective_app then status = r end
        end
        for _, r in ipairs(rr.records or {}) do
          if r.chosen or resume == nil then resume = r end
        end
        if status or resume then
          list[#list + 1] = {
            session_id = s.session_id, session_label = s.label, session_index = si,
            block_id = b.block_id, window_id = b.window_id, label = b.label,
            app = status and (status.effective_app or status.app) or (resume and resume.program),
            state = status and status.state or "idle",
            updated_at = status and status.updated_at,
            resume = resume,
          }
        end
      end
    end
  end
  return list
end

-- The Rex app to show results in: `client` when it names one, else the app on
-- this Mac, which reaches the server over its local socket rather than from
-- another machine. An action run from a menu's pane is the CLI's, not the
-- app's, so it can't queue client actions of its own.
function M.app_client(client)
  local list = rex.call("client.list") or {}
  local found
  for _, c in ipairs(list.clients or {}) do
    if c.info and c.info.kind == "app" then
      if c.client_id == client then return client end
      if found == nil or (c.principal and c.principal.transport == "unix") then found = c.client_id end
    end
  end
  return found
end

-- Asks the app to perform one of its actions, such as showing a session. Does
-- nothing with the app closed.
function M.app(action, args, client)
  local id = M.app_client(client)
  if id then pcall(rex.call, "client.perform", { client_id = id, action = action, args = args }) end
end

-- Which tab of its session a window is, counting from 1
function M.window_index(session_id, window_id)
  M.attach(session_id)
  local view = rex.call("session.view", { session_id = session_id }) or {}
  for i, w in ipairs(view.windows or {}) do
    if w.window_id == window_id then return i end
  end
end

-- JSON state kept between actions and the watcher, one file per kind
function M.read_state(name)
  local f = io.open(M.state_dir .. "/" .. name .. ".json", "r")
  if not f then return {} end
  local text = f:read("*a")
  f:close()
  return rex.json.decode(text) or {}
end

function M.write_state(name, value)
  M.sh("mkdir -p " .. M.quote(M.state_dir))
  local path = M.state_dir .. "/" .. name .. ".json"
  local f = io.open(path .. ".tmp", "w")
  if not f then return end
  f:write(rex.json.encode(value, { indent = true }) or "{}")
  f:close()
  os.rename(path .. ".tmp", path)
end

return M
