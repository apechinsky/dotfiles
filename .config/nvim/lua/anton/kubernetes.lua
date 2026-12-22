---
--- Kubernetes support helpers.
---
--- Kubernetes manifests have no distinctive file names, so the Kubernetes
--- schema is not bound to file patterns globally.
--- Instead it is enabled and disabled on demand for a particular file.
---
local M = {}

local KUBERNETES_SCHEMA = 'kubernetes'

---
--- Returns real buffer number for the buffer argument.
---
--- @param bufnr integer|nil buffer number, current buffer if nil or 0.
--- @return integer buffer number.
---
local function resolve_bufnr(bufnr)
    if bufnr == nil or bufnr == 0 then
        return vim.api.nvim_get_current_buf()
    end
    return bufnr
end

---
--- Returns yamlls client attached to the buffer.
---
--- @param bufnr integer buffer number.
--- @return vim.lsp.Client|nil yamlls client or nil if yamlls is not attached.
---
local function find_yamlls(bufnr)
    return vim.lsp.get_clients({ bufnr = bufnr, name = 'yamlls' })[1]
end

---
--- Converts file path to a glob pattern matching exactly this file.
---
--- yamlls treats file patterns as globs, so glob metacharacters are escaped.
---
--- @param path string absolute file path.
--- @return string glob pattern.
---
local function to_glob(path)
    return (path:gsub('[%*%?%[%]{}()!]', '\\%0'))
end

---
--- Normalizes schema association value to a list of file patterns.
---
--- @param patterns string|string[]|nil single pattern, list of patterns or nil.
--- @return string[] list of file patterns, empty if nil.
---
local function as_list(patterns)
    if type(patterns) == 'string' then
        return { patterns }
    end
    return patterns or {}
end

---
--- Returns file pattern list containing the given pattern.
---
--- @param patterns string[] file patterns, not modified.
--- @param pattern string file pattern to add.
--- @return string[] new file pattern list.
---
local function with_pattern(patterns, pattern)
    local result = vim.list_extend({}, patterns)
    if not vim.list_contains(result, pattern) then
        table.insert(result, pattern)
    end
    return result
end

---
--- Returns file pattern list without the given pattern.
---
--- @param patterns string[] file patterns, not modified.
--- @param pattern string file pattern to remove.
--- @return string[] new file pattern list.
---
local function without_pattern(patterns, pattern)
    return vim.tbl_filter(function(existing)
        return existing ~= pattern
    end, patterns)
end

---
--- Returns copy of yamlls settings with updated schema file patterns.
---
--- Source settings are not modified.
--- The schema association is removed when no file patterns are left.
---
--- @param settings table yamlls client settings.
--- @param schema string schema URL or 'kubernetes' keyword.
--- @param update_patterns fun(patterns: string[]): string[] returns new file
---     pattern list built from the current one.
--- @return table new yamlls client settings.
---
local function with_schema_patterns(settings, schema, update_patterns)
    local new_settings = vim.deepcopy(settings)
    new_settings.yaml = new_settings.yaml or {}
    new_settings.yaml.schemas = new_settings.yaml.schemas or {}

    local patterns = update_patterns(as_list(new_settings.yaml.schemas[schema]))
    new_settings.yaml.schemas[schema] = #patterns > 0 and patterns or nil

    return new_settings
end

---
--- Replaces client settings and notifies the server about the change.
---
--- yamlls pulls settings from the client on 'workspace/didChangeConfiguration'
--- and revalidates all open documents.
---
--- @param client vim.lsp.Client yamlls client.
--- @param settings table new yamlls client settings.
---
local function apply_settings(client, settings)
    client.settings = settings
    client:notify('workspace/didChangeConfiguration', { settings = settings })
end

---
--- Checks whether Kubernetes schema is enabled for a buffer.
---
--- @param bufnr integer|nil buffer number, current buffer if nil or 0.
--- @return boolean true if the buffer file is in the Kubernetes schema
---     association of the attached yamlls.
---
local function is_schema_enabled(bufnr)
    local target_bufnr = resolve_bufnr(bufnr)
    local client = find_yamlls(target_bufnr)
    if not client then
        return false
    end

    local schemas = vim.tbl_get(client.settings or {}, 'yaml', 'schemas') or {}
    local pattern = to_glob(vim.api.nvim_buf_get_name(target_bufnr))
    return vim.list_contains(as_list(schemas[KUBERNETES_SCHEMA]), pattern)
end

---
--- Updates the Kubernetes schema file patterns with the buffer file pattern.
---
--- @param bufnr integer|nil buffer number, current buffer if nil or 0.
--- @param update_patterns fun(patterns: string[], pattern: string): string[]
---     returns new file pattern list built from the current one and the buffer
---     file pattern.
--- @param message_prefix string notification text followed by the file name.
---
local function update_file_patterns(bufnr, update_patterns, message_prefix)
    local target_bufnr = resolve_bufnr(bufnr)

    local client = find_yamlls(target_bufnr)
    if not client then
        vim.notify('yamlls is not attached to the buffer', vim.log.levels.WARN)
        return
    end

    local path = vim.api.nvim_buf_get_name(target_bufnr)
    local pattern = to_glob(path)
    apply_settings(client, with_schema_patterns(client.settings or {}, KUBERNETES_SCHEMA, function(patterns)
        return update_patterns(patterns, pattern)
    end))

    vim.notify(message_prefix .. vim.fn.fnamemodify(path, ':t'))
end

---
--- Enables Kubernetes schema validation and completion for a buffer.
---
--- The buffer file path is added to the yamlls 'kubernetes' schema association.
--- The association lives until yamlls is restarted.
---
--- @param bufnr integer|nil buffer number, current buffer if nil or 0.
---
function M.enable_schema(bufnr)
    update_file_patterns(bufnr, with_pattern, 'Kubernetes schema enabled for ')
end

---
--- Disables Kubernetes schema validation and completion for a buffer.
---
--- The buffer file path is removed from the yamlls 'kubernetes' schema
--- association.
---
--- @param bufnr integer|nil buffer number, current buffer if nil or 0.
---
function M.disable_schema(bufnr)
    update_file_patterns(bufnr, without_pattern, 'Kubernetes schema disabled for ')
end

---
--- Disables Kubernetes schema for a buffer if it is enabled, enables otherwise.
---
--- @param bufnr integer|nil buffer number, current buffer if nil or 0.
---
function M.toggle_schema(bufnr)
    if is_schema_enabled(bufnr) then
        M.disable_schema(bufnr)
    else
        M.enable_schema(bufnr)
    end
end

return M
