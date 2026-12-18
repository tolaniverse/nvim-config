local c = require("tolaniverse.utils.c")

vim.bo.commentstring = "// %s"
c.set_makeprg(0)

local function map(lhs, rhs, desc)
	vim.keymap.set("n", lhs, rhs, { buffer = true, desc = desc })
end

map("<leader>ch", c.switch_source_header, "Switch header/source")
map("<leader>cm", c.build, "Build (quickfix on errors)")
map("<leader>cx", c.run, "Build and run")
map("]q", "<cmd>cnext<cr>", "Next build error")
map("[q", "<cmd>cprevious<cr>", "Previous build error")
