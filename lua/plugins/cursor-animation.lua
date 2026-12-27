-- The cursor leaves a short trail when it goes to another window or tab, so that you see where it went.
-- :SmearCursorToggle switches this off and on.

---@type LazySpec
return {
  "sphamba/smear-cursor.nvim",
  event = "VeryLazy",
  opts = {
    cursor_color = "SmearCursorTrail", -- of the trail; from lua/user/brogrammer_plugins/smear_cursor.lua
    smear_between_buffers = true, -- also between windows
    -- Not for small moves. Moves within a window get no trail at all, see lua/user/cursor_trail.lua
    smear_between_neighbor_lines = false,
    min_vertical_distance_smear = 5,
    min_horizontal_distance_smear = 20,
    smear_insert_mode = false,
    smear_to_cmd = false,
    smear_on_mouse = false, -- after a click you know where the cursor is
    -- The speed of the front of the trail, faster than normal
    stiffness = 0.8,
    -- These keep the trail in one piece. Otherwise it is shorter than the distance between two frames in a wide
    -- window, and looks cut into parts. A higher trailing_stiffness makes it shorter.
    trailing_stiffness = 0.42,
    max_length = 200,
    time_interval = 8, -- milliseconds between two frames
  },
  config = function(_, opts)
    require("smear_cursor").setup(opts)
    require("user.cursor_trail").setup() -- when it appears, and its colors
  end,
}
