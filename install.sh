#!/usr/bin/env bash
# Installs this config's plugins as native packages (no plugin manager), each pinned to
# the version this config was last used with. Safe to run again: it moves every plugin
# to its pinned version. To update a plugin, check out the new version in its folder
# and change its line below.
#
#   git clone https://github.com/tolaniverse/nvim-config ~/.config/nvim
#   ~/.config/nvim/install.sh
set -euo pipefail

dest="${XDG_DATA_HOME:-$HOME/.local/share}/nvim/site/pack/lean/start"
mkdir -p "$dest"

# name  repository  version (tag or commit)
plugins=(
	"bento.nvim         https://github.com/serhez/bento.nvim            v2.0.0"
	"blink.cmp          https://github.com/saghen/blink.cmp             v1.10.2"
	"catppuccin.nvim    https://github.com/catppuccin/nvim              edefef779ab08ce1a4a404713e3012b0d202bd35"
	"cinnamon.nvim      https://github.com/declancm/cinnamon.nvim       v1.2.5"
	"inkpair.nvim       https://github.com/tolaniverse/inkpair.nvim     daca8d3790a1f9f9abf8866729db3866ea7563af"
	"intellij-lsp.nvim  https://github.com/JetBrains/intellij-lsp.nvim  4b10f7a9e2f81476dcd3af05bd5a06334eee0497"
	"nvim-dap           https://github.com/mfussenegger/nvim-dap        844fb68fb8716fb85e68e133668f4f195ac7aa5f"
	"plenary.nvim       https://github.com/nvim-lua/plenary.nvim        74b06c6c75e4eeb3108ec01852001636d85a932b"
	"smear-cursor.nvim  https://github.com/sphamba/smear-cursor.nvim    v0.6.2"
	"telescope.nvim     https://github.com/nvim-telescope/telescope.nvim 1e1bab730218eaf97fce743be3f56e51075928ac"
)

for entry in "${plugins[@]}"; do
	read -r name url ref <<<"$entry"
	dir="$dest/$name"
	if [ -L "$dir" ]; then
		echo "skip  $name (symlink to $(readlink "$dir"))"
		continue
	fi
	if [ ! -d "$dir/.git" ]; then
		echo "clone $name"
		git clone --quiet --filter=blob:none "$url" "$dir"
	fi
	git -C "$dir" fetch --quiet --tags origin
	git -C "$dir" -c advice.detachedHead=false checkout --quiet "$ref"
	echo "ok    $name @ $ref"
done

# blink.cmp downloads its prebuilt fuzzy matcher on the first start of Neovim.
echo
echo "Done. Also install the language servers you use (see README.md), then run nvim."
