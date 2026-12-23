-- The part of T3 Code's thread handling that needs a clock, run by the
-- com.sogamoso.rex-watch LaunchAgent as `rex do ~/.config/rex/watch.lua`:
--
-- - An agent stopped by a usage limit is snoozed: its tab's label shows when
--   the limit resets, read from Omarchy's usage collectors, and once it has, the
--   agent is sent `continue`. Snooze Until Limits Reset (prefix+shift+s) asks
--   for the same by hand. An agent that resumes on its own is left alone.
-- - A thread whose pull request has merged is settled, as Settle Thread does.

package.path = os.getenv("HOME") .. "/.config/rex/?.lua;" .. package.path
local u = require("util")
local threads = require("threads")

-- What Claude Code, Codex and Antigravity print when a limit stops them. A
-- monthly spend limit or cap doesn't reset on its own, so it isn't here.
local LIMIT = {
  "hit your usage limit", "hit your session limit", "hit your weekly limit",
  "hit your fast limit", "usage limit reached", "quota limit reached",
  "you have reached your",
}
local SELF_RESUMING = "continues automatically"
local RETRY = 15 * 60

local function utc_offset()
  local now = os.time()
  return os.difftime(now, os.time(os.date("!*t", now)))
end

-- 2026-12-04T23:29:59.615+00:00 to a Unix time
local function parse_time(s)
  local y, mo, d, h, mi, se, sign, oh, om =
    s:match("^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)[%.%d]*([%+%-]?)(%d*):?(%d*)")
  if not y then return nil end
  local t = os.time{ year = y, month = mo, day = d, hour = h, min = mi, sec = se } + utc_offset()
  if sign ~= "" and oh ~= "" then
    local off = (tonumber(oh) * 3600 + (tonumber(om) or 0) * 60)
    t = sign == "+" and t - off or t + off
  end
  return t
end

-- When the provider's exhausted limit resets: the limit closest to full
local function reset_time(provider_id)
  if not provider_id then return nil end
  local r = u.sh("OMARCHY_PATH=$HOME/.local/share/omarchy /opt/homebrew/bin/python3 " ..
    "$HOME/.local/share/omarchy/bin/omarchy-agent-usage-" .. provider_id, { timeout = 30 })
  local data = r.ok and rex.json.decode(r.stdout)
  local best
  for _, l in ipairs(data and data.limits or {}) do
    if l.resetsAt and (best == nil or (l.percent or 0) > (best.percent or 0)) then best = l end
  end
  if best then return parse_time(best.resetsAt) end
  if provider_id == "agy" then
    local agy = u.sh("agy usage", { timeout = 20 })
    local lowest_pct, reset_iso
    if agy.ok then
      for line in (agy.stdout or ""):gmatch("[^\n]+") do
        local pct, iso = line:match("\t(%d+)%%\t(%d%d%d%d%-%d%d%-%d%dT[^\t]+)$")
        local n = tonumber(pct)
        if n and iso and (lowest_pct == nil or n < lowest_pct) then
          lowest_pct, reset_iso = n, iso
        end
      end
    end
    return reset_iso and parse_time(reset_iso)
  end
  return nil
end

local function provider_id(app)
  app = (app or ""):gsub("%-code$", "")
  if app == "cursor-agent" then return "cursor" end
  if app == "antigravity" or app == "antigravity-cli" then return "agy" end
  return app ~= "" and app or nil
end

local function window_label(session_id, window_id)
  u.attach(session_id)
  local view = rex.call("session.view", { session_id = session_id }) or {}
  for _, w in ipairs(view.windows or {}) do
    if w.window_id == window_id then return w.label end
  end
end

local function snooze(snoozes, a, why)
  local at = reset_time(provider_id(a.app)) or (os.time() + RETRY)
  if at < os.time() then at = os.time() + 60 end
  local label = window_label(a.session_id, a.window_id) or ""
  snoozes[a.block_id] = {
    session_id = a.session_id, window_id = a.window_id, resume_at = at,
    label = label, why = why,
  }
  rex.call("session.set_window_label", {
    session_id = a.session_id, window_id = a.window_id,
    label = "zz " .. os.date("%H:%M", at) .. " " .. label,
  })
end

local function wake(id, s, woken)
  woken[id] = os.time()
  u.attach(s.session_id)
  rex.call("session.set_window_label", { session_id = s.session_id, window_id = s.window_id, label = s.label or "" })
  rex.call("block.method", {
    session_id = s.session_id, block_id = id, method = "write", args = { data = "continue\r" },
  })
end

local function check_limits()
  local snoozes = u.read_state("snoozes")
  -- When each agent was last sent `continue`: its screen can still show the
  -- limit afterwards, so only a stop it reports later counts as a new one
  local woken = u.read_state("woken")
  local by_block = {}
  for _, a in ipairs(u.agents()) do by_block[a.block_id] = a end

  for id, s in pairs(snoozes) do
    local a = by_block[id]
    if not a then
      snoozes[id] = nil
    elseif s.manual and not s.resume_at then
      snooze(snoozes, a, "manual")
    elseif s.resume_at and os.time() >= s.resume_at then
      wake(id, s, woken)
      snoozes[id] = nil
    end
  end

  for id, a in pairs(by_block) do
    local stopped = a.updated_at and parse_time(a.updated_at) or 0
    if not snoozes[id] and a.state ~= "working" and stopped > (woken[id] or 0) then
      local screen = u.tail(a.session_id, id, 12):lower()
      if not screen:find(SELF_RESUMING, 1, true) then
        for _, needle in ipairs(LIMIT) do
          if screen:find(needle, 1, true) then
            snooze(snoozes, a, needle)
            break
          end
        end
      end
    end
  end
  for id in pairs(woken) do
    if not by_block[id] then woken[id] = nil end
  end
  u.write_state("snoozes", snoozes)
  u.write_state("woken", woken)
end

-- A thread whose branch's pull request merged gets settled once
local function check_merged()
  local state = u.read_state("threads")
  local live = {}
  for _, s in ipairs((rex.call("session.list") or {}).sessions or {}) do live[s.session_id] = s end
  local changed = false
  for sid, t in pairs(state) do
    if not live[sid] then
      state[sid] = nil
      changed = true
    elseif t.branch and t.repo and not t.settled then
      local r = u.sh("cd " .. u.quote(t.repo) .. " && gh pr list --head " .. u.quote(t.branch) ..
        " --state merged --json number --jq length", { timeout = 30 })
      if r.ok and tonumber(r.stdout) and tonumber(r.stdout) > 0 then
        threads.settle(sid)
        t.settled = true
        changed = true
      end
    end
  end
  if changed then u.write_state("threads", state) end
end

local function guarded(fn)
  return function()
    local ok, err = pcall(fn)
    if not ok then rex.log("warn", tostring(err)) end
  end
end

guarded(check_limits)()
guarded(check_merged)()
rex.every(30, guarded(check_limits))
rex.every(300, guarded(check_merged))
