--
-- Kotlin utilities based on treesitter.
--
local java_utils = require('anton.java.utils')

local M = {}

local CLASS_TYPES = { class_declaration = true, object_declaration = true }
local NESTED_CLASS_DELIMITER = '$'

local get_root_node, get_class_names

--
-- Returns current method (function) name without backticks.
--
function M.get_current_method()
    local current_node = vim.treesitter.get_node()
    if not current_node then return nil end

    local method = java_utils.find_parent(current_node, java_utils.by_type('function_declaration'))
    if not method then return nil end

    local method_name = java_utils.find_child(method, java_utils.by_type('simple_identifier'))
    if not method_name then return nil end

    return (vim.treesitter.get_node_text(method_name, 0):gsub('`', ''))
end

--
-- Returns current full method name: full class name and a method name.
--
-- @param delimiter delimiter between class name and method name (default: '.')
--
function M.get_current_method_full(delimiter)
    delimiter = delimiter or '.'
    local class_name = M.get_current_class_full()
    local method_name = M.get_current_method()
    return class_name and method_name and class_name .. delimiter .. method_name
end

--
-- Returns current class name in the JVM binary form.
--
-- Nested classes are joined with '$' (e.g. 'Outer$Inner') as Gradle test filters expect.
--
function M.get_current_class()
    local current_node = vim.treesitter.get_node()
    if not current_node then return nil end

    local class_names = get_class_names(current_node)
    if #class_names == 0 then return nil end

    return table.concat(class_names, NESTED_CLASS_DELIMITER)
end

--
-- Returns current full class name (package and class name).
--
function M.get_current_class_full()
    local class = M.get_current_class()
    if not class then return nil end

    local package = M.get_current_package()
    return package and package .. '.' .. class or class
end

--
-- Returns current package name or nil for the default package.
--
function M.get_current_package()
    local package_header = java_utils.find_child(get_root_node(), java_utils.by_type('package_header'))
    if not package_header then return nil end

    local package_name = java_utils.find_child(package_header, java_utils.by_type('identifier'))
    return package_name and vim.treesitter.get_node_text(package_name, 0)
end

get_root_node = function()
    return vim.treesitter.get_parser(0, 'kotlin'):parse()[1]:root()
end

--
-- Returns names of the classes enclosing the node, outermost first.
--
get_class_names = function(node)
    local class_names = {}
    while node do
        if CLASS_TYPES[node:type()] then
            local class_name = java_utils.find_child(node, java_utils.by_type('type_identifier'))
            if class_name then
                table.insert(class_names, 1, vim.treesitter.get_node_text(class_name, 0))
            end
        end
        node = node:parent()
    end
    return class_names
end

return M
