-- AmberOS Neovim defaults. Plugin-free so it works offline on first boot.
-- Add your own config in ~/.config/nvim/lua/local.lua.
vim.g.mapleader = " "
vim.g.maplocalleader = " "

local o = vim.opt
o.number = true
o.relativenumber = true
o.cursorline = true
o.signcolumn = "yes"
o.termguicolors = true
o.mouse = "a"
o.clipboard = "unnamedplus"
o.undofile = true
o.ignorecase = true
o.smartcase = true
o.splitright = true
o.splitbelow = true
o.scrolloff = 8
o.sidescrolloff = 8
o.expandtab = true
o.shiftwidth = 4
o.tabstop = 4
o.smartindent = true
o.wrap = false
o.updatetime = 250
o.timeoutlen = 400
o.showmode = false
o.list = true
o.listchars = { tab = "» ", trail = "·", nbsp = "␣" }
o.fillchars = { eob = " ", fold = " " }
o.inccommand = "split"
o.confirm = true
o.winborder = "rounded"
o.laststatus = 3

vim.cmd.colorscheme("amber")

-- Keys
local map = vim.keymap.set
map("n", "<Esc>", "<cmd>nohlsearch<CR>")
map("n", "<leader>w", "<cmd>write<CR>", { desc = "Save" })
map("n", "<leader>q", "<cmd>quit<CR>", { desc = "Quit" })
map("n", "<leader>e", "<cmd>Explore<CR>", { desc = "File explorer" })
map("n", "<leader>d", vim.diagnostic.open_float, { desc = "Line diagnostics" })
map("n", "<C-h>", "<C-w>h") map("n", "<C-j>", "<C-w>j")
map("n", "<C-k>", "<C-w>k") map("n", "<C-l>", "<C-w>l")
map("v", "J", ":m '>+1<CR>gv=gv", { desc = "Move selection down" })
map("v", "K", ":m '<-2<CR>gv=gv", { desc = "Move selection up" })
map("v", "<", "<gv") map("v", ">", ">gv")
map("t", "<Esc><Esc>", "<C-\\><C-n>", { desc = "Leave terminal mode" })

-- Flash yanked text
vim.api.nvim_create_autocmd("TextYankPost", {
    callback = function() vim.hl.on_yank({ higroup = "IncSearch", timeout = 180 }) end,
})
-- Reopen files at the last position
vim.api.nvim_create_autocmd("BufReadPost", {
    callback = function(args)
        local mark = vim.api.nvim_buf_get_mark(args.buf, '"')
        if mark[1] > 0 and mark[1] <= vim.api.nvim_buf_line_count(args.buf) then
            pcall(vim.api.nvim_win_set_cursor, 0, mark)
        end
    end,
})

vim.diagnostic.config({ virtual_text = { prefix = "●" }, severity_sort = true, float = { border = "rounded" } })
vim.g.netrw_banner = 0
vim.g.netrw_liststyle = 3

-- Statusline: mode, file, then position
local modes = { n = "NORMAL", i = "INSERT", v = "VISUAL", V = "V-LINE", ["\22"] = "V-BLOCK",
                c = "COMMAND", R = "REPLACE", t = "TERMINAL", s = "SELECT" }
function _G.amber_statusline()
    local mode = modes[vim.fn.mode():sub(1, 1)] or vim.fn.mode()
    local file = vim.fn.expand("%:~:.")
    if file == "" then file = "[No Name]" end
    local flags = (vim.bo.modified and " ●" or "") .. (vim.bo.readonly and " 󰌾" or "")
    return table.concat({
        "%#AmberMode# ", mode, " %#AmberSepModeFile#\u{e0b0}",
        "%#AmberFile# ", file, flags, " %#AmberSepFileInfo#\u{e0b0}",
        "%#AmberInfo# %=", vim.bo.filetype, "  %l:%c  %p%% ",
    })
end
o.statusline = "%!v:lua.amber_statusline()"

pcall(require, "local")
