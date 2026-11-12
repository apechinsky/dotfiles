--
-- Support for 'jar:' URIs returned by kotlin-lsp for library classes,
-- e.g. 'jar:///path/lib-sources.jar!/pkg/Type.java'.
--
-- Sources are extracted from the archive, '.class' files are decompiled by the server.
-- The buffer is attached to the running kotlin-lsp client, so navigation keeps working inside it.
--
local M = {}

local KOTLIN_LSP = 'kotlin_lsp'
local JAR_URI_PATTERN = '^jar://(.-)!/(.+)$'
local CLASS_FILE_PATTERN = '%.class$'
local DECOMPILED_FILETYPE = 'java'
local DECOMPILE_TIMEOUT_MS = 30000

local JDTLS_AUGROUP = 'jdtls'
local CLASS_FILE_AUTOCMD_PATTERN = '*.class'

local find_kotlin_client, read_source, decompile, fill_buffer, route_jdtls_class_files

--
-- Returns true if the buffer represents a file inside an archive ('jar:' URI).
--
function M.is_jar_buffer(bufnr)
    return vim.api.nvim_buf_get_name(bufnr):match('^jar:') ~= nil
end

--
-- Loads the content of the 'jar:' buffer and attaches kotlin-lsp to it.
--
function M.load_buffer(bufnr)
    local uri = vim.api.nvim_buf_get_name(bufnr)
    local archive, entry = uri:match(JAR_URI_PATTERN)
    if not archive then
        vim.notify('Unsupported jar URI: ' .. uri, vim.log.levels.ERROR)
        return
    end

    local client = find_kotlin_client()
    local is_class_file = entry:match(CLASS_FILE_PATTERN) ~= nil
    local lines = is_class_file and decompile(client, uri)
        or read_source(vim.uri_decode(archive), vim.uri_decode(entry))
    if not lines then return end

    local filetype = is_class_file and DECOMPILED_FILETYPE or vim.filetype.match({ filename = entry })
    fill_buffer(bufnr, lines, filetype)

    if client then
        vim.lsp.buf_attach_client(bufnr, client.id)
    end
end

--
-- Registers the 'jar:' URI reader.
--
function M.setup()
    local group = vim.api.nvim_create_augroup('anton_kotlin_jar', { clear = true })
    vim.api.nvim_create_autocmd('BufReadCmd', {
        group = group,
        -- a pattern without '/' is matched against the file name tail only
        pattern = 'jar://*',
        callback = function(event) M.load_buffer(event.buf) end,
    })
    route_jdtls_class_files(group)
end

--
-- Returns kotlin-lsp client of the buffer navigation came from, or any running one.
--
find_kotlin_client = function()
    local clients = vim.lsp.get_clients({ bufnr = vim.fn.bufnr('#'), name = KOTLIN_LSP })
    if #clients == 0 then
        clients = vim.lsp.get_clients({ name = KOTLIN_LSP })
    end
    return clients[1]
end

read_source = function(archive, entry)
    local result = vim.system({ 'unzip', '-p', archive, entry }, { text = true }):wait()
    if result.code ~= 0 then
        vim.notify('Can not read ' .. entry .. ' from ' .. archive .. ': ' .. result.stderr, vim.log.levels.ERROR)
        return nil
    end
    return vim.split(result.stdout, '\r?\n')
end

decompile = function(client, uri)
    if not client then
        vim.notify('Can not decompile ' .. uri .. ': kotlin-lsp is not running', vim.log.levels.ERROR)
        return nil
    end

    local response = client:request_sync('workspace/executeCommand',
        { command = 'decompile', arguments = { uri } }, DECOMPILE_TIMEOUT_MS)
    if not response or response.err or not response.result then
        vim.notify('Can not decompile ' .. uri .. ': ' .. vim.inspect(response and response.err),
            vim.log.levels.ERROR)
        return nil
    end
    return vim.split(response.result.code, '\r?\n')
end

--
-- Replaces the nvim-jdtls '*.class' reader with the one that skips 'jar:' buffers.
--
-- nvim-jdtls reads every '*.class' buffer and fails without a running jdtls client,
-- while 'jar:' class files from kotlin-lsp are decompiled by M.load_buffer.
--
route_jdtls_class_files = function(group)
    pcall(vim.api.nvim_clear_autocmds,
        { group = JDTLS_AUGROUP, event = 'BufReadCmd', pattern = CLASS_FILE_AUTOCMD_PATTERN })
    vim.api.nvim_create_autocmd('BufReadCmd', {
        group = group,
        pattern = CLASS_FILE_AUTOCMD_PATTERN,
        callback = function(event)
            if not M.is_jar_buffer(event.buf) then
                require('jdtls').open_classfile(event.buf, event.match)
            end
        end,
    })
end

--
-- Fills the buffer as read-only, non-file content.
--
-- buftype is set before filetype: LSP auto-start (vim.lsp.enable) skips non-file buffers,
-- so no extra kotlin-lsp instance is spawned for the archive entry.
--
fill_buffer = function(bufnr, lines, filetype)
    vim.bo[bufnr].buftype = 'nowrite'
    vim.bo[bufnr].swapfile = false
    vim.bo[bufnr].modifiable = true
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
    vim.bo[bufnr].modified = false
    vim.bo[bufnr].modifiable = false
    vim.bo[bufnr].readonly = true
    vim.bo[bufnr].filetype = filetype or ''
end

return M
