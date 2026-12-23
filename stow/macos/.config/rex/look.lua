-- Rex's look, matching herdr and Ghostty on Omarchy: dark appearance,
-- 12pt font, steady block cursor, copy on select, tabs down the left like
-- herdr's sidebar, compact panes with headers only on hover, inactive panes
-- dimmed, herdr's silence (its ui.sound is off) and a hint for the next key of
-- the Ctrl+Space prefix. These are the app's settings, which init.lua can't set
-- at load, so they're an action the app runs: install/macos/rex.sh runs it when
-- Rex is open, and it's in the palette as Apply Dotfiles Look. The theme and
-- font family are set by rex.sh itself.

local SETTINGS = {
  { "client.setting.interface.appearance.scheme", { value = "dark" } },
  { "client.setting.interface.toolbar.layout", { value = "left" } },
  { "client.setting.interface.panes.density", { value = "compact" } },
  { "client.setting.interface.panes.headers", { value = "on_hover" } },
  -- Nothing says what scale the opacity takes, so it's Rex's default lowered
  -- two steps of the Settings control
  { "client.setting.interface.inactive_panes.content_opacity", { reset = true } },
  { "client.setting.interface.inactive_panes.content_opacity", { decrease = 2 } },
  { "client.setting.interface.active_panes.active_border", { value = true } },
  { "client.setting.terminal.typography.size", { value = 12 } },
  { "client.setting.terminal.cursor.style", { value = "block" } },
  { "client.setting.terminal.cursor.blink", { value = "off" } },
  { "client.setting.terminal.selection.copy_on_select", { value = true } },
  { "client.setting.notifications.activity.tab_activity", { value = true } },
  { "client.setting.notifications.activity.sounds", { value = false } },
  { "client.setting.terminal.keyboard.sequence_hints", { value = true } },
}

-- Through util's app(), which reaches the app from rex.sh's CLI call too: a
-- queued client action goes back to whoever ran the action
local u = require("util")

rex.action{
  name = "dotfiles_look", title = "Apply Dotfiles Look", category = "Appearance",
  run = function(ctx)
    for _, s in ipairs(SETTINGS) do
      u.app(s[1], s[2], ctx.client_id)
    end
  end,
}
