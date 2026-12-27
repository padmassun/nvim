-- The trail of the cursor (lua/plugins/cursor-animation.lua): only when the window or tab changes, and in three colors:
--
--     where it came from                            where it is now
--     |-- END_PART --|------------------|-- END_PART --|
--     background  ->        yellow          ->  color of the cursor
--
-- The terminal colors the cursor itself, by swapping the colors of the letter and its background. Do not set a color
-- for it in 'guicursor': GNOME Terminal then stops swapping, and the letter under the cursor is unreadable.
--
-- smear-cursor.nvim has no settings for this, so some of its functions are wrapped here. When an update of the plugin
-- removes them, the trail also appears for long moves in a file, or has one color that fades out.

local M = {}

local END_PART = 0.15 -- of the length of the trail

-- Milliseconds after a window change in which moves still get a trail. The file tree, for example, puts the cursor on the
-- open file a moment after it opens. Longer than a trail takes, because later events end it.
local SETTLE_TIME = 400

local STEPS = 40 -- different colors along the trail
local ATTENUATION_STEPS = 8 -- for cells that the trail covers only partly
local GAMMA = 2.2 -- how the plugin mixes these

-- The groups that the colors come from: { name, attribute, color when the theme has none }
local sources = {
  start = { "Normal", "bg", 0x000000 },
  middle = { "SmearCursorTrail", "bg", 0xf1c40f },
  finish = { "Cursor", "bg", 0xffffff },
}

local colors = {} -- of the current theme, as numbers
local created = {} -- the groups that exist already

local function reset()
  created = {}
  for name, source in pairs(sources) do
    colors[name] = vim.api.nvim_get_hl(0, { name = source[1], link = false })[source[2]] or source[3]
  end
end

local function mix(from, to, amount)
  local mixed = 0
  for _, unit in ipairs { 0x10000, 0x100, 1 } do
    local first, second = math.floor(from / unit) % 0x100, math.floor(to / unit) % 0x100
    mixed = mixed + math.floor(first + (second - first) * amount + 0.5) * unit
  end
  return mixed
end

-- position: 0 at the start of the trail, 1 at the cursor
local function color_at(position)
  if position < END_PART then return mix(colors.start, colors.middle, position / END_PART) end
  if position > 1 - END_PART then return mix(colors.finish, colors.middle, (1 - position) / END_PART) end
  return colors.middle
end

-- coverage: how much of the cell the trail covers. inverted: the character is what the trail does not cover.
local function group_for(position, coverage, inverted)
  local step = math.floor(position * STEPS + 0.5)
  local shade = math.max(1, math.floor(coverage * ATTENUATION_STEPS + 0.5))
  local name = ("UserCursorTrail%s%d_%d"):format(inverted and "Inverted" or "", step, shade)
  if not created[name] then
    local color = mix(colors.start, color_at(step / STEPS), (shade / ATTENUATION_STEPS) ^ (1 / GAMMA))
    local group = inverted and { fg = colors.start, bg = color } or { fg = color }
    group.blend = 0 -- solid, because the windows of the plugin are transparent
    vim.api.nvim_set_hl(0, name, group)
    created[name] = true
  end
  return name
end

-- A trail only when the cursor goes to another window or tab, not when it moves within a window
local function limit_to_window_changes()
  local has_animation, animation = pcall(require, "smear_cursor.animation")
  if not has_animation or not animation.change_target_position or not animation.jump then return end

  local last_window
  local changed_at = 0
  local move_with_trail, jump = animation.change_target_position, animation.jump
  animation.jump = function(...)
    last_window = vim.api.nvim_get_current_win() -- also after a mouse click, which gets no trail
    jump(...)
  end
  animation.change_target_position = function(row, column)
    local window, now = vim.api.nvim_get_current_win(), vim.uv.now()
    if window ~= last_window then
      last_window, changed_at = window, now
    end
    if now - changed_at < SETTLE_TIME then
      move_with_trail(row, column)
    else
      animation.jump(row, column)
    end
  end
end

function M.setup()
  limit_to_window_changes()

  local has_draw, draw = pcall(require, "smear_cursor.draw")
  local has_config, config = pcall(require, "smear_cursor.config")
  if not has_draw or not has_config or not draw.draw_quad or not draw.draw_character then return end

  reset()
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("user_cursor_trail", { clear = true }),
    callback = reset,
  })
  config.gradient_exponent = 0 -- no fading by the plugin, so that its level is only the coverage of a cell

  local origin, direction -- of the trail that is being drawn: its front, and the way to its other end
  local draw_quad, draw_character = draw.draw_quad, draw.draw_character

  draw.draw_quad = function(corners, target, vertical_bar, gradient_origin, gradient_direction, ...)
    origin, direction = gradient_origin, gradient_direction
    -- Neovim forbids new windows for a moment (E565), such as while cc finds the indentation of HTML. The plugin then
    -- stops with all events switched off, and no other plugin works anymore.
    local events = vim.o.eventignore
    local is_drawn, problem = pcall(draw_quad, corners, target, vertical_bar, gradient_origin, gradient_direction, ...)
    origin, direction = nil, nil
    if is_drawn then return end
    vim.o.eventignore = events
    if not tostring(problem):find "E565" then error(problem, 0) end
  end

  draw.draw_character = function(row, column, character, group, ...)
    local inverted, level = tostring(group):match "^SmearCursor(%a*)(%d*)$"
    if inverted then
      local position = 1 -- also for the block that the plugin draws in place of the cursor
      if origin and direction then
        local distance = (row + 0.5 - origin[1]) * direction[1] + (column + 0.5 - origin[2]) * direction[2]
        position = 1 - math.max(0, math.min(1, distance))
      end
      group = group_for(position, (tonumber(level) or config.color_levels) / config.color_levels, inverted ~= "")
    end
    draw_character(row, column, character, group, ...)
  end
end

return M
