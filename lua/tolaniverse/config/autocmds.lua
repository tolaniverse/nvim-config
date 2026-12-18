local lsp = require("tolaniverse.utils.lsp")

local attach_group = vim.api.nvim_create_augroup("tolaniverse-lsp", { clear = true })
local save_group = vim.api.nvim_create_augroup("tolaniverse-lsp-save", { clear = true })

vim.api.nvim_create_autocmd("LspAttach", {
	group = attach_group,
	callback = function(args)
		local client = assert(vim.lsp.get_client_by_id(args.data.client_id))
		local function map(lhs, rhs, desc)
			vim.keymap.set("n", lhs, rhs, { buffer = args.buf, desc = desc })
		end

		map("gd", vim.lsp.buf.definition, "Definition")
		map("gr", vim.lsp.buf.references, "References")
		map("K", vim.lsp.buf.hover, "Hover")
		map("<leader>rn", vim.lsp.buf.rename, "Rename")
		map("<leader>ca", vim.lsp.buf.code_action, "Code action")
		map("<leader>cf", function()
			vim.lsp.buf.format({ bufnr = args.buf, async = false })
		end, "Format")

		-- Completion menu: blink.cmp (plugins/blink.lua).

		vim.api.nvim_clear_autocmds({ group = save_group, buffer = args.buf })
		vim.api.nvim_create_autocmd("BufWritePre", {
			group = save_group,
			buffer = args.buf,
			callback = function()
				-- Several servers can share a buffer (html + htmx): run every one.
				for _, c in ipairs(vim.lsp.get_clients({ bufnr = args.buf })) do
					lsp.cleanup_before_save(args.buf, c)
				end
			end,
			desc = "Organize imports and format before saving",
		})
	end,
})
