-- conform's prettier uses the project's node_modules/.bin/prettier when present.
return {
  markers = { 'package.json', 'tsconfig.json' },
  mason = { 'vtsls', 'eslint-lsp' },
  parsers = { 'javascript', 'typescript', 'tsx', 'json', 'css', 'html' },
  formatters = {
    javascript = { 'prettier' },
    typescript = { 'prettier' },
    json = { 'prettier' },
    css = { 'prettier' },
  },
  servers = { vtsls = {}, eslint = {} },
}
