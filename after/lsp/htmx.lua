-- htmx-lsp (cargo install htmx-lsp): completion + hover docs for hx-* attributes.
return {
	cmd = { "htmx-lsp" },
	filetypes = { "html", "templ", "gotmpl", "htmldjango", "jinja" },
	root_markers = { ".git" },
	single_file_support = true,
}
