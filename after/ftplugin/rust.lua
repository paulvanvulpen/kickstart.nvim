-- rustaceanvim loads only in Rust projects (custom/languages/rust.lua).
if #vim.api.nvim_get_runtime_file('lua/rustaceanvim/init.lua', false) == 0 then return end

local bufnr = vim.api.nvim_get_current_buf()
vim.keymap.set('n', 'gra', function()
  vim.cmd.RustLsp 'codeAction'
end, { silent = true, buffer = bufnr }
)
vim.keymap.set(
  "n",
  "K",  -- Override Neovim's built-in hover keymap with rustaceanvim's hover actions
  function()
    vim.cmd.RustLsp({'hover', 'actions'})
  end,
  { silent = true, buffer = bufnr }
)

-- Rustaceanvim specific keymaps
vim.keymap.set('n', '<leader>rr', '<cmd>RustLsp runnables<CR>', { desc = 'Rust: Runnables' })
vim.keymap.set('n', '<leader>rd', '<cmd>RustLsp debuggables<CR>', { desc = 'Rust: Debuggables' })
