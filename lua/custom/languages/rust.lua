return {
  markers = { 'Cargo.toml' },
  parsers = { 'rust', 'toml' },
  formatters = { rust = { 'rustfmt' } },
  -- rustaceanvim starts rust-analyzer itself, so no servers entry here.
  setup = function()
    vim.pack.add { {
      src = 'https://github.com/mrcjkb/rustaceanvim',
      version = vim.version.range '^9',
    } }
  end,
}
