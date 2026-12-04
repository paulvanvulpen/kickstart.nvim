return {
  markers = { 'CMakeLists.txt', 'compile_commands.json', '.clangd' },
  -- clangd comes from the Command Line Tools, clang-format from Homebrew (mason needs python).
  parsers = { 'c', 'cpp', 'cmake' },
  formatters = { c = { 'clang-format' }, cpp = { 'clang-format' } },
  servers = {
    clangd = { cmd = { 'clangd', '--background-index', '--clang-tidy' } },
  },
}
