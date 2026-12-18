# Lean Neovim

A deliberately boring Neovim setup for Go, Odin, Rust, Lua,
TypeScript/JavaScript, and C/C++, plus a focused IDE interface.

- Native LSP and completion via `gopls`, `ols`, `rust-analyzer`,
  `lua-language-server`, `typescript-language-server`, and `clangd`
- Native formatting, diagnostics, and netrw (`<Space>e`)
- Telescope fuzzy finding (`<Space>ff` files, `<Space>fg` grep, `<Space>fb`
  buffers, `<Space>fr` recent files, `<Space>fp` projects)
- Startup dashboard (`:Dashboard` / `<Space>h`): themed ASCII header, actions,
  and recent project directories. `nvim <dir>` opens the dashboard plus file
  search instead of netrw. Themes live in
  `lua/tolaniverse/plugins/dashboard/themes.lua`; switch with `t` on the
  dashboard or `<Space>ft`.
- New project (`n` on the dashboard, `:NewProject`, `<Space>np`): type any
  path (folders are created), pick a template (Empty, Go, C, Rust), and it
  opens with a colocated jj + git repo and a `main` bookmark. The prompt
  starts in the last parent you used (first time:
  `/Volumes/CloudcrafterStore/proj`). An existing non-empty folder is offered
  for opening instead.
- Bento buffer switcher on `;`
- Cinnamon smooth scrolling on standard paging/search motions
- Smear Cursor animation in normal and insert mode
- Catppuccin Macchiato with native buffer tabs and a compact statusline
- Jujutsu workflow graph for `main`, `dev`, `feat/*`, `bugfix/*`, and
  `experiment/*` bookmarks
- Modular configuration under `lua/tolaniverse/`, with per-language settings in
  `after/lsp/`

Completion is blink.cmp (`lua/tolaniverse/plugins/blink.lua`): menu while typing, docs popup,
signature help and ghost text. `<C-y>` accepts, `<C-n>`/`<C-p>` move, `<C-space>` opens it or toggles
docs, `<C-e>` closes, `<C-k>` shows the signature. Run `:checkhealth vim.lsp` if a language
server does not attach.

## Install on a new machine

Needs Neovim 0.11+, git, and macOS or Linux.

```sh
git clone https://github.com/tolaniverse/nvim-config ~/.config/nvim
~/.config/nvim/install.sh   # plugins, pinned, into ~/.local/share/nvim/site/pack/lean/start
```

Then install the tools for the languages you use (Homebrew names):

```sh
brew install ripgrep fd jj gopls rust-analyzer lua-language-server llvm   # llvm: clangd
npm i -g typescript typescript-language-server vscode-langservers-extracted   # ts_ls, html
cargo install htmx-lsp
```

`ols` (Odin) is built from source. Java and Kotlin need only a JDK (SDKMAN's `current`
or `JAVA_HOME`): the IntelliJ server downloads itself on the first start.
`/Volumes/CloudcrafterStore/proj` in `lua/tolaniverse/plugins/dashboard/init.lua` is where the
dashboard looks for projects; change it if that drive is not on this machine.

## Configuration layout

```text
.
├── after/lsp/               # Per-language LSP configurations
├── lua/tolaniverse/
│   ├── config/              # Options, keymaps, diagnostics, UI, and autocommands
│   ├── plugins/             # Native packages and Catppuccin theme
│   └── utils/               # Shared helpers
├── init.lua                 # Entry point
└── README.md
```

## Go

Open a `.go` file inside a Go module (`go.mod`) or workspace (`go.work`).
`gopls` provides completion, diagnostics (including Staticcheck), navigation,
rename, and code actions. Saving a Go file organizes imports (adds missing
imports and removes unused ones) and formats with gofumpt through `gopls`.

The other configured language servers also organize imports when supported and
format before saving. Selecting an auto-import completion adds its required Go,
Rust, TypeScript/JavaScript, or C/C++ import/include automatically.

| Key | Action |
| --- | --- |
| `gd` / `gr` | Definition / references |
| `K` | Documentation |
| `<Space>rn` / `<Space>ca` | Rename / code action |
| `<Space>cf` | Format now |
| `<C-x><C-o>` / `<C-y>` | Request completion / accept suggestion |

