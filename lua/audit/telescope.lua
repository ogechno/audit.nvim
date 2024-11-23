local M = {}

-- Telescope integration for audit findings
local has_telescope, telescope = pcall(require, "telescope")
if not has_telescope then
  return M
end

local pickers = require("telescope.pickers")
local finders = require("telescope.finders")
local conf = require("telescope.config").values
local actions = require("telescope.actions")
local action_state = require("telescope.actions.state")
local previewers = require("telescope.previewers")
local utils = require("telescope.utils")

local ui = require("audit.ui")

function M.search_findings(opts)
  opts = opts or {}
  
  local findings = require("audit.findings")
  local data = findings.get_findings()
  
  local all_items = {}
  
  -- Collect findings
  for _, finding in ipairs(data.findings or {}) do
    local entry = {
      item = finding,
      display = string.format("[%s] %s", 
        finding.severity:upper(), finding.description),
      ordinal = finding.description .. " " .. finding.file,
      filename = finding.file,
      lnum = finding.start_line,
      col = finding.start_col,
      text = finding.text,
      type = "finding",
      resolved = finding.resolved
    }
    table.insert(all_items, entry)
  end
  
  -- Collect notes
  for _, note in ipairs(data.notes or {}) do
    local entry = {
      item = note,
      display = string.format("[NOTE] %s", note.content),
      ordinal = note.content .. " " .. note.file,
      filename = note.file,
      lnum = note.start_line,
      col = note.start_col,
      text = note.text,
      type = "note"
    }
    table.insert(all_items, entry)
  end
  
  if #all_items == 0 then
    vim.notify("No findings or notes found", vim.log.levels.INFO)
    return
  end
  
  pickers.new(opts, {
    prompt_title = "Audit Findings",
    finder = finders.new_table({
      results = all_items,
      entry_maker = function(entry)
        local display = entry.display
        if entry.resolved then
          display = "✅ " .. display
        elseif entry.type == "finding" then
          display = "❌ " .. display
        else
          display = "📝 " .. display
        end
        
        return {
          value = entry.item,
          display = display,
          ordinal = entry.ordinal,
          filename = entry.filename,
          lnum = entry.lnum,
          col = entry.col,
          text = entry.text,
          type = entry.type,
        }
      end,
    }),
    sorter = conf.generic_sorter(opts),
    previewer = M.create_finding_previewer(),
    attach_mappings = function(prompt_bufnr, map)
      actions.select_default:replace(function()
        actions.close(prompt_bufnr)
        local entry = action_state.get_selected_entry()
        if entry then
          ui.jump_to_finding(entry.value)
        end
      end)
      
      -- Show detailed view
      map("i", "<C-d>", function()
        local entry = action_state.get_selected_entry()
        if entry then
          actions.close(prompt_bufnr)
          ui.show_finding_details(entry.value)
        end
      end)
      
      -- Toggle resolved status (only for findings)
      map("i", "<C-r>", function()
        local entry = action_state.get_selected_entry()
        if entry and entry.type == "finding" then
          require("audit.findings").toggle_finding_resolved(entry.value.id)
          -- Refresh the picker
          M.search_findings(opts)
        end
      end)
      
      -- Delete finding/note
      map("i", "<C-x>", function()
        local entry = action_state.get_selected_entry()
        if entry then
          local confirm = vim.fn.confirm(
            string.format("Delete %s: %s?", entry.type,
              entry.value.description or entry.value.content or "Unknown"),
            "&Yes\n&No", 2
          )
          
          if confirm == 1 then
            require("audit.findings").delete_item(entry.value.id)
            -- Refresh the picker
            M.search_findings(opts)
          end
        end
      end)
      
      return true
    end,
  }):find()
end

function M.create_finding_previewer()
  return previewers.new_buffer_previewer({
    title = "Finding Preview",
    define_preview = function(self, entry, status)
      local finding = entry.value
      
      -- Set up the preview buffer
      local preview_lines = {}
      
      -- Header
      table.insert(preview_lines, "Finding Details")
      table.insert(preview_lines, string.rep("-", 40))
      table.insert(preview_lines, "")
      
      -- Basic info
      table.insert(preview_lines, "Type: " .. (finding.type or "unknown"))
      if finding.severity then
        table.insert(preview_lines, "Severity: " .. finding.severity:upper())
      end
      table.insert(preview_lines, "File: " .. (finding.file or "unknown"))
      table.insert(preview_lines, string.format("Location: lines %d-%d", 
        finding.start_line or 0, finding.end_line or 0))
      table.insert(preview_lines, "Created: " .. (finding.created or "unknown"))
      
      if finding.resolved then
        table.insert(preview_lines, "Status: RESOLVED ✅")
        if finding.resolved_at then
          table.insert(preview_lines, "Resolved: " .. finding.resolved_at)
        end
      else
        table.insert(preview_lines, "Status: OPEN ❌")
      end
      
      table.insert(preview_lines, "")
      
      -- Description
      local desc = finding.description or finding.content or "No description"
      table.insert(preview_lines, "Description:")
      table.insert(preview_lines, desc)
      table.insert(preview_lines, "")
      
      -- Code snippet
      if finding.text and finding.text ~= "" then
        table.insert(preview_lines, "Code:")
        table.insert(preview_lines, string.rep("-", 20))
        local code_lines = vim.split(finding.text, "\\n")
        for _, line in ipairs(code_lines) do
          table.insert(preview_lines, line)
        end
      end
      
      vim.api.nvim_buf_set_lines(self.state.bufnr, 0, -1, false, preview_lines)
      
      -- Set filetype for basic highlighting
      vim.api.nvim_buf_set_option(self.state.bufnr, "filetype", "text")
    end
  })
