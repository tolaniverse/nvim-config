-- Go html/template: reuse HTML ftplugin, Go-template comments.
vim.cmd("runtime! ftplugin/html.vim ftplugin/html.lua")
vim.bo.commentstring = "{{/* %s */}}"
