--[[
  audit.nvim - Storage Module
  
  This module handles data persistence for audit findings and notes.
  It manages JSON file storage, directory creation, and data serialization.
--]]

local M = {}

local config = require("audit.config")
local uv = vim.loop

function M.get_storage_dir()
  local cwd = vim.fn.getcwd()
  local storage_dir = config.get("storage_dir")
  return cwd .. "/" .. storage_dir
end

function M.ensure_storage_dir()
  local dir = M.get_storage_dir()
  local stat = uv.fs_stat(dir)
  if not stat then
    local success = vim.fn.mkdir(dir, "p")
    if success == 0 then
      vim.notify("Failed to create audit storage directory: " .. dir, vim.log.levels.ERROR)
      return false
    end
  end
  return true
end

function M.get_user_file()
  local username = os.getenv("USER") or os.getenv("USERNAME") or "unknown"
  return M.get_storage_dir() .. "/" .. username .. ".json"
end

-- Load audit data from the user's JSON file
-- @return table: Loaded data or default structure if file doesn't exist
function M.load_data()
  if not M.ensure_storage_dir() then
    return {}
  end
  
  local file_path = M.get_user_file()
  local file = io.open(file_path, "r")
  if not file then
    return {
      findings = {},
      notes = {},
      metadata = {
        version = "1.0",
        created = os.date("%Y-%m-%d %H:%M:%S"),
        last_modified = os.date("%Y-%m-%d %H:%M:%S")
      }
    }
  end
  
  local content = file:read("*all")
  file:close()
  
  local success, data = pcall(vim.json.decode, content)
  if not success then
    vim.notify("Failed to parse audit data file: " .. file_path, vim.log.levels.WARN)
    return {}
  end
  
  return data
end

function M.save_data(data)
  if not M.ensure_storage_dir() then
    return false
  end
  
  data.metadata = data.metadata or {}
  data.metadata.last_modified = os.date("%Y-%m-%d %H:%M:%S")
  data.metadata.version = "1.0"
  
  local file_path = M.get_user_file()
  local file = io.open(file_path, "w")
  if not file then
    vim.notify("Failed to open audit data file for writing: " .. file_path, vim.log.levels.ERROR)
    return false
  end
  
  local json_content = vim.json.encode(data)
  file:write(json_content)
  file:close()
  
  return true
end

function M.get_relative_path(absolute_path)
  local cwd = vim.fn.getcwd()
  if absolute_path:sub(1, #cwd) == cwd then
    return absolute_path:sub(#cwd + 2) -- +2 to remove leading slash
  end
  return absolute_path
end

function M.generate_id()
  local timestamp = os.time()
  local random = math.random(1000, 9999)
  return string.format("%d_%d", timestamp, random)
end

return M