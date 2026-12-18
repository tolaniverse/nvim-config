-- "New Project" for the dashboard: ask for a path (anywhere), pick a template,
-- scaffold it, and initialise a colocated jj + git repository.
local M = {}

local function write(path, lines)
	vim.fn.mkdir(vim.fs.dirname(path), "p")
	vim.fn.writefile(lines, path)
end

local function run(command, cwd)
	local result = vim.system(command, { cwd = cwd, text = true }):wait()
	if result.code ~= 0 then
		error(table.concat(command, " ") .. ": " .. vim.trim(result.stderr ~= "" and result.stderr or result.stdout), 0)
	end
end

local function readme(name)
	return { "# " .. name, "" }
end

-- Each template returns the file to open once the project exists.
M.templates = {
	{
		name = "Empty",
		description = "README and .gitignore",
		create = function(path, name)
			write(path .. "/README.md", readme(name))
			write(path .. "/.gitignore", { ".DS_Store" })
			return "README.md"
		end,
	},
	{
		name = "Go",
		description = "go.mod and main.go",
		requires = "go",
		create = function(path, name)
			run({ "go", "mod", "init", name }, path)
			write(path .. "/main.go", {
				"package main",
				"",
				'import "fmt"',
				"",
				"func main() {",
				'\tfmt.Println("hello from ' .. name .. '")',
				"}",
			})
			write(path .. "/README.md", readme(name))
			write(path .. "/.gitignore", { ".DS_Store", "/bin/" })
			return "main.go"
		end,
	},
	{
		name = "C",
		description = "src/main.c, include/, compile_flags.txt, .clang-format",
		create = function(path, name)
			vim.fn.mkdir(path .. "/include", "p")
			write(path .. "/src/main.c", {
				"#include <stdio.h>",
				"",
				"int main(void) {",
				'\tprintf("hello from ' .. name .. '\\n");',
				"\treturn 0;",
				"}",
			})
			write(path .. "/README.md", vim.list_extend(readme(name), {
				"Build and run in Neovim with `<Space>cx`.",
			}))
			write(path .. "/.gitignore", { ".DS_Store", "/build/", ".cache/" })
			return "src/main.c", function()
				-- Writes compile_flags.txt and .clang-format for clangd.
				require("tolaniverse.utils.c").setup_project({ quiet = true })
			end
		end,
	},
	{
		name = "Rust",
		description = "cargo init (binary)",
		requires = "cargo",
		create = function(path)
			run({ "cargo", "init", "--vcs", "none", "--quiet" }, path)
			write(path .. "/.gitignore", { ".DS_Store", "/target/" })
			return "src/main.rs"
		end,
	},
}

local function init_vcs(path)
	if vim.fn.executable("jj") == 1 then
		run({ "jj", "git", "init", "--colocate" }, path)
		-- Workflow default: `main` is production (see Setup Neovim note).
		pcall(run, { "jj", "bookmark", "create", "main", "-r", "@" }, path)
	elseif vim.fn.executable("git") == 1 then
		run({ "git", "init", "-q", "-b", "main" }, path)
	end
end

local function is_empty_dir(path)
	return vim.fs.dir(path)() == nil
end

local function expand(input)
	local path = vim.fs.normalize(vim.fn.fnamemodify(vim.fn.expand(vim.trim(input)), ":p"))
	path = path:gsub("/+$", "")
	-- Resolve symlinks in the existing part (e.g. /var → /private/var) so recents don't duplicate.
	local parent = vim.fs.dirname(path)
	while parent ~= "/" and not vim.uv.fs_stat(parent) do
		parent = vim.fs.dirname(parent)
	end
	local real = vim.uv.fs_realpath(parent)
	if real and real ~= parent then
		path = real .. path:sub(#parent + 1)
	end
	return path
end

-- Exposed for tests: scaffold without prompts. Returns path, file to open, after-hook.
function M.scaffold(path, template)
	local name = vim.fs.basename(path)
	vim.fn.mkdir(path, "p")
	local file, after = template.create(path, name)
	init_vcs(path)
	return path, file, after
end

-- opts.default_parent: directory prefilled in the prompt
-- opts.on_open(path, file, after): called with the project to open
function M.prompt(opts)
	vim.ui.input({
		prompt = "New project path: ",
		default = opts.default_parent .. "/",
		completion = "dir",
	}, function(input)
		if not input or vim.trim(input) == "" then
			return
		end
		local path = expand(input)
		if path == expand(opts.default_parent) or vim.fs.basename(path) == "" then
			return vim.notify("Add a project name to the path", vim.log.levels.WARN)
		end
		if vim.fn.filereadable(path) == 1 then
			return vim.notify("A file already exists at " .. path, vim.log.levels.ERROR)
		end
		if vim.fn.isdirectory(path) == 1 and not is_empty_dir(path) then
			if vim.fn.confirm(path .. " already exists and is not empty. Open it?", "&Open\n&Cancel", 2) == 1 then
				opts.on_open(path)
			end
			return
		end

		local choices = vim.tbl_filter(function(template)
			return not template.requires or vim.fn.executable(template.requires) == 1
		end, M.templates)
		local function create(template)
			local ok, result, file, after = pcall(M.scaffold, path, template)
			if not ok then
				return vim.notify("New project failed: " .. result, vim.log.levels.ERROR)
			end
			opts.on_open(result, file, after)
		end

		-- Telescope rather than vim.ui.select: the built-in numbered list leaves
		-- a hit-enter prompt behind once the project opens.
		local actions = require("telescope.actions")
		local action_state = require("telescope.actions.state")
		require("telescope.pickers")
			.new({ previewer = false, layout_config = { width = 0.6, height = 0.4 } }, {
				prompt_title = "Template · " .. vim.fn.fnamemodify(path, ":~"),
				finder = require("telescope.finders").new_table({
					results = choices,
					entry_maker = function(template)
						return {
							value = template,
							display = ("%-6s %s"):format(template.name, template.description),
							ordinal = template.name, -- "c" should find C, not "cargo" under Rust
						}
					end,
				}),
				sorter = require("telescope.config").values.generic_sorter({}),
				attach_mappings = function(prompt_bufnr)
					actions.select_default:replace(function()
						local entry = action_state.get_selected_entry()
						actions.close(prompt_bufnr)
						if entry then
							vim.schedule(function()
								create(entry.value)
							end)
						end
					end)
					return true
				end,
			})
			:find()
	end)
end

return M
