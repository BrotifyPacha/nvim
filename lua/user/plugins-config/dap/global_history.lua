local M = {}

local function history_path()
  return vim.fs.joinpath(vim.fn.stdpath("state"), "dap-favourites.json")
end

function M.get_favourites()
  local file = io.open(history_path(), "r")
  local favourites = {}
  if file then
    local content = file:read("*a")
    file:close()
    local ok, data = pcall(vim.json.decode, content)
    if ok and type(data) == "table" then
      favourites = data
    end
  end

  return {
    args = vim.islist(favourites.args) and favourites.args or {},
    env = vim.islist(favourites.env) and favourites.env or {},
  }
end

function M.save_favourites(changes)
  local favourites = vim.tbl_extend("force", M.get_favourites(), changes)
  local path = history_path()
  if not pcall(vim.fn.mkdir, vim.fs.dirname(path), "p") then
    return false
  end

  local content = vim.json.encode(favourites)
  -- mkstemp creates a private file, and rename keeps existing data intact on write failure.
  local file, temporary_path = vim.uv.fs_mkstemp(path .. ".XXXXXX")
  if not file then
    return false
  end
  local written = vim.uv.fs_write(file, content, 0)
  local closed = vim.uv.fs_close(file)
  if written == #content and closed and vim.uv.fs_rename(temporary_path, path) then
    return true
  end
  vim.uv.fs_unlink(temporary_path)
  return false
end

return M
