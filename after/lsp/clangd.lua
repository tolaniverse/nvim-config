return {
	cmd = {
		"clangd",
		"--background-index",
		"--clang-tidy",
		"--completion-style=detailed",
		"--header-insertion=iwyu",
		"--function-arg-placeholders=false",
		-- Used only when no .clang-format exists. clangd 17 accepts preset names only
		-- (inline YAML is ignored); WebKit = 4-wide indents. :CSetup writes a
		-- .clang-format with tabs to match options.lua.
		"--fallback-style=WebKit",
	},
	filetypes = { "c", "cpp", "objc", "objcpp", "cuda", "proto" },
	root_markers = { "compile_commands.json", "compile_flags.txt", ".clangd", ".git" },
}
