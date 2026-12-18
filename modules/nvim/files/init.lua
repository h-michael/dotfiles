-- No external providers: plugins here are Lua only. Set before
-- lazy.nvim loads anything that might probe for them.
vim.g.loaded_python_provider = 0
vim.g.loaded_python3_provider = 0
vim.g.loaded_node_provider = 0
vim.g.loaded_ruby_provider = 0
vim.g.loaded_perl_provider = 0

local is_vs_code = vim.g.vscode

if not is_vs_code then
	require("config.lazy")
end

require("option")
require("keymap")
require("vim_extension")
require("autocmd")
