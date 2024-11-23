--[[
  audit.nvim - UI Module
  
  This module handles user interface components including floating windows,
  finding lists, detail views, and interactive pickers.
--]]

local M = {}

local config = require("audit.config")

-- Create a floating window with content
-- @param content string|table: Content to display (string or lines table)
-- @param opts table: Window options (width, height, title, filetype)
-- @return table: Window info with bufnr, winid, close function
function M.create_floating_window(content, opts)
  opts = opts or {}
  local ui_config = config.get("ui")
  
  -- Calculate window dimensions
  local width = opts.width or math.floor(vim.o.columns * ui_config.width_ratio)
  local height = opts.height or math.floor(vim.o.lines * ui_config.height_ratio)
  
  -- Calculate position to center the window
  local col = math.floor((vim.o.columns - width) / 2)
  local row = math.floor((vim.o.lines - height) / 2)
  
  -- Create buffer
  local bufnr = vim.api.nvim_create_buf(false, true) -- Not listed, scratch buffer
  
  -- Set buffer content
  if content then
    local lines = type(content) == "string" and vim.split(content, "\\n") or content
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
  end
  
  -- Set buffer options (with error handling)
  pcall(vim.api.nvim_buf_set_option, bufnr, "modifiable", false)
  pcall(vim.api.nvim_buf_set_option, bufnr, "bufhidden", "wipe")
  pcall(vim.api.nvim_buf_set_option, bufnr, "filetype", opts.filetype or "audit")
  
  -- Window options
  local win_opts = {
    relative = "editor",
    width = width,
    height = height,
    col = col,
    row = row,
    anchor = "NW",
    style = "minimal",
    border = ui_config.float_border,
    title = opts.title,
    title_pos = "center",
  }
  
  -- Create window
  local winid = vim.api.nvim_open_win(bufnr, true, win_opts)
  
  -- Set window options (with error handling)
  pcall(vim.api.nvim_win_set_option, winid, "wrap", true)
  pcall(vim.api.nvim_win_set_option, winid, "cursorline", true)
  
  -- Set up keymaps for the floating window
  local keymaps = {
    ["<Esc>"] = "<cmd>close<cr>",
    ["q"] = "<cmd>close<cr>",
  }
  
  for key, cmd in pairs(keymaps) do
    vim.api.nvim_buf_set_keymap(bufnr, "n", key, cmd, { noremap = true, silent = true })
  end
  
  return {
    bufnr = bufnr,
    winid = winid,
    close = function()
      if vim.api.nvim_win_is_valid(winid) then
        vim.api.nvim_win_close(winid, true)
      end
    end
  }
end

function M.show_finding_details(finding, back_callback)
  local lines = {}
  
  -- Title
  table.insert(lines, "# Finding Details")
  table.insert(lines, "")
  
  -- Basic info
  table.insert(lines, "**Type:** " .. (finding.type or "unknown"))
  if finding.severity then
    table.insert(lines, "**Severity:** " .. finding.severity:upper())
  end
  table.insert(lines, "**File:** " .. (finding.file or "unknown"))
  table.insert(lines, string.format("**Location:** lines %d-%d", 
    finding.start_line or 0, finding.end_line or 0))
  table.insert(lines, "**Created:** " .. (finding.created or "unknown"))
  
  table.insert(lines, "")
  
  -- Description/Content
  local desc = finding.description or finding.content or "No description"
  table.insert(lines, "## Description")
  table.insert(lines, "")
  table.insert(lines, desc)
  table.insert(lines, "")
  
  -- Code snippet
  if finding.text and finding.text ~= "" then
    table.insert(lines, "## Code")
    table.insert(lines, "")
    table.insert(lines, "```")
    local code_lines = vim.split(finding.text, "\\n")
    for _, line in ipairs(code_lines) do
      table.insert(lines, line)
    end
    table.insert(lines, "```")
  end
  
  -- Add navigation hint if back_callback exists
  if back_callback then
    table.insert(lines, "")
    table.insert(lines, "Press 'b' to go back, <Esc> or 'q' to close")
  end
  
  local float = M.create_floating_window(lines, {
    title = " Finding Details ",
    filetype = "markdown"
  })
  
  local bufnr = float.bufnr
  
  -- Add back navigation if callback provided
  if back_callback then
    vim.api.nvim_buf_set_keymap(bufnr, "n", "b", "", {
      noremap = true,
      silent = true,
      callback = function()
        float.close()
        back_callback()
      end
    })
  end
  
  return float
