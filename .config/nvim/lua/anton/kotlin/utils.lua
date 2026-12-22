--
-- Kotlin utilities (treesitter based)
--
-- The Kotlin treesitter grammar uses different node names than the Java one:
--   package_header > identifier
--   class_declaration / object_declaration > type_identifier
--   function_declaration > simple_identifier
--
local java_utils = require('anton.java.utils')

local M = {}

local CLASS_TYPES = { class_declaration = true, object_declaration = true }

local function text(node)
    return vim.treesitter.get_node_text(node, 0)
end

--
-- Returns the treesitter node under the cursor. The buffer is parsed first because
-- get_node() returns nil for a buffer that has not been parsed yet.
--
local function current_node()
    local ok, parser = pcall(vim.treesitter.get_parser, 0, 'kotlin')
    if not ok or not parser then return nil end

    parser:parse()
    return vim.treesitter.get_node({ lang = 'kotlin' })
end

-- Kotlin allows names in backticks: `does something`. JVM name has no backticks.
local function unquote(name)
    return (name:gsub('^`(.*)`$', '%1'))
end

--
-- Returns current package name or nil.
--
function M.get_current_package()
    local node = current_node()
    if not node then return nil end

    local root = java_utils.find_parent(node, java_utils.by_type('source_file'))
    if not root then return nil end

    local header = java_utils.find_child(root, java_utils.by_type('package_header'))
    if not header then return nil end

    local identifier = java_utils.find_child(header, java_utils.by_type('identifier'))
    return identifier and text(identifier) or nil
end

--
-- Returns current class name including enclosing classes in JVM binary form
-- (Outer$Inner), without package.
--
function M.get_current_class()
    local node = current_node()
    local names = {}

    while node do
        if CLASS_TYPES[node:type()] then
            local name = java_utils.find_child(node, java_utils.by_type('type_identifier'))
            if name then
                table.insert(names, 1, text(name))
            end
        end
        node = node:parent()
    end

    return #names > 0 and table.concat(names, '$') or nil
end

--
-- Returns current full class name (package.Outer$Inner) or nil.
--
function M.get_current_class_full()
    local class = M.get_current_class()
    if not class then return nil end

    local package = M.get_current_package()
    return package and (package .. '.' .. class) or class
end

--
-- Returns the name of the member function the cursor is in or nil.
-- Local functions declared inside a member function are skipped:
-- the member function is the one that Gradle can run.
--
function M.get_current_method()
    local node = current_node()

    while node do
        local parent = node:parent()
        if node:type() == 'function_declaration' and parent and parent:type() == 'class_body' then
            local name = java_utils.find_child(node, java_utils.by_type('simple_identifier'))
            return name and unquote(text(name)) or nil
        end
        node = parent
    end

    return nil
end

--
-- Returns full method name (package.Outer$Inner.method) or nil.
--
-- @param delimiter delimiter between class name and method name (default: '.')
--
function M.get_current_method_full(delimiter)
    delimiter = delimiter or '.'
    local class = M.get_current_class_full()
    local method = M.get_current_method()
    return class and method and (class .. delimiter .. method) or nil
end

return M
