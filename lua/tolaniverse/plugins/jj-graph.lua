local M = {}

local namespace = vim.api.nvim_create_namespace("tolaniverse-jj-graph")

local workflow = {
	{ title = "Production", pattern = "main", group = "TolaniverseJjMain" },
	{ title = "Staging", pattern = "dev", group = "TolaniverseJjDev" },
	{ title = "Features", pattern = "feat/<feature-name>", group = "TolaniverseJjFeature" },
	{ title = "Bug fixes", pattern = "bugfix/<bug-name>", group = "TolaniverseJjBugfix" },
	{
		title = "Experiments",
		pattern = "experiment/<experiment-name>",
		group = "TolaniverseJjExperiment",
	},
	{ title = "Outside workflow", pattern = nil, group = "TolaniverseJjInvalid" },
}

local function classify(bookmark)
	if bookmark == "main" then
		return 1
	end
	if bookmark == "dev" then
		return 2
	end
	if bookmark:match("^feat/[^%s]+$") then
		return 3
	end
	if bookmark:match("^bugfix/[^%s]+$") then
		return 4
	end
	if bookmark:match("^experiment/[^%s]+$") then
		return 5
	end
	return 6
end

local function repository_root()
	local name = vim.api.nvim_buf_get_name(0)
	local start = name ~= "" and vim.fs.dirname(name) or vim.uv.cwd()
	return vim.fs.root(start, { ".jj" })
end

local function run(root, arguments, callback)
	local command = { "jj", "--no-pager", "--color=never", "--ignore-working-copy" }
	vim.list_extend(command, arguments)

	vim.system(command, { cwd = root, text = true }, function(result)
		vim.schedule(function()
			callback(result)
		end)
	end)
end

local function parse_bookmarks(output)
	local bookmarks = {}
	for line in output:gmatch("[^\r\n]+") do
		local name = vim.trim(line)
		if name ~= "" then
			table.insert(bookmarks, name)
		end
	end
	table.sort(bookmarks)
	return bookmarks
end

local function add_highlight(bufnr, group, line, start_col, end_col)
	vim.api.nvim_buf_add_highlight(bufnr, namespace, group, line - 1, start_col or 0, end_col or -1)
end

