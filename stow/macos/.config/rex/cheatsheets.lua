-- The cheatsheets, in a floating pane over whatever the Rex app on this Mac
-- shows, where the arrows and the pager's keys scroll them (q closes). They're
-- the Raycast script commands' output, so the README stays their one source.
-- AeroSpace's Option+K chords reach this through ~/.config/dotfiles/cheatsheet.sh.

local u = require("util")

local SCRIPTS = u.home .. "/.config/raycast/script-commands/"

rex.action{
  name = "dotfiles_cheatsheet", title = "Show a Cheatsheet…", category = "Help",
  keywords = "hotkeys keys shortcuts help",
  args = { name = "string" },
  run = function(ctx, args)
    if not args.name:match("^[%w-]+$") then error("No cheatsheet " .. args.name, 0) end
    local script = SCRIPTS .. args.name .. "-cheatsheet.sh"
    if not io.open(script, "r") then error("No cheatsheet " .. args.name, 0) end

    -- The session the app is showing; a key pressed in a pane has its own
    local session = ctx.session_id
    if not session then
      local app = u.app_client(nil)
      for _, c in ipairs((rex.call("client.list") or {}).clients or {}) do
        if c.client_id == app then session = (c.session_ids or {})[1] end
      end
    end
    if not session then error("Rex isn't showing a session", 0) end

    u.attach(session)
    local r, err = rex.call("session.new_layer", {
      session_id = session, bounds = { 0.1, 0.06, 0.8, 0.88 }, focus = true,
      layout = { block = { flavor = u.shell, label = args.name .. " cheatsheet", options = {
        -- -R keeps the colours, -K lets Ctrl+C close it too
        command = { "/bin/zsh", "-lc", u.quote(script) .. " | less -RK" },
      } } },
    })
    if not r then error("Couldn't open the cheatsheet: " .. tostring(err), 0) end
    return { session = session }
  end,
}
