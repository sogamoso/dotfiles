-- tokyonight.nvim drawn in this repo's Tokyo Night palette
-- (themes/tokyo-night/colors.toml, Omarchy's), not folke's, so Neovim matches
-- Ghostty, Rex and the rest. The palette is registered as a tokyonight style of
-- its own: tokyonight derives every highlight from a style's palette, so
-- swapping the palette keeps its highlight design. Where tokyonight has a shade
-- the palette doesn't, it takes the nearest one. .github/check.py fails on a
-- value here that isn't in colors.toml.
local palette = {
  bg = "#1a1b26", -- background
  bg_dark = "#13141c", -- dark_background
  bg_dark1 = "#0e0e14", -- darker_background
  bg_highlight = "#292e42", -- selection
  fg = "#c0caf5", -- bright_foreground
  fg_dark = "#a9b1d6", -- foreground
  fg_gutter = "#414868", -- muted
  terminal_black = "#414868", -- muted
  comment = "#565f89", -- dark_foreground
  dark3 = "#565f89", -- dark_foreground
  dark5 = "#565f89", -- dark_foreground
  blue = "#7aa2f7", -- blue
  blue0 = "#414868", -- muted: search and visual backgrounds
  blue1 = "#0db9d7", -- bright_cyan
  blue2 = "#0db9d7", -- bright_cyan
  blue5 = "#0db9d7", -- bright_cyan
  blue6 = "#b4bee6", -- light_foreground
  blue7 = "#414868", -- muted
  cyan = "#449dab", -- cyan
  green = "#9ece6a", -- green
  green1 = "#449dab", -- cyan
  green2 = "#449dab", -- cyan
  teal = "#449dab", -- cyan
  magenta = "#ad8ee6", -- magenta
  purple = "#bb9af7", -- bright_magenta
  magenta2 = "#ff7a93", -- bright_red
  orange = "#eb927b", -- orange
  red = "#f7768e", -- red
  red1 = "#f7768e", -- red
  yellow = "#e0af68", -- yellow
  git = { add = "#9ece6a", change = "#7aa2f7", delete = "#f7768e" }, -- green, blue, red
}

return {
  {
    "folke/tokyonight.nvim",
    lazy = false,
    priority = 1000,
    opts = {
      style = "omarchy",
      on_colors = function(c)
        -- The terminal's selection, and its ANSI colours as Ghostty and Rex have them
        c.bg_visual = "#292e42" -- selection
        -- stylua: ignore
        c.terminal = {
          black = "#1a1b26", red = "#f7768e", green = "#9ece6a", yellow = "#e0af68",
          blue = "#7aa2f7", magenta = "#ad8ee6", cyan = "#449dab", white = "#a9b1d6",
          black_bright = "#414868", red_bright = "#ff7a93", green_bright = "#b9f27c", yellow_bright = "#ff9e64",
          blue_bright = "#7da6ff", magenta_bright = "#bb9af7", cyan_bright = "#0db9d7", white_bright = "#c0caf5",
        }
      end,
    },
    config = function(_, opts)
      -- tokyonight loads a style's palette from package.loaded first
      package.loaded["tokyonight.colors.omarchy"] = palette
      require("tokyonight").setup(opts)
      vim.cmd("colorscheme tokyonight")
    end,
  },
}
