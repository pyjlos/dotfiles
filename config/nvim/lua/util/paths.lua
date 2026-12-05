local strings = require("util.strings")

local M = {}

function M.basename(path)
	local parts = strings.split(strings.trim(path), "/")
	return parts[#parts]
end

function M.dirname(path)
	local parts = strings.split(strings.trim(path), "/")
	table.remove(parts)
	return table.concat(parts, "/")
end

return M
