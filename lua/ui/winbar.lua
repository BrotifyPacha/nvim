local M = {}

local h = require "ui.helpers"

-- иконки для популярных команд в терминале
local term_icons = {
  claude = '󱚡',
  opencode = '󱚡',
}

function M.getMyWinbar()
  local devicons, err = require 'nvim-web-devicons'
  local icon = nil
  local icon_highlight = nil

  if err == nil then
    icon, icon_highlight = devicons.get_icon_by_filetype(vim.bo.ft)
  end

  if icon == nil then
    icon = ''
  end
  if icon_highlight == nil then
    icon_highlight = ''
  end

  local winbarHL = h.get_hl("WinBar")
  h.create_hl("WinbarErr", h.extend("ErrorMsg", { bg = winbarHL.bg }))
  h.create_hl("WinbarNormal", h.extend("Normal", { bg = winbarHL.bg }))
  h.create_hl("WinbarNone", h.extend("FoldColumn", { bg = winbarHL.bg }))

  local cwds = {}
  for _, win_id in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local cwd = vim.fn.getcwd(win_id, 0)
    if not vim.tbl_contains(cwds, cwd) then
      cwds[#cwds + 1] = cwd
    end
  end

  local fname = vim.fn.expand('%')

  for _, wd in ipairs(cwds) do
    local relname = vim.fs.relpath(wd, fname)
    if relname ~= nil and relname ~= "." then
      fname = relname
    end
  end

  local buftype = vim.bo.buftype
  local highlight = "WinbarNone"
  if fname == '' then
    icon = ''
    if buftype ~= '' and buftype == 'quickfix' then
      local title = vim.fn.getqflist({ title = 1 }).title
      icon = '󰉺'
      if string.match(title, '.+fail.+') then
        highlight = 'WinbarErr'
        icon_highlight = highlight
      end
      fname = '%#' .. highlight .. '%*' .. title .. '%*%#WinbarNone# - Quickfix%*'
    else
      highlight = "WinbarNone"
      icon_highlight = highlight
      fname = '%#' .. highlight .. '#' .. '-No-name-' .. '%*'
    end
  else
    if buftype == 'terminal' then
      icon = ''
      fname = 'Terminal'

      local term_cwd, term_cmd = vim.api.nvim_buf_get_name(0):match('^term://(.-)//%d+:(.*)$')
      if term_cmd ~= nil then
        local cmd = vim.fs.basename(vim.split(term_cmd, ' ', { trimempty = true })[1] or term_cmd)
        icon = term_icons[cmd] or icon

        local term_cwds = {}
        for _, win_id in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
          local name = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win_id))
          local other_cwd = name:match('^term://(.-)//%d+:')
          if other_cwd ~= nil and not vim.tbl_contains(term_cwds, other_cwd) then
            term_cwds[#term_cwds + 1] = other_cwd
          end
        end

        fname = cmd
        if #term_cwds > 1 then
          local win_cwd = vim.fn.getcwd(vim.api.nvim_get_current_win())
          local rel = vim.fs.relpath(win_cwd, term_cwd)
          if rel == nil then
            rel = vim.fn.fnamemodify(term_cwd, ':~')
          end
          fname = cmd .. ' (' .. rel .. ')'
        end
      end
    else
      local win_cwd = vim.fn.getcwd(vim.api.nvim_get_current_win())
      if #cwds > 1 then
        fname = "(" .. vim.fs.basename(win_cwd) .. ") " .. fname
      end
    end
  end

  icon = '%#' .. icon_highlight .. '#' .. icon .. '%*'

  local output = {
    ' ',
    -- '['.. win_id .. ', '.. buf_id ..'] ',
    icon,
    fname,
    '%#WinbarNone%',
  }

  return table.concat(output, ' ')
end

return M
