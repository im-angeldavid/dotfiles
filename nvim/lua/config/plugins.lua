-- Plugins installed with Neovim's built-in package manager (0.12+).
if vim.pack then
  local ok, err = pcall(vim.pack.add, {
    "https://github.com/nvim-tree/nvim-web-devicons",
    "https://github.com/neovim/nvim-lspconfig",
    "https://github.com/mason-org/mason.nvim",
    "https://github.com/mason-org/mason-lspconfig.nvim",
  })
  if not ok then
    vim.notify("Failed to install plugins: " .. tostring(err), vim.log.levels.WARN)
  end
end
