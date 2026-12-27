-- Keeps the closed folds of the files in a session. See lua/user/keep_folds.lua.

local M = {}

function M.on_save() return require("user.keep_folds").save() end

function M.on_post_load(folds) require("user.keep_folds").restore(folds) end

return M
