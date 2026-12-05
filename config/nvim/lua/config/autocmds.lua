-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
-- Add any additional autocmds here

-- Track this instance as the most recently focused Neovim, so WezTerm's
-- hyperlink/Quick Select file:line jump (bin/nvim-jump) knows which running
-- instance to send the jump to. Only meaningful when started with --listen
-- (see the `nvim` shell function in config/zsh/zshrc).
vim.api.nvim_create_autocmd({ "VimEnter", "FocusGained" }, {
  group = vim.api.nvim_create_augroup("nvim_jump_last_socket", { clear = true }),
  callback = function()
    if vim.v.servername == "" then
      return
    end
    local dir = vim.fn.expand("~/.cache/nvim")
    vim.fn.mkdir(dir, "p")
    vim.fn.writefile({ vim.v.servername }, dir .. "/last-socket")
  end,
})
