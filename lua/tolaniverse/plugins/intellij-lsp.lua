-- Java & Kotlin via JetBrains' intellij-server (github.com/JetBrains/intellij-lsp.nvim).
-- Loaded at startup on purpose: `nvim` in a Maven/Gradle project starts the import
-- before any file is open. First start downloads the server and asks for region,
-- EULA and usage statistics; `:IntellijLspLicense` handles the trial/license.
vim.cmd.packadd("nvim-dap")
vim.cmd.packadd("intellij-lsp.nvim")

require("intellij-lsp").setup({
	-- JDK for projects that don't configure their own (SDKMAN's `current`).
	default_sdk = vim.env.JAVA_HOME or vim.fn.expand("~/.sdkman/candidates/java/current"),
	-- Keep Catppuccin and the existing 'completeopt'.
	colorscheme = false,
	completeopt = false,
	-- blink.cmp owns the completion menu (and <C-y> accepts); the plugin's
	-- built-in popup would open a second menu on top of it.
	autotrigger = false,
	word_triggers = false,
	enter_accepts_completion = false,
	-- blink.cmp shows signature help too.
	signature_help = false,
	-- Default <leader> maps clash with <leader>w (write) and <leader>bd;
	-- move them under <leader>i: <leader>irr run, <leader>ib breakpoint, ...
	keymaps = { prefix = "<leader>i" },
})

-- Import typed-out class names automatically (utils/java_imports.lua).
require("tolaniverse.utils.java_imports").setup()
