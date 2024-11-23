local M = {}

local config = require("audit.config")

function M.is_git_repo()
  local result = vim.fn.system("git rev-parse --is-inside-work-tree")
  return vim.trim(result) == "true"
end

function M.get_git_root()
  if not M.is_git_repo() then
    return nil
  end
  
  local result = vim.fn.system("git rev-parse --show-toplevel")
  if vim.v.shell_error ~= 0 then
    return nil
  end
  
  return vim.trim(result)
end

function M.get_current_branch()
  if not M.is_git_repo() then
    return nil
  end
  
  local result = vim.fn.system("git branch --show-current")
  if vim.v.shell_error ~= 0 then
    return nil
  end
  
  return vim.trim(result)
end

function M.get_current_commit()
  if not M.is_git_repo() then
    return nil
  end
  
  local result = vim.fn.system("git rev-parse HEAD")
  if vim.v.shell_error ~= 0 then
    return nil
  end
  
  return vim.trim(result)
end

function M.get_remote_url(remote_name)
  remote_name = remote_name or config.get("git").preferred_remote or "origin"
  
  if not M.is_git_repo() then
    return nil
  end
  
  local result = vim.fn.system("git remote get-url " .. remote_name)
  if vim.v.shell_error ~= 0 then
    -- Try to get any remote if preferred doesn't exist
    result = vim.fn.system("git remote")
    local remotes = vim.split(vim.trim(result), "\\n")
    if #remotes > 0 then
      result = vim.fn.system("git remote get-url " .. remotes[1])
      if vim.v.shell_error ~= 0 then
        return nil
      end
    else
      return nil
    end
  end
  
  return vim.trim(result)
end

function M.parse_remote_url(url)
  if not url then
    return nil
  end
  
  -- Handle SSH URLs like git@github.com:user/repo.git
  local ssh_pattern = "git@([^:]+):([^/]+)/(.+)%.git"
  local host, user, repo = url:match(ssh_pattern)
  
  if host and user and repo then
    return {
      host = host,
      user = user,
      repo = repo,
      protocol = "ssh"
    }
  end
  
  -- Handle HTTPS URLs like https://github.com/user/repo.git
  local https_pattern = "https://([^/]+)/([^/]+)/(.+)%.git"
  host, user, repo = url:match(https_pattern)
  
  if host and user and repo then
    return {
      host = host,
      user = user,
      repo = repo,
      protocol = "https"
    }
  end
  
  -- Handle HTTPS URLs without .git suffix
  https_pattern = "https://([^/]+)/([^/]+)/(.+)"
  host, user, repo = url:match(https_pattern)
  
  if host and user and repo then
    return {
      host = host,
      user = user,
      repo = repo,
      protocol = "https"
    }
  end
  
  return nil
end

