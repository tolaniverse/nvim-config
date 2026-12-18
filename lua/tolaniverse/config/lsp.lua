vim.lsp.enable({ "gopls", "ols", "rust_analyzer", "lua_ls", "ts_ls", "clangd", "html", "htmx" })

-- Go html/template files: HTML + {{ }} actions (syntax/gotmpl.vim).
-- Attaches gopls, html and htmx LSPs.
vim.filetype.add({
	extension = { gohtml = "gotmpl", tmpl = "gotmpl", gotmpl = "gotmpl" },
	pattern = { [".*%.go%.html"] = "gotmpl", [".*%.html%.tmpl"] = "gotmpl" },
})

-- C: `.h` headers are C unless C++ sources are next to them (Neovim defaults to cpp).
vim.filetype.add({
	extension = {
		h = function(path)
			return require("tolaniverse.utils.c").header_filetype(path)
		end,
	},
})

vim.api.nvim_create_user_command("CSetup", function()
	require("tolaniverse.utils.c").setup_project()
end, { desc = "Give clangd this C project's flags (compile_commands.json or compile_flags.txt)" })
