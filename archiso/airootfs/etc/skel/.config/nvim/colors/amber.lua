-- AmberOS colorscheme for Neovim
vim.cmd("highlight clear")
vim.g.colors_name = "amber"
vim.o.background = "dark"

local c = {
    bg = "#161620", bg_alt = "#171720", surface = "#272732", surface2 = "#34343F",
    fg = "#E6E5F6", muted = "#AAA9B7", faint = "#5C5B6B", white = "#FFFBF3",
    amber = "#FF9A17", gold = "#FFAC37", sun = "#FFB328", accent = "#FFBB6A",
    cream = "#FFFFDD", ridge = "#DE5E0C", copper = "#BC4900", rust = "#B43E0B",
    green = "#A9B665", blue = "#7E9CC7", rose = "#C77D8E", teal = "#85B5A8",
}
local transparent = vim.g.amber_transparent ~= false

local groups = {
    Normal = { fg = c.fg, bg = transparent and "NONE" or c.bg },
    NormalNC = { link = "Normal" },
    NormalFloat = { fg = c.fg, bg = c.bg_alt },
    FloatBorder = { fg = c.copper, bg = c.bg_alt },
    FloatTitle = { fg = c.amber, bg = c.bg_alt, bold = true },
    Cursor = { fg = c.bg, bg = c.amber },
    CursorLine = { bg = "#1E1E29" },
    CursorLineNr = { fg = c.amber, bold = true },
    LineNr = { fg = c.faint },
    SignColumn = { bg = "NONE" },
    ColorColumn = { bg = "#1E1E29" },
    VertSplit = { fg = c.surface }, WinSeparator = { fg = c.surface },
    StatusLine = { fg = c.fg, bg = c.surface }, StatusLineNC = { fg = c.faint, bg = c.bg_alt },
    TabLine = { fg = c.muted, bg = c.bg_alt }, TabLineSel = { fg = c.bg, bg = c.amber, bold = true },
    TabLineFill = { bg = "NONE" },
    Pmenu = { fg = c.fg, bg = c.bg_alt }, PmenuSel = { fg = c.bg, bg = c.amber, bold = true },
    PmenuSbar = { bg = c.surface }, PmenuThumb = { bg = c.copper },
    Visual = { bg = "#3A2A1A" },
    Search = { fg = c.bg, bg = c.sun }, IncSearch = { fg = c.bg, bg = c.amber },
    CurSearch = { fg = c.bg, bg = c.amber, bold = true },
    MatchParen = { fg = c.amber, bold = true, underline = true },
    Folded = { fg = c.muted, bg = c.bg_alt }, FoldColumn = { fg = c.faint },
    NonText = { fg = c.surface2 }, Whitespace = { fg = c.surface2 }, EndOfBuffer = { fg = c.bg },
    Directory = { fg = c.accent }, Title = { fg = c.amber, bold = true },
    ErrorMsg = { fg = c.ridge, bold = true }, WarningMsg = { fg = c.sun },
    MoreMsg = { fg = c.green }, Question = { fg = c.accent }, ModeMsg = { fg = c.amber, bold = true },
    WildMenu = { link = "PmenuSel" },
    SpellBad = { undercurl = true, sp = c.ridge }, SpellCap = { undercurl = true, sp = c.sun },

    Comment = { fg = c.faint, italic = true },
    Constant = { fg = c.rose }, String = { fg = c.green }, Character = { fg = c.green },
    Number = { fg = c.rose }, Boolean = { fg = c.rose, bold = true }, Float = { fg = c.rose },
    Identifier = { fg = c.fg }, Function = { fg = c.accent },
    Statement = { fg = c.amber }, Keyword = { fg = c.amber, italic = true },
    Conditional = { fg = c.amber }, Repeat = { fg = c.amber }, Exception = { fg = c.ridge },
    Operator = { fg = c.gold }, PreProc = { fg = c.sun }, Include = { fg = c.amber },
    Type = { fg = c.blue }, StorageClass = { fg = c.amber }, Structure = { fg = c.blue },
    Special = { fg = c.gold }, Delimiter = { fg = c.muted }, Tag = { fg = c.accent },
    Underlined = { underline = true }, Error = { fg = c.ridge }, Todo = { fg = c.bg, bg = c.sun, bold = true },

    ["@variable"] = { fg = c.fg }, ["@variable.builtin"] = { fg = c.rose, italic = true },
    ["@variable.parameter"] = { fg = c.cream }, ["@variable.member"] = { fg = c.teal },
    ["@property"] = { fg = c.teal }, ["@constructor"] = { fg = c.blue },
    ["@function.builtin"] = { fg = c.gold }, ["@function.call"] = { fg = c.accent },
    ["@keyword.return"] = { fg = c.ridge, italic = true }, ["@keyword.function"] = { fg = c.amber, italic = true },
    ["@punctuation.bracket"] = { fg = c.muted }, ["@string.escape"] = { fg = c.gold },
    ["@markup.heading"] = { fg = c.amber, bold = true }, ["@markup.link"] = { fg = c.accent, underline = true },
    ["@markup.raw"] = { fg = c.green }, ["@markup.strong"] = { bold = true }, ["@markup.italic"] = { italic = true },
    ["@tag"] = { fg = c.amber }, ["@tag.attribute"] = { fg = c.accent }, ["@tag.delimiter"] = { fg = c.muted },

    DiagnosticError = { fg = c.ridge }, DiagnosticWarn = { fg = c.sun },
    DiagnosticInfo = { fg = c.blue }, DiagnosticHint = { fg = c.teal }, DiagnosticOk = { fg = c.green },
    DiagnosticUnderlineError = { undercurl = true, sp = c.ridge },
    DiagnosticUnderlineWarn = { undercurl = true, sp = c.sun },
    DiagnosticVirtualTextError = { fg = c.ridge, bg = "#2A1812" },
    DiagnosticVirtualTextWarn = { fg = c.sun, bg = "#2A2214" },
    DiffAdd = { bg = "#232A16" }, DiffChange = { bg = "#2A2214" },
    DiffDelete = { fg = c.ridge, bg = "#3A1A12" }, DiffText = { bg = "#4A3518" },
    Added = { fg = c.green }, Changed = { fg = c.sun }, Removed = { fg = c.ridge },

    -- Statusline pieces used by init.lua
    AmberMode = { fg = c.bg, bg = c.amber, bold = true },
    AmberFile = { fg = c.fg, bg = c.surface, bold = true },
    AmberInfo = { fg = c.muted, bg = c.bg_alt },
    AmberSepModeFile = { fg = c.amber, bg = c.surface },
    AmberSepFileInfo = { fg = c.surface, bg = c.bg_alt },
}
for name, spec in pairs(groups) do vim.api.nvim_set_hl(0, name, spec) end

local term = { c.surface, c.ridge, c.green, c.amber, c.blue, c.rose, c.teal, c.fg,
               c.faint, "#FF7A3D", "#C3D17E", c.sun, "#A3BDE0", "#E0A3B0", "#A8D1C4", c.white }
for i, color in ipairs(term) do vim.g["terminal_color_" .. (i - 1)] = color end
