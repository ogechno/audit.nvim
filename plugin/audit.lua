-- Auto-loading script for audit.nvim
if vim.g.loaded_audit then
  return
end
vim.g.loaded_audit = 1

-- Set up the plugin when Neovim starts
vim.api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = function()
    -- Only auto-setup if user hasn't called setup() manually
    if not vim.g.audit_manual_setup then
      require("audit").setup()
    end
  end,
})