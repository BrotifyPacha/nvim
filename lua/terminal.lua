local M = {}

--- @type table<string, integer[]>
local terminals = {}

function M.cleanup()
  for wd, list in pairs(terminals) do
    local valid = {}

    for _, buf in ipairs(list) do
      if vim.api.nvim_buf_is_valid(buf) then
        valid[#valid + 1] = buf
      end
    end

    terminals[wd] = valid
  end
end

function M.open()
  M.cleanup()

  local wd = vim.fn.getcwd(0)

  local buf = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_buf_call(buf, function()
    vim.cmd("terminal")
  end)

  terminals[wd] = terminals[wd] or {}
  table.insert(terminals[wd], buf)

  M.show(buf)

  vim.cmd("startinsert")
end

---@param buf integer
function M.show(buf)
  local win = vim.api.nvim_get_current_win()

  vim.api.nvim_win_set_buf(win, buf)

  vim.wo[win][0].number = false
  vim.wo[win][0].signcolumn = "yes:1"
end

--- Summon a new or cycle through terminals
--- @param scope "local"|"global"|nil - default "local"
--- @param direction "next"|"prev"|nil - default "next"
function M.summon(scope, direction)
  M.cleanup()

  --- @type integer[]
  local candidates = {}
  if scope == "local" then
    candidates = terminals[vim.fn.getcwd(0)] or {}
  else
    local wds = vim.tbl_keys(terminals)
    table.sort(wds)
    for _, wd in ipairs(wds) do
      vim.list_extend(candidates, terminals[wd])
    end
  end

  if #candidates == 0 then
    M.open()
    return
  end

  local current = vim.api.nvim_get_current_buf()
  local idx = vim.fn.index(candidates, current) + 1 -- 0 если текущий буфер не терминал из списка

  local count = #candidates

  local target
  if direction == "prev" then
    -- из не-терминала идем к последнему
    target = idx == 0 and count or (idx - 2) % count + 1
  else
    target = idx % count + 1
  end

  M.show(candidates[target])
end

return M
