local M = {}

local modes = {
	n = { "NORMAL", "TolaniverseModeNormal" },
	no = { "OPERATOR", "TolaniverseModeNormal" },
	i = { "INSERT", "TolaniverseModeInsert" },
	ic = { "INSERT", "TolaniverseModeInsert" },
	v = { "VISUAL", "TolaniverseModeVisual" },
	V = { "V-LINE", "TolaniverseModeVisual" },
	["\22"] = { "V-BLOCK", "TolaniverseModeVisual" },
	R = { "REPLACE", "TolaniverseModeReplace" },
	Rv = { "V-REPLACE", "TolaniverseModeReplace" },
	c = { "COMMAND", "TolaniverseModeCommand" },
	cv = { "EX", "TolaniverseModeCommand" },
	ce = { "EX", "TolaniverseModeCommand" },
	s = { "SELECT", "TolaniverseModeVisual" },
	S = { "S-LINE", "TolaniverseModeVisual" },
	t = { "TERMINAL", "TolaniverseModeCommand" },
}

local function escape(value)
	return value:gsub("%%", "%%%%")
end

local function statusline_buffer()
	local winid = tonumber(vim.g.statusline_winid)
	if winid and vim.api.nvim_win_is_valid(winid) then
		return vim.api.nvim_win_get_buf(winid)
	end
	return vim.api.nvim_get_current_buf()
end

local function diagnostic_section(bufnr)
	local sections = {}
	local severities = {
		{ vim.diagnostic.severity.ERROR, "E", "DiagnosticError" },
		{ vim.diagnostic.severity.WARN, "W", "DiagnosticWarn" },
		{ vim.diagnostic.severity.INFO, "I", "DiagnosticInfo" },
		{ vim.diagnostic.severity.HINT, "H", "DiagnosticHint" },
	}

	for _, item in ipairs(severities) do
		local lines = {}
		local seen = {}

		for _, diagnostic in ipairs(vim.diagnostic.get(bufnr, { severity = item[1] })) do
			local line = diagnostic.lnum + 1
			if not seen[line] then
				seen[line] = true
				table.insert(lines, line)
			end
		end

		table.sort(lines)
		if #lines > 0 then
			local displayed = {}
			for index = 1, math.min(#lines, 3) do
				table.insert(displayed, lines[index])
			end
			local remaining = #lines > 3 and ("+%d"):format(#lines - 3) or ""
			table.insert(
				sections,
				("%%#%s#%s:%s%s"):format(item[3], item[2], table.concat(displayed, ","), remaining)
			)
		end
	end

	return table.concat(sections, " ")
end

local function lsp_section(bufnr)
	local names = {}
	for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
		table.insert(names, client.name)
	end
	table.sort(names)

	if #names == 0 then
		return ""
	end
	return "%#TolaniverseStatusMuted# LSP " .. escape(table.concat(names, ",")) .. " "
end

function M.statusline()
	local bufnr = statusline_buffer()
	local mode = modes[vim.api.nvim_get_mode().mode] or { "NORMAL", "TolaniverseModeNormal" }
	local diagnostics = diagnostic_section(bufnr)
	local lsp = lsp_section(bufnr)

	local left = ("%%#%s# %s "):format(mode[2], mode[1])
		.. "%#TolaniverseStatusFile# %f %m%r "
	if diagnostics ~= "" then
		left = left .. " " .. diagnostics .. " "
	end

	return left
		.. "%#TolaniverseStatusBase#%="
		.. lsp
		.. "%#TolaniverseStatusMuted# %Y  %l:%c  %p%% "
end

function M.tabline()
	local current = vim.api.nvim_get_current_buf()
	local line = {}

	for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
		if vim.bo[bufnr].buflisted then
			local name = vim.api.nvim_buf_get_name(bufnr)
			name = name == "" and "[No Name]" or vim.fn.fnamemodify(name, ":t")
			local modified = vim.bo[bufnr].modified and " ●" or ""
			local group = bufnr == current and "TolaniverseTabActive" or "TolaniverseTabInactive"
			table.insert(
				line,
				("%%#%s#%%%d@v:lua.TolaniverseTablineSelect@ %s%s %%X"):format(
					group,
					bufnr,
					escape(name),
					modified
				)
			)
		end
	end

	table.insert(line, "%#TolaniverseTabFill#%=")
	return table.concat(line)
end

_G.TolaniverseTablineSelect = function(bufnr)
	if vim.api.nvim_buf_is_valid(bufnr) then
		vim.api.nvim_set_current_buf(bufnr)
	end
end

vim.opt.laststatus = 3
vim.opt.showtabline = 2
vim.opt.statusline = "%!v:lua.require'tolaniverse.config.ui'.statusline()"
vim.opt.tabline = "%!v:lua.require'tolaniverse.config.ui'.tabline()"

return M
