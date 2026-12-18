-- Built-in file explorer (netrw) shown in a left side panel.
-- Netrw ships with Neovim and is loaded automatically at startup.

-- No banner or icons, and keep the panel a sensible width.
vim.g.netrw_banner = 0
vim.g.netrw_winsize = 25
-- Expand/collapse subdirectories with <CR> (tree listing style).
vim.g.netrw_liststyle = 3
-- Netrw's default double-click is "-" (go up a directory), which walks out of
-- the project on repeated double-clicks. Disable its mouse maps; double-click
-- is bound to <CR> below, and single-click just moves the cursor.
vim.g.netrw_mousemaps = 0
-- Hide the "./" and "../" entries; "-" still goes up a directory.
vim.g.netrw_list_hide = [[^\./$,^\.\./$,^\./\s,^\.\./\s]]
-- Keep the editor's working directory fixed while browsing.
vim.g.netrw_keepdir = 1
-- Open files in the window to the right instead of replacing the panel.
vim.g.netrw_browse_split = 4
vim.g.netrw_altv = 1

-- Netrw's tree listing unconditionally re-adds a top-level "../" row and
-- rebuilds the buffer on every expand/collapse. Blank those rows after each
-- rebuild. (The row itself must stay: netrw treats rows above bannercnt + 2 as
-- the tree root, so deleting it breaks expanding top-level directories.)
local watched_bufs = {}
local render_pending = {}

local function hide_dot_rows(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end

  local rows = {}
  for i, line in ipairs(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)) do
    if line == "../" or line == "./" then
      rows[#rows + 1] = i
    end
  end
  if #rows == 0 then
    return
  end

  local was_modifiable = vim.bo[bufnr].modifiable
  local was_readonly = vim.bo[bufnr].readonly
  vim.bo[bufnr].modifiable = true
  vim.bo[bufnr].readonly = false
  for _, row in ipairs(rows) do
    vim.api.nvim_buf_set_lines(bufnr, row - 1, row, false, { "" })
  end
  vim.bo[bufnr].modifiable = was_modifiable
  vim.bo[bufnr].readonly = was_readonly
  vim.bo[bufnr].modified = false

  -- Keep the cursor off the blanked row when a window first shows the panel.
  for _, win in ipairs(vim.fn.win_findbuf(bufnr)) do
    local row = vim.api.nvim_win_get_cursor(win)[1]
    if row == rows[1] and vim.api.nvim_buf_line_count(bufnr) > row then
      vim.api.nvim_win_set_cursor(win, { row + 1, 0 })
    end
  end
end

-- File and folder icons drawn as virtual text over the netrw listing. The
-- buffer text is untouched, so netrw keeps parsing filenames correctly.
local icon_ns = vim.api.nvim_create_namespace("netrw_icons")
local FOLDER_ICON = "\u{f07b}" -- nf-fa-folder
local FILE_ICON = "\u{f15b}" -- nf-fa-file

vim.api.nvim_set_hl(0, "NetrwFolderIcon", { link = "Directory", default = true })
vim.api.nvim_set_hl(0, "NetrwFileIcon", { link = "Normal", default = true })

local function devicons()
  local ok, mod = pcall(require, "nvim-web-devicons")
  return ok and mod or nil
end

local function icon_for(name, is_dir, dev)
  if is_dir then
    return FOLDER_ICON, "NetrwFolderIcon"
  end

  if dev then
    local ext = name:match("%.([^.]+)$") or ""
    local ok, icon, hl = pcall(dev.get_icon, name, ext)
    if ok and icon then
      return icon, hl
    end
  end

  return FILE_ICON, "NetrwFileIcon"
end

local function render_icons(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) or vim.bo[bufnr].filetype ~= "netrw" then
    return
  end

  vim.api.nvim_buf_clear_namespace(bufnr, icon_ns, 0, -1)

  -- Wide listings pack several entries per line, which needs per-entry column
  -- math; icons are only drawn for tree/thin/long listings.
  local liststyle = vim.b[bufnr].netrw_liststyle or vim.g.netrw_liststyle
  if liststyle == 2 then
    return
  end

  local dev = devicons()
  for i, line in ipairs(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)) do
    if line ~= "" then
      local prefix = line:match("^[| ]*") or ""
      local name = line:sub(#prefix + 1):gsub("\t.*$", "")
      if liststyle == 1 then
        -- Long listings append size/date columns after the filename.
        name = name:match("^(%S+)") or name
      end
      local is_dir = name:sub(-1) == "/"
      if is_dir then
        name = name:sub(1, -2)
      end
      name = name:gsub("[@*]$", "")

      if name ~= "" then
        local icon, hl = icon_for(name, is_dir, dev)
        vim.api.nvim_buf_set_extmark(bufnr, icon_ns, i - 1, #prefix, {
          virt_text = { { icon .. " ", hl } },
          virt_text_pos = "inline",
          hl_mode = "combine",
        })
      end
    end
  end
