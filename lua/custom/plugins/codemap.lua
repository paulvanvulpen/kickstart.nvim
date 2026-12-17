-- Codemap in neovim: colours the line numbers of Endra code by how well you know each line,
-- and records what you studied without Claude.
--
-- It sets itself up when it is loaded (lua/custom/plugins/init.lua loads every file here).
-- It needs the codemap skill (~/.claude/skills/codemap, from the dev-setup repo); without its
-- data it does nothing.
--
--   :Codemap              toggle the colours
--   :CodemapStudied       record a study of the function under the cursor
--   :CodemapStudied!      record a study of the known lines of the file
--   :CodemapExplain       why this file has its score, with its functions
--
-- Data: ~/.claude/codemap/lines.json and targets/<blob>.txt, written by codemap.py on each
-- sync or study. Their line numbers are those of the code that codemap scores (main plus your
-- unmerged work); a diff maps them to the buffer, so local edits do not shift the colours.

local M = {}

local HOME = vim.fn.expand(vim.env.CODEMAP_HOME or "~/.claude/codemap")
local REPO = vim.fn.expand(vim.env.CODEMAP_REPO or "~/git/endra")
local SCRIPT = vim.fn.expand("~/.claude/skills/codemap/codemap.py")
local NS = vim.api.nvim_create_namespace("codemap")

-- tokyonight-storm palette, as in the map and the stepper pages.
local GROUPS = {
  CodemapSeen = "#565f89",    -- traversed or approved, below 15%
  CodemapKnown = "#e0af68",   -- 15% to 49%
  CodemapStrong = "#9ece6a",  -- 50% or more
  CodemapRefresh = "#ff9e64", -- written, lost points to time, below 15%
  CodemapChanged = "#bb9af7", -- others changed it after you learned it
}

M.enabled = true
local data, data_mtime = nil, -1
local roots = {} -- git root -> true when it is the Endra repo or one of its worktrees
local maps = {} -- buffer -> {target line -> buffer line}

local function highlights()
  for name, colour in pairs(GROUPS) do
    vim.api.nvim_set_hl(0, name, { fg = colour, bold = name ~= "CodemapSeen" })
  end
end

local function load()
  local stat = vim.uv.fs_stat(HOME .. "/lines.json")
  if not stat then
    data = {}
    return data
  end
  local mtime = stat.mtime.sec * 1e9 + stat.mtime.nsec
  if mtime ~= data_mtime then
    local ok, decoded = pcall(vim.json.decode, table.concat(vim.fn.readfile(HOME .. "/lines.json"), "\n"))
    data, data_mtime = ok and decoded or {}, mtime
  end
  return data
end

