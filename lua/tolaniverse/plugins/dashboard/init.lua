-- Startup dashboard: ASCII theme header, actions on the left, recent
-- project directories on the right. Replaces netrw on `nvim <dir>`.

local themes = require("tolaniverse.plugins.dashboard.themes")

local M = {}

local ns = vim.api.nvim_create_namespace("tolaniverse-dashboard")
local ns_selection = vim.api.nvim_create_namespace("tolaniverse-dashboard-selection")
local filetype = "tolaniverse-dashboard"
local state_path = vim.fn.stdpath("data") .. "/tolaniverse/dashboard.json"
local home = vim.fs.normalize(vim.fn.expand("~"))

local config = {
	title = "tolaniverse",
	default_theme = "cosmos",
	-- Where "Choose Dir" looks for directories.
	roots = { "~", "/Volumes/CloudcrafterStore/proj" },
	-- Prefilled parent for "New Project" until one has been used.
	projects_dir = "/Volumes/CloudcrafterStore/proj",
	max_depth = 4,
	max_recent = 9,
	exclude = { "Library", "node_modules", ".git", ".jj", ".cache", "target", "vendor" },
}

local window_options = {
	number = false,
	relativenumber = false,
	signcolumn = "no",
	foldcolumn = "0",
	statuscolumn = "",
	cursorline = false,
	cursorcolumn = false,
	colorcolumn = "",
	list = false,
	wrap = false,
	spell = false,
	fillchars = "eob: ",
}

local stars = { "◇", "✦", "·", "●" }

-- Persistent state ---------------------------------------------------------

local state

local function load_state()
	if state then
		return state
	end
	state = { theme = nil, recent = {} }
	local file = io.open(state_path, "r")
	if file then
		local ok, data = pcall(vim.json.decode, file:read("*a"))
		file:close()
		if ok and type(data) == "table" then
			state.theme = type(data.theme) == "string" and data.theme or nil
			state.recent = type(data.recent) == "table" and data.recent or {}
			state.new_parent = type(data.new_parent) == "string" and data.new_parent or nil
		end
	end
	return state
end

local function save_state()
	vim.fn.mkdir(vim.fs.dirname(state_path), "p")
	local file = io.open(state_path, "w")
	if file then
		file:write(vim.json.encode(state))
		file:close()
	end
end

local function normalize(path)
	path = vim.fs.normalize(vim.fn.fnamemodify(vim.fn.expand(path), ":p"))
	if #path > 1 then
		path = path:gsub("/+$", "")
	end
	return path
end

function M.record(path)
	path = normalize(path)
	if path == home or path == "/" or vim.fn.isdirectory(path) == 0 then
		return
	end
	load_state()
	local recent = { path }
	for _, existing in ipairs(state.recent) do
		if existing ~= path and #recent < 30 then
			table.insert(recent, existing)
		end
	end
	state.recent = recent
	save_state()
end

-- Saved recents first, then project roots inferred from recent files.
local function recent_dirs()
	load_state()
	local result, seen = {}, {}
	local function add(path)
		if #result >= config.max_recent or not path or seen[path] then
			return
		end
		if path ~= home and path ~= "/" and vim.fn.isdirectory(path) == 1 then
			seen[path] = true
			table.insert(result, path)
		end
	end

	for _, path in ipairs(state.recent) do
		add(path)
	end
	for _, file in ipairs(vim.v.oldfiles or {}) do
		if #result >= config.max_recent then
			break
		end
		if file:sub(1, 1) == "/" and vim.uv.fs_stat(file) then
			add(vim.fs.root(file, { ".jj", ".git" }))
		end
	end
	return result
end

-- Text helpers -------------------------------------------------------------

local function width(text)
	return vim.fn.strdisplaywidth(text)
end

local function truncate(text, max)
	if width(text) <= max then
		return text
	end
	local chars = vim.fn.strchars(text)
	while chars > 0 and width(text) > max - 1 do
		chars = chars - 1
		text = vim.fn.strcharpart(text, 0, chars)
	end
	return text .. "…"
end

local function truncate_left(text, max)
	if width(text) <= max then
		return text
	end
	while width(text) > max - 1 do
		text = vim.fn.strcharpart(text, 1)
	end
	return "…" .. text
end

-- Builder: collects lines plus byte-accurate highlight ranges ---------------