end

function M.search_files_with_findings(opts)
  opts = opts or {}
  
  local findings = require("audit.findings")
  local data = findings.get_findings()
  
  -- Collect files that have findings
  local files_with_findings = {}
  local file_counts = {}
  
  for _, finding in ipairs(data.findings or {}) do
    if not file_counts[finding.file] then
      file_counts[finding.file] = {
        findings = 0,
        notes = 0,
        resolved = 0
      }
    end
    
    if finding.resolved then
      file_counts[finding.file].resolved = file_counts[finding.file].resolved + 1
    else
      file_counts[finding.file].findings = file_counts[finding.file].findings + 1
    end
  end
  
  for _, note in ipairs(data.notes or {}) do
    if not file_counts[note.file] then
      file_counts[note.file] = {
        findings = 0,
        notes = 0,
        resolved = 0
      }
    end
    file_counts[note.file].notes = file_counts[note.file].notes + 1
  end
  
  for file, counts in pairs(file_counts) do
    table.insert(files_with_findings, {
      filename = file,
      counts = counts,
      display = string.format("%s (%d findings, %d notes, %d resolved)", 
        file, counts.findings, counts.notes, counts.resolved)
    })
  end
  
  if #files_with_findings == 0 then
    vim.notify("No files with findings found", vim.log.levels.INFO)
    return
  end
  
  pickers.new(opts, {
    prompt_title = "Files with Findings",
    finder = finders.new_table({
      results = files_with_findings,
      entry_maker = function(entry)
        return {
          value = entry.filename,
          display = entry.display,
          ordinal = entry.filename,
          filename = entry.filename
        }
      end,
    }),
    sorter = conf.file_sorter(opts),
    previewer = conf.file_previewer(opts),
    attach_mappings = function(prompt_bufnr, map)
      actions.select_default:replace(function()
        actions.close(prompt_bufnr)
        local entry = action_state.get_selected_entry()
        if entry then
          vim.cmd("edit " .. vim.fn.fnameescape(entry.value))
        end
      end)
      
      -- Show findings for this file
      map("i", "<C-f>", function()
        local entry = action_state.get_selected_entry()
        if entry then
          actions.close(prompt_bufnr)
          M.search_findings_in_file(entry.value)
        end
      end)
      
      return true
    end,
  }):find()
end

function M.search_findings_in_file(filename)
  local findings = require("audit.findings")
  local buffer_findings = findings.get_buffer_findings(filename)
  
  if #buffer_findings == 0 then
    vim.notify("No findings in file: " .. filename, vim.log.levels.INFO)
    return
  end
  
  local entries = {}
  for _, item in ipairs(buffer_findings) do
    local display
    if item.type == "finding" then
      display = string.format("[%s] %s", item.severity:upper(), item.description)
      if item.resolved then
        display = "✅ " .. display
      else
        display = "❌ " .. display
      end
    else
      display = "📝 [NOTE] " .. item.content
    end
    
    table.insert(entries, {
      item = item,
      display = display,
      ordinal = (item.description or item.content) .. " " .. item.start_line,
      filename = filename,
      lnum = item.start_line,
      col = item.start_col,
      text = item.text
    })
  end
  
  pickers.new({}, {
    prompt_title = "Findings in " .. filename,
    finder = finders.new_table({
      results = entries,
      entry_maker = function(entry)
        return {
          value = entry.item,
          display = entry.display,
          ordinal = entry.ordinal,
          filename = entry.filename,
          lnum = entry.lnum,
          col = entry.col,
          text = entry.text
        }
      end,
    }),
    sorter = conf.generic_sorter({}),
    previewer = M.create_finding_previewer(),
    attach_mappings = function(prompt_bufnr, map)
      actions.select_default:replace(function()
        actions.close(prompt_bufnr)
        local entry = action_state.get_selected_entry()
        if entry then
          ui.jump_to_finding(entry.value)
        end
      end)
      
      return true
    end,
  }):find()
end

-- Setup function for telescope extension
function M.setup()
  return telescope.register_extension({
    exports = {
      findings = M.search_findings,
      files_with_findings = M.search_files_with_findings,
    },
  })
end

return M