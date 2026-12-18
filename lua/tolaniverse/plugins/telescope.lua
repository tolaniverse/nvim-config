vim.cmd.packadd("plenary.nvim")
vim.cmd.packadd("telescope.nvim")

local telescope = require("telescope")
local actions = require("telescope.actions")
local builtin = require("telescope.builtin")

telescope.setup({
	defaults = {
		prompt_prefix = " ❯ ",
		selection_caret = "▸ ",
		entry_prefix = "  ",
		sorting_strategy = "ascending",
		layout_strategy = "horizontal",
		layout_config = {
			prompt_position = "top",
			width = 0.87,
			height = 0.8,
			preview_width = 0.55,
		},
		borderchars = { "─", "│", "─", "│", "╭", "╮", "╯", "╰" },
		path_display = { "truncate" },
		file_ignore_patterns = { "^%.git/", "^%.jj/", "/node_modules/" },
		mappings = {
			i = {
				["<C-j>"] = actions.move_selection_next,
				["<C-k>"] = actions.move_selection_previous,
				["<Esc>"] = actions.close,
			},
		},
	},
	pickers = {
		find_files = {
			find_command = { "fd", "--type", "f", "--hidden", "--exclude", ".git", "--exclude", ".jj" },
		},
		live_grep = {
			additional_args = { "--hidden", "--glob", "!.git", "--glob", "!.jj" },
		},
		buffers = {
			sort_mru = true,
			ignore_current_buffer = true,
		},
	},
})

local map = vim.keymap.set
map("n", "<leader>ff", builtin.find_files, { desc = "Find file" })
map("n", "<leader>fg", builtin.live_grep, { desc = "Grep project" })
map("n", "<leader>fw", builtin.grep_string, { desc = "Grep word under cursor" })
map("n", "<leader>fb", builtin.buffers, { desc = "Find buffer" })
map("n", "<leader>fr", builtin.oldfiles, { desc = "Recent files" })
map("n", "<leader>fh", builtin.help_tags, { desc = "Help tags" })
map("n", "<leader>fd", builtin.diagnostics, { desc = "Diagnostics" })
map("n", "<leader>fs", builtin.lsp_document_symbols, { desc = "Document symbols" })
map("n", "<leader>f/", builtin.current_buffer_fuzzy_find, { desc = "Search buffer" })
map("n", "<leader>fk", builtin.keymaps, { desc = "Keymaps" })
