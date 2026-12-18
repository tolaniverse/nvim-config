vim.cmd.packadd("bento.nvim")

require("bento").setup({})

local bento = require("bento.api")
bento.register_expand_key(";")
bento.register_last_buffer_key(";")
bento.register_collapse_key("<Esc>")
bento.register_prev_page_key("[")
bento.register_next_page_key("]")
bento.register_action("open", {
	key = "<CR>",
	action = bento.actions.open,
	hl = "DiagnosticVirtualTextHint",
})
bento.register_action("delete", {
	key = "<BS>",
	action = bento.actions.delete,
	hl = "DiagnosticVirtualTextError",
})
bento.register_action("vsplit", {
	key = "|",
	action = bento.actions.vsplit,
	hl = "DiagnosticVirtualTextInfo",
})
bento.register_action("split", {
	key = "_",
	action = bento.actions.split,
	hl = "DiagnosticVirtualTextInfo",
})
bento.register_action("lock", {
	key = "*",
	action = bento.actions.lock,
	hl = "DiagnosticVirtualTextWarn",
})
bento.set_default_action("open")
