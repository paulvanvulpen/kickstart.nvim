-- :QfDiff [ref] shows each file you open next to its version at the base of the
-- current branch, in diff mode. Use it to step through a quickfix list.
-- Without ref, the base is where the branch left its parent branch.
-- :QfDiff off stops it.
local enabled = false
local ref = nil
local bases = {}
local diff_win = nil
local busy = false

local function gitRaw(dir, args)
  local out = vim.system(vim.list_extend({ 'git', '-C', dir }, args), { text = true }):wait()
  return out.code == 0 and out.stdout or nil
end

local function git(dir, args)
  local out = gitRaw(dir, args)
  return out and vim.trim(out)
end

-- --fork-point reads the reflog of the ref, so it finds the old base also after
-- the parent branch was rebased.
local function forkPoint(dir, r)
  return git(dir, { 'merge-base', '--fork-point', r, 'HEAD' })
    or git(dir, { 'merge-base', r, 'HEAD' })
end

-- The parent branch is the candidate with the fewest commits from its fork point
-- to HEAD. Branches that contain HEAD and go past it are children: skip them.
local function parentBase(dir)
  local head = git(dir, { 'rev-parse', 'HEAD' })
  local current = git(dir, { 'branch', '--show-current' })
  local refs = vim.split(git(dir, { 'for-each-ref', 'refs/heads', '--format=%(refname:short)' }) or '', '\n')
  if git(dir, { 'rev-parse', '--verify', '-q', 'origin/main' }) then
    table.insert(refs, 'origin/main')
  end

  local best, best_name, best_count = nil, nil, math.huge
  for _, r in ipairs(refs) do
    local tip = r ~= '' and r ~= current and git(dir, { 'rev-parse', r })
    local child = tip and tip ~= head
      and git(dir, { 'merge-base', '--is-ancestor', head, r }) ~= nil
    local fp = tip and not child and forkPoint(dir, r)
    local count = fp and tonumber(git(dir, { 'rev-list', '--count', fp .. '..HEAD' }))
    if count and count < best_count then
      best, best_name, best_count = fp, r, count
    end
  end
  return best, best_name
end

local function base(dir)
  local root = git(dir, { 'rev-parse', '--show-toplevel' })
  if not root then
    return nil
  end

  if not bases[root] then
    local sha, name
    if ref then
      sha, name = forkPoint(dir, ref), ref
    else
      sha, name = parentBase(dir)
    end
    bases[root] = { sha = sha, name = name }
  end
  return bases[root]
end

local function closeDiff()
  if diff_win and vim.api.nvim_win_is_valid(diff_win) then
    vim.api.nvim_win_close(diff_win, true)
  end
  diff_win = nil
  vim.cmd 'diffoff!'
end

local function show()
  local buf = vim.api.nvim_get_current_buf()
  local path = vim.api.nvim_buf_get_name(buf)
  if busy or not enabled or vim.bo[buf].buftype ~= '' or path == '' then
    return
  end

  if vim.api.nvim_get_current_win() == diff_win then
    return
  end

  busy = true
  closeDiff()
  local dir = vim.fs.dirname(path)
  local b = base(dir)
  if not b or not b.sha then
    busy = false
    return
  end

  local old = gitRaw(dir, { 'show', b.sha .. ':./' .. vim.fs.basename(path) }) or ''
  local lines = vim.split(old, '\n')
  if lines[#lines] == '' then
    table.remove(lines)
  end

  local file_win = vim.api.nvim_get_current_win()
  local ft = vim.bo[buf].filetype
  vim.cmd 'leftabove vnew'
  diff_win = vim.api.nvim_get_current_win()
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.bo.buftype, vim.bo.bufhidden, vim.bo.modifiable = 'nofile', 'wipe', false
  vim.bo.filetype = ft
  vim.api.nvim_buf_set_name(0, b.name .. ':' .. vim.fs.basename(path))
  vim.cmd 'diffthis'
  vim.api.nvim_set_current_win(file_win)
  vim.cmd 'diffthis'
  busy = false
end

local group = vim.api.nvim_create_augroup('QfDiff', { clear = true })
vim.api.nvim_create_autocmd('BufWinEnter', { group = group, callback = show })

vim.api.nvim_create_user_command('QfDiff', function(opts)
  closeDiff()
  bases = {}
  enabled = opts.args ~= 'off'
  ref = enabled and opts.args ~= '' and opts.args or nil
  if not enabled then
    return
  end

  local qf = vim.fn.getqflist { winid = 0 }
  if vim.api.nvim_get_current_win() == qf.winid then
    vim.cmd 'wincmd p'
  end

  show()
end, { nargs = '?', desc = 'Show each opened file as a diff to the base of its branch' })
