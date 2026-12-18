-- Set the leader before loading plugins so their mappings pick it up.
vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- Entry point for the Neovim configuration.
require("config.plugins")
require("config.options")
require("config.keymaps")
require("config.lsp")
require("config.explorer")