end

function M.jump_to_finding(finding)
  -- Open the file
  local file_path = finding.file
  if not vim.startswith(file_path, "/") then
    file_path = vim.fn.getcwd() .. "/" .. file_path
  end
  
  vim.cmd("edit " .. vim.fn.fnameescape(file_path))
  
  -- Jump to the location
  vim.api.nvim_win_set_cursor(0, {finding.start_line, finding.start_col - 1})
  
  -- Center the view
  vim.cmd("normal! zz")
  
  -- Briefly highlight the finding
  local ns_id = vim.api.nvim_create_namespace("audit_jump")
  vim.api.nvim_buf_add_highlight(0, ns_id, "IncSearch", 
    finding.start_line - 1, finding.start_col - 1, finding.end_col)
  
  -- Clear highlight after a delay
  vim.defer_fn(function()
    vim.api.nvim_buf_clear_namespace(0, ns_id, 0, -1)
  end, 1500)
end

function M.show_findings_list()
  local findings = require("audit.findings")
  local data = findings.get_findings()
  
  local lines = {}
  local items = {}
  
  -- Header
  table.insert(lines, "# Audit Findings")
  table.insert(lines, "")
  table.insert(items, nil) -- No item for header lines
  table.insert(items, nil)
  
  -- Findings
  if data.findings and #data.findings > 0 then
    table.insert(lines, "## Findings")
    table.insert(lines, "")
    table.insert(items, nil)
    table.insert(items, nil)
    
    for _, finding in ipairs(data.findings) do
      local line = string.format("[%s] %s (%s:%d)", 
        finding.severity:upper(), finding.description, finding.file, finding.start_line)
      table.insert(lines, line)
      table.insert(items, finding)
    end
    table.insert(lines, "")
    table.insert(items, nil)
  else
    table.insert(lines, "No findings found")
    table.insert(items, nil)
  end
  
  -- Notes
  if data.notes and #data.notes > 0 then
    table.insert(lines, "## Notes")
    table.insert(lines, "")
    table.insert(items, nil)
    table.insert(items, nil)
    
    for _, note in ipairs(data.notes) do
      local line = string.format("📝 %s (%s:%d)", 
        note.content, note.file, note.start_line)
      table.insert(lines, line)
      table.insert(items, note)
    end
    table.insert(lines, "")
    table.insert(items, nil)
  end
  
  if #lines <= 4 then -- Only headers
    table.insert(lines, "No findings or notes found.")
    table.insert(items, nil)
  end
  
  local float = M.create_floating_window(lines, {
    title = " Audit Summary ",
    filetype = "markdown"
  })
  
  -- Add navigation keymap
  vim.api.nvim_buf_set_keymap(float.bufnr, "n", "<CR>", "", {
    noremap = true,
    silent = true,
    callback = function()
      local line_nr = vim.fn.line(".")
      local item = items[line_nr]
      
      if item then
        if item.type == "finding" or item.type == "note" then
          float.close()
          M.show_finding_details(item)
        elseif item.file then
          float.close()
          vim.cmd("edit " .. vim.fn.fnameescape(item.file))
        end
      end
    end
  })
  
  return float
end

