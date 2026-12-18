return {
	cmd = { "typescript-language-server", "--stdio" },
	filetypes = {
		"javascript",
		"javascriptreact",
		"typescript",
		"typescriptreact",
	},
	root_markers = { "tsconfig.json", "jsconfig.json", "package.json", ".git" },
	settings = {
		javascript = {
			preferences = {
				includeCompletionsForModuleExports = true,
				includeCompletionsWithInsertText = true,
			},
		},
		typescript = {
			preferences = {
				includeCompletionsForModuleExports = true,
				includeCompletionsWithInsertText = true,
			},
		},
	},
}