end

local function watch_buffer(bufnr)
  if watched_bufs[bufnr] then
    return
  end
  watched_bufs[bufnr] = true

  -- Double-click opens/collapses the item, like <CR>. With netrw's mouse maps
  -- disabled, the first click only places the cursor there.
  vim.keymap.set("n", "<2-LeftMouse>", "<CR>", {
    buffer = bufnr,
    remap = true,
    silent = true,
    desc = "Open/collapse item",
  })

  vim.api.nvim_buf_attach(bufnr, false, {
    on_lines = function()
      if render_pending[bufnr] then
        return
      end
      render_pending[bufnr] = true
      vim.schedule(function()
        render_pending[bufnr] = nil
        hide_dot_rows(bufnr)
        render_icons(bufnr)
      end)
    end,
    on_detach = function()
      watched_bufs[bufnr] = nil
      render_pending[bufnr] = nil
    end,
  })
end

vim.api.nvim_create_autocmd("FileType", {
  pattern = "netrw",
  callback = function(args)
    watch_buffer(args.buf)
  end,
})

local explorer_win
local explorer_buf
local explorer_state

local function is_explorer_open()
  return explorer_win
    and vim.api.nvim_win_is_valid(explorer_win)
    and vim.bo[vim.api.nvim_win_get_buf(explorer_win)].filetype == "netrw"
end

-- Remember the last non-explorer window so focus can jump back to it.
local editor_win

local function is_editor_win(win)
  return type(win) == "number"
    and win ~= explorer_win
    and vim.api.nvim_win_is_valid(win)
    and vim.bo[vim.api.nvim_win_get_buf(win)].filetype ~= "netrw"
end

vim.api.nvim_create_autocmd("WinEnter", {
  callback = function()
    local win = vim.api.nvim_get_current_win()
    if is_editor_win(win) then
      editor_win = win
    end
  end,
})

-- Window-local netrw state that would otherwise be lost when the panel window
-- is closed. Kept so toggling the panel doesn't reset the tree.
local PANEL_VARS = {
  "netrw_treedict",
  "netrw_treetop",
  "netrw_liststyle",
  "netrw_bannercnt",
}

local function save_explorer_state()
  local win = explorer_win
  if not (win and vim.api.nvim_win_is_valid(win)) then
    return
  end

  local state = {
    view = vim.api.nvim_win_call(win, vim.fn.winsaveview),
    vars = {},
  }

  -- A lone window is not a side panel (e.g. adopted `nvim .`); don't restore
  -- its full-screen width later.
  if #vim.api.nvim_list_wins() > 1 then
    state.width = vim.api.nvim_win_get_width(win)
  end

  for _, name in ipairs(PANEL_VARS) do
    local ok, value = pcall(vim.api.nvim_win_get_var, win, name)
    if ok then
      state.vars[name] = vim.deepcopy(value)
    end
  end

  explorer_buf = vim.api.nvim_win_get_buf(win)
  explorer_state = state
end

local function default_panel_width()
  -- g:netrw_winsize is a percentage when positive, an absolute width otherwise.
  local winsize = tonumber(vim.g.netrw_winsize) or 25
  local width = winsize > 0 and math.floor(vim.o.columns * winsize / 100)
    or -winsize
  return math.max(1, math.min(width, vim.o.columns - 1))
end

local function restore_explorer_state(win)
  if not explorer_state then
    return
  end

  for name, value in pairs(explorer_state.vars) do
    vim.api.nvim_win_set_var(win, name, value)
  end

  vim.api.nvim_win_set_width(win, explorer_state.width or default_panel_width())

  if explorer_state.view then
    vim.api.nvim_win_call(win, function()
      vim.fn.winrestview(explorer_state.view)
    end)
  end
end

-- Split to the right of the panel with a clean unnamed editor buffer.
local function open_editor_window()
  local fresh = vim.api.nvim_create_buf(true, false)
  return vim.api.nvim_open_win(fresh, true, {
    split = "right",
    win = explorer_win,
  })
end

