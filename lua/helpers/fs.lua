local M = {}

function M.project_root()
  return vim.fs.root(0, { '.git', 'go.mod', 'go.sum', 'README.md' })
end

function M.change_tab_dir_to_root()
  local root = M.project_root()
  if root == nil then
    vim.notify("can not detect project's config dir", vim.log.levels.WARN)
    return
  end

  vim.cmd { cmd = 'tcd', args = { M.project_root() } }
end

function M.project_config_dir()
  local root = M.project_root()
  if root == nil then
    return nil
  end

  return vim.fs.joinpath(root, ".nvim")
end

function M.ensure_project_config_dir()
  local project_config_dir = M.project_config_dir()
  if project_config_dir == nil then
    vim.notify("can not detect project's config dir", vim.log.levels.WARN)
    return
  end

  vim.fs.mkdir(project_config_dir, { parents = true })
end

return M