function M.search_findings_fallback()
  local findings = require("audit.findings")
  local data = findings.get_findings()
  
  local all_items = {}
  
  -- Collect all findings and notes
  for _, finding in ipairs(data.findings or {}) do
    table.insert(all_items, finding)
  end
  
  for _, note in ipairs(data.notes or {}) do
    table.insert(all_items, note)
  end
  
  if #all_items == 0 then
    vim.notify("No findings or notes to search", vim.log.levels.INFO)
    return
  end
  
  -- Simple input-based search
  local query = vim.fn.input("Search findings: ")
  if query == "" then
    return
  end
  
  query = query:lower()
  local matches = {}
  
  for _, item in ipairs(all_items) do
    local searchable = ""
    if item.description then
      searchable = searchable .. item.description:lower() .. " "
    end
    if item.content then
      searchable = searchable .. item.content:lower() .. " "
    end
    if item.file then
      searchable = searchable .. item.file:lower() .. " "
    end
    if item.text then
      searchable = searchable .. item.text:lower() .. " "
    end
    
    if searchable:find(query, 1, true) then -- Plain text search
      table.insert(matches, item)
    end
  end
  
  if #matches == 0 then
    vim.notify("No matches found for: " .. query, vim.log.levels.INFO)
    return
  end
  
  if #matches == 1 then
    M.jump_to_finding(matches[1])
    return
  end
  
  -- Show matches in a list
  local lines = {}
  table.insert(lines, "# Search Results for '" .. query .. "'")
  table.insert(lines, "")
  
  for _, item in ipairs(matches) do
    local desc = item.description or item.content or "No description"
    local line = string.format("- %s (%s:%d)", desc, item.file, item.start_line)
    table.insert(lines, line)
  end
  
  local float = M.create_floating_window(lines, {
    title = " Search Results ",
    filetype = "markdown"
  })
  
  -- Add selection keymap
  vim.api.nvim_buf_set_keymap(float.bufnr, "n", "<CR>", "", {
    noremap = true,
    silent = true,
    callback = function()
      local line_nr = vim.fn.line(".")
      local match_index = line_nr - 2 -- Account for header lines
      
      if match_index > 0 and match_index <= #matches then
        float.close()
        M.jump_to_finding(matches[match_index])
      end
    end
  })
  
  return float
end

function M.show_delete_picker()
  local findings = require("audit.findings")
  local data = findings.get_findings()
  
  local all_items = {}
  
  -- Collect findings
  for _, finding in ipairs(data.findings or {}) do
    table.insert(all_items, {
      id = finding.id,
      type = "finding",
      display = string.format("[%s] %s (%s:%d)", 
        finding.severity:upper(), finding.description, finding.file, finding.start_line),
      item = finding
    })
  end
  
  -- Collect notes
  for _, note in ipairs(data.notes or {}) do
    table.insert(all_items, {
      id = note.id,
      type = "note", 
      display = string.format("[NOTE] %s (%s:%d)",
        note.content, note.file, note.start_line),
      item = note
    })
  end
  
  if #all_items == 0 then
    vim.notify("No findings or notes to delete", vim.log.levels.INFO)
    return
  end
  
  local lines = {}
  table.insert(lines, "# Delete Finding or Note")
  table.insert(lines, "")
  table.insert(lines, "Select an item to delete:")
  table.insert(lines, "")
  
  for _, item in ipairs(all_items) do
    table.insert(lines, item.display)
  end
  
  local float = M.create_floating_window(lines, {
    title = " Delete Item ",
    filetype = "markdown"
  })
  
  -- Add delete keymap
  vim.api.nvim_buf_set_keymap(float.bufnr, "n", "<CR>", "", {
    noremap = true,
    silent = true,
    callback = function()
      local line_nr = vim.fn.line(".")
      local item_index = line_nr - 4 -- Account for header lines
      
      if item_index > 0 and item_index <= #all_items then
        local item = all_items[item_index]
        
        findings.delete_item(item.id)
        float.close()
      end
    end
  })
  
  -- Add direct delete keymap
  vim.api.nvim_buf_set_keymap(float.bufnr, "n", "d", "", {
    noremap = true,
    silent = true,
    callback = function()
      local line_nr = vim.fn.line(".")
      local item_index = line_nr - 4
      
      if item_index > 0 and item_index <= #all_items then
        local item = all_items[item_index]
        findings.delete_item(item.id)
        float.close()
      end
    end
  })
  
  return float