local Builder = {}
Builder.__index = Builder

local function new_builder()
	return setmetatable({ lines = {}, highlights = {}, items = {} }, Builder)
end

-- segments: list of { text, group?, item? }
function Builder:line(segments, pad)
	local row = #self.lines
	local parts = { string.rep(" ", pad or 0) }
	local col = #parts[1]
	for _, segment in ipairs(segments) do
		local text = segment[1]
		if segment[2] and #text > 0 then
			table.insert(self.highlights, { row, col, col + #text, segment[2] })
		end
		if segment.item then
			segment.item.row = row
			segment.item.col = col
			segment.item.end_col = col + #text
			table.insert(self.items, segment.item)
		end
		table.insert(parts, text)
		col = col + #text
	end
	table.insert(self.lines, table.concat(parts))
end

function Builder:blank()
	table.insert(self.lines, "")
end

-- Centered block of plain lines with star glyphs picked out.
function Builder:block(lines, group, total_width)
	local block_width = 0
	for _, line in ipairs(lines) do
		block_width = math.max(block_width, width(line))
	end
	local pad = math.max(0, math.floor((total_width - block_width) / 2))
	for _, line in ipairs(lines) do
		local row = #self.lines
		self:line({ { line, group } }, pad)
		for _, star in ipairs(stars) do
			local start = 1
			while true do
				local s, e = line:find(star, start, true)
				if not s then
					break
				end
				table.insert(self.highlights, { row, pad + s - 1, pad + e, "TolaniverseDashStar" })
				start = e + 1
			end
		end
	end
end

-- Cell: segments padded with spaces to an exact display width.
local function cell(segments, cell_width)
	local used = 0
	for _, segment in ipairs(segments) do
		used = used + width(segment[1])
	end
	if used < cell_width then
		table.insert(segments, { string.rep(" ", cell_width - used) })
	end
	return segments
end

-- Actions ------------------------------------------------------------------

local render_all

local function find_files()
	require("telescope.builtin").find_files({ cwd = vim.uv.cwd() })
end

function M.open_dir(path)
	path = normalize(path)
	if vim.fn.isdirectory(path) == 0 then
		vim.notify("Not a directory: " .. path, vim.log.levels.WARN)
		return
	end
	vim.cmd.cd(vim.fn.fnameescape(path))
	M.record(path)
	render_all()
	require("telescope.builtin").find_files({ cwd = path, prompt_title = vim.fs.basename(path) })
end

function M.choose_dir()
	local pickers = require("telescope.pickers")
	local finders = require("telescope.finders")
	local conf = require("telescope.config").values
	local actions = require("telescope.actions")
	local action_state = require("telescope.actions.state")

	local command = {
		"fd",
		"--type",
		"d",
		"--absolute-path",
		"--max-depth",
		tostring(config.max_depth),
	}
	for _, pattern in ipairs(config.exclude) do
		vim.list_extend(command, { "--exclude", pattern })
	end
	table.insert(command, ".")
	for _, root in ipairs(config.roots) do
		local path = normalize(root)
		if vim.fn.isdirectory(path) == 1 then
			table.insert(command, path)
		end
	end

	pickers
		.new({}, {
			prompt_title = "Choose Dir",
			finder = finders.new_oneshot_job(command, {
				entry_maker = function(line)
					local path = line:gsub("/+$", "")
					return {
						value = path,
						path = path,
						display = vim.fs.basename(path) .. "  " .. vim.fn.fnamemodify(vim.fs.dirname(path), ":~"),
						ordinal = path,
					}
				end,
			}),
			sorter = conf.generic_sorter({}),
			previewer = conf.file_previewer({}),
			attach_mappings = function(prompt_bufnr)
				actions.select_default:replace(function()
					local entry = action_state.get_selected_entry()
					actions.close(prompt_bufnr)
					if entry then
						M.open_dir(entry.value)
					end
				end)
				return true
			end,
		})
		:find()
end

local function theme_lines(theme)
	local lines = vim.list_extend({}, theme.art or {})
	if #lines > 0 then
		table.insert(lines, "")
	end
	return lines
end

function M.change_theme()
	local pickers = require("telescope.pickers")
	local finders = require("telescope.finders")
	local previewers = require("telescope.previewers")
	local conf = require("telescope.config").values
	local actions = require("telescope.actions")
	local action_state = require("telescope.actions.state")

	load_state()
	local current = themes.get(state.theme or config.default_theme).name
	local selection = 1
	for index, theme in ipairs(themes.list) do
		if theme.name == current then
			selection = index
		end
	end

	pickers
		.new({}, {
			prompt_title = "Change Theme",
			default_selection_index = selection,
			finder = finders.new_table({
				results = themes.list,
				entry_maker = function(theme)
					local marker = theme.name == current and "● " or "  "
					return {
						value = theme,
						display = marker .. theme.name .. "  " .. theme.description,
						ordinal = theme.name .. " " .. theme.description,
					}
				end,
			}),
			sorter = conf.generic_sorter({}),
			previewer = previewers.new_buffer_previewer({
				title = "Preview",
				define_preview = function(self, entry)
					local theme = entry.value
					local builder = new_builder()
					local preview_width = vim.api.nvim_win_get_width(self.state.winid)
					builder:blank()
					builder:block(theme_lines(theme), "TolaniverseDashArt", preview_width)
					builder:block(themes.title(config.title), "TolaniverseDashTitle", preview_width)
					if theme.footer and #theme.footer > 0 then
						builder:blank()
						builder:block(theme.footer, "TolaniverseDashArt", preview_width)
					end
					local buf = self.state.bufnr
					vim.api.nvim_buf_set_lines(buf, 0, -1, false, builder.lines)
					for _, hl in ipairs(builder.highlights) do
						vim.api.nvim_buf_set_extmark(buf, ns, hl[1], hl[2], { end_col = hl[3], hl_group = hl[4] })
					end
				end,
			}),
			attach_mappings = function(prompt_bufnr)
				actions.select_default:replace(function()
					local entry = action_state.get_selected_entry()
					actions.close(prompt_bufnr)
					if entry then
						state.theme = entry.value.name
						save_state()
						render_all()
					end
				end)
				return true
			end,
		})
		:find()
end

function M.new_project()
	load_state()
	local parent = state.new_parent or normalize(config.projects_dir)
	if vim.fn.isdirectory(parent) == 0 then
		parent = home
	end
	require("tolaniverse.plugins.dashboard.new_project").prompt({
		default_parent = vim.fn.fnamemodify(parent, ":~"),
		on_open = function(path, file, after)
			if not file then
				return M.open_dir(path)
			end
			state.new_parent = vim.fs.dirname(path)
			save_state()
			vim.cmd.cd(vim.fn.fnameescape(path))
			M.record(path)
			render_all()
			vim.cmd.edit(vim.fn.fnameescape(path .. "/" .. file))
			if after then
				after()
			end
		end,
	})
end

local function quit()
	vim.cmd("confirm qall")
end

local menu = {
	{ key = "n", label = "New Project", action = M.new_project },
	{ key = "d", label = "Choose Dir", action = M.choose_dir },
	{ key = "f", label = "Find File", action = find_files },
	{ key = "t", label = "Change Theme", action = M.change_theme },
	{ key = "m", label = "Inkpair Notes", action = function() vim.cmd("Inkpair start") end },
	{ key = "q", label = "Quit", action = quit },
}

-- Rendering ----------------------------------------------------------------

local buffers = {} -- bufnr -> { columns = { {items}, {items} }, column, index }

local function draw_selection(buf)
	local view = buffers[buf]
	if not view then
		return
	end
	vim.api.nvim_buf_clear_namespace(buf, ns_selection, 0, -1)
	local item = view.columns[view.column] and view.columns[view.column][view.index]
	if not item then
		return
	end
	vim.api.nvim_buf_set_extmark(buf, ns_selection, item.row, item.col, {
		end_col = item.end_col,
		hl_group = "TolaniverseDashSelected",
		priority = 200,
	})
	vim.api.nvim_buf_set_extmark(buf, ns_selection, item.row, item.col - 2, {
		virt_text = { { "▸", "TolaniverseDashMarker" } },
		virt_text_pos = "overlay",
	})
	local win = vim.fn.bufwinid(buf)
	if win ~= -1 then
		view.moving = true
		vim.api.nvim_win_set_cursor(win, { item.row + 1, item.col })
		view.moving = false
	end
end

local function render(buf)
	local win = vim.fn.bufwinid(buf)
	if win == -1 then
		return
	end
	load_state()
	local view = buffers[buf]
	local total_width = vim.api.nvim_win_get_width(win)
	local total_height = vim.api.nvim_win_get_height(win)
	local theme = themes.get(state.theme or config.default_theme)
	local builder = new_builder()

	builder:block(theme_lines(theme), "TolaniverseDashArt", total_width)
	builder:block(themes.title(config.title), "TolaniverseDashTitle", total_width)
	if theme.footer and #theme.footer > 0 then
		builder:blank()
		builder:block(theme.footer, "TolaniverseDashArt", total_width)
	end
	builder:blank()

	-- Panel geometry
	local left_width = 22
	local right_width = math.max(30, math.min(56, total_width - left_width - 7))
	local panel_width = left_width + right_width + 3
	local pad = math.max(0, math.floor((total_width - panel_width) / 2))
	local border = "TolaniverseDashBorder"

	local left_rows = {
		cell({ { "  " }, { "Start", "TolaniverseDashHeading" } }, left_width),
		cell({ { "  " }, { string.rep("─", left_width - 4), border } }, left_width),
	}
	local left_items = {}
	for _, entry in ipairs(menu) do
		local item = { action = entry.action, column = 1 }
		table.insert(left_items, item)
		table.insert(
			left_rows,
			cell({
				{ "  " },
				{ "[" .. entry.key .. "] " .. entry.label, "TolaniverseDashItem", item = item },
			}, left_width)
		)
	end

	local right_rows = {
		cell({ { "  " }, { "Recent Dir", "TolaniverseDashHeading" } }, right_width),
		cell({ { "  " }, { string.rep("─", right_width - 4), border } }, right_width),
	}
	local right_items = {}
	local dirs = recent_dirs()
	local name_width = math.min(20, math.floor((right_width - 8) / 2))
	for index, path in ipairs(dirs) do
		local item = { column = 2, path = path }
		item.action = function()
			M.open_dir(path)
		end
		table.insert(right_items, item)
		local name = truncate(vim.fs.basename(path), name_width)
		local label = ("[%d] %s"):format(index, name)
		label = label .. string.rep(" ", name_width + 4 - width(label))
		local location = truncate_left(vim.fn.fnamemodify(vim.fs.dirname(path), ":~"), right_width - width(label) - 5)
		table.insert(
			right_rows,
			cell({
				{ "  " },
				{ label, "TolaniverseDashItem", item = item },
				{ " " },
				{ location, "TolaniverseDashPath" },
			}, right_width)
		)
	end
	if #dirs == 0 then
		table.insert(right_rows, cell({ { "  " }, { "No recent projects yet", "TolaniverseDashPath" } }, right_width))
	end

	local rows = math.max(#left_rows, #right_rows, 7)
	builder:line({
		{ "╭" .. string.rep("─", left_width) .. "┬" .. string.rep("─", right_width) .. "╮", border },
	}, pad)
	for row = 1, rows do
		local segments = { { "│", border } }
		vim.list_extend(segments, left_rows[row] or { { string.rep(" ", left_width) } })
		table.insert(segments, { "│", border })
		vim.list_extend(segments, right_rows[row] or { { string.rep(" ", right_width) } })
		table.insert(segments, { "│", border })
		builder:line(segments, pad)
	end
	builder:line({
		{ "╰" .. string.rep("─", left_width) .. "┴" .. string.rep("─", right_width) .. "╯", border },
	}, pad)
	builder:blank()
	builder:block({ "j/k move · h/l/tab switch · ⏎ open · n d f t q 1-9 shortcuts" }, "TolaniverseDashHint", total_width)

	-- Vertical centering
	local offset = math.max(0, math.floor((total_height - #builder.lines) / 2))
	local lines = {}
	for _ = 1, offset do
		table.insert(lines, "")
	end
	vim.list_extend(lines, builder.lines)

	vim.bo[buf].modifiable = true
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	vim.bo[buf].modifiable = false
	vim.bo[buf].modified = false

	vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
	for _, hl in ipairs(builder.highlights) do
		vim.api.nvim_buf_set_extmark(buf, ns, hl[1] + offset, hl[2], { end_col = hl[3], hl_group = hl[4] })
	end
	for _, item in ipairs(builder.items) do
		item.row = item.row + offset
	end

	view.columns = { left_items, right_items }
	if not view.columns[view.column] or #view.columns[view.column] == 0 then
		view.column = 1
	end
	view.index = math.max(1, math.min(view.index, #view.columns[view.column]))
	draw_selection(buf)
end

render_all = function()
	for buf in pairs(buffers) do
		if vim.api.nvim_buf_is_valid(buf) then
			render(buf)
		else
			buffers[buf] = nil
		end
	end
end

-- Navigation ---------------------------------------------------------------

local function move(buf, delta)
	local view = buffers[buf]
	local items = view.columns[view.column]
	if #items == 0 then
		return
	end
	view.index = (view.index - 1 + delta) % #items + 1
	draw_selection(buf)
end

local function switch(buf, column)
	local view = buffers[buf]
	column = column or (view.column == 1 and 2 or 1)
	if #view.columns[column] == 0 then
		return
	end
	if column ~= view.column then
		view.column = column
		view.index = math.min(view.index, #view.columns[column])
	end
	draw_selection(buf)
end

local function activate(buf)
	local view = buffers[buf]
	local item = view.columns[view.column][view.index]
	if item then
		item.action()
	end
end

-- Snap the selection to whatever the cursor (or a mouse click) landed on.
local function snap(buf)
	local view = buffers[buf]
	if not view or view.moving or not view.columns then
		return
	end
	local cursor = vim.api.nvim_win_get_cursor(0)
	local row, col = cursor[1] - 1, cursor[2]
	local best, best_distance
	for column, items in ipairs(view.columns) do
		for index, item in ipairs(items) do
			local distance = math.abs(item.row - row) * 1000 + math.abs(item.col - col)
			if not best_distance or distance < best_distance then
				best, best_distance = { column, index }, distance
			end
		end
	end
	if best then
		view.column, view.index = best[1], best[2]
		draw_selection(buf)
	end
end

local function set_window_options(win)
	for name, value in pairs(window_options) do
		vim.api.nvim_set_option_value(name, value, { win = win, scope = "local" })
	end
end

local function restore_window_options(win)
	if not vim.api.nvim_win_is_valid(win) then
		return
	end
	for name in pairs(window_options) do
		local value = vim.api.nvim_get_option_value(name, { scope = "global" })
		vim.api.nvim_set_option_value(name, value, { win = win, scope = "local" })
	end
end

function M.open()
	for buf in pairs(buffers) do
		if vim.api.nvim_buf_is_valid(buf) then
			vim.api.nvim_win_set_buf(0, buf)
			set_window_options(0)
			render(buf)
			return buf
		end
	end

	local buf = vim.api.nvim_create_buf(false, true)
	vim.bo[buf].bufhidden = "wipe"
	vim.bo[buf].buftype = "nofile"
	vim.bo[buf].swapfile = false
	vim.bo[buf].filetype = filetype
	vim.api.nvim_buf_set_name(buf, "tolaniverse://dashboard")
	buffers[buf] = { column = 1, index = 1 }

	vim.api.nvim_win_set_buf(0, buf)
	set_window_options(0)

	local function map(lhs, fn)
		vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true, silent = true })
	end
	map("j", function() move(buf, 1) end)
	map("k", function() move(buf, -1) end)
	map("<Down>", function() move(buf, 1) end)
	map("<Up>", function() move(buf, -1) end)
	map("h", function() switch(buf, 1) end)
	map("l", function() switch(buf, 2) end)
	map("<Left>", function() switch(buf, 1) end)
	map("<Right>", function() switch(buf, 2) end)
	map("<Tab>", function() switch(buf) end)
	map("<CR>", function() activate(buf) end)
	map("<2-LeftMouse>", function() snap(buf); activate(buf) end)
	for _, entry in ipairs(menu) do
		map(entry.key, entry.action)
	end
	for index = 1, 9 do
		map(tostring(index), function()
			local item = buffers[buf].columns[2][index]
			if item then
				item.action()
			end
		end)
	end

	local group = vim.api.nvim_create_augroup("tolaniverse-dashboard-" .. buf, { clear = true })
	vim.api.nvim_create_autocmd("CursorMoved", {
		group = group,
		buffer = buf,
		callback = function()
			snap(buf)
		end,
	})
	vim.api.nvim_create_autocmd({ "WinResized", "VimResized" }, {
		group = group,
		callback = function()
			if vim.api.nvim_buf_is_valid(buf) then
				render(buf)
			end
		end,
	})
	vim.api.nvim_create_autocmd("BufWinLeave", {
		group = group,
		buffer = buf,
		callback = function()
			local win = vim.api.nvim_get_current_win()
			vim.schedule(function()
				if vim.api.nvim_win_get_buf(win) ~= buf then
					restore_window_options(win)
				end
			end)
		end,
	})
	vim.api.nvim_create_autocmd("BufWipeout", {
		group = group,
		buffer = buf,
		callback = function()
			buffers[buf] = nil
			pcall(vim.api.nvim_del_augroup_by_id, group)
		end,
	})

	render(buf)
	return buf
end

-- Setup --------------------------------------------------------------------

local function set_highlights()
	local links = {
		TolaniverseDashArt = "Special",
		TolaniverseDashStar = "WarningMsg",
		TolaniverseDashTitle = "Title",
		TolaniverseDashBorder = "FloatBorder",
		TolaniverseDashHeading = "Function",
		TolaniverseDashItem = "Normal",
		TolaniverseDashPath = "Comment",
		TolaniverseDashSelected = "Visual",
		TolaniverseDashMarker = "Special",
		TolaniverseDashHint = "NonText",
	}
	for name, target in pairs(links) do
		vim.api.nvim_set_hl(0, name, { link = target, default = true })
	end
end

local function is_empty_startup_buffer()
	local buf = vim.api.nvim_get_current_buf()
	return vim.api.nvim_buf_get_name(buf) == ""
		and vim.api.nvim_buf_line_count(buf) == 1
		and vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == ""
		and not vim.bo[buf].modified
end

function M.setup(opts)
	config = vim.tbl_deep_extend("force", config, opts or {})
	set_highlights()

	local group = vim.api.nvim_create_augroup("tolaniverse-dashboard", { clear = true })
	vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = set_highlights })
	vim.api.nvim_create_autocmd("StdinReadPre", {
		group = group,
		callback = function()
			vim.g.tolaniverse_stdin = true
		end,
	})
	vim.api.nvim_create_autocmd("DirChanged", {
		group = group,
		pattern = "global",
		callback = function()
			M.record(vim.v.event.cwd)
		end,
	})
	vim.api.nvim_create_autocmd("VimEnter", {
		group = group,
		nested = true,
		callback = function()
			if vim.g.tolaniverse_stdin then
				return
			end
			local argc = vim.fn.argc()
			if argc == 0 and is_empty_startup_buffer() then
				local previous = vim.api.nvim_get_current_buf()
				M.open()
				pcall(vim.api.nvim_buf_delete, previous, {})
			elseif argc == 1 and vim.fn.isdirectory(vim.fn.argv(0)) == 1 then
				-- `nvim <dir>`: open the project instead of netrw.
				local dir = normalize(vim.fn.argv(0))
				vim.schedule(function()
					vim.cmd.cd(vim.fn.fnameescape(dir))
					M.record(dir)
					local dashboard = M.open()
					-- Drop the directory/netrw buffers left over from startup.
					for _, buf in ipairs(vim.api.nvim_list_bufs()) do
						local name = vim.api.nvim_buf_get_name(buf)
						if buf ~= dashboard and (vim.bo[buf].filetype == "netrw" or (name ~= "" and vim.fn.isdirectory(name) == 1)) then
							pcall(vim.api.nvim_buf_delete, buf, { force = true })
						end
					end
					find_files()
				end)
			end
		end,
	})

	vim.api.nvim_create_user_command("Dashboard", M.open, { desc = "Open the tolaniverse dashboard" })
	vim.api.nvim_create_user_command("Projects", M.choose_dir, { desc = "Choose a project directory" })
	vim.api.nvim_create_user_command("NewProject", M.new_project, { desc = "Create a new project anywhere" })
	vim.keymap.set("n", "<leader>h", M.open, { desc = "Dashboard (home)" })
	vim.keymap.set("n", "<leader>np", M.new_project, { desc = "New project" })
	vim.keymap.set("n", "<leader>fp", M.choose_dir, { desc = "Find project directory" })
	vim.keymap.set("n", "<leader>ft", M.change_theme, { desc = "Dashboard theme" })
end

return M
