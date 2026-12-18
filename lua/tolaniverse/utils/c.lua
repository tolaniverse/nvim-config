-- C development helpers: project root, compile database setup, build/run, and
-- header/source switching. clangd itself is configured in after/lsp/clangd.lua.
local M = {}

local ROOT_MARKERS = { "compile_commands.json", "compile_flags.txt", ".clangd", "CMakeLists.txt", "Makefile", ".git" }
local CPP_EXTENSIONS = { cc = true, cpp = true, cxx = true, hpp = true, hh = true, hxx = true }
local SKIP_DIRS = { [".git"] = true, [".jj"] = true, build = true, node_modules = true, vendor = true }

-- Executable chosen with `<leader>cx` for Make/CMake projects, per root.
local run_targets = {}

function M.root(bufnr)
	return vim.fs.root(bufnr or 0, ROOT_MARKERS) or vim.uv.cwd()
end

-- `.h` is C unless C++ sources sit in the same or the parent directory.
function M.header_filetype(path)
	local dir = vim.fs.dirname(path)
	for _, candidate in ipairs({ dir, vim.fs.dirname(dir) }) do
		for name, kind in vim.fs.dir(candidate) do
			local extension = name:match("%.(%w+)$")
			if kind == "file" and extension and CPP_EXTENSIONS[extension] then
				return "cpp"
			end
		end
	end
	return "c"
end

local function build_system(root)
	if vim.uv.fs_stat(root .. "/CMakeLists.txt") then
		return "cmake"
	end
	if vim.uv.fs_stat(root .. "/Makefile") or vim.uv.fs_stat(root .. "/makefile") then
		return "make"
	end
	return "single"
end

