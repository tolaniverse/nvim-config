-- Apple `container` sidebar: containers, images, machines (VMs), clusters,
-- Kubernetes contexts, and the Dockerfiles of the current project.
local M = {}

local namespace = vim.api.nvim_create_namespace("tolaniverse-containers")
local BUFNAME = "container://sidebar"
local WIDTH = 46
local REFRESH_MS = 5000

local state = {
	bufnr = nil,
	timer = nil,
	busy = false,
	items = {}, -- line number -> item
	collapsed = {},
	data = {},
	announced = {}, -- project roots already announced
}

local SKIP_DIRS = {
	[".git"] = true,
	[".jj"] = true,
	node_modules = true,
	vendor = true,
	target = true,
	dist = true,
	build = true,
	[".venv"] = true,
	[".gradle"] = true,
	[".idea"] = true,
}

-- Helpers -------------------------------------------------------------------

local function exec(command, callback)
	local ok, err = pcall(vim.system, command, { text = true }, function(result)
		vim.schedule(function()
			callback(result)
		end)
	end)
	if not ok then
		vim.schedule(function()
			callback({ code = 127, stdout = "", stderr = tostring(err) })
		end)
	end
end

local function decode(text)
	local ok, value = pcall(vim.json.decode, text or "", { luanil = { object = true, array = true } })
	if ok and type(value) == "table" then
		return value
	end
end

local function first(...)
	for index = 1, select("#", ...) do
		local value = select(index, ...)
		if value ~= nil and value ~= "" then
			return value
		end
	end
end

local function state_of(entry)
	local status = entry.status
	if type(status) == "table" then
		return first(status.state, status.status)
	end
	return first(status, entry.state)
end

local function short_image(reference)
	reference = reference or "?"
	return (reference:gsub("^docker%.io/library/", ""):gsub("^docker%.io/", ""))
end

local function truncate(text, width)
	if vim.fn.strdisplaywidth(text) <= width then
		return text
	end
	return vim.fn.strcharpart(text, 0, width - 1) .. "…"
end

local function project_root()
	local name = vim.api.nvim_buf_get_name(0)
	local start = (name ~= "" and vim.bo.buftype == "") and vim.fs.dirname(name) or vim.uv.cwd()
	return vim.fs.root(start, { ".jj", ".git", "go.mod", "Cargo.toml", "package.json" }) or vim.uv.cwd()
end

local function is_dockerfile(name)
	return name == "Dockerfile"
		or name == "Containerfile"
		or name:match("^Dockerfile%.") ~= nil
		or name:match("^Containerfile%.") ~= nil
		or name:match("%.[Dd]ockerfile$") ~= nil
end

-- Breadth-limited scan; avoids walking dependency trees in big repositories.
function M.find_dockerfiles(root)
	local found = {}
	local visited = 0
	local queue = { { root, 0 } }
	while #queue > 0 and visited < 5000 do
		local dir, depth = unpack(table.remove(queue, 1))
		for name, kind in vim.fs.dir(dir) do
			visited = visited + 1
			local path = dir .. "/" .. name
			if kind == "file" and is_dockerfile(name) then
				table.insert(found, path)
			elseif kind == "directory" and depth < 4 and not SKIP_DIRS[name] and not name:match("^%.") then
				table.insert(queue, { path, depth + 1 })
			end
		end
	end
	table.sort(found)
	return found
end

-- Terminal / prompts --------------------------------------------------------

local function terminal(command, title)
	local sidebar = state.bufnr and vim.fn.bufwinid(state.bufnr) or -1
	-- Open below the code windows, not inside the sidebar column.
	if sidebar ~= -1 and vim.api.nvim_get_current_win() == sidebar then
		vim.cmd("wincmd p")
	end
	vim.cmd("botright 15split")
	vim.cmd.terminal(command)
	vim.bo.buflisted = false
	if title then
		pcall(vim.api.nvim_buf_set_name, 0, "container://" .. title .. "/" .. vim.api.nvim_get_current_buf())
	end
	vim.cmd.startinsert()
end

local function shell_join(parts)
	return table.concat(vim.tbl_map(vim.fn.shellescape, parts), " ")
