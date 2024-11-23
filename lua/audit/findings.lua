--[[
  audit.nvim - Findings Management Module
  
  This module handles creating, storing, and managing security findings and notes.
  It provides the core functionality for adding findings to code, managing their
  lifecycle, and exporting them to various formats.
--]]

local M = {}

local config = require("audit.config")
local storage = require("audit.storage")


-- In-memory cache of current findings
M._data = {}

function M.setup()
	M._data = storage.load_data()
	M._data.findings = M._data.findings or {}
	M._data.notes = M._data.notes or {}
end

function M.save_findings()
	storage.save_data(M._data)
end

local function save_and_refresh()
	if config.get("auto_save") then
		M.save_findings()
	end
	require("audit.highlights").refresh_buffer()
end

-- Get the current selection (visual mode) or current line
-- @return table: Selection data with start_line, start_col, end_line, end_col
function M.get_current_selection()
	local mode = vim.fn.mode()
	local start_pos, end_pos

	if mode == "v" or mode == "V" or mode == "\22" then -- Visual mode
		vim.cmd("normal! \\<Esc>")
		start_pos = vim.fn.getpos("'<")
		end_pos = vim.fn.getpos("'>")
	else
		-- Use current line
		local line = vim.fn.line(".")
		start_pos = { 0, line, 1, 0 }
		end_pos = { 0, line, vim.fn.col("$"), 0 }
	end

	return {
		start_line = start_pos[2],
		start_col = start_pos[3],
		end_line = end_pos[2],
		end_col = end_pos[3],
	}
end

