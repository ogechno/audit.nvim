# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

audit.nvim is a Neovim plugin for security auditors and code reviewers. It tracks findings and notes annotated on code regions, with git permalink generation, Telescope integration, and JSON-based persistence. Inspired by Trail of Bits' weAudit VSCode extension.

## Architecture

The plugin follows standard Neovim plugin layout (`plugin/` for auto-load, `lua/audit/` for modules):

- **init.lua** — Entry point. Orchestrates setup: initializes config, highlights, findings, then creates user commands, keymaps, and autocommands. Exports a public API (`M.add_finding`, `M.add_note`, etc.).
- **config.lua** — Holds defaults and merged user options. All modules read config via `config.get(key)`.
- **findings.lua** — Core domain logic. Manages in-memory `_data` (findings + notes), handles CRUD operations, visual selection capture, and markdown/JSON export.
- **storage.lua** — JSON file persistence under `<cwd>/.audit/<username>.json`. Per-user files enable multi-user collaboration. Generates IDs via `timestamp_random`.
- **highlights.lua** — Places emoji signs (gutter indicators) on lines with findings/notes. Findings take priority over notes on the same line.
- **git.lua** — Git operations: remote URL parsing (GitHub/GitLab SSH+HTTPS), permalink construction, blame info, browser opening.
- **ui.lua** — Floating window system for detail views, item lists, search fallback, and delete picker. All float windows close with `q`/`<Esc>`.
- **telescope.lua** — Telescope picker integration with preview, search, delete (`<C-x>`), and resolved toggle (`<C-r>`).

**Data flow**: User action → `findings.lua` (mutate `_data`) → `storage.lua` (persist JSON) → `highlights.lua` (refresh signs).

## Development

No build step, test framework, or linter is configured. To test, install the plugin in Neovim (e.g., symlink or use a plugin manager pointing to the local path) and exercise commands manually.

### User Commands

`AuditAddFinding [severity]`, `AuditAddNote`, `AuditCopyPermalink`, `AuditListFindings`, `AuditExport [markdown|json]`, `AuditToggle`, `AuditDelete [id]`, `AuditDeleteHere`, `AuditShowHere`, `AuditSearchFindings`

### Storage

Data lives in `.audit/` (gitignored). Each user gets a separate `<username>.json` file. The storage module uses `vim.loop` (libuv) for filesystem checks and Lua `io` for reads/writes.

## Known TODOs

- SARIF export support
- Coverage report integration
- Better visual mode / multiline support for add/remove
- Improve editing of issue details and metadata
- Test collaboration feature
