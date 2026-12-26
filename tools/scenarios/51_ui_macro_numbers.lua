-- Monra UI's macro window: the game numbers macros by the order of their names, so the number of the one being
-- edited changes when another is made. Save, Pick up and Delete must stay with the macro that was shown.

local Modules = require("modules")
local blank, environment, load = Modules.blank, Modules.environment, Modules.load

local macros = { { "Beta", 1, "/beta" }, { "Gamma", 1, "/gamma" } }
local picked, said, start, pages, popup
local buttons = {}

local function box()
    local value = ""
    return blank({
        SetText = function(_, v) value = v end,
        GetText = function() return value end,
        SetScript = function() end,
    })
end

local Kit = blank({
    Window = function(opts) pages = opts.pages return blank({ Refresh = function() end }) end,
    List = function() return blank({ Set = function() end }) end,
    Button = function(_, label, _, act) buttons[label] = act return blank() end,
    Say = function(words) said = words end,
    Heading = function() end, Panel = function() end, Lines = function() end,
    Text = function() return blank() end, Tex = function() return blank() end,
    GOLD = { 1, 1, 1 }, TEXT = { 1, 1, 1 }, MUTED = { 1, 1, 1 },
})
local dialogs = {}
local env = environment({
    MonraUI = { UI = blank({ Kit = Kit, Module = function(_, fn) start = fn end }) },
    CreateFrame = function(kind) return kind == "EditBox" and box() or blank() end,
    StaticPopupDialogs = dialogs,
    MonraPopup = { Dialogs = dialogs, Show = function() popup = {} return popup end },
    StaticPopup_Show = function() popup = {} return popup end,
    InCombatLockdown = function() return false end,
    MAX_ACCOUNT_MACROS = 120,
    GetNumMacros = function() return #macros, 0 end,
    GetMacroInfo = function(i) local m = macros[i] if m then return m[1], m[2], m[3] end end,
    EditMacro = function(i, name, icon, body) macros[i] = { name, icon, body } return i end,
    PickupMacro = function(i) picked = macros[i][1] end,
    DeleteMacro = function(i) table.remove(macros, i) end,
})
load("modules/MonraUICharacter/MacroWindow.lua", env)
start()

local def = pages[1]
local page = blank({ lists = {} })
page.window = blank({ Refresh = function() def.refresh(page) end })
def.build(page)
page.picked = 2
def.refresh(page)
assert(page.text:GetText() == "/gamma", "the picked macro is shown")

-- another addon makes a macro that comes first: Gamma is number 3 now, and what was typed stays
page.text:SetText("/gamma and more")
table.insert(macros, 1, { "Alpha", 1, "/alpha" })
def.refresh(page)
assert(page.text:GetText() == "/gamma and more", "typed text is kept")
buttons.Save()
assert(macros[2][1] == "Beta" and macros[2][3] == "/beta", "the macro that took the number is not overwritten")
assert(macros[3][3] == "/gamma and more", "the shown macro is saved")
def.refresh(page)

-- the same without a refresh in between
table.insert(macros, 1, { "Aaa", 1, "/aaa" })
buttons["Pick up"]()
assert(picked == "Gamma", "the shown macro is picked up, not " .. tostring(picked))
buttons.Delete()
dialogs.MONRAUI_DELETE_MACRO.OnAccept(nil, popup.data)
assert(#macros == 3 and macros[3][1] == "Beta", "the shown macro is deleted")

-- the shown macro is gone: nothing else is written over
page.picked, page.loaded = 3, nil -- as a click on its line does
def.refresh(page)
table.remove(macros, 3)
table.insert(macros, { "Zeta", 1, "/zeta" })
buttons.Save()
assert(macros[3][3] == "/zeta" and said, "a missing macro saves nothing, and says so")
