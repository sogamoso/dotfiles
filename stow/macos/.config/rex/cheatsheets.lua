-- The cheatsheets, in a floating pane over whatever the Rex app on this Mac
-- shows, where the arrows and the pager's keys scroll them (q closes). They're
-- the Raycast script commands' output, so the README stays their one source.
-- AeroSpace's Option+K chords reach this through ~/.config/dotfiles/cheatsheet.sh.

local u = require("util")

local SCRIPTS = u.home .. "/.config/raycast/script-commands/"

-- The newest block on the server; block ids are time ordered
local function newest_block()
  local best
  for _, s in ipairs((rex.call("session.list") or {}).sessions or {}) do
    u.attach(s.session_id)
    for _, b in ipairs((rex.call("session.list_blocks", { session_id = s.session_id }) or {}).blocks or {}) do
      if not best or b.block_id > best.block_id then
        best = { block_id = b.block_id, session_id = s.session_id }
      end
    end
  end
  return best
end

-- The session the app is showing. Rex doesn't report it, and a client's
-- session_ids are every session it has attached, so the app is asked to open a
-- floating pane, which lands there, and that pane is closed again. A session
-- on another Mac's server is out of sight here: its probe pane stays, and the
-- error says why.
local function shown_session(client)
  local app = u.app_client(client)
  if not app then return nil end
  local before = newest_block()
  rex.call("client.perform", { client_id = app, action = "pane.new_floating" })
  for _ = 1, 20 do
    local b = newest_block()
    if b and (not before or b.block_id > before.block_id) then
      rex.call("block.close", { session_id = b.session_id, block_id = b.block_id })
      return b.session_id
    end
    u.sh("sleep 0.05")
  end
end

rex.action{
  name = "dotfiles_cheatsheet", title = "Show a Cheatsheet…", category = "Help",
  keywords = "hotkeys keys shortcuts help",
  args = { name = "string", client = "string?" },
  run = function(ctx, args)
    if not args.name:match("^[%w-]+$") then error("No cheatsheet " .. args.name, 0) end
    local script = SCRIPTS .. args.name .. "-cheatsheet.sh"
    if not io.open(script, "r") then error("No cheatsheet " .. args.name, 0) end

    -- A key pressed in a pane has its own session
    local session = ctx.session_id or shown_session(args.client)
    if not session then error("Rex is showing a session from another server; close its new pane and switch to one of this Mac's", 0) end

    u.attach(session)
    local r, err = rex.call("session.new_layer", {
      session_id = session, bounds = { 0.04, 0.04, 0.92, 0.92 }, focus = true,
      layout = { block = { flavor = u.shell, label = args.name .. " cheatsheet", options = {
        -- -R keeps the colours, -K lets Ctrl+C close it too
        command = { "/bin/zsh", "-lc", u.quote(script) .. " | less -RK" },
      } } },
    })
    if not r then error("Couldn't open the cheatsheet: " .. tostring(err), 0) end
    return { session = session }
  end,
}
