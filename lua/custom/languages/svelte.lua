-- Svelte files embed TypeScript and CSS, so enable 'typescript' together with this.
return {
  markers = { 'svelte.config.js', 'svelte.config.ts' },
  mason = { 'svelte-language-server' },
  parsers = { 'svelte' },
  formatters = { svelte = { 'prettier' } },
  servers = { svelte = {} },
}
