local M = {}

local function organize_imports(bufnr, client)
	if not client:supports_method("textDocument/codeAction") then
		return
	end

	local params = {
		textDocument = vim.lsp.util.make_text_document_params(bufnr),
		range = {
			start = { line = 0, character = 0 },
			["end"] = { line = 0, character = 0 },
		},
		context = { only = { "source.organizeImports" }, diagnostics = {} },
	}
	local response = client:request_sync("textDocument/codeAction", params, 3000, bufnr)

	for _, action in ipairs(response and response.result or {}) do
		if action.edit then
			vim.lsp.util.apply_workspace_edit(action.edit, client.offset_encoding)
		end

		local command = type(action.command) == "table" and action.command
			or type(action.command) == "string" and action
		if command then
			client:exec_cmd(command, { bufnr = bufnr })
		end
	end
end

function M.cleanup_before_save(bufnr, client)
	if not vim.lsp.buf_is_attached(bufnr, client.id) then
		return
	end

	organize_imports(bufnr, client)

	if client:supports_method("textDocument/formatting") then
		vim.lsp.buf.format({ bufnr = bufnr, id = client.id, timeout_ms = 3000 })
	end
end

return M