function M.get_file_relative_path(file_path)
  local git_root = M.get_git_root()
  if not git_root then
    return file_path
  end
  
  -- Convert to absolute path if needed
  if not vim.startswith(file_path, "/") then
    file_path = vim.fn.expand(file_path)
  end
  
  -- Make relative to git root
  if vim.startswith(file_path, git_root) then
    return file_path:sub(#git_root + 2) -- +2 to remove leading slash
  end
  
  return file_path
end

function M.build_permalink(remote_info, file_path, line_number, commit_hash)
  if not remote_info then
    return nil
  end
  
  local base_url
  
  -- Build base URL based on host
  if remote_info.host == "github.com" then
    base_url = string.format("https://github.com/%s/%s", remote_info.user, remote_info.repo)
  elseif remote_info.host == "gitlab.com" then
    base_url = string.format("https://gitlab.com/%s/%s", remote_info.user, remote_info.repo)
  elseif remote_info.host:find("gitlab") then
    -- Generic GitLab instance
    base_url = string.format("https://%s/%s/%s", remote_info.host, remote_info.user, remote_info.repo)
  else
    -- Try generic format - might work for other Git hosting services
    base_url = string.format("https://%s/%s/%s", remote_info.host, remote_info.user, remote_info.repo)
  end
  
  -- Build the full URL
  local url
  if remote_info.host == "github.com" then
    if line_number then
      url = string.format("%s/blob/%s/%s#L%d", base_url, commit_hash, file_path, line_number)
    else
      url = string.format("%s/blob/%s/%s", base_url, commit_hash, file_path)
    end
  elseif remote_info.host == "gitlab.com" or remote_info.host:find("gitlab") then
    if line_number then
      url = string.format("%s/-/blob/%s/%s#L%d", base_url, commit_hash, file_path, line_number)
    else
      url = string.format("%s/-/blob/%s/%s", base_url, commit_hash, file_path)
    end
  else
    -- Generic fallback
    if line_number then
      url = string.format("%s/blob/%s/%s#L%d", base_url, commit_hash, file_path, line_number)
    else
      url = string.format("%s/blob/%s/%s", base_url, commit_hash, file_path)
    end
  end
  
  return url
end

function M.copy_permalink(line_number)
  -- Get current line if not specified
  line_number = line_number or vim.fn.line(".")
  
  if not M.is_git_repo() then
    vim.notify("Not in a git repository", vim.log.levels.WARN)
    return nil
  end
  
  -- Get current file path
  local file_path = vim.api.nvim_buf_get_name(0)
  if file_path == "" then
    vim.notify("Cannot create permalink for unnamed buffer", vim.log.levels.WARN)
    return nil
  end
  
  -- Get git information
  local commit_hash = M.get_current_commit()
  if not commit_hash then
    vim.notify("Failed to get current commit hash", vim.log.levels.ERROR)
    return nil
  end
  
  local remote_url = M.get_remote_url()
  if not remote_url then
    vim.notify("No git remote found", vim.log.levels.WARN)
    return nil
  end
  
  local remote_info = M.parse_remote_url(remote_url)
  if not remote_info then
    vim.notify("Failed to parse remote URL: " .. remote_url, vim.log.levels.ERROR)
    return nil
  end
  
  -- Get file path relative to git root
  local relative_path = M.get_file_relative_path(file_path)
  
  -- Build permalink
  local permalink = M.build_permalink(remote_info, relative_path, line_number, commit_hash)
  if not permalink then
    vim.notify("Failed to build permalink", vim.log.levels.ERROR)
    return nil
  end
  
  -- Copy to clipboard
  vim.fn.setreg("+", permalink)
  vim.fn.setreg("*", permalink) -- Also set primary selection on Linux
  
  vim.notify("Copied permalink: " .. permalink, vim.log.levels.INFO)
  
  -- Optionally open in browser
  local browser_cmd = config.get("git").browser_command
  if browser_cmd then
    vim.fn.system(browser_cmd .. " " .. vim.fn.shellescape(permalink))
  end
  
  return permalink
end

function M.copy_file_permalink()
  return M.copy_permalink(nil) -- No specific line
end

function M.get_blame_info(line_number)
  line_number = line_number or vim.fn.line(".")
  
  if not M.is_git_repo() then
    return nil
  end
  
  local file_path = vim.api.nvim_buf_get_name(0)
  if file_path == "" then
    return nil
  end
  
  local cmd = string.format("git blame -L %d,%d --porcelain %s", 
    line_number, line_number, vim.fn.shellescape(file_path))
  
  local result = vim.fn.system(cmd)
  if vim.v.shell_error ~= 0 then
    return nil
  end
  
  local lines = vim.split(result, "\\n")
  if #lines == 0 then
    return nil
  end
  
  local commit_hash = lines[1]:match("^([a-f0-9]+)")
  local author, author_time, summary
  
  for _, line in ipairs(lines) do
    if line:match("^author ") then
      author = line:match("^author (.+)")
    elseif line:match("^author%-time ") then
      author_time = tonumber(line:match("^author%-time (%d+)"))
    elseif line:match("^summary ") then
      summary = line:match("^summary (.+)")
    end
  end
  
  return {
    commit = commit_hash,
    author = author,
    time = author_time and os.date("%Y-%m-%d %H:%M:%S", author_time),
    summary = summary
  }
end

function M.open_in_browser(url)
  local browser_cmd = config.get("git").browser_command
  
  if not browser_cmd then
    -- Auto-detect browser command
    if vim.fn.has("mac") == 1 then
      browser_cmd = "open"
    elseif vim.fn.has("unix") == 1 then
      browser_cmd = "xdg-open"
    elseif vim.fn.has("win32") == 1 then
      browser_cmd = "start"
    else
      vim.notify("Cannot auto-detect browser command. Please set config.git.browser_command", vim.log.levels.WARN)
      return false
    end
  end
  
  local cmd = browser_cmd .. " " .. vim.fn.shellescape(url)
  local result = vim.fn.system(cmd)
  
  return vim.v.shell_error == 0
end

return M