-- Opens the panel if needed. Returns the window that had focus before the
-- panel was created, so callers can put the cursor back there.
local function open_explorer()
  if is_explorer_open() then
    return nil
  end

  -- A directory argument (e.g. `nvim path/to/dir`) that netrw hasn't browsed
  -- yet. Open the panel in a new left split rooted at that directory, then
  -- turn the original window into a clean editor buffer.
  local bufname = vim.api.nvim_buf_get_name(0)
  local is_dir = vim.bo.filetype == "directory"
    or (bufname ~= "" and vim.fn.isdirectory(bufname) == 1)

  if vim.bo.filetype ~= "netrw" and is_dir then
    local editor_win = vim.api.nvim_get_current_win()
    local dir_buf = vim.api.nvim_get_current_buf()

    vim.cmd("Lexplore " .. vim.fn.fnameescape(bufname))
    explorer_win = vim.api.nvim_get_current_win()
    explorer_buf = vim.api.nvim_get_current_buf()
    vim.bo[explorer_buf].bufhidden = "hide"

    local fresh = vim.api.nvim_create_buf(true, false)
    vim.api.nvim_win_set_buf(editor_win, fresh)
    if
      dir_buf ~= explorer_buf
      and vim.api.nvim_buf_is_valid(dir_buf)
      and vim.fn.bufwinid(dir_buf) == -1
      and not vim.bo[dir_buf].modified
    then
      vim.api.nvim_buf_delete(dir_buf, { force = true })
    end

    vim.wo[explorer_win].winfixwidth = true
    vim.api.nvim_win_set_width(explorer_win, default_panel_width())
    vim.api.nvim_set_current_win(editor_win)
    return editor_win
  end

  -- Netrw is already showing (e.g. `nvim .`); adopt that window as the panel.
  if vim.bo.filetype == "netrw" then
    explorer_win = vim.api.nvim_get_current_win()
    explorer_buf = vim.api.nvim_get_current_buf()
    vim.bo[explorer_buf].bufhidden = "hide"

    -- A full-screen netrw has no editor window to open files into, so netrw
    -- would create a horizontal split at the top. Add an empty editor to the
    -- right to get the usual side-panel + editor layout.
    if #vim.api.nvim_list_wins() == 1 then
      local editor_win = open_editor_window()
      vim.wo[explorer_win].winfixwidth = true
      vim.api.nvim_win_set_width(explorer_win, default_panel_width())
      return editor_win
    end

    return nil
  end

  local previous_win = vim.api.nvim_get_current_win()

  -- Re-show the hidden panel buffer instead of building a new listing, so the
  -- expanded directories and cursor position are preserved.
  if
    explorer_buf
    and vim.api.nvim_buf_is_valid(explorer_buf)
    and vim.api.nvim_buf_is_loaded(explorer_buf)
    and vim.bo[explorer_buf].filetype == "netrw"
  then
    vim.cmd("topleft vertical sbuffer " .. explorer_buf)
    local win = vim.api.nvim_get_current_win()
    vim.bo[explorer_buf].bufhidden = "hide"
    vim.wo[win].winfixwidth = true
    restore_explorer_state(win)
    explorer_win = win
    return previous_win
  end

  explorer_state = nil
  vim.cmd("Lexplore")
  explorer_win = vim.api.nvim_get_current_win()
  explorer_buf = vim.api.nvim_win_get_buf(explorer_win)
  -- Lexplore normally wipes the buffer when its window closes; keep it instead
  -- so the panel can be toggled without losing its state.
  vim.bo[explorer_buf].bufhidden = "hide"
  return previous_win
end

local function close_explorer()
  if not (explorer_win and vim.api.nvim_win_is_valid(explorer_win)) then
    explorer_win = nil
    return
  end

  save_explorer_state()
  vim.bo[explorer_buf].bufhidden = "hide"

  if #vim.api.nvim_list_wins() == 1 then
    -- The panel is the last window; clear it instead of closing Neovim.
    vim.cmd("enew")
  else
    vim.api.nvim_win_hide(explorer_win)
  end
  explorer_win = nil
end

local function toggle_explorer()
  if is_explorer_open() then
    close_explorer()
  else
    open_explorer()
  end
end

vim.keymap.set("n", "<C-b>", toggle_explorer, { desc = "Toggle file explorer" })

local function editor_target()
  if is_editor_win(editor_win) then
    return editor_win
  end

  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if is_editor_win(win) then
      return win
    end
  end
end

-- Move focus between the panel and the editor; opens the panel if hidden.
local function toggle_focus()
  if is_explorer_open() and vim.api.nvim_get_current_win() == explorer_win then
    local target = editor_target()
    if target then
      vim.api.nvim_set_current_win(target)
    end
  elseif is_explorer_open() then
    vim.api.nvim_set_current_win(explorer_win)
  else
    open_explorer()
  end
end

vim.keymap.set("n", "<leader>e", toggle_focus, { desc = "Focus explorer/editor" })

-- Show the panel on startup, keeping the cursor in the file window.
vim.api.nvim_create_autocmd("VimEnter", {
  callback = function()
    -- Nothing to display in headless sessions.
    if #vim.api.nvim_list_uis() == 0 then
      return
    end

    -- Defer until netrw has finished browsing directory arguments (`nvim .`).
    vim.schedule(function()
      local previous_win = open_explorer()
      if previous_win and vim.api.nvim_win_is_valid(previous_win) then
        vim.api.nvim_set_current_win(previous_win)
      end
    end)
  end,
})
