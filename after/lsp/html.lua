-- vscode-html-language-server (brew install vscode-langservers-extracted):
-- tags, attributes, embedded CSS/JS, formatting. htmx-lsp layers hx-* on top.
return {
	cmd = { "vscode-html-language-server", "--stdio" },
	filetypes = { "html", "templ", "gotmpl" },
	-- The server only treats "html" documents as HTML.
	get_language_id = function(_, ft)
		return ft == "gotmpl" and "html" or ft
	end,
	root_markers = { "package.json", ".git" },
	init_options = {
		provideFormatter = true,
		embeddedLanguages = { css = true, javascript = true },
		configurationSection = { "html", "css", "javascript" },
	},
}
