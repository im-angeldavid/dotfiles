local opt = vim.opt

-- Show absolute line numbers in the gutter.
opt.number = true

-- Enable 24-bit color for icon and colorscheme highlights.
opt.termguicolors = true

-- Enable regex syntax highlighting as a fallback for filetypes without
-- tree-sitter parsers. Do it after startup so filetype detection doesn't run
-- before the first buffer is loaded (tree-sitter ftplugins fail otherwise).
vim.api.nvim_create_autocmd("VimEnter", {
  callback = function()
    vim.cmd("syntax enable")
  end,
})
