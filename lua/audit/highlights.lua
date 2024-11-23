--[[
  audit.nvim - Highlights Module
  
  This module manages emoji signs in the gutter for findings and notes.
--]]

local M = {}

local config = require("audit.config")

M.sign_group = "audit_signs"
M.visible = true

function M.setup()
	M.setup_signs()
end

function M.setup_signs()
	local signs = config.get("signs")

	vim.fn.sign_define("AuditFinding", {
		text = signs.finding,
		texthl = "",
		linehl = "",
		numhl = "",
	})

	vim.fn.sign_define("AuditNote", {
		text = signs.note,
		texthl = "",
		linehl = "",
		numhl = "",
	})
end

-- Refresh emoji signs for the current buffer
-- @param bufnr number: Buffer number (defaults to current buffer)
function M.refresh_buffer(bufnr)
	if not M.visible then
		return
	end

	bufnr = bufnr or vim.api.nvim_get_current_buf()

	if not vim.api.nvim_buf_is_valid(bufnr) then
		return
	end

	-- Clear existing signs
	vim.fn.sign_unplace(M.sign_group, { buffer = bufnr })

	-- Get findings for this buffer
	local findings_mod = require("audit.findings")
	local storage_mod = require("audit.storage")

	local buf_name = vim.api.nvim_buf_get_name(bufnr)
	if buf_name == "" then
		return
	end

	local file_path = storage_mod.get_relative_path(buf_name)
	if file_path == "" then
		return
	end

	local buffer_findings = findings_mod.get_buffer_findings(file_path)

	-- Group items by line to handle multiple items per line
	local items_by_line = {}
	for _, item in ipairs(buffer_findings) do
		if item.start_line then
			local line_count = vim.api.nvim_buf_line_count(bufnr)
			if item.start_line > 0 and item.start_line <= line_count then
				if not items_by_line[item.start_line] then
					items_by_line[item.start_line] = {}
				end
				table.insert(items_by_line[item.start_line], item)
			end
		end
	end

	-- Add signs for each line - findings take priority over notes
	for line_num, line_items in pairs(items_by_line) do
		local has_finding = false

		-- Check if there are any findings on this line
		for _, item in ipairs(line_items) do
			if item.type == "finding" then
				has_finding = true
				break
			end
		end

		local sign_name = has_finding and "AuditFinding" or "AuditNote"

		vim.fn.sign_place(0, M.sign_group, sign_name, bufnr, {
			lnum = line_num,
			priority = 10,
		})
	end
end

function M.clear_buffer(bufnr)
	bufnr = bufnr or vim.api.nvim_get_current_buf()

	if vim.api.nvim_buf_is_valid(bufnr) then
		vim.fn.sign_unplace(M.sign_group, { buffer = bufnr })
	end
end

function M.toggle_visibility()
	M.visible = not M.visible

	if M.visible then
		M.refresh_buffer()
		vim.notify("Audit signs enabled", vim.log.levels.INFO)
	else
		M.clear_buffer()
		vim.notify("Audit signs disabled", vim.log.levels.INFO)
	end
end

return M

