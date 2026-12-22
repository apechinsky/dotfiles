
vim.opt_local.suffixes:append({ '.yml', '.yaml' })
vim.opt_local.tabstop = 2
vim.opt_local.shiftwidth = 2

local kubernetes = require('anton.kubernetes')

local kubernetes_schema_actions = {
    on = kubernetes.enable_schema,
    off = kubernetes.disable_schema,
    toggle = kubernetes.toggle_schema,
}

vim.api.nvim_buf_create_user_command(0, 'K8sSchema', function(command)
    local action = kubernetes_schema_actions[command.args]
    if not action then
        vim.notify('Usage: K8sSchema on|off|toggle', vim.log.levels.ERROR)
        return
    end
    action(0)
end, {
    nargs = 1,
    complete = function()
        return vim.tbl_keys(kubernetes_schema_actions)
    end,
    desc = 'Enable, disable or toggle Kubernetes schema for the current file',
})

vim.keymap.set('n', "<Leader>kt", function ()
    kubernetes.toggle_schema(0)
end, { buffer = 0, desc = 'Toggle Kubernetes schema for the current file' })
