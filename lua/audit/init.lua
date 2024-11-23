--[[
  audit.nvim - Main plugin entry point
  
  This module handles plugin initialization, user command creation,
  key mapping setup, and autocommand registration.
--]]

local M = {}

-- Safe require with error handling
local function safe_require(module)
  local ok, result = pcall(require, module)
  if not ok then
    vim.notify("audit.nvim: Failed to load " .. module .. ": " .. result, vim.log.levels.ERROR)
    return nil
  end
  return result
end

local config = safe_require("audit.config")
local findings = safe_require("audit.findings")
local highlights = safe_require("audit.highlights")
local git = safe_require("audit.git")
local ui = safe_require("audit.ui")

-- Early exit if core modules failed to load
if not config or not findings then
  vim.notify("audit.nvim: Core modules failed to load, plugin disabled", vim.log.levels.ERROR)
  return M
end

-- Initialize the plugin with user configuration
-- @param opts table: User configuration options
M.setup = function(opts)
  -- Ensure safe initialization
  if not config then
    vim.notify("audit.nvim: Config module not loaded", vim.log.levels.ERROR)
    return
  end
  
  config.setup(opts)
  
  -- Initialize components
  if highlights then
    highlights.setup()
  end
  
  if findings then
    findings.setup()
  end
  
  -- Create user commands
  M.create_commands()
  
  -- Set up key mappings
  M.setup_mappings()
  
  -- Set up autocommands  
  M.setup_autocommands()
end

-- Create all user commands for the plugin
M.create_commands = function()
  if not findings then
    return
  end
  
  local commands = {
    { "AuditAddFinding", function(args)
        local severity = args.args ~= "" and args.args or "medium"
        findings.add_finding(severity)
      end, {
        nargs = "?",
        complete = function() return { "high", "medium", "low", "info" } end,
        desc = "Add an audit finding to the current selection"
      }
    },
    { "AuditAddNote", findings.add_note, { desc = "Add an audit note to the current selection" } },
    { "AuditCopyPermalink", function() if git then git.copy_permalink() end end, { desc = "Copy git permalink for current line" } },
    { "AuditListFindings", function() if ui then ui.show_findings_list() end end, { desc = "Show list of all findings" } },
    { "AuditExport", function(args)
        local format = args.args ~= "" and args.args or "markdown"
        findings.export_findings(format)
      end, {
        nargs = "?",
        complete = function() return { "markdown", "json" } end,
        desc = "Export findings to file"
      }
    },
    { "AuditToggle", function() if highlights then highlights.toggle_visibility() end end, { desc = "Toggle finding visibility" } },
    { "AuditDelete", function(args)
        if args.args ~= "" then
          findings.delete_item(args.args)
        elseif ui then
          ui.show_delete_picker()
        end
      end, {
        nargs = "?",
        desc = "Delete a finding or note by ID"
      }
    },
    { "AuditDeleteHere", findings.delete_at_cursor, { desc = "Delete finding or note at cursor position" } },
    { "AuditShowHere", findings.show_at_cursor, { desc = "Show finding or note details at cursor position" } },
    { "AuditSearchFindings", function()
        if pcall(require, "telescope") then
          require("audit.telescope").search_findings()
        elseif ui then
          ui.search_findings_fallback()
        end
      end, { desc = "Search findings (requires Telescope)" }
    }
  }
  
  for _, cmd in ipairs(commands) do
    vim.api.nvim_create_user_command(cmd[1], cmd[2], cmd[3])
  end
  
end

M.setup_mappings = function()
  local mappings = config.get("mappings")
  local opts = { noremap = true, silent = true, desc = "Audit" }
  
  vim.keymap.set({"n", "v"}, mappings.add_finding, "<cmd>AuditAddFinding<cr>", 
    vim.tbl_extend("force", opts, { desc = "Add finding" }))
  vim.keymap.set({"n", "v"}, mappings.add_note, "<cmd>AuditAddNote<cr>",
    vim.tbl_extend("force", opts, { desc = "Add note" }))
  vim.keymap.set("n", mappings.copy_permalink, "<cmd>AuditCopyPermalink<cr>",
    vim.tbl_extend("force", opts, { desc = "Copy permalink" }))
  vim.keymap.set("n", mappings.search_findings, "<cmd>AuditSearchFindings<cr>",
    vim.tbl_extend("force", opts, { desc = "Search findings" }))
  vim.keymap.set("n", mappings.list_findings, "<cmd>AuditListFindings<cr>",
    vim.tbl_extend("force", opts, { desc = "List findings" }))
  vim.keymap.set("n", mappings.export_findings, "<cmd>AuditExport<cr>",
    vim.tbl_extend("force", opts, { desc = "Export findings" }))
  vim.keymap.set("n", mappings.toggle_findings, "<cmd>AuditToggle<cr>",
    vim.tbl_extend("force", opts, { desc = "Toggle findings" }))
  vim.keymap.set("n", mappings.delete_item, "<cmd>AuditDelete<cr>",
    vim.tbl_extend("force", opts, { desc = "Delete finding/note" }))
  vim.keymap.set("n", mappings.delete_here, "<cmd>AuditDeleteHere<cr>",
    vim.tbl_extend("force", opts, { desc = "Delete at cursor" }))
  vim.keymap.set("n", mappings.show_here, "<cmd>AuditShowHere<cr>",
    vim.tbl_extend("force", opts, { desc = "Show details at cursor" }))
end

M.setup_autocommands = function()
  local group = vim.api.nvim_create_augroup("Audit", { clear = true })
  
  -- Auto-save on buffer write
  vim.api.nvim_create_autocmd("BufWritePost", {
    group = group,
    callback = function()
      if config and config.get("auto_save") and findings then
        findings.save_findings()
      end
    end,
  })
  
  -- Refresh highlights when entering a buffer
  vim.api.nvim_create_autocmd("BufEnter", {
    group = group,
    callback = function()
      if highlights then
        highlights.refresh_buffer()
      end
    end,
  })
end

-- API exports
M.add_finding = findings.add_finding
M.add_note = findings.add_note
M.copy_permalink = git.copy_permalink
M.get_findings = findings.get_findings
M.export = findings.export_findings

return M