end


function M.show_items_picker(items, title)
  local lines = {}
  local display_items = {}
  
  -- Header
  table.insert(lines, "# " .. title)
  table.insert(lines, "")
  table.insert(display_items, nil)
  table.insert(display_items, nil)
  
  -- Items
  for i, item in ipairs(items) do
    local type_emoji = item.type == "finding" and "🚨" or "📝"
    
    local desc = item.description or item.content or "No description"
    if #desc > 60 then
      desc = desc:sub(1, 57) .. "..."
    end
    
    local line = string.format("%d. %s %s", i, type_emoji, desc)
    table.insert(lines, line)
    table.insert(display_items, item)
  end
  
  table.insert(lines, "")
  table.insert(lines, "Press <CR> to view details, 'dd' to delete, <Esc> or 'q' to close")
  table.insert(display_items, nil)
  table.insert(display_items, nil)
  
  local float = M.create_floating_window(lines, {
    title = " " .. title .. " ",
    filetype = "markdown"
  })
  
  -- Add navigation keymap
  vim.api.nvim_buf_set_keymap(float.bufnr, "n", "<CR>", "", {
    noremap = true,
    silent = true,
    callback = function()
      local line_nr = vim.fn.line(".")
      local item = display_items[line_nr]
      
      if item then
        M.show_finding_details(item, function()
          -- Callback to return to picker
          M.show_items_picker(items, title)
        end)
      else
        -- Debug: try to find the item by looking for numbered lines
        local current_line = vim.api.nvim_buf_get_lines(0, line_nr - 1, line_nr, false)[1]
        if current_line then
          local item_num = current_line:match("^(%d+)%.")
          if item_num then
            local idx = tonumber(item_num)
            if idx and items[idx] then
              M.show_finding_details(items[idx], function()
                -- Callback to return to picker
                M.show_items_picker(items, title)
              end)
            end
          end
        end
      end
    end
  })
  
  -- Add delete keymap
  vim.api.nvim_buf_set_keymap(float.bufnr, "n", "dd", "", {
    noremap = true,
    silent = true,
    callback = function()
      local line_nr = vim.fn.line(".")
      local item = display_items[line_nr]
      
      if item then
        -- Delete the item
        local findings = require("audit.findings")
        if findings.delete_item(item.id) then
          float.close()
          -- Refresh the list by removing the deleted item and reopening
          local updated_items = {}
          for _, existing_item in ipairs(items) do
            if existing_item.id ~= item.id then
              table.insert(updated_items, existing_item)
            end
          end
          
          if #updated_items > 0 then
            M.show_items_picker(updated_items, title)
          else
            vim.notify("All items deleted", vim.log.levels.INFO)
          end
        end
      else
        -- Fallback: try to find item by numbered line
        local current_line = vim.api.nvim_buf_get_lines(0, line_nr - 1, line_nr, false)[1]
        if current_line then
          local item_num = current_line:match("^(%d+)%.")
          if item_num then
            local idx = tonumber(item_num)
            if idx and items[idx] then
              local findings = require("audit.findings")
              if findings.delete_item(items[idx].id) then
                float.close()
                -- Refresh the list
                local updated_items = {}
                for i, existing_item in ipairs(items) do
                  if i ~= idx then
                    table.insert(updated_items, existing_item)
                  end
                end
                
                if #updated_items > 0 then
                  M.show_items_picker(updated_items, title)
                else
                  vim.notify("All items deleted", vim.log.levels.INFO)
                end
              end
            end
          end
        end
      end
    end
  })
  
  return float
end

return M