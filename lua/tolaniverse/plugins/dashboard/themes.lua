-- ASCII themes for the startup dashboard.
--
-- A theme is { name, description, art, footer }:
--   art    - lines drawn above the title (decoration)
--   footer - optional lines drawn below the title
-- The "tolaniverse" title itself is rendered from the font below so every
-- theme shares it. Add a theme by appending to M.list; it shows up in the
-- "Change Theme" picker automatically.

local M = {}

-- Three-row box-drawing font (lowercase letters used by the title).
local font = {
	t = { "╺┳╸", " ┃ ", " ╹ " },
	o = { "┏━┓", "┃ ┃", "┗━┛" },
	l = { "╻  ", "┃  ", "┗━╸" },
	a = { "┏━┓", "┣━┫", "╹ ╹" },
	n = { "┏┓╻", "┃┗┫", "╹ ╹" },
	i = { "╻", "┃", "╹" },
	v = { "╻ ╻", "┃┏┛", "┗┛ " },
	e = { "┏━╸", "┣╸ ", "┗━╸" },
	r = { "┏━┓", "┣┳┛", "╹┗╸" },
	s = { "┏━┓", "┗━┓", "┗━┛" },
	[" "] = { "  ", "  ", "  " },
}

function M.title(text)
	local rows = { {}, {}, {} }
	for char in text:lower():gmatch(".") do
		local glyph = font[char] or font[" "]
		for row = 1, 3 do
			table.insert(rows[row], glyph[row])
		end
	end
	return {
		table.concat(rows[1], " "),
		table.concat(rows[2], " "),
		table.concat(rows[3], " "),
	}
end

M.list = {
	{
		name = "cosmos",
		description = "Diamonds, stars, and a crescent moon",
		art = {
			[[                                              _..._    ]],
			[[     ◇                  ✦                   .'   .::.  ]],
			[[         ◇                       ·         :    ::::: ]],
			[[                  ·                        :    ::::: ]],
			[[   ✦                         ·             `.   '::'  ]],
			[[                                             `-...-'   ]],
		},
		footer = {
			[[ ◇                  ·                ✦                 ]],
		},
	},
	{
		name = "minimal",
		description = "Just the name",
		art = {},
		footer = {},
	},
	{
		name = "orbit",
		description = "A ringed planet drifting past",
		art = {
			[[     ·            ✦              .-~~~-.          ·    ]],
			[[            ·             .- ~ ~-(       )_ _         ]],
			[[   ✦                     /                    ~ -.    ]],
			[[                        |    ◇           ·        ',  ]],
			[[         ·               \                         .' ]],
			[[                           ~- ._ ,. ,.,.,., ,.. -~     ]],
			[[                                  '       '            ]],
		},
		footer = {},
	},
	{
		name = "peaks",
		description = "Mountains under a night sky",
		art = {
			[[        ✦          ·              ·         ✦         ]],
			[[   ·          /\          ·            /\        ·    ]],
			[[             /  \    /\               /  \  /\        ]],
			[[        /\  /    \  /  \     /\      /    \/  \       ]],
			[[       /  \/      \/    \   /  \    /          \  /\  ]],
			[[      /    \       \     \_/    \__/            \/  \ ]],
		},
		footer = {},
	},
	{
		name = "terminal",
		description = "A blinking prompt",
		art = {
			[[ ╭───────────────────────────╮ ]],
			[[ │ ● ● ●                     │ ]],
			[[ │ ~ ❯ nvim .                │ ]],
			[[ │ ~ ❯ █                     │ ]],
			[[ ╰───────────────────────────╯ ]],
		},
		footer = {},
	},
}

function M.get(name)
	for _, theme in ipairs(M.list) do
		if theme.name == name then
			return theme
		end
	end
	return M.list[1]
end

return M
