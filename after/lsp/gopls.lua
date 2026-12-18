return {
	cmd = { "gopls" },
	filetypes = { "go", "gomod", "gowork", "gotmpl" },
	root_markers = { "go.work", "go.mod", ".git" },
	settings = {
		gopls = {
			gofumpt = true,
			-- Template diagnostics, hover and definitions for these extensions.
			templateExtensions = { "tmpl", "gohtml", "gotmpl" },
			staticcheck = true,
			completeUnimported = true,
			analyses = { nilness = true, unusedparams = true, unusedwrite = true },
			hints = {
				assignVariableTypes = true,
				compositeLiteralFields = true,
				parameterNames = true,
			},
		},
	},
}
