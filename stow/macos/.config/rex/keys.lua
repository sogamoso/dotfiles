-- herdr's keymap (stow/macos/.config/herdr/config.toml and herdr-app/keys.json)
-- on Rex: the same Ctrl+Space prefix and the same direct Command/Control chords,
-- so a key means the same thing in Rex as in herdr. Rex's own defaults stay for
-- everything this doesn't name. The README's Rex table lists every binding and
-- the cheatsheet renders from it, so change both together.

local P = "ctrl+space>"

-- Prefix keys
rex.bind(P .. "v", "pane.split", { direction = "right" })
rex.bind(P .. "-", "pane.split", { direction = "down" })
rex.bind(P .. "z", "pane.zoom")
rex.bind(P .. "x", "pane.close")
rex.bind(P .. "c", "client.tab.new")
rex.bind(P .. "p", "client.tab.previous")
rex.bind(P .. "n", "client.tab.next")
rex.bind(P .. "shift+p", "session.previous")
rex.bind(P .. "shift+n", "session.next")
for i = 1, 9 do
  rex.bind(P .. i, "client.tab.goto", { index = i })
  rex.bind(P .. "shift+" .. i, "dotfiles_go_to_session", { index = i })
  rex.bind("ctrl+" .. i, "dotfiles_go_to_session", { index = i })
end
rex.bind(P .. "w", "session.switch")
rex.bind(P .. "b", "client.sidebar.toggle")
rex.bind(P .. "[", "pane.copy_mode.enter")
rex.bind(P .. "r", "client.mode.enter", { name = "resize" })
rex.bind(P .. "shift+/", "client.palette.toggle")
-- A second Ctrl+Space sends one to the terminal
rex.bind(P .. "ctrl+space", "pane.send_key", { key = "ctrl+space" })

-- Agents and threads
rex.bind(P .. "a", "dotfiles_quick_agent")
rex.bind(P .. "shift+a", "dotfiles_new_agent")
rex.bind(P .. "u", "dotfiles_agent_from_link")
rex.bind(P .. "shift+u", "dotfiles_open_link_browser")
rex.bind(P .. "f", "dotfiles_finish_agent")
rex.bind(P .. "o", "dotfiles_latest_attention")
rex.bind(P .. "g", "dotfiles_go_to_agent")
rex.bind(P .. "k", "dotfiles_continue_from")
rex.bind(P .. "m", "dotfiles_switch_provider")
rex.bind(P .. "l", "dotfiles_link")
rex.bind(P .. "shift+b", "dotfiles_open_link")
rex.bind(P .. "s", "dotfiles_settle")
rex.bind(P .. "shift+s", "dotfiles_snooze")
rex.bind(P .. ".", "dotfiles_providers")

-- Rex defaults AeroSpace takes before Rex sees them: Option+Cmd+Enter opens
-- Rex with tmux and Option+Cmd+F is AeroSpace's full screen
rex.bind(P .. "shift+f", "pane.float")
rex.bind(P .. "/", "client.sidebar.filter.focus")

-- Direct chords, as in herdr and the Herdr app. Cmd+Left/Right give up line
-- start and end (Ctrl+A / Ctrl+E still do it), Cmd+Up/Down give up prompt
-- jumping, which moves to Option+Cmd+Up/Down, and Cmd+Shift+Left/Right give up
-- splitting left and right (Cmd+D still splits right).
rex.bind("cmd+b", "client.sidebar.toggle")
rex.bind("f2", "client.tab.rename")
rex.bind("shift+f2", "session.rename")
rex.bind("ctrl+tab", "client.tab.next")
rex.bind("ctrl+shift+tab", "client.tab.previous")
rex.bind("cmd+left", "client.tab.previous")
rex.bind("cmd+right", "client.tab.next")
rex.bind("cmd+up", "session.previous")
rex.bind("cmd+down", "session.next")
rex.bind("cmd+shift+left", "client.tab.move", { direction = "backward" })
rex.bind("cmd+shift+right", "client.tab.move", { direction = "forward" })
rex.bind("alt+cmd+up", "client.prompt.previous")
rex.bind("alt+cmd+down", "client.prompt.next")
for _, d in ipairs({ "left", "right", "up", "down" }) do
  rex.bind("ctrl+cmd+" .. d, "pane.focus", { direction = d })
  rex.bind("ctrl+cmd+shift+" .. d, "pane.resize", { direction = d })
end

-- Resize mode, as herdr's prefix+r: arrows or h/j/k/l move the border, with
-- Shift for bigger steps, = balances, Enter or Escape leaves
rex.mode("resize", { exclusive = true })
local vim = { left = "h", down = "j", up = "k", right = "l" }
for d, key in pairs(vim) do
  for _, k in ipairs({ d, key }) do
    rex.bind("resize/" .. k, "pane.resize", { direction = d })
    rex.bind("resize/shift+" .. k, "pane.resize", { direction = d, amount = 15 })
  end
end
rex.bind("resize/=", "pane.balance")
rex.bind("resize/enter", "client.mode.exit")