## C

`clangd` (Apple clangd 17 from the swiftly toolchain) gives completion,
diagnostics, clang-tidy, and include insertion. `.h` files open as C unless C++
sources sit beside them.

Run `:CSetup` once per project so clangd sees your include paths and flags:

| Project has | `:CSetup` does |
| --- | --- |
| `CMakeLists.txt` | Configures `build/` with `compile_commands.json` and links it to the root |
| `Makefile` | `bear -- make` if `bear` is installed, else `compile_flags.txt` |
| neither | Writes `compile_flags.txt` (`-std=c17 -Wall -Wextra -Wpedantic -I<header dirs>`) |

It also writes a `.clang-format` (tabs, width 4) if the project has none.
Without one, formatting falls back to the `WebKit` preset.

| Key | Action |
| --- | --- |
| `<Space>ch` | Switch header/source |
| `<Space>cm` | Build with `:make`; errors open in quickfix |
| `<Space>cx` | Build and run in a terminal split |
| `]q` / `[q` | Next / previous build error |

Without CMake or Make, `<Space>cm` compiles every `.c` file in the buffer's
folder into `build/<name>`.

## Jujutsu graph

Run `:JjGraph` or press `<Space>jg` inside a Jujutsu repository. The centered
modal groups bookmarks according to the workflow, flags names outside the
pattern, and draws the revision graph. Press `r` in the modal to refresh or `q`
to close it. `:JjGraph <revset>` opens a custom revision set.

## Containers sidebar

`:Containers` / `<Space>cc` toggles a right-hand sidebar for Apple's
`container` CLI. It refreshes every 5 s while open. A coloured dot shows state:
green running, red stopped, yellow starting/stopping.

Sections: project Dockerfiles/Containerfiles (auto-detected under the project
root, 4 levels deep, skipping `node_modules`, `vendor`, `target`, …),
containers, images, machines (VMs), clusters (only when the `container
cluster` plugin is installed), and Kubernetes contexts from `kubectl`.

| Key | Action |
| --- | --- |
| `<CR>` | Logs (container), shell (machine), run (image), edit (Dockerfile), use-context (cluster/context) |
| `s` / `d` | Start/stop, delete (asks first) |
| `x` / `i` | Exec shell / inspect JSON (or nodes+pods for clusters) |
| `p` | Watch pods for a cluster or context |
| `b` / `c` | Build Dockerfile / create machine or cluster |
| `S` | `container system start` |
| `<Tab>` `r` `q` `?` | Collapse section, refresh, close, help |

`<Space>cb` / `:ContainerBuild` builds a project Dockerfile from anywhere.
Opening a project with Dockerfiles shows a one-time notice.

Go 1.26.2 is installed. `~/.local/bin/gopls` is pinned to v0.23.0 and takes
precedence over the older Homebrew copy on `PATH`. Restart Neovim after updating
the server or configuration. No Go-specific plugin or plugin manager is needed.

## Java & Kotlin

JetBrains' `intellij-server` via [intellij-lsp.nvim](https://github.com/JetBrains/intellij-lsp.nvim)
(pre-alpha; `pack/lean/start/intellij-lsp.nvim` + `nvim-dap`). Run `nvim` in a Maven, Gradle,
Bazel or JPS project. The first start downloads the server and asks for region, EULA and
statistics. After a 30-day trial it needs an IntelliJ IDEA Ultimate license (`:IntellijLspLicense`).
Uses about 2 GB of RAM. Check with `:checkhealth intellij-lsp`.

Its maps live under `<leader>i` (`<leader>irr` run main, `<leader>irt` run test, `<leader>ib`
breakpoint, `<leader>its` subtypes, `<leader>ici` incoming calls, `<leader>iws` symbols).
`grr`, `gra`, `K`, `CTRL-]` work as usual. Class names you type out (`Users`, `@Data`, `List`) are
imported automatically once the server flags them (`lua/tolaniverse/utils/java_imports.lua`); an
ambiguous name opens a "Class to Import" picker.
