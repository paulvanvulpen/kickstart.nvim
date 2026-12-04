-- Language support (plugins, LSP servers, formatters, parsers) that loads only for
-- projects that use the language. Each sibling module returns a spec:
--   markers    files in the project root that turn the language on
--   mason      mason packages to install
--   parsers    treesitter parsers to install
--   formatters conform formatters_by_ft entries (these also format on save)
--   servers    LSP server configs to enable
--   setup      optional function for anything else (e.g. vim.pack.add)
local M = {}

local languages_dir = vim.fs.joinpath(vim.fn.stdpath 'config', 'lua', 'custom', 'languages')
local enabled = {}

local function install_mason_packages(names)
  local registry = require 'mason-registry'
  registry.refresh(function()
    for _, name in ipairs(names) do
      local ok, pkg = pcall(registry.get_package, name)
      if ok and not pkg:is_installed() then
        vim.notify('Installing ' .. name)
        pkg:install()
      end
    end
  end)
end

function M.enable(names)
  for _, name in ipairs(names) do
    if not enabled[name] then
      enabled[name] = true
      local lang = require('custom.languages.' .. name)
      if lang.mason then install_mason_packages(lang.mason) end
      if lang.parsers then require('nvim-treesitter').install(lang.parsers) end
      for ft, formatters in pairs(lang.formatters or {}) do
        require('conform').formatters_by_ft[ft] = formatters
      end
      if lang.setup then lang.setup() end
      for server, config in pairs(lang.servers or {}) do
        vim.lsp.config(server, config)
        vim.lsp.enable(server)
      end
    end
  end
end

function M.detect(root)
  local names = {}
  for file_name, type in vim.fs.dir(languages_dir) do
    if type == 'file' and file_name:match '%.lua$' and file_name ~= 'init.lua' then
      local name = file_name:gsub('%.lua$', '')
      for _, marker in ipairs(require('custom.languages.' .. name).markers or {}) do
        if vim.uv.fs_stat(vim.fs.joinpath(root, marker)) then
          table.insert(names, name)
          break
        end
      end
    end
  end
  return names
end

function M.enabled() return vim.tbl_keys(enabled) end

return M
