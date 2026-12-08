-- Persists recently used args/env combos per project+config so the
-- <leader>da picker has candidates beyond what's in dap-profiles.json.

local M = {}

local fs = require "helpers.fs"

local function history_path()
  local dir = fs.project_config_dir()
  return dir and vim.fs.joinpath(dir, 'dap-history.json')
end

---@class bp.dap_history
---@field last bp.dap_history.last_item

---@class bp.dap_history.last_item
---@field config_name string
---@field args string[]
---@field env table<string,string>

---@return bp.dap_history
local function read_all()
  local path = history_path()
  if not path or vim.fn.filereadable(path) == 0 then
    return {}
  end
  local fd = io.open(path, 'r')
  if not fd then
    return {}
  end
  local content = fd:read('*a')
  fd:close()
  local ok, decoded = pcall(vim.json.decode, content)
  if not ok or type(decoded) ~= 'table' then
    return {}
  end
  return decoded
end

---@param data bp.dap_history
local function write_all(data)
  local path = history_path()
  if not path then
    return
  end
  fs.ensure_project_config_dir()

  local fd = io.open(path, 'w')
  if not fd then
    vim.notify("dap-picker: unable to save history", vim.log.levels.WARN)
    return
  end
  fd:write(vim.json.encode(data))
  fd:close()
end

---@return bp.dap_history.last_item
function M.get_last()
  local last = read_all().last
  return last or { args = {}, env = vim.empty_dict() }
end

-- args: list of strings. env: list of "KEY=VALUE" strings.
function M.remember(config_name, args, env)
  local dap_history = read_all()
  local entry = dap_history.last or { config_name = "", args = {}, env = vim.empty_dict() }

  for _, value in ipairs(args) do
    if not vim.tbl_contains(entry.args, value) then
      table.insert(entry.args, value)
    end
  end
  for _, value in ipairs(env) do
    if not vim.tbl_contains(entry.env, value) then
      table.insert(entry.env, value)
    end
  end

  entry.config_name = config_name
  dap_history.last = entry
  write_all(dap_history)
end

return M
