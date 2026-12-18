-- Inkpair: markdown notes edited live with agents (~/Documents/opensource/inkpair,
-- linked into pack/lean/start/inkpair.nvim). Notes folder = Obsidian vault "Personal"
-- (set with `inkpair setup --obsidian-vault Personal`).
require("inkpair").setup({
	-- The tolaniverse dashboard owns startup; open Inkpair's start screen with <leader>ll.
	start_screen = false,
})

local map = function(lhs, cmd, desc)
	vim.keymap.set("n", lhs, "<cmd>Inkpair " .. cmd .. "<cr>", { desc = "Inkpair: " .. desc })
end
map("<leader>ll", "start", "start screen")
map("<leader>ln", "new", "new note")
map("<leader>lf", "find", "find note")
map("<leader>ls", "search", "search notes")
map("<leader>lp", "spec", "open project spec")
map("<leader>lv", "preview", "toggle preview")
map("<leader>la", "attach", "sync this markdown file")
map("<leader>lr", "proposals", "review agent proposals")
