local M = {}

M.strings = require("util.strings")
M.paths = require("util.paths")

function M.clean_label(label)
	return M.strings.trim(label)
end

return M
