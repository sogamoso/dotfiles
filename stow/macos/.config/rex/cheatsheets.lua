-- The cheatsheets, in a floating pane over whatever the Rex app shows, where
-- the arrows and the pager's keys scroll them (q closes). They're the Raycast
-- script commands' output, so the README stays their one source. AeroSpace's
-- Option+K chords reach this through ~/.config/dotfiles/cheatsheet.sh, which
-- works out the session on screen.

local u = require("util")

local SCRIPTS = u.home .. "/.config/raycast/script-commands/"

-- The newest block on this server (block ids are time ordered), for
-- cheatsheet.sh to spot the pane it has the app open
rex.action{
  name = "dotfiles_newest_block", title = "Newest Pane", category = "Help",
  run = function()
    local best
    for _, s in ipairs((rex.call("session.list") or {}).sessions or {}) do
      u.attach(s.session_id)
      for _, b in ipairs((rex.call("session.list_blocks", { session_id = s.session_id }) or {}).blocks or {}) do
        if not best or b.block_id > best.block_id then
          best = { block_id = b.block_id, session_id = s.session_id }
        end
      end
    end
    return best or {}
  end,
}

rex.action{
  name = "dotfiles_cheatsheet", title = "Show a Cheatsheet…", category = "Help",
  keywords = "hotkeys keys shortcuts help",
  args = { name = "string", session = "string?" },
  run = function(ctx, args)
    if not args.name:match("^[%w-]+$") then error("No cheatsheet " .. args.name, 0) end
    local script = SCRIPTS .. args.name .. "-cheatsheet.sh"
    if not io.open(script, "r") then error("No cheatsheet " .. args.name, 0) end
    local session = args.session or ctx.session_id
    if not session then error("No session to show it in", 0) end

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
