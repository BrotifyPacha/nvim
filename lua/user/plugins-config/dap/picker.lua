-- Floating picker used by <leader>da to build up a dap config's args/env
-- before running it. <Tab>/<S-Tab> switches between Args/Env, <Down>/<Up>
-- moves between Candidates and Favourites. Edit either buffer directly.
-- <Space> toggles the current value and <M-f> copies a candidate to Favourites.
-- <Esc> or <CR> in Insert returns to Normal. In Normal, q saves and closes
-- the picker, and <CR> saves and runs.

local profiles = require('user.plugins-config.dap.profiles')
local history = require('user.plugins-config.dap.history')
local global_history = require('user.plugins-config.dap.global_history')

local M = {}

local width, height = 70, 20

local function dedup(list)
  local seen, out = {}, {}
  for _, v in ipairs(list) do
    if v ~= "" and not seen[v] then
      seen[v] = true
      table.insert(out, v)
    end
  end
  return out
end

local function env_to_strings(env)
  local out = {}
  for k, v in pairs(env or {}) do
    table.insert(out, k .. "=" .. tostring(v))
  end
  return out
end

local function to_set(list)
  local set = {}
  for _, v in ipairs(list) do
    set[v] = true
  end
  return set
end

local function collect_tabs(config, favourites)
  local args = { unpack(config.args or {}) }
  local env = env_to_strings(config.env)

  local last = history.get_last()
  vim.list_extend(args, last.args)
  vim.list_extend(env, last.env)

  for _, profile in ipairs(profiles.get_profiles(vim.bo.filetype, config.name)) do
    vim.list_extend(args, profile.args or {})
    vim.list_extend(env, env_to_strings(profile.env))
  end

  return {
    {
      title = "Arguments",
      key = "args",
      enabled = to_set(last.args),
      panes = { { lines = dedup(args) }, { lines = favourites.args } },
    },
    {
      title = "Environment",
      key = "env",
      enabled = to_set(last.env),
      panes = { { lines = dedup(env) }, { lines = favourites.env } },
    },
  }
end

