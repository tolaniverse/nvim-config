-- Completion menu for every language server (github.com/saghen/blink.cmp).
-- Pinned to a release tag so its prebuilt Rust fuzzy matcher downloads; update with
-- `git fetch --tags && git checkout <tag>` in pack/lean/start/blink.cmp.
vim.cmd.packadd("blink.cmp")

require("blink.cmp").setup({
	-- <C-y> accept, <C-n>/<C-p> move, <C-space> open/docs, <C-e> close, <C-k> signature.
	-- <Tab> also accepts (the first item when none is selected); otherwise it jumps to
	-- the next snippet field, else inserts a tab.
	keymap = {
		preset = "default",
		["<Tab>"] = { "select_and_accept", "snippet_forward", "fallback" },
		["<S-Tab>"] = { "snippet_backward", "fallback" },
	},
	completion = {
		-- Auto-insert brackets after functions and methods.
		accept = { auto_brackets = { enabled = true } },
		menu = {
			draw = {
				columns = { { "kind_icon" }, { "label", "label_description", gap = 1 }, { "kind" } },
			},
		},
		documentation = { auto_show = true, auto_show_delay_ms = 200 },
		ghost_text = { enabled = true },
	},
	signature = { enabled = true },
	sources = { default = { "lsp", "path", "snippets", "buffer" } },
	fuzzy = { implementation = "prefer_rust_with_warning" },
})
