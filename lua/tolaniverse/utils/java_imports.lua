-- Auto-import for intellij-server buffers, like IntelliJ's "add imports on the fly".
--
-- Completion already adds the import when you accept a class from the menu. A class name
-- typed out (or pasted) only gets a "Cannot resolve symbol" diagnostic whose fixes include
-- "Import class"; this applies that fix once the diagnostic arrives. A unique match is
-- imported straight away; an ambiguous one (List: java.util / java.awt / ...) opens the
-- server's "Class to Import" picker. Each symbol is tried once until its error goes away,
-- so cancelling the picker does not bring it back.
local M = {}

local group = vim.api.nvim_create_augroup("tolaniverse-java-imports", { clear = true })
local tried = {} ---@type table<integer, table<string, true>>
local busy = {} ---@type table<integer, boolean>

local function has_import_fix(d)
	local fixes = vim.tbl_get(d, "user_data", "lsp", "data", "fixes")
	for _, fix in ipairs(fixes or {}) do
		if fix.name == "Import class" then
			return true
		end
	end
	return false
end

local function import_next(bufnr)
	if busy[bufnr] or vim.api.nvim_get_mode().mode:sub(1, 1) == "i" then
		return
	end
	local client = vim.lsp.get_clients({ bufnr = bufnr, name = "intellij" })[1]
	if not client then
		return
	end

	local seen, buf_tried = {}, tried[bufnr] or {}
	tried[bufnr] = buf_tried
	local target
	for _, d in ipairs(vim.diagnostic.get(bufnr)) do
		seen[d.message] = true
		if not target and not buf_tried[d.message] and has_import_fix(d) then
			target = d
		end
	end
	-- Forget symbols whose error is gone, so typing them again imports again.
	for msg in pairs(buf_tried) do
		if not seen[msg] then
			buf_tried[msg] = nil
		end
	end
	if not target then
		return
	end

	buf_tried[target.message] = true
	busy[bufnr] = true
	local lsp_diag = target.user_data.lsp
	client:request("textDocument/codeAction", {
		textDocument = { uri = vim.uri_from_bufnr(bufnr) },
		range = lsp_diag.range,
		context = { diagnostics = { lsp_diag }, only = { "quickfix" } },
	}, function(_, actions)
		busy[bufnr] = false
		for _, action in ipairs(actions or {}) do
			if action.title == "Import class" and action.command then
				client:exec_cmd(action.command, { bufnr = bufnr })
				return
			end
		end
	end, bufnr)
end

function M.setup()
	vim.api.nvim_create_autocmd("DiagnosticChanged", {
		group = group,
		pattern = { "*.java", "*.kt" },
		callback = function(args)
			import_next(args.buf)
		end,
	})
	-- Diagnostics for what was just typed may already be in when insert mode ends.
	vim.api.nvim_create_autocmd("InsertLeave", {
		group = group,
		pattern = { "*.java", "*.kt" },
		callback = function(args)
			import_next(args.buf)
		end,
	})
	vim.api.nvim_create_autocmd("BufWipeout", {
		group = group,
		callback = function(args)
			tried[args.buf], busy[args.buf] = nil, nil
		end,
	})
end

return M
