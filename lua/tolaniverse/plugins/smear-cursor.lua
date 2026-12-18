vim.cmd.packadd("smear-cursor.nvim")

require("smear_cursor").setup({
	cursor_color = "none",
	hide_target_hack = true,
	smear_between_buffers = true,
	smear_between_neighbor_lines = true,
	scroll_buffer_space = true,
	smear_insert_mode = true,
})