-- config: a dap configuration table (as found in dap.configurations[ft]).
-- on_confirm: called with a copy of `config` that has `args`/`env` filled in.
function M.pick_args_and_env(config, on_confirm)
  local source_buf = vim.api.nvim_get_current_buf()
  local favourites = global_history.get_favourites()
  local tabs = collect_tabs(config, favourites)

  local active = 1
  local function tab_bar_title()
    local parts = {}
    for i, tab in ipairs(tabs) do
      table.insert(parts, i == active and "[" .. tab.title .. "]" or " " .. tab.title .. " ")
    end
    return " " .. table.concat(parts, " ─ ") .. " "
  end

  local ns = vim.api.nvim_create_namespace("dap_picker")
  for _, tab in ipairs(tabs) do
    for _, pane in ipairs(tab.panes) do
      local buf = vim.api.nvim_create_buf(false, true)
      vim.bo[buf].bufhidden = "hide"
      local undolevels = vim.bo[buf].undolevels
      vim.bo[buf].undolevels = -1
      vim.api.nvim_buf_set_lines(buf, 0, -1, false, pane.lines)
      vim.bo[buf].undolevels = undolevels
      pane.buf = buf
      pane.lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      pane.tick = vim.api.nvim_buf_get_changedtick(buf)
      for _, value in ipairs(pane.lines) do
        tab.enabled[value] = tab.enabled[value] == true
      end
    end
  end

  local available_height = math.max(2, vim.o.lines - vim.o.cmdheight - 4)
  local favourites_height = math.min(8, math.max(1, math.floor(available_height / 3)))
  local candidates_height = math.min(height, available_height - favourites_height)
  local pane_width = math.min(width, vim.o.columns - 2)
  local row = math.floor((available_height - candidates_height - favourites_height) / 2)
  local col = math.floor((vim.o.columns - pane_width - 2) / 2)

  local function open_pane(buf, pane_row, pane_height, title, focus)
    local win = vim.api.nvim_open_win(buf, focus, {
      relative = "editor",
      row = pane_row,
      col = col,
      width = pane_width,
      height = pane_height,
      border = "single",
      title = title,
      title_pos = "center",
    })
    vim.wo[win].number = false
    vim.wo[win].signcolumn = "yes:2"
    vim.wo[win].winhighlight = "NormalFloat:Normal"
    return win
  end

  local win = open_pane(tabs[active].panes[1].buf, row, candidates_height, tab_bar_title(), true)
  local favourites_win = open_pane(tabs[active].panes[2].buf, row + candidates_height + 2, favourites_height,
    "Favourites", false)

  local function place_signs(tab)
    for _, pane in ipairs(tab.panes) do
      vim.api.nvim_buf_clear_namespace(pane.buf, ns, 0, -1)
      for i, value in ipairs(pane.lines) do
        if value ~= "" then
          vim.api.nvim_buf_set_extmark(pane.buf, ns, i - 1, 0, {
            sign_text = tab.enabled[value] and " 󰡖" or " 󰄱",
            sign_hl_group = tab.enabled[value] and "DiagnosticOk" or "Comment",
          })
        end
      end
      if #pane.lines == 1 and pane.lines[1] == "" then
        vim.api.nvim_buf_set_extmark(pane.buf, ns, 0, 0, {
          virt_text = { { "Press i or o to add an item", "Comment" } },
        })
      end
    end
  end

  local function sync(tab)
    local changed = false
    for _, pane in ipairs(tab.panes) do
      local tick = vim.api.nvim_buf_get_changedtick(pane.buf)
      if tick ~= pane.tick then
        local lines = vim.api.nvim_buf_get_lines(pane.buf, 0, -1, false)
        local hunks = vim.text.diff(table.concat(pane.lines, "\n") .. "\n", table.concat(lines, "\n") .. "\n", {
          result_type = "indices",
        })
        -- Remember values across deletions and renames so undo and moves recover their selection.
        for _, hunk in ipairs(hunks) do
          local old_start, old_count, new_start, new_count = unpack(hunk)
          for offset = 0, new_count - 1 do
            local value = lines[new_start + offset]
            if value ~= "" and tab.enabled[value] == nil then
              local previous = offset < old_count and pane.lines[old_start + offset]
              tab.enabled[value] = not previous or previous == "" or tab.enabled[previous] == true
            end
          end
        end
        pane.lines, pane.tick = lines, tick
        changed = true
      end
    end
    if changed then
      place_signs(tab)
    end
  end

  local closed = false
  local function close()
    closed = true
    for _, pane_win in ipairs({ favourites_win, win }) do
      if vim.api.nvim_win_is_valid(pane_win) then
        vim.api.nvim_win_close(pane_win, true)
      end
    end
    for _, tab in ipairs(tabs) do
      for _, pane in ipairs(tab.panes) do
        if vim.api.nvim_buf_is_valid(pane.buf) then
          vim.api.nvim_buf_delete(pane.buf, { force = true })
        end
      end
    end
  end

  local function switch(step)
    sync(tabs[active])
    active = (active + step - 1) % #tabs + 1
    local panes = tabs[active].panes
    vim.api.nvim_win_set_buf(win, panes[1].buf)
    vim.api.nvim_win_set_buf(favourites_win, panes[2].buf)
    vim.api.nvim_win_set_config(win, { title = tab_bar_title() })
  end

  local function selected_values(tab)
    local values = vim.list_extend(vim.list_extend({}, tab.panes[1].lines), tab.panes[2].lines)
    local selected = {}
    for _, value in ipairs(dedup(values)) do
      if tab.enabled[value] then
        table.insert(selected, value)
      end
    end
    return selected
  end

  local initial_args, initial_env = selected_values(tabs[1]), selected_values(tabs[2])

  local function finish(launch)
    if closed then
      return
    end

    local changes = {}
    for _, tab in ipairs(tabs) do
      sync(tab)
      local items = dedup(tab.panes[2].lines)
      if not vim.deep_equal(items, favourites[tab.key]) then
        changes[tab.key] = items
      end
    end
    if next(changes) and not global_history.save_favourites(changes) then
      vim.notify("dap-picker: unable to save favourites", vim.log.levels.WARN)
      if not vim.api.nvim_win_is_valid(win) or not vim.api.nvim_win_is_valid(favourites_win) then
        close()
      end
      return
    end
    local args, env = selected_values(tabs[1]), selected_values(tabs[2])

    close()
    if launch or not vim.deep_equal(args, initial_args) or not vim.deep_equal(env, initial_env) then
      if vim.api.nvim_buf_is_valid(source_buf) then
        vim.api.nvim_buf_call(source_buf, function() history.remember(config.name, args, env) end)
      end
    end
    if not launch then
      return
    end

    local env_table = vim.empty_dict()
    for _, pair in ipairs(env) do
      local key, value = pair:match("^([^=]+)=(.*)$")
      if key then
        env_table[key] = value
      end
    end

    local final_config = vim.deepcopy(config)
    final_config.args = args
    final_config.env = env_table
    on_confirm(final_config)
  end

  local function save_and_close()
    finish(false)
  end

  vim.api.nvim_create_autocmd("WinClosed", {
    pattern = { tostring(win), tostring(favourites_win) },
    once = true,
    callback = function()
      if not closed then
        vim.schedule(save_and_close)
      end
    end,
  })

  for _, tab in ipairs(tabs) do
    place_signs(tab)
    for index, pane in ipairs(tab.panes) do
      local opts = { buffer = pane.buf, nowait = true }
      vim.api.nvim_create_autocmd({ "InsertLeave", "TextChanged" }, {
        buffer = pane.buf,
        callback = function() sync(tab) end,
      })
      vim.keymap.set("n", "<Tab>", function() switch(1) end, opts)
      vim.keymap.set("n", "<S-Tab>", function() switch(-1) end, opts)
      vim.keymap.set("n", "<Space>", function()
        sync(tab)
        local value = pane.lines[vim.api.nvim_win_get_cursor(0)[1]]
        if value and value ~= "" then
          tab.enabled[value] = not tab.enabled[value]
          place_signs(tab)
        end
      end, opts)
      vim.keymap.set("n", "<CR>", function() finish(true) end, opts)
      vim.keymap.set("n", "q", save_and_close, opts)
      vim.keymap.set("n", "<Esc>", "<Nop>", opts)
      vim.keymap.set("i", "<CR>", "<Esc>", opts)

      if index == 1 then
        vim.keymap.set("n", "<Down>", function() vim.api.nvim_set_current_win(favourites_win) end, opts)
        vim.keymap.set("n", "<M-f>", function()
          sync(tab)
          local value = pane.lines[vim.api.nvim_win_get_cursor(win)[1]]
          local favourite_pane = tab.panes[2]
          if value and value ~= "" and not vim.tbl_contains(favourite_pane.lines, value) then
            local last = #favourite_pane.lines
            local start = last == 1 and favourite_pane.lines[1] == "" and 0 or last
            vim.api.nvim_buf_set_lines(favourite_pane.buf, start, last, false, { value })
            sync(tab)
          end
        end, opts)
      else
        vim.keymap.set("n", "<Up>", function() vim.api.nvim_set_current_win(win) end, opts)
      end
    end
  end
end

return M