end

local function confirm(message, action)
	if vim.fn.confirm(message, "&Yes\n&No", 2) == 1 then
		action()
	end
end

-- No progress notifications: stacked messages trigger a hit-enter prompt that
-- swallows keys. The item's dot turns yellow (pending) until the next refresh.
local function run_then_refresh(command, _, item)
	if item and item.state then
		item.state = "pending"
	end
	vim.schedule(function()
		if state.bufnr and vim.api.nvim_buf_is_valid(state.bufnr) then
			M.render()
		end
	end)
	exec(command, function(result)
		if result.code ~= 0 then
			vim.notify(vim.trim(result.stderr ~= "" and result.stderr or result.stdout), vim.log.levels.ERROR, {
				title = "container",
			})
		end
		M.refresh()
	end)
end

-- Data loading --------------------------------------------------------------

local function load(callback)
	local data = { root = project_root() }
	data.dockerfiles = M.find_dockerfiles(data.root)

	if vim.fn.executable("container") == 0 then
		data.error = "`container` CLI not found on PATH"
		return callback(data)
	end

	local pending = 0
	local function done()
		pending = pending - 1
		if pending == 0 then
			callback(data)
		end
	end
	local function job(command, handler)
		pending = pending + 1
		exec(command, function(result)
			handler(result)
			done()
		end)
	end

	job({ "container", "list", "--all", "--format", "json" }, function(result)
		if result.code ~= 0 then
			data.system_down = true
			return
		end
		data.containers = {}
		for _, entry in ipairs(decode(result.stdout) or {}) do
			local config = entry.configuration or {}
			local ports = {}
			for _, port in ipairs(config.publishedPorts or {}) do
				table.insert(ports, ("%s→%s"):format(port.hostPort or "?", port.containerPort or "?"))
			end
			table.insert(data.containers, {
				kind = "container",
				name = first(config.id, entry.id),
				image = short_image(config.image and config.image.reference),
				state = state_of(entry) or "unknown",
				ports = table.concat(ports, ","),
			})
		end
		table.sort(data.containers, function(a, b)
			if (a.state == "running") ~= (b.state == "running") then
				return a.state == "running"
			end
			return a.name < b.name
		end)
	end)

	job({ "container", "image", "list", "--format", "json" }, function(result)
		data.images = {}
		for _, entry in ipairs(decode(result.stdout) or {}) do
			local reference = entry.configuration and entry.configuration.name or entry.name
			if reference then
				table.insert(data.images, {
					kind = "image",
					name = reference,
					label = short_image(reference),
					id = entry.id,
				})
			end
		end
		table.sort(data.images, function(a, b)
			return a.label < b.label
		end)
	end)

	job({ "container", "machine", "list", "--format", "json" }, function(result)
		data.machines = {}
		-- 1.7.1 shape: { id, status = "running", default, ipAddress, cpus, memory (bytes), diskSize }
		for _, entry in ipairs(decode(result.stdout) or {}) do
			local details = {}
			if entry.ipAddress then
				table.insert(details, entry.ipAddress)
			end
			if entry.cpus then
				table.insert(details, entry.cpus .. " cpu")
			end
			if tonumber(entry.memory) then
				table.insert(details, ("%dG"):format(math.floor(entry.memory / 1073741824 + 0.5)))
			end
			table.insert(data.machines, {
				kind = "machine",
				name = first(entry.id, entry.name) or "?",
				detail = table.concat(details, "  "),
				state = state_of(entry) or "unknown",
				default = entry.default,
			})
		end
	end)

	-- `container cluster` ships as a plugin in newer releases; hide the section when absent.
	job({ "container", "cluster", "list", "--format", "json" }, function(result)
		local text = (result.stderr or "") .. (result.stdout or "")
		if result.code ~= 0 and text:match("not found") then
			data.clusters = nil
			return
		end
		data.clusters = {}
		local decoded = decode(result.stdout)
		if decoded then
			-- 1.7.1 shape: { id, configuration = { name, kubernetesVersion, nodes, sharedImageStore },
			--               status = { state, nodes = [{ name, status, addresses, ports }] } }
			for _, entry in ipairs(decoded) do
				local config = entry.configuration or {}
				local nodes = (entry.status and entry.status.nodes) or config.nodes or {}
				local api_port = nodes[1] and nodes[1].ports and nodes[1].ports[1]
				local details = { config.kubernetesVersion, ("%d node%s"):format(#nodes, #nodes == 1 and "" or "s") }
				if api_port then
					table.insert(details, ":" .. api_port:match("^(%d+)"))
				end
				if config.sharedImageStore then
					table.insert(details, "shared-images")
				end
				table.insert(data.clusters, {
					kind = "cluster",
					name = first(entry.id, config.name, entry.name) or "?",
					detail = table.concat(vim.tbl_filter(function(value)
						return value ~= nil
					end, details), "  "),
					state = state_of(entry) or "unknown",
				})
			end
		else
			for line in (result.stdout or ""):gmatch("[^\r\n]+") do
				local name, rest = line:match("^(%S+)%s+(.*)$")
				if name and name ~= "NAME" then
					table.insert(data.clusters, {
						kind = "cluster",
						name = name,
						state = rest:match("running") and "running" or (rest:match("stopped") and "stopped" or "unknown"),
					})
				end
			end
		end
	end)

	if vim.fn.executable("kubectl") == 1 then
		job({ "kubectl", "config", "get-contexts", "-o", "name" }, function(result)
			data.contexts = {}
			for name in (result.stdout or ""):gmatch("[^\r\n]+") do
				table.insert(data.contexts, { kind = "context", name = name })
			end
		end)
		job({ "kubectl", "config", "current-context" }, function(result)
			data.current_context = vim.trim(result.stdout or "")
		end)
	end
end

-- Rendering -----------------------------------------------------------------

local STATE_GROUP = {
	running = "TolaniverseCtrRunning",
	stopped = "TolaniverseCtrStopped",
	stopping = "TolaniverseCtrPending",
	starting = "TolaniverseCtrPending",
	booting = "TolaniverseCtrPending",
	creating = "TolaniverseCtrPending",
	pending = "TolaniverseCtrPending",
}

local function render()
	local bufnr = state.bufnr
	if not bufnr or not vim.api.nvim_buf_is_valid(bufnr) then
		return
	end
	local data = state.data
	local lines, highlights, items = {}, {}, {}

	local function add(text, group, item)
		table.insert(lines, text)
		if group then
			table.insert(highlights, { #lines, group, 0, -1 })
		end
		items[#lines] = item
		return #lines
	end
	local function hl(line, group, start_col, end_col)
		table.insert(highlights, { line, group, start_col, end_col })
	end
	local function section(key, title, count)
		local arrow = state.collapsed[key] and "▸" or "▾"
		add("", nil)
		local line = add((" %s %s"):format(arrow, title), "TolaniverseCtrHeading", { kind = "section", key = key })
		if count then
			local suffix = (" (%d)"):format(count)
			lines[line] = lines[line] .. suffix
			hl(line, "TolaniverseCtrMuted", #lines[line] - #suffix, -1)
		end
		return not state.collapsed[key]
	end
	local function dot_line(item, label, detail)
		local group = STATE_GROUP[item.state] or "TolaniverseCtrUnknown"
		local text = "   ● " .. truncate(label, WIDTH - 8)
		local line = add(text, "TolaniverseCtrName", item)
		hl(line, group, 3, 3 + #"●")
		if detail and detail ~= "" then
			add("     " .. truncate(detail, WIDTH - 6), "TolaniverseCtrMuted", item)
		end
	end

	add(" CONTAINERS", "TolaniverseCtrTitle")
	add(" " .. truncate(vim.fn.fnamemodify(data.root or vim.uv.cwd(), ":~"), WIDTH - 2), "TolaniverseCtrMuted")
	add(" ? help  r refresh  q close", "TolaniverseCtrMuted")

	if data.error then
		add("")
		add(" " .. data.error, "TolaniverseCtrError")
	end

	if section("project", "Project Dockerfiles", #(data.dockerfiles or {})) then
		if #(data.dockerfiles or {}) == 0 then
			add("   (none found)", "TolaniverseCtrMuted")
		end
		for _, path in ipairs(data.dockerfiles or {}) do
			local relative = path:sub(#data.root + 2)
			add("    " .. truncate(relative, WIDTH - 6), "TolaniverseCtrFile", { kind = "dockerfile", path = path })
		end
	end

	if data.system_down then
		add("")
		add(" container system is stopped", "TolaniverseCtrError")
		add(" press S to start it", "TolaniverseCtrMuted", { kind = "system" })
	elseif not data.error then
		if section("containers", "Containers", #(data.containers or {})) then
			if #(data.containers or {}) == 0 then
				add("   (none)", "TolaniverseCtrMuted")
			end
			for _, item in ipairs(data.containers or {}) do
				local detail = item.image .. (item.ports ~= "" and ("  " .. item.ports) or "")
				dot_line(item, item.name, detail)
			end
		end

		if section("images", "Images", #(data.images or {})) then
			for _, item in ipairs(data.images or {}) do
				add("    " .. truncate(item.label, WIDTH - 6), "TolaniverseCtrName", item)
			end
		end

		if section("machines", "Machines (VMs)", #(data.machines or {})) then
			if #(data.machines or {}) == 0 then
				add("   (none) — c to create", "TolaniverseCtrMuted", { kind = "machine-new" })
			end
			for _, item in ipairs(data.machines or {}) do
				dot_line(item, item.name .. (item.default and " (default)" or ""), item.detail)
			end
		end

		if data.clusters then
			if section("clusters", "Clusters", #data.clusters) then
				if #data.clusters == 0 then
					add("   (none) — c to create", "TolaniverseCtrMuted", { kind = "cluster-new" })
				end
				for _, item in ipairs(data.clusters) do
					dot_line(item, item.name, item.detail)
				end
			end
		end
	end

	if data.contexts then
		if section("kube", "Kubernetes contexts", #data.contexts) then
			for _, item in ipairs(data.contexts) do
				local current = item.name == data.current_context
				local line = add(
					(current and "   * " or "     ") .. truncate(item.name, WIDTH - 6),
					current and "TolaniverseCtrRunning" or "TolaniverseCtrName",
					item
				)
				if current then
					hl(line, "TolaniverseCtrTitle", 0, 5)
				end
			end
		end
	end

	local view = vim.fn.bufwinid(bufnr) ~= -1 and vim.api.nvim_win_get_cursor(vim.fn.bufwinid(bufnr))
	vim.bo[bufnr].modifiable = true
	vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
	vim.bo[bufnr].modifiable = false
	vim.bo[bufnr].modified = false
	vim.api.nvim_buf_clear_namespace(bufnr, namespace, 0, -1)
	for _, h in ipairs(highlights) do
		vim.api.nvim_buf_add_highlight(bufnr, namespace, h[2], h[1] - 1, h[3], h[4])
	end
	state.items = items
	if view then
		local winid = vim.fn.bufwinid(bufnr)
		view[1] = math.min(view[1], #lines)
		pcall(vim.api.nvim_win_set_cursor, winid, view)
	end
end

M.render = render

function M.refresh()
	if state.busy or not state.bufnr or not vim.api.nvim_buf_is_valid(state.bufnr) then
		return
	end
	state.busy = true
	load(function(data)
		state.busy = false
		state.data = data
		render()
	end)
end

-- Actions -------------------------------------------------------------------

local function current_item()
	local line = vim.api.nvim_win_get_cursor(0)[1]
	return state.items[line]
end

function M.build(path)
	local dir = vim.fs.dirname(path)
	local default_tag = vim.fs.basename(dir):lower():gsub("[^%w%-_.]", "-") .. ":dev"
	vim.ui.input({ prompt = "Image tag: ", default = default_tag }, function(tag)
		if not tag or tag == "" then
			return
		end
		terminal(shell_join({ "container", "build", "-t", tag, "-f", path, dir }), "build")
	end)
end

local actions = {}

actions.open = function(item)
	if item.kind == "section" then
		state.collapsed[item.key] = not state.collapsed[item.key]
		return render()
	elseif item.kind == "dockerfile" then
		vim.cmd("wincmd p")
		vim.cmd.edit(vim.fn.fnameescape(item.path))
	elseif item.kind == "container" then
		terminal(shell_join({ "container", "logs", "-f", "-n", "200", item.name }), "logs")
	elseif item.kind == "image" then
		vim.ui.input({
			prompt = "Run: ",
			default = "container run -d --rm " .. item.name,
		}, function(command)
			if command and command ~= "" then
				run_then_refresh({ "sh", "-c", command }, "Starting " .. item.label, item)
			end
		end)
	elseif item.kind == "machine" then
		terminal(shell_join({ "container", "machine", "run", "-n", item.name }), "machine")
	elseif item.kind == "cluster" or item.kind == "context" then
		run_then_refresh({ "kubectl", "config", "use-context", item.name }, "Switching to " .. item.name, item)
	elseif item.kind == "system" then
		actions.system_start()
	elseif item.kind == "machine-new" or item.kind == "cluster-new" then
		actions.create(item)
	end
end

actions.toggle = function(item)
	if item.kind == "container" then
		local verb = item.state == "running" and "stop" or "start"
		run_then_refresh({ "container", verb, item.name }, verb .. " " .. item.name, item)
	elseif item.kind == "machine" then
		if item.state == "running" then
			run_then_refresh({ "container", "machine", "stop", item.name }, "Stopping " .. item.name, item)
		else
			-- `machine run` boots a stopped machine; `true` exits immediately.
			run_then_refresh({ "container", "machine", "run", "-n", item.name, "true" }, "Booting " .. item.name, item)
		end
	end
end

actions.delete = function(item)
	if item.kind == "container" then
		confirm("Delete container " .. item.name .. "?", function()
			run_then_refresh({ "container", "delete", "--force", item.name }, "Deleting " .. item.name, item)
		end)
	elseif item.kind == "image" then
		confirm("Delete image " .. item.name .. "?", function()
			run_then_refresh({ "container", "image", "delete", item.name }, "Deleting " .. item.label, item)
		end)
	elseif item.kind == "machine" then
		confirm("Delete machine " .. item.name .. " and its storage?", function()
			run_then_refresh({ "container", "machine", "delete", item.name }, "Deleting " .. item.name, item)
		end)
	elseif item.kind == "cluster" then
		confirm("Delete cluster " .. item.name .. " and its nodes?", function()
			run_then_refresh({ "container", "cluster", "delete", "--name", item.name }, "Deleting " .. item.name, item)
		end)
	end
end

actions.exec = function(item)
	if item.kind == "container" then
		terminal(shell_join({ "container", "exec", "-it", item.name, "sh" }), "exec")
	elseif item.kind == "machine" then
		actions.open(item)
	end
end

actions.inspect = function(item)
	local command
	if item.kind == "container" then
		command = { "container", "inspect", item.name }
	elseif item.kind == "image" then
		command = { "container", "image", "inspect", item.name }
	elseif item.kind == "machine" then
		command = { "container", "machine", "inspect", item.name }
	elseif item.kind == "cluster" or item.kind == "context" then
		return terminal(shell_join({ "kubectl", "--context", item.name, "get", "nodes,pods", "-A", "-o", "wide" }), "kube")
	else
		return
	end
	exec(command, function(result)
		vim.cmd("wincmd p")
		vim.cmd("botright 20split")
		local bufnr = vim.api.nvim_create_buf(false, true)
		vim.api.nvim_win_set_buf(0, bufnr)
		vim.bo[bufnr].bufhidden = "wipe"
		local text = result.code == 0 and result.stdout or result.stderr
		local pretty = vim.fn.executable("jq") == 1 and vim.fn.system({ "jq", "." }, text) or text
		vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, vim.split(pretty, "\n"))
		vim.bo[bufnr].filetype = "json"
		vim.bo[bufnr].modifiable = false
		vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = bufnr })
	end)
end

actions.build = function(item)
	if item.kind == "dockerfile" then
		M.build(item.path)
	end
end

actions.pods = function(item)
	if item.kind == "cluster" or item.kind == "context" then
		terminal(shell_join({ "kubectl", "--context", item.name, "get", "pods", "-A", "-w" }), "pods")
	end
end

actions.create = function(item)
	local kind = item.kind
	if kind == "machine" or kind == "machine-new" then
		vim.ui.input({ prompt = "Machine image: ", default = "alpine:latest" }, function(image)
			if not image or image == "" then
				return
			end
			vim.ui.input({ prompt = "Machine name: " }, function(name)
				local command = { "container", "machine", "create", image }
				if name and name ~= "" then
					vim.list_extend(command, { "--name", name })
				end
				terminal(shell_join(command), "machine-create")
			end)
		end)
	elseif kind == "cluster" or kind == "cluster-new" then
		vim.ui.input({ prompt = "Cluster name: ", default = "cluster-dev" }, function(name)
			if not name or name == "" then
				return
			end
			vim.ui.input({ prompt = "Extra flags: ", default = "--shared-image-store" }, function(flags)
				local command = "container cluster create --name " .. vim.fn.shellescape(name)
				if flags and flags ~= "" then
					command = command .. " " .. flags
				end
				terminal(command, "cluster-create")
			end)
		end)
	end
end

actions.system_start = function()
	terminal("container system start", "system")
	vim.api.nvim_create_autocmd("TermClose", {
		buffer = 0,
		once = true,
		callback = function()
			vim.schedule(M.refresh)
		end,
	})
end

local HELP = {
	"<CR>  open: logs / shell / run image / edit file / use context",
	"s     start or stop container, boot or stop machine",
	"d     delete (asks first)",
	"x     exec shell in container",
	"i     inspect (JSON) / nodes+pods for clusters",
	"p     watch pods for cluster or context",
	"b     build the Dockerfile under the cursor",
	"c     create machine / cluster (in that section)",
	"S     start container system services",
	"<Tab> collapse section   r refresh   q close",
}

local function bind(bufnr)
	local function map(lhs, fn, desc)
		vim.keymap.set("n", lhs, function()
			local item = current_item()
			if item then
				fn(item)
			end
		end, { buffer = bufnr, nowait = true, desc = desc })
	end
	map("<CR>", actions.open, "Open")
	map("<Tab>", function(item)
		if item.kind == "section" then
			actions.open(item)
		end
	end, "Collapse section")
	map("s", actions.toggle, "Start/stop")
	map("d", actions.delete, "Delete")
	map("x", actions.exec, "Exec shell")
	map("i", actions.inspect, "Inspect")
	map("p", actions.pods, "Watch pods")
	map("b", actions.build, "Build Dockerfile")
	map("c", actions.create, "Create")
	vim.keymap.set("n", "S", actions.system_start, { buffer = bufnr, desc = "Start container system" })
	vim.keymap.set("n", "r", M.refresh, { buffer = bufnr, desc = "Refresh" })
	vim.keymap.set("n", "q", M.close, { buffer = bufnr, desc = "Close" })
	vim.keymap.set("n", "?", function()
		vim.notify(table.concat(HELP, "\n"), vim.log.levels.INFO, { title = "Container sidebar" })
	end, { buffer = bufnr, desc = "Help" })
end

-- Window management ---------------------------------------------------------

local function stop_timer()
	if state.timer then
		state.timer:stop()
		state.timer:close()
		state.timer = nil
	end
end

function M.close()
	stop_timer()
	if state.bufnr and vim.api.nvim_buf_is_valid(state.bufnr) then
		local winid = vim.fn.bufwinid(state.bufnr)
		if winid ~= -1 and #vim.api.nvim_list_wins() > 1 then
			vim.api.nvim_win_close(winid, true)
		end
	end
end

function M.open()
	if not state.bufnr or not vim.api.nvim_buf_is_valid(state.bufnr) then
		state.bufnr = vim.api.nvim_create_buf(false, true)
		vim.api.nvim_buf_set_name(state.bufnr, BUFNAME)
		vim.bo[state.bufnr].buftype = "nofile"
		vim.bo[state.bufnr].bufhidden = "hide"
		vim.bo[state.bufnr].swapfile = false
		vim.bo[state.bufnr].filetype = "containers"
		bind(state.bufnr)
	end

	local winid = vim.fn.bufwinid(state.bufnr)
	if winid == -1 then
		vim.cmd("botright vertical " .. WIDTH .. "split")
		winid = vim.api.nvim_get_current_win()
		vim.api.nvim_win_set_buf(winid, state.bufnr)
	end
	vim.api.nvim_set_current_win(winid)
	local wo = vim.wo[winid]
	wo.number = false
	wo.relativenumber = false
	wo.signcolumn = "no"
	wo.foldcolumn = "0"
	wo.wrap = false
	wo.cursorline = true
	wo.winfixwidth = true
	wo.list = false
	wo.statusline = " containers"

	if #vim.api.nvim_buf_get_lines(state.bufnr, 0, -1, false) <= 1 then
		vim.bo[state.bufnr].modifiable = true
		vim.api.nvim_buf_set_lines(state.bufnr, 0, -1, false, { " CONTAINERS", "", " Loading…" })
		vim.bo[state.bufnr].modifiable = false
	end
	M.refresh()

	stop_timer()
	state.timer = vim.uv.new_timer()
	state.timer:start(
		REFRESH_MS,
		REFRESH_MS,
		vim.schedule_wrap(function()
			if state.bufnr and vim.api.nvim_buf_is_valid(state.bufnr) and vim.fn.bufwinid(state.bufnr) ~= -1 then
				M.refresh()
			else
				stop_timer()
			end
		end)
	)
end

function M.toggle()
	if state.bufnr and vim.api.nvim_buf_is_valid(state.bufnr) and vim.fn.bufwinid(state.bufnr) ~= -1 then
		M.close()
	else
		M.open()
	end
end

-- Dockerfile autodetection --------------------------------------------------

local function announce()
	if vim.bo.buftype ~= "" then
		return
	end
	local root = project_root()
	if not root or state.announced[root] or root == vim.uv.os_homedir() then
		return
	end
	state.announced[root] = true
	local files = M.find_dockerfiles(root)
	vim.g.tolaniverse_dockerfiles = #files
	if #files > 0 then
		vim.notify(
			("%d Dockerfile%s in %s — <Space>cc to manage, <Space>cb to build"):format(
				#files,
				#files == 1 and "" or "s",
				vim.fn.fnamemodify(root, ":t")
			),
			vim.log.levels.INFO,
			{ title = "container" }
		)
	end
	if state.bufnr and vim.fn.bufwinid(state.bufnr) ~= -1 then
		M.refresh()
	end
end

function M.pick_build()
	local files = M.find_dockerfiles(project_root())
	if #files == 0 then
		return vim.notify("No Dockerfile or Containerfile in this project", vim.log.levels.WARN)
	end
	if #files == 1 then
		return M.build(files[1])
	end
	vim.ui.select(files, {
		prompt = "Build which Dockerfile?",
		format_item = function(path)
			return vim.fn.fnamemodify(path, ":~:.")
		end,
	}, function(choice)
		if choice then
			M.build(choice)
		end
	end)
end

function M.setup()
	vim.filetype.add({
		filename = { Containerfile = "dockerfile" },
		pattern = {
			["Containerfile%..*"] = "dockerfile",
			["Dockerfile%..*"] = "dockerfile",
			[".*%.[Dd]ockerfile"] = "dockerfile",
		},
	})

	local group = vim.api.nvim_create_augroup("TolaniverseContainers", { clear = true })
	vim.api.nvim_create_autocmd({ "BufEnter", "DirChanged" }, {
		group = group,
		callback = function()
			vim.schedule(announce)
		end,
	})
	vim.api.nvim_create_autocmd("WinClosed", {
		group = group,
		callback = function(args)
			if state.bufnr and tonumber(args.match) == vim.fn.bufwinid(state.bufnr) then
				stop_timer()
			end
		end,
	})

	vim.api.nvim_create_user_command("Containers", M.toggle, { desc = "Toggle the container sidebar" })
	vim.api.nvim_create_user_command("ContainerBuild", M.pick_build, { desc = "Build a project Dockerfile" })
	vim.keymap.set("n", "<leader>cc", M.toggle, { desc = "Containers sidebar" })
	vim.keymap.set("n", "<leader>cb", M.pick_build, { desc = "Build Dockerfile" })
end

return M