-- The path of the buffer relative to the Endra repo or worktree, or nil.
local function relative(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" then return nil end
  local root = vim.fs.root(name, ".git")
  if not root then return nil end
  if roots[root] == nil then
    local out = vim.system({ "git", "-C", root, "rev-parse", "--path-format=absolute", "--git-common-dir" },
      { text = true }):wait()
    local common = vim.fs.normalize(vim.trim(out.stdout or ""))
    roots[root] = common == vim.fs.normalize(REPO .. "/.git")
  end
  if not roots[root] then return nil end
  return name:sub(#root + 2)
end

-- {target line -> buffer line} for the lines that are the same in both.
local function lineMap(target_text, buf)
  local buffer_text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n") .. "\n"
  local map, a, b = {}, 1, 1
  local total = select(2, target_text:gsub("\n", ""))
  local hunks = vim.diff(target_text, buffer_text, { result_type = "indices", algorithm = "histogram" })
  for _, h in ipairs(hunks) do
    local a_start, a_count, b_start, b_count = h[1], h[2], h[3], h[4]
    if a_count == 0 then a_start = a_start + 1 end -- An insertion: git gives the line before it.
    if b_count == 0 then b_start = b_start + 1 end
    while a < a_start do
      map[a], a, b = b, a + 1, b + 1
    end
    a, b = a_start + a_count, b_start + b_count
  end
  while a <= total do
    map[a], a, b = b, a + 1, b + 1
  end
  return map
end

local function groupOf(segment)
  local score, written, decayed = segment[3], segment[4] == 1, segment[5] == 1
  if written and decayed and score < 15 then return "CodemapRefresh" end
  if score >= 50 then return "CodemapStrong" end
  if score >= 15 then return "CodemapKnown" end
  return "CodemapSeen"
end

local function entryOf(buf)
  local path = relative(buf)
  if not path then return nil end
  return load()[path], path
end

function M.refresh(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  vim.api.nvim_buf_clear_namespace(buf, NS, 0, -1)
  maps[buf] = nil
  if not M.enabled then return end
  local entry = entryOf(buf)
  if not entry then return end
  local file = HOME .. "/targets/" .. entry.blob .. ".txt"
  if vim.fn.filereadable(file) == 0 then return end
  local map = lineMap(table.concat(vim.fn.readfile(file, "b"), "\n"), buf)
  local count = vim.api.nvim_buf_line_count(buf)
  local function mark(line, group)
    local at = map[line]
    if at and at <= count then
      vim.api.nvim_buf_set_extmark(buf, NS, at - 1, 0, { number_hl_group = group, priority = 5 })
    end
  end
  for _, s in ipairs(entry.segments) do
    local group = groupOf(s)
    for line = s[1], s[2] do mark(line, group) end
  end
  for _, c in ipairs(entry.changed) do
    for line = c[1], c[2] do mark(line, "CodemapChanged") end
  end
  maps[buf] = map
end

-- The innermost function around the cursor, as codemap knows it.
local function functionAtCursor(buf, entry)
  local map = maps[buf] or {}
  local cursor, target = vim.api.nvim_win_get_cursor(0)[1], nil
  for t, b in pairs(map) do
    if b == cursor then target = tonumber(t) break end
  end
  if not target then return nil end
  local best
  for _, f in ipairs(entry.functions or {}) do
    if f[2] <= target and target <= f[3] and (not best or f[3] - f[2] < best[3] - best[2]) then best = f end
  end
  return best and best[1]
end

local function run(args, done)
  vim.system(vim.list_extend({ "python3", SCRIPT }, args), { text = true }, vim.schedule_wrap(function(out)
    if out.code ~= 0 then
      vim.notify("codemap: " .. vim.trim(out.stderr or ""), vim.log.levels.ERROR)
      return
    end
    done(out)
  end))
end

function M.studied(whole_file)
  local buf = vim.api.nvim_get_current_buf()
  local entry, path = entryOf(buf)
  if not path then
    vim.notify("codemap: not a file in the Endra repo", vim.log.levels.WARN)
    return
  end
  local selector
  if whole_file then
    selector = entry and (path .. "@known") or path
  else
    local name = entry and functionAtCursor(buf, entry)
    if not name then
      vim.notify("codemap: no known function at the cursor. Use :CodemapStudied! for the file",
        vim.log.levels.WARN)
      return
    end
    selector = path .. "#" .. name
  end
  run({ "study", selector }, function()
    vim.notify("codemap: studied " .. selector)
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_loaded(b) then M.refresh(b) end
    end
  end)
end

function M.explain()
  local _, path = entryOf(vim.api.nvim_get_current_buf())
  if not path then return end
  run({ "explain", path }, function(out)
    vim.cmd("botright new")
    local b = vim.api.nvim_get_current_buf()
    vim.bo[b].buftype, vim.bo[b].bufhidden = "nofile", "wipe"
    vim.api.nvim_buf_set_lines(b, 0, -1, false, vim.split(out.stdout, "\n", { trimempty = true }))
    vim.bo[b].modifiable = false
  end)
end

function M.setup()
  highlights()
  local group = vim.api.nvim_create_augroup("codemap", { clear = true })
  vim.api.nvim_create_autocmd("ColorScheme", { group = group, callback = highlights })
  vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost", "InsertLeave", "FocusGained" }, {
    group = group,
    callback = function(ev) M.refresh(ev.buf) end,
  })
  vim.api.nvim_create_user_command("Codemap", function()
    M.enabled = not M.enabled
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_loaded(b) then M.refresh(b) end
    end
  end, { desc = "Toggle the codemap colours on the line numbers" })
  vim.api.nvim_create_user_command("CodemapStudied", function(o) M.studied(o.bang) end,
    { bang = true, desc = "Record a study of the function under the cursor (! = the file)" })
  vim.api.nvim_create_user_command("CodemapExplain", M.explain,
    { desc = "Why this file has its codemap score" })
end

M.setup()
return M
