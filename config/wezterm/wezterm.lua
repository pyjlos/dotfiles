-- Pull in the wezterm API
local wezterm = require("wezterm")

-- This will hold the configuration.
local config = wezterm.config_builder()
local action = wezterm.action
-- This is where you actually apply your config choices

config.font = wezterm.font("MesloLGS Nerd Font Mono")
config.font_size = 15

config.enable_tab_bar = false
config.color_scheme = "Dracula (Official)"

-- without this, Ctrl-H and plain Backspace are the same byte (0x08) and
-- can't be told apart — breaks Ctrl-hjkl navigation in Neovim and herdr,
-- since neither ever sees a distinguishable "Ctrl-h" keypress
config.enable_kitty_keyboard = true

config.window_decorations = "RESIZE"

config.window_background_opacity = 0.9
config.macos_window_background_blur = 10

-- jump straight to a file:line reference (agent output, grep results, a
-- stack trace) in the most recently focused Neovim instance, via
-- bin/nvim-jump. Two ways to trigger it: click a hyperlink, or Quick Select
-- (Ctrl+Shift+F) when the text isn't a clickable hyperlink.
local function resolve_path(pane, file)
	if file:sub(1, 1) == "/" then
		return file
	end
	local ok, cwd = pcall(function()
		return pane:get_current_working_dir()
	end)
	local cwd_path
	if ok and cwd then
		if type(cwd) == "string" then
			cwd_path = cwd:gsub("^file://[^/]*", "")
		elseif cwd.file_path then
			cwd_path = cwd.file_path
		end
	end
	if cwd_path then
		return cwd_path .. "/" .. file
	end
	return file
end

local function jump_to_file(pane, file, line)
	local path = resolve_path(pane, file)
	wezterm.run_child_process({ os.getenv("HOME") .. "/.local/bin/nvim-jump", path, line })
end

config.hyperlink_rules = wezterm.default_hyperlink_rules()
table.insert(config.hyperlink_rules, {
	regex = [[([\w\-./]+\.[A-Za-z0-9]+):(\d+)]],
	format = "nvimjump:$1:$2",
})

wezterm.on("open-uri", function(window, pane, uri)
	local file, line = uri:match("^nvimjump:(.+):(%d+)$")
	if file then
		jump_to_file(pane, file, line)
		return false
	end
end)

-- text editing on cmd line
config.keys = {
	-- Rebind OPT-Left, OPT-Right as ALT-b, ALT-f respectively to match Terminal.app behavior
	{
		key = "LeftArrow",
		mods = "OPT",
		action = action.SendKey({
			key = "b",
			mods = "ALT",
		}),
	},
	{
		key = "RightArrow",
		mods = "OPT",
		action = action.SendKey({ key = "f", mods = "ALT" }),
	},
	{
		key = "f",
		mods = "CTRL|SHIFT",
		action = action.QuickSelectArgs({
			label = "open in neovim",
			patterns = { [[[\w\-./]+\.[A-Za-z0-9]+:\d+]] },
			action = wezterm.action_callback(function(window, pane)
				local sel = window:get_selection_text_for_pane(pane)
				local file, line = sel:match("([%w%-%./]+%.%a+):(%d+)")
				if file then
					jump_to_file(pane, file, line)
				end
			end),
		}),
	},
}

-- and finally, return the configuration to wezterm
return config
