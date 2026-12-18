vim.cmd.packadd("cinnamon.nvim")

require("cinnamon").setup({
	keymaps = { basic = true, extra = false },
	options = {
		mode = "cursor",
		delay = 5,
		max_delta = { line = false, column = false, time = 300 },
	},
})
