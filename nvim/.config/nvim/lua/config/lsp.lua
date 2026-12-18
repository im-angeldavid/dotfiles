-- Language servers: Mason installs/updates them; Neovim's built-in
-- vim.lsp.config / vim.lsp.enable provide the client configuration.
local servers = {
  "lua_ls", -- Lua
  "pyright", -- Python
  "ts_ls", -- JavaScript / TypeScript / JSX / TSX
  "html", -- HTML
  "cssls", -- CSS / SCSS / Less
  "clangd", -- C / C++
  "rust_analyzer", -- Rust
  "jdtls", -- Java
}

require("mason").setup()

require("mason-lspconfig").setup({
  ensure_installed = servers,
  automatic_enable = false,
})

-- Server-specific settings, merged over nvim-lspconfig's defaults.
vim.lsp.config("lua_ls", {
  settings = {
    Lua = {
      runtime = { version = "LuaJIT" },
      workspace = { library = vim.api.nvim_get_runtime_file("", true) },
      diagnostics = { globals = { "vim" } },
    },
  },
})

vim.lsp.config("pyright", {
  settings = {
    python = {
      analysis = {
        autoSearchPaths = true,
        useLibraryCodeForTypes = true,
        typeCheckingMode = "basic",
      },
    },
  },
})

vim.lsp.config("ts_ls", {
  init_options = { hostInfo = "neovim" },
})

vim.lsp.enable(servers)

-- Native LSP autocompletion, no external completion plugin required.
-- menu: show the popup; menuone: also for a single match; noselect: don't
-- preselect; popup: show completion item docs in a popup.
vim.opt.completeopt = { "menu", "menuone", "noselect", "popup" }

vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(args)
    local client = vim.lsp.get_client_by_id(args.data.client_id)
    if client and client:supports_method("textDocument/completion") then
      -- autotrigger follows each server's triggerCharacters (e.g. "." for Lua).
      vim.lsp.completion.enable(true, client.id, args.buf, { autotrigger = true })
    end
  end,
})

vim.diagnostic.config({
  severity_sort = true,
  float = { border = "rounded", source = true },
})
