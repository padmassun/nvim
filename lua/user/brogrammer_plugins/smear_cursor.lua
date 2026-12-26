-- https://github.com/sphamba/smear-cursor.nvim (lua/plugins/cursor-animation.lua)

return function(c)
  return {
    -- The trail of the cursor, which fades out by itself. For a weaker one: c.tint(c.yellow, 0.8)
    SmearCursorTrail = { bg = c.yellow },
  }
end