local function render(bufnr, root, bookmarks, graph, error_message)
	if not vim.api.nvim_buf_is_valid(bufnr) then
		return
	end

	local lines = {
		" JJ WORKFLOW",
		" " .. root,
		" r refresh   q close",
		"",
		" BOOKMARK PATTERNS",
	}
	local highlights = {
		{ "TolaniverseJjTitle", 1 },
		{ "TolaniverseJjMuted", 2 },
		{ "TolaniverseJjMuted", 3 },
		{ "TolaniverseJjHeading", 5 },
	}

	for index = 1, 5 do
		local category = workflow[index]
		table.insert(lines, (" %-12s %s"):format(category.title, category.pattern))
		table.insert(highlights, { category.group, #lines })
	end

	table.insert(lines, "")
	table.insert(lines, " BOOKMARKS")
	table.insert(highlights, { "TolaniverseJjHeading", #lines })

	local grouped = { {}, {}, {}, {}, {}, {} }
	for _, bookmark in ipairs(bookmarks) do
		table.insert(grouped[classify(bookmark)], bookmark)
	end

	local has_bookmarks = false
	for index, category in ipairs(workflow) do
		if #grouped[index] > 0 then
			has_bookmarks = true
			table.insert(lines, " " .. category.title)
			table.insert(highlights, { "TolaniverseJjMuted", #lines })
			for _, bookmark in ipairs(grouped[index]) do
				local marker = index == 6 and " ! " or " • "
				table.insert(lines, marker .. bookmark)
				table.insert(highlights, { category.group, #lines })
			end
		end
	end
	if not has_bookmarks then
		table.insert(lines, " (no bookmarks)")
		table.insert(highlights, { "TolaniverseJjMuted", #lines })
	end

	table.insert(lines, "")
	table.insert(lines, " REVISION GRAPH")
	table.insert(highlights, { "TolaniverseJjHeading", #lines })

	if error_message then
		for message_line in error_message:gmatch("[^\r\n]+") do
			table.insert(lines, " " .. message_line)
			table.insert(highlights, { "TolaniverseJjInvalid", #lines })
		end
	else
		for graph_line in graph:gmatch("[^\r\n]+") do
			table.insert(lines, graph_line)
			table.insert(highlights, {
				graph_line:match("^@") and "TolaniverseJjWorkingCopy" or "TolaniverseJjGraph",
				#lines,
			})
		end
	end

	vim.bo[bufnr].modifiable = true
	vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
	vim.api.nvim_buf_clear_namespace(bufnr, namespace, 0, -1)
	for _, highlight in ipairs(highlights) do
		add_highlight(bufnr, highlight[1], highlight[2])
	end

	for line_number, line in ipairs(lines) do
		if line_number > 5 then
			for _, bookmark in ipairs(bookmarks) do
				local start_col = line:find(bookmark, 1, true)
				if start_col then
					local category = workflow[classify(bookmark)]
					add_highlight(bufnr, category.group, line_number, start_col - 1, start_col - 1 + #bookmark)
				end
			end
		end
	end

	vim.bo[bufnr].modifiable = false
	vim.bo[bufnr].modified = false
	vim.b[bufnr].jj_graph_loading = false
end

function M.refresh(bufnr, revset)
	bufnr = bufnr or vim.api.nvim_get_current_buf()
	if not vim.api.nvim_buf_is_valid(bufnr) then
		return
	end

	local root = vim.b[bufnr].jj_graph_root
	if not root then
		vim.notify("This is not a jj graph buffer", vim.log.levels.WARN)
		return
	end

	revset = revset or vim.b[bufnr].jj_graph_revset or "::(@ | bookmarks())"
	vim.b[bufnr].jj_graph_revset = revset
	vim.b[bufnr].jj_graph_loading = true
	vim.bo[bufnr].modifiable = true
	vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "", " Loading jj graph…" })
	vim.bo[bufnr].modifiable = false

	local results = {}
	local pending = 2
	local function complete()
		pending = pending - 1
		if pending > 0 or not vim.api.nvim_buf_is_valid(bufnr) then
			return
		end

		local bookmark_result = results.bookmarks
		local graph_result = results.graph
		if bookmark_result.code ~= 0 or graph_result.code ~= 0 then
			local message = bookmark_result.code ~= 0 and bookmark_result.stderr or graph_result.stderr
			render(bufnr, root, {}, "", vim.trim(message ~= "" and message or "jj command failed"))
			return
		end

		render(bufnr, root, parse_bookmarks(bookmark_result.stdout), graph_result.stdout)
	end

	run(root, { "bookmark", "list", "-T", 'name ++ "\\n"' }, function(result)
		results.bookmarks = result
		complete()
	end)
	run(root, { "log", "-r", revset, "-n", "100" }, function(result)
		results.graph = result
		complete()
	end)
end

local function find_buffer(root)
	local expected = "jj://graph" .. root
	for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
		if vim.api.nvim_buf_is_valid(bufnr) and vim.api.nvim_buf_get_name(bufnr) == expected then
			return bufnr
		end
	end
end

local function open_window(bufnr)
	local width = math.min(math.max(60, math.floor(vim.o.columns * 0.84)), vim.o.columns - 4)
	local height = math.min(math.max(16, math.floor(vim.o.lines * 0.78)), vim.o.lines - 4)

	return vim.api.nvim_open_win(bufnr, true, {
		relative = "editor",
		style = "minimal",
		border = "rounded",
		title = " Jujutsu Graph ",
		title_pos = "center",
		width = width,
		height = height,
		col = math.floor((vim.o.columns - width) / 2),
		row = math.floor((vim.o.lines - height) / 2) - 1,
	})
end

function M.open(revset)
	local root = repository_root()
	if not root then
		vim.notify("No Jujutsu repository found for the current buffer", vim.log.levels.ERROR)
		return
	end

	local bufnr = find_buffer(root)
	local winid = bufnr and vim.fn.bufwinid(bufnr) or -1
	if winid ~= -1 then
		vim.api.nvim_set_current_win(winid)
	else
		if not bufnr then
			bufnr = vim.api.nvim_create_buf(false, true)
			vim.api.nvim_buf_set_name(bufnr, "jj://graph" .. root)
			vim.bo[bufnr].buftype = "nofile"
			vim.bo[bufnr].bufhidden = "wipe"
			vim.bo[bufnr].swapfile = false
			vim.bo[bufnr].filetype = "jjgraph"
			vim.bo[bufnr].buflisted = false
			vim.b[bufnr].jj_graph_root = root

			vim.keymap.set("n", "r", function()
				M.refresh(bufnr)
			end, { buffer = bufnr, desc = "Refresh jj graph" })
			vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = bufnr, desc = "Close jj graph" })
		end
		winid = open_window(bufnr)
	end

	vim.wo[winid].number = false
	vim.wo[winid].relativenumber = false
	vim.wo[winid].signcolumn = "no"
	vim.wo[winid].wrap = false
	vim.wo[winid].cursorline = true
	M.refresh(bufnr, revset ~= "" and revset or nil)
end

function M.setup()
	vim.api.nvim_create_user_command("JjGraph", function(options)
		M.open(options.args)
	end, {
		nargs = "?",
		desc = "Open the Jujutsu workflow graph",
	})

	vim.api.nvim_create_user_command("JjGraphRefresh", function()
		M.refresh()
	end, { desc = "Refresh the current Jujutsu graph" })

	vim.keymap.set("n", "<leader>jg", M.open, { desc = "Jujutsu graph" })
end

M.classify = classify

return M