-- Directories holding headers, relative to root, so `#include "x.h"` resolves.
local function include_dirs(root)
	local found, seen = {}, {}
	local queue = { { root, 0 } }
	while #queue > 0 do
		local dir, depth = unpack(table.remove(queue, 1))
		for name, kind in vim.fs.dir(dir) do
			if kind == "file" and name:match("%.h$") and not seen[dir] then
				seen[dir] = true
				table.insert(found, dir == root and "." or dir:sub(#root + 2))
			elseif kind == "directory" and depth < 3 and not SKIP_DIRS[name] and not name:match("^%.") then
				table.insert(queue, { dir .. "/" .. name, depth + 1 })
			end
		end
	end
	table.sort(found)
	return found
end

function M.restart_clangd()
	local clients = vim.lsp.get_clients({ name = "clangd" })
	for _, client in ipairs(clients) do
		client:stop()
	end
	vim.wait(3000, function()
		return #vim.lsp.get_clients({ name = "clangd" }) == 0
	end, 50)
	vim.cmd.doautoall("nvim.lsp.enable FileType")
end

local function write_compile_flags(root, quiet)
	local flags = { "-std=c17", "-Wall", "-Wextra", "-Wpedantic" }
	for _, dir in ipairs(include_dirs(root)) do
		table.insert(flags, "-I" .. dir)
	end
	vim.fn.writefile(flags, root .. "/compile_flags.txt")
	if not quiet then
		vim.notify("Wrote compile_flags.txt: " .. table.concat(flags, " "), vim.log.levels.INFO, { title = "C" })
	end
	M.restart_clangd()
end

-- Give clangd the project's real compiler flags.
--   CMake  → configure into build/ with compile_commands.json, linked to the root
--   Make   → `bear -- make` when bear is installed, else compile_flags.txt
--   other  → compile_flags.txt with -std=c17, warnings, and -I for header dirs
local CLANG_FORMAT = {
	"# Written by :CSetup to match the editor (tabs, width 4). Edit freely.",
	"BasedOnStyle: LLVM",
	"IndentWidth: 4",
	"TabWidth: 4",
	"UseTab: ForIndentation",
	"ColumnLimit: 100",
	"AllowShortFunctionsOnASingleLine: Empty",
}

local function has_clang_format(root)
	return vim.fs.find({ ".clang-format", "_clang-format" }, { path = root, upward = true, type = "file" })[1]
end

-- opts.quiet: no message for the compile_flags.txt case (used by New Project).
function M.setup_project(opts)
	opts = opts or {}
	local root = M.root()
	local system = build_system(root)
	if not has_clang_format(root) then
		vim.fn.writefile(CLANG_FORMAT, root .. "/.clang-format")
	end
	local command
	if system == "cmake" then
		command = "cmake -S . -B build -DCMAKE_EXPORT_COMPILE_COMMANDS=ON -DCMAKE_BUILD_TYPE=Debug"
			.. " && ln -sf build/compile_commands.json compile_commands.json"
	elseif system == "make" and vim.fn.executable("bear") == 1 then
		command = "make clean >/dev/null 2>&1; bear -- make"
	else
		if system == "make" then
			vim.notify("bear not installed (brew install bear); using compile_flags.txt", vim.log.levels.WARN)
		end
		return write_compile_flags(root, opts.quiet)
	end

	vim.cmd("botright 12split")
	vim.cmd.lcd(vim.fn.fnameescape(root))
	vim.cmd.terminal(command)
	vim.bo.buflisted = false
	vim.api.nvim_create_autocmd("TermClose", {
		buffer = 0,
		once = true,
		callback = function()
			if vim.v.event.status == 0 then
				vim.schedule(M.restart_clangd)
			end
		end,
	})
end

local function output_path(root, file)
	return root .. "/build/" .. vim.fn.fnamemodify(file, ":t:r")
end

-- Configure :make for the buffer, so errors land in the quickfix list.
function M.set_makeprg(bufnr)
	local root = M.root(bufnr)
	local system = build_system(root)
	local prg
	if system == "cmake" then
		prg = "cmake --build " .. vim.fn.shellescape(root .. "/build")
	elseif system == "make" then
		prg = "make -C " .. vim.fn.shellescape(root)
	else
		-- Compile every .c file in the buffer's directory into build/<name>.
		local file = vim.api.nvim_buf_get_name(bufnr)
		local dir = vim.fs.dirname(file)
		local includes = {}
		for _, include in ipairs(include_dirs(root)) do
			table.insert(includes, "-I" .. vim.fn.shellescape(root .. "/" .. include))
		end
		prg = ("mkdir -p %s && cc -std=c17 -Wall -Wextra -g %s %s/*.c -o %s"):format(
			vim.fn.shellescape(root .. "/build"),
			table.concat(includes, " "),
			vim.fn.shellescape(dir),
			vim.fn.shellescape(output_path(root, file))
		)
	end
	vim.bo[bufnr].makeprg = prg
	vim.bo[bufnr].errorformat = "%f:%l:%c: %trror: %m,%f:%l:%c: %tarning: %m,%f:%l:%c: %m,%f:%l: %m,%-G%.%#"
end

function M.build()
	vim.cmd("silent! write")
	M.set_makeprg(0)
	vim.cmd("silent make!")
	local errors = #vim.tbl_filter(function(item)
		return item.valid == 1
	end, vim.fn.getqflist())
	if errors > 0 then
		vim.cmd("botright copen")
		return false
	end
	vim.cmd("cclose")
	vim.notify("Build OK", vim.log.levels.INFO, { title = "C" })
	return vim.v.shell_error == 0
end

local function run_in_terminal(executable)
	vim.cmd("botright 12split")
	vim.cmd.terminal(vim.fn.shellescape(executable))
	vim.bo.buflisted = false
	vim.cmd.startinsert()
end

function M.run()
	local root = M.root()
	if not M.build() then
		return
	end
	if build_system(root) == "single" then
		return run_in_terminal(output_path(root, vim.api.nvim_buf_get_name(0)))
	end
	if run_targets[root] then
		return run_in_terminal(run_targets[root])
	end
	vim.ui.input({ prompt = "Executable to run: ", default = root .. "/build/", completion = "file" }, function(path)
		if path and path ~= "" then
			run_targets[root] = path
			run_in_terminal(path)
		end
	end)
end

-- clangd's switchSourceHeader extension; falls back to a same-name search.
function M.switch_source_header()
	local bufnr = vim.api.nvim_get_current_buf()
	local client = vim.lsp.get_clients({ bufnr = bufnr, name = "clangd" })[1]
	local function fallback()
		local name = vim.fn.expand("%:t:r")
		local wanted = vim.fn.expand("%:e") == "h" and name .. ".c" or name .. ".h"
		local match = vim.fs.find(wanted, { path = M.root(bufnr), type = "file" })[1]
		if match then
			vim.cmd.edit(vim.fn.fnameescape(match))
		else
			vim.notify("No matching " .. wanted, vim.log.levels.WARN)
		end
	end
	if not client then
		return fallback()
	end
	client:request("textDocument/switchSourceHeader", vim.lsp.util.make_text_document_params(bufnr), function(err, uri)
		if err or not uri or uri == vim.NIL then
			return fallback()
		end
		vim.cmd.edit(vim.fn.fnameescape(vim.uri_to_fname(uri)))
	end, bufnr)
end

return M
