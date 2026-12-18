require("tolaniverse.config")
require("tolaniverse.plugins")
-- Routine language support, when that checkout exists on this machine.
local routine = "/Volumes/CloudcrafterStore/proj/opensource/routine language/editors/nvim"
if vim.uv.fs_stat(routine) then
	vim.opt.rtp:append(routine)
end