function M.get_selection_text(selection)
	local lines = vim.api.nvim_buf_get_lines(0, selection.start_line - 1, selection.end_line, false)

	if #lines == 0 then
		return ""
	end

	-- Handle single line selection
	if #lines == 1 then
		local line = lines[1]
		if selection.start_col < selection.end_col then
			return line:sub(selection.start_col, selection.end_col - 1)
		else
			return line
		end
	end

	-- Handle multi-line selection
	lines[1] = lines[1]:sub(selection.start_col)
	lines[#lines] = lines[#lines]:sub(1, selection.end_col - 1)

	return table.concat(lines, "\\n")
end

-- Add a security finding to the current selection
-- @param severity string: Severity level (high/medium/low/info)
-- @return table|nil: Created finding or nil if cancelled
function M.add_finding(severity)
	severity = severity or "medium"
	local valid_severities = { high = true, medium = true, low = true, info = true }
	if not valid_severities[severity] then
		vim.notify("Invalid severity: " .. severity, vim.log.levels.WARN)
		return
	end

	local file_path = storage.get_relative_path(vim.api.nvim_buf_get_name(0))
	if file_path == "" then
		vim.notify("Cannot add finding to unnamed buffer", vim.log.levels.WARN)
		return
	end

	local selection = M.get_current_selection()
	local text = M.get_selection_text(selection)

	-- Get description from user
	local description = vim.fn.input("Finding description: ")
	-- Clear the input field
	vim.cmd("redraw")
	if description == "" then
		vim.notify("Finding cancelled - no description provided", vim.log.levels.INFO)
		return
	end

	local finding = {
		id = storage.generate_id(),
		type = "finding",
		severity = severity,
		file = file_path,
		start_line = selection.start_line,
		start_col = selection.start_col,
		end_line = selection.end_line,
		end_col = selection.end_col,
		text = text,
		description = description,
		created = os.date("%Y-%m-%d %H:%M:%S"),
	}

	table.insert(M._data.findings, finding)
	save_and_refresh()

	-- Simple notification
	-- vim.notify("Finding added", vim.log.levels.INFO)
	return finding
end

function M.add_note()
	local file_path = storage.get_relative_path(vim.api.nvim_buf_get_name(0))
	if file_path == "" then
		vim.notify("Cannot add note to unnamed buffer", vim.log.levels.WARN)
		return
	end

	local selection = M.get_current_selection()
	local text = M.get_selection_text(selection)

	-- Get note content from user
	local content = vim.fn.input("Note: ")
	-- Clear the input field
	vim.cmd("redraw")
	if content == "" then
		vim.notify("Note cancelled - no content provided", vim.log.levels.INFO)
		return
	end

	local note = {
		id = storage.generate_id(),
		type = "note",
		file = file_path,
		start_line = selection.start_line,
		start_col = selection.start_col,
		end_line = selection.end_line,
		end_col = selection.end_col,
		text = text,
		content = content,
		created = os.date("%Y-%m-%d %H:%M:%S"),
	}

	table.insert(M._data.notes, note)
	save_and_refresh()

	-- vim.notify("Note added", vim.log.levels.INFO)
	return note
end



local function delete_item_from_list(list, item_id, item_type)
	for i, item in ipairs(list) do
		if item.id == item_id then
			table.remove(list, i)
			save_and_refresh()
			
			local description = item.description or item.content or "Unknown"
			vim.notify("Deleted " .. item_type .. ": " .. description, vim.log.levels.INFO)
			return true
		end
	end

	vim.notify(item_type:gsub("^%l", string.upper) .. " not found: " .. item_id, vim.log.levels.WARN)
	return false
end

function M.delete_finding(finding_id)
	return delete_item_from_list(M._data.findings, finding_id, "finding")
end

function M.delete_note(note_id)
	return delete_item_from_list(M._data.notes, note_id, "note")
end

function M.delete_item(item_id)
	-- Find the item first to determine its type
	for _, finding in ipairs(M._data.findings) do
		if finding.id == item_id then
			return M.delete_finding(item_id)
		end
	end
	
	for _, note in ipairs(M._data.notes) do
		if note.id == item_id then
			return M.delete_note(item_id)
		end
	end
	
	vim.notify("Item not found: " .. item_id, vim.log.levels.WARN)
	return false
end

function M.delete_at_cursor()
	local file_path = storage.get_relative_path(vim.api.nvim_buf_get_name(0))
	if file_path == "" then
		vim.notify("Cannot delete from unnamed buffer", vim.log.levels.WARN)
		return false
	end

	local cursor_line = vim.fn.line(".")
	local buffer_findings = M.get_buffer_findings(file_path)
	local items_to_delete = {}

	-- Find all items at the cursor line
	for _, item in ipairs(buffer_findings) do
		if item.start_line == cursor_line then
			table.insert(items_to_delete, item)
		end
	end

	if #items_to_delete == 0 then
		vim.notify("No finding or note at current line", vim.log.levels.INFO)
		return false
	end

	-- If multiple items, delete all of them
	local deleted_count = 0
	for _, item in ipairs(items_to_delete) do
		if M.delete_item(item.id) then
			deleted_count = deleted_count + 1
		end
	end

	if deleted_count > 0 then
		vim.notify(string.format("Deleted %d item(s) at line %d", deleted_count, cursor_line), vim.log.levels.INFO)
		return true
	else
		vim.notify("Failed to delete items", vim.log.levels.ERROR)
		return false
	end
end

function M.show_at_cursor()
	local file_path = storage.get_relative_path(vim.api.nvim_buf_get_name(0))
	if file_path == "" then
		vim.notify("Cannot show details from unnamed buffer", vim.log.levels.WARN)
		return false
	end

	local cursor_line = vim.fn.line(".")
	local buffer_findings = M.get_buffer_findings(file_path)
	local items_at_cursor = {}

	-- Find all items at the cursor line
	for _, item in ipairs(buffer_findings) do
		if item.start_line == cursor_line then
			table.insert(items_at_cursor, item)
		end
	end

	if #items_at_cursor == 0 then
		vim.notify("No finding or note at current line", vim.log.levels.INFO)
		return false
	end

	local ui = require("audit.ui")
	
	if #items_at_cursor == 1 then
		-- Single item - show details directly
		ui.show_finding_details(items_at_cursor[1])
	else
		-- Multiple items - show picker
		ui.show_items_picker(items_at_cursor, "Items at line " .. cursor_line)
	end

	return true
end

function M.get_buffer_findings(file_path)
	file_path = file_path or storage.get_relative_path(vim.api.nvim_buf_get_name(0))

	local buffer_items = {}

	-- Add findings
	for _, finding in ipairs(M._data.findings) do
		if finding.file == file_path then
			table.insert(buffer_items, finding)
		end
	end

	-- Add notes
	for _, note in ipairs(M._data.notes) do
		if note.file == file_path then
			table.insert(buffer_items, note)
		end
	end

	-- Sort by line number
	table.sort(buffer_items, function(a, b)
		return a.start_line < b.start_line
	end)

	return buffer_items
end


function M.get_findings()
	return M._data
end

function M.export_findings(format)
	format = format or "markdown"
	local filename = "audit_report_" .. os.date("%Y%m%d_%H%M%S")
	
	if format == "markdown" then
		filename = filename .. ".md"
		local content = M.generate_markdown_report()
		local file = io.open(filename, "w")
		if file then
			file:write(content)
			file:close()
			vim.notify("Exported audit report to: " .. filename, vim.log.levels.INFO)
		else
			vim.notify("Failed to export audit report", vim.log.levels.ERROR)
		end
	elseif format == "json" then
		filename = filename .. ".json"
		local file = io.open(filename, "w")
		if file then
			file:write(vim.json.encode(M._data))
			file:close()
			vim.notify("Exported audit data to: " .. filename, vim.log.levels.INFO)
		else
			vim.notify("Failed to export audit data", vim.log.levels.ERROR)
		end
	else
		vim.notify("Unsupported export format: " .. format, vim.log.levels.ERROR)
	end
end

function M.generate_markdown_report()
	-- Count items for summary
	local finding_count = M._data.findings and #M._data.findings or 0
	local note_count = M._data.notes and #M._data.notes or 0
	
	-- Group findings by severity
	local findings_by_severity = {high = {}, medium = {}, low = {}, info = {}}
	if M._data.findings then
		for _, finding in ipairs(M._data.findings) do
			table.insert(findings_by_severity[finding.severity], finding)
		end
	end

	local output = {
		"# 🔍 Audit Report",
		"",
		"**Generated:** " .. os.date("%Y-%m-%d %H:%M:%S"),
		"**Total Findings:** " .. finding_count,
		"**Total Notes:** " .. note_count,
		""
	}

	-- Summary table
	if finding_count > 0 then
		table.insert(output, "## 📊 Summary")
		table.insert(output, "")
		table.insert(output, "| Severity | Count |")
		table.insert(output, "|----------|-------|")
		table.insert(output, string.format("| 🚨 High | %d |", #findings_by_severity.high))
		table.insert(output, string.format("| ⚠️ Medium | %d |", #findings_by_severity.medium))
		table.insert(output, string.format("| ℹ️ Low | %d |", #findings_by_severity.low))
		table.insert(output, string.format("| 💡 Info | %d |", #findings_by_severity.info))
		table.insert(output, "")
	end

	-- Export findings by severity
	if finding_count > 0 then
		table.insert(output, "## 🚨 Findings")
		table.insert(output, "")
		
		local severities = {"high", "medium", "low", "info"}
		local severity_emojis = {high = "🚨", medium = "⚠️", low = "ℹ️", info = "💡"}
		
		for _, severity in ipairs(severities) do
			local severity_findings = findings_by_severity[severity]
			if #severity_findings > 0 then
				table.insert(output, string.format("### %s %s Severity (%d)", 
					severity_emojis[severity], severity:gsub("^%l", string.upper), #severity_findings))
				table.insert(output, "")
				
				for i, finding in ipairs(severity_findings) do
					table.insert(output, string.format("#### %d. %s", i, finding.description))
					table.insert(output, "")
					table.insert(output, string.format("- **File:** `%s`", finding.file))
					table.insert(output, string.format("- **Location:** Lines %d-%d", finding.start_line, finding.end_line))
					table.insert(output, string.format("- **Created:** %s", finding.created))
					table.insert(output, string.format("- **Author:** %s", finding.created_by or "Unknown"))
					table.insert(output, "")
					
					if finding.text and finding.text ~= "" then
						table.insert(output, "**Code:**")
						table.insert(output, "")
						table.insert(output, "```")
						table.insert(output, finding.text)
						table.insert(output, "```")
						table.insert(output, "")
					end
					
					table.insert(output, "---")
					table.insert(output, "")
				end
			end
		end
	end

	-- Export notes
	if note_count > 0 then
		table.insert(output, "## 📝 Notes")
		table.insert(output, "")

		for i, note in ipairs(M._data.notes) do
			table.insert(output, string.format("### %d. %s", i, note.content))
			table.insert(output, "")
			table.insert(output, string.format("- **File:** `%s`", note.file))
			table.insert(output, string.format("- **Location:** Lines %d-%d", note.start_line, note.end_line))
			table.insert(output, string.format("- **Created:** %s", note.created))
			table.insert(output, string.format("- **Author:** %s", note.created_by or "Unknown"))
			table.insert(output, "")
			
			if note.text and note.text ~= "" then
				table.insert(output, "**Code:**")
				table.insert(output, "")
				table.insert(output, "```")
				table.insert(output, note.text)
				table.insert(output, "```")
				table.insert(output, "")
			end
			
			table.insert(output, "---")
			table.insert(output, "")
		end
	end

	return table.concat(output, "\n")
end

return M

