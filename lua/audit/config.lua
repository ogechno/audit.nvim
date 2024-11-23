local M = {}

M.defaults = {
  -- Storage configuration
  storage_dir = ".audit",
  auto_save = true,
  
  
  -- Signs configuration
  signs = {
    finding = "🚨",
    note = "📝",
  },
  
  
  -- Git integration
  git = {
    auto_detect_remote = true,
    preferred_remote = "origin",
    browser_command = nil, -- Auto-detect
  },
  
  -- UI configuration
  ui = {
    float_border = "rounded",
    width_ratio = 0.8,
    height_ratio = 0.8,
  },
  
  -- Key mappings
  mappings = {
    add_finding = "<leader>af",
    add_note = "<leader>an", 
    copy_permalink = "<leader>ac",
    search_findings = "<leader>as",
    list_findings = "<leader>al",
    export_findings = "<leader>ae",
    toggle_findings = "<leader>at",
    delete_item = "<leader>ad",
    delete_here = "<leader>ax",
    show_here = "<leader>ai",
  },
}

M.options = {}

function M.setup(opts)
  M.options = vim.tbl_deep_extend("force", M.defaults, opts or {})
end

function M.get(key)
  if key then
    return M.options[key]
  end
  return M.options
end

return M