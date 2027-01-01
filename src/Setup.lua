-- MonraUIBags: setup guide. Shown once to every account a few seconds after login (again after REV goes up).
-- It is a single screen on purpose: players skip a guide with several pages. Small pictures drawn from the
-- player's own bags (SetupPreview.lua) explain the main features and the layouts, and the few choices are written to the saved settings and applied
-- at once to the bag window, which opens beside the guide. Closing it any way keeps what was chosen.
-- Reopen with /eb setup.
local _, ns = ...
-- our own question boxes (Monra - Libraries), never the game's StaticPopup: it taints the game's dialogs
local Popup = MonraPopup or { Dialogs = {}, Show = function()
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Monra: please update Monra - Libraries.") end
end }

local L = ns.L
local Theme = ns.Theme
local Data = ns.Data
local Dialog = ns.Dialog

local Setup = {}
ns.Setup = Setup

local FRAME_NAME = "MonraBagSetup"
-- Raise only when everyone, old players included, should see the guide once more.
local REV = 3
local W = 640
local PAD = 28
local INNER_W = W - 2 * PAD
local GAP = 12
local COL_W = math.floor((INNER_W - 2 * GAP) / 3)
local TOP = 46
local FOOT = 58
local ROW = 24
local LOGIN_DELAY = 4
local PIC_W = COL_W - 12
local FEATURE_H = 106
local VIEW_H = 128

local _win
local _leaving = false

local function Set(key, value)
    if not ns.db then return end
    ns.db[key] = value
    if ns.Panel and ns.Panel.RefreshAllUI then ns.Panel.RefreshAllUI() end
end

local function Repaint(p)
    p.preview = ns.SetupPreview.Collect()
    for _, paint in ipairs(p.paints) do paint() end
end

local function Column(i)
    return PAD + (i - 1) * (COL_W + GAP)
end

-- A live picture inside `parent`, redrawn on every repaint so it follows the theme and the bags.
local function Picture(p, parent, kind, height)
    local pic = ns.SetupPreview.New(parent, kind, PIC_W, height)
    pic:SetPoint("TOP", parent, "TOP", 0, -6)
    p.paints[#p.paints + 1] = function() pic:Render(p.preview) end
    return pic
end

local function Heading(p, text)
    local fs = Dialog.Text(p, 13, "text")
    fs:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, p.y)
    fs:SetText(text)
    p.y = p.y - 20
end

local function Caption(card, text, y)
    local fs = Dialog.Text(card, 11, "text")
    fs:SetPoint("TOP", card, "TOP", 0, y)
    fs:SetWidth(PIC_W)
    fs:SetWordWrap(true)
    fs:SetJustifyH("CENTER")
    fs:SetText(text)
    -- A caption just too long for one line leaves a lone word below: split it into two even lines.
    local natural = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or 0
    if natural > PIC_W then fs:SetWidth(math.min(PIC_W, math.ceil(natural / 2) + 16)) end
end

-- What the addon does that the plain bags do not: one picture and one short line each.
local FEATURES = {
    { "junk", "su_pic_junk" },
    { "pin", "su_pic_pin" },
    { "bank", "su_pic_bank" },
}

local function BuildFeatures(p)
    local h = FEATURE_H + 50
    for i, f in ipairs(FEATURES) do
        local card = Dialog.Card(p, COL_W, h)
        card:SetPoint("TOPLEFT", p, "TOPLEFT", Column(i), p.y)
        Picture(p, card, f[1], FEATURE_H)
        Caption(card, L(f[2]), -FEATURE_H - 11)
    end
    p.y = p.y - h - 14
end

local VIEWS = {
    { view = Data.VIEW_ALL, picture = "all", label = "all_items", tip = "su_view_all_sub" },
    { view = Data.VIEW_ONEBAG, picture = "onebag", label = "onebag", tip = "su_view_onebag_sub" },
    { view = Data.VIEW_MULTIBAG, picture = "multibag", label = "multibag", tip = "su_view_multi_sub" },
}

local function BuildViewTiles(p)
    local h = VIEW_H + 44 -- room for a caption of two lines
    local tiles = {}
    for i, v in ipairs(VIEWS) do
        local t = Dialog.Tile(p, COL_W, h, function()
            if ns.db then ns.db.oneBagPlain = false end
            Set("defaultBagView", v.view)
            if ns.BagWindow and ns.BagWindow.SetView then ns.BagWindow.SetView(v.view) end
            Repaint(p)
        end)
        t:SetPoint("TOPLEFT", p, "TOPLEFT", Column(i), p.y)
        Picture(p, t, v.picture, VIEW_H)
        Caption(t, L(v.label), -VIEW_H - 13)
        local tip = L(v.tip)
        t:SetScript("OnEnter", function(self) ns.ShowWidgetTooltip(self, tip) end)
        t:SetScript("OnLeave", ns.HideWidgetTooltip)
        tiles[v.view] = t
    end
    p.pad[#p.pad + 1] = { tiles[Data.VIEW_ALL], tiles[Data.VIEW_ONEBAG], tiles[Data.VIEW_MULTIBAG] }
    p.paints[#p.paints + 1] = function()
        local chosen = Data.GetSetting("defaultBagView") or Data.VIEW_ALL
        for view, t in pairs(tiles) do t:SetChosen(view == chosen) end
    end
    p.y = p.y - h - 14
end

-- Old profiles can still hold a theme that was removed; it draws as "dark" (Theme.lua), so that button lights up.
local function ThemeID()
    local id = Data.GetSetting("theme")
    return ns.THEMES[id] and id or "dark"
end

-- One button per theme in ns.THEME_ORDER, on the same line as its heading.
local function BuildThemeButtons(p)
    local label = Dialog.Text(p, 13, "text")
    label:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, p.y - 6)
    label:SetText(L("theme"))
    -- two to a line beside the heading (the shared themes are more than one line holds)
    local tiles, line = {}, nil
    for i, id in ipairs(ns.THEME_ORDER) do
        local at = (i - 1) % 2
        if at == 0 then
            line = {}
            p.pad[#p.pad + 1] = line
        end
        local t = Dialog.Tile(p, COL_W, 26, function()
            Theme.SetTheme(id)
            if ns.Panel and ns.Panel.RefreshAllUI then ns.Panel.RefreshAllUI() end
            Repaint(p)
        end)
        t:SetPoint("TOPLEFT", p, "TOPLEFT", Column(at + 2), p.y - math.floor((i - 1) / 2) * 30)
        local name = Dialog.Text(t, 12, "text")
        name:SetPoint("CENTER")
        name:SetText(ns.ThemeName(id))
        tiles[id] = t
        line[#line + 1] = t
    end
    p.paints[#p.paints + 1] = function()
        for id, t in pairs(tiles) do t:SetChosen(id == ThemeID()) end
    end
    p.y = p.y - math.ceil(#ns.THEME_ORDER / 2) * 30 - 10
end

-- Switches bound to settings, one under another so long translations fit; labels and tooltips are the /eb ones.
-- defs: { key, labelId, tipId [, on, off] }; a def with `on`/`off` drives a multi-choice setting as a switch
-- (on counts as long as the setting is not `off`).
local function Checks(p, defs)
    for i, d in ipairs(defs) do
        local key, onValue, offValue = d[1], d[4], d[5]
        local c = Dialog.Check(p, L(d[2]), d[3] and L(d[3]) or nil,
            function()
                if onValue == nil then return Data.GetSetting(key) == true end
                return Data.GetSetting(key) ~= offValue
            end,
            function(on)
                if onValue == nil then Set(key, on) else Set(key, on and onValue or offValue) end
                Repaint(p)
            end)
        c:SetWidth(INNER_W)
        c:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, p.y - (i - 1) * ROW)
        p.paints[#p.paints + 1] = function() c:Sync() end
        p.pad[#p.pad + 1] = { c }
    end
    p.y = p.y - #defs * ROW
end

---------------------------------------------------------------------------
-- Links
---------------------------------------------------------------------------
-- The game cannot open a browser, so a link opens a box with the address selected for Ctrl+C.
local function ShowLink(name, url)
    local function EditBoxOf(dialog)
        return dialog.editBox or (dialog.GetEditBox and dialog:GetEditBox())
    end
    local function Fill(dialog)
        local box = EditBoxOf(dialog)
        if not box then return end
        box:SetText(url)
        box:HighlightText()
        box:SetFocus()
    end
    Popup.Dialogs["MONRABAGSYSTEM_LINK"] = Popup.Dialogs["MONRABAGSYSTEM_LINK"] or {
        text = "%s\n\n" .. L("su_comp_copy"),
        button1 = _G.CLOSE or _G.OKAY or "Close",
        hasEditBox = 1, copy = true, editBoxWidth = 340, timeout = 0, whileDead = 1, hideOnEscape = 1,
        OnShow = function(self) if self.mbsFill then self.mbsFill(self) end end,
        EditBoxOnTextChanged = function(box)
            local parent = box:GetParent()
            if parent.mbsUrl and box:GetText() ~= parent.mbsUrl then parent.mbsFill(parent) end
        end,
        EditBoxOnEnterPressed = function(box) box:GetParent():Hide() end,
        EditBoxOnEscapePressed = function(box) box:GetParent():Hide() end,
    }
    local dialog = Popup.Show("MONRABAGSYSTEM_LINK", name)
    if not dialog then return end
    dialog.mbsUrl, dialog.mbsFill = url, Fill
    Fill(dialog)
end

Setup.ShowLink = ShowLink

---------------------------------------------------------------------------
-- The last step, with Monra UI: "want one of the experimental modules?". No: done. Yes: the interface reloads and
-- the settings page of each chosen module is opened in turn, with a strip under it to go on.
---------------------------------------------------------------------------
local EXP_W, EXP_COL = 560, 250
-- the title of a module's page in Monra UI's settings; the window looks have nothing to set
local PAGES = { units = "Frames", group = "Frames", healer = "Healer", buffs = "Buffs",
    bars = "Action bars", chat = "Chat", plates = "Nameplates", autopad = "Controller" }

local _exp, _tour

local function Modules()
    local ui = _G.MonraUI and _G.MonraUI.UI
    if ui and ui.MODULES and ui.SwitchModule and ui.ModuleOn then return ui end
end

local function Chosen(ui)
    local list = {}
    for _, m in ipairs(ui.MODULES) do
        if m.flag and ui.ModuleOn(m.key) then list[#list + 1] = m end
    end
    return list
end

local function Finish(ui)
    if not _exp.changed then
        _exp:Hide()
        return
    end
    -- the game blocks a reload during a fight: the window stays, so the button can be used once it is over
    if InCombatLockdown and InCombatLockdown() then
        ns.Print(_G.ERR_NOT_IN_COMBAT or "Not in combat.")
        return
    end
    local keys = {}
    for _, m in ipairs(Chosen(ui)) do keys[#keys + 1] = m.key end
    _exp.changed = nil
    if ns.db then ns.db.setupTour = keys end
    _exp:Hide()
    ReloadUI()
end

local function BuildQuestion(ui)
    local f = Dialog.NewWindow(FRAME_NAME .. "Experimental", EXP_W, 200, L("su_exp_title"))
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)

    local warn = Dialog.Text(f, 11, "muted")
    warn:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -TOP)
    warn:SetWidth(EXP_W - 2 * PAD)
    warn:SetWordWrap(true)
    warn:SetJustifyH("CENTER")
    warn:SetText(L("su_exp_warn"))
    local top = -TOP - math.ceil(warn:GetStringHeight() or 12) - 14

    local list = {}
    for _, m in ipairs(ui.MODULES) do
        if m.flag then list[#list + 1] = m end
    end
    local rows = math.ceil(#list / 2)
    f.checks = {}
    local function Sync()
        for _, c in ipairs(f.checks) do c:Sync() end
        f.done:SetLabel(L(f.changed and "su_exp_reload" or "su_exp_no"))
    end
    for i, m in ipairs(list) do
        local c = Dialog.Check(f, m.label, nil,
            function() return ui.ModuleOn(m.key) == true end,
            function(on)
                ui.SwitchModule(m.key, on)
                f.changed = true -- a switch takes effect with a reload
                -- one switch can turn another on with it (the healer needs the group frames)
                Sync()
            end)
        c:SetWidth(EXP_COL)
        c:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + (i > rows and EXP_COL + GAP or 0), top - ((i - 1) % rows) * ROW)
        f.checks[#f.checks + 1] = c
    end
    f:SetHeight(-top + rows * ROW + FOOT)

    f.done = Dialog.Button(f, L("su_exp_no"), 260, function() Finish(ui) end)
    f.done:SetPoint("BOTTOM", f, "BOTTOM", 0, 20)
    f.Sync = Sync
    Dialog.AttachPad(f)
    return f
end

function Setup.ShowExperimental()
    local ui = Modules()
    if not ui then return end
    _exp = _exp or BuildQuestion(ui)
    _exp.Sync()
    _exp:Show()
    _exp:Raise()
    return _exp
end

---------------------------------------------------------------------------
-- After the reload: one page per chosen module
---------------------------------------------------------------------------
local function TourPage(ui)
    local m = _tour.list[_tour.at]
    ui.OpenSettings(PAGES[m.key])
    _tour.title:SetText(("%s  (%d / %d)"):format(m.label, _tour.at, #_tour.list))
    _tour.next:SetLabel(L(_tour.at < #_tour.list and "su_tour_next" or "setup_finish"))
end

local function BuildTour(ui)
    local f = Dialog.NewWindow(FRAME_NAME .. "Tour", 660, 92, "")
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f.next = Dialog.Button(f, L("su_tour_next"), 200, function()
        if f.at < #f.list then
            f.at = f.at + 1
            TourPage(ui)
        else
            f:Hide()
            if MonraHub.frame then MonraHub.frame:Hide() end
        end
    end)
    f.next:SetPoint("BOTTOM", f, "BOTTOM", 0, 16)
    Dialog.AttachPad(f)
    f:HookScript("OnHide", function()
        if not _leaving and ns.db then ns.db.setupTour = nil end
    end)
    return f
end

-- after login: the pages of the modules picked before the reload
function Setup.ContinueTour()
    local ui, keys = Modules(), ns.db and ns.db.setupTour
    if not (ui and keys and ui.OpenSettings and MonraHub and MonraHub.OpenAt) then return end
    if InCombatLockdown() then
        C_Timer.After(LOGIN_DELAY, Setup.ContinueTour)
        return
    end
    local wanted, list, taken = {}, {}, {}
    for _, key in ipairs(keys) do wanted[key] = true end
    for _, m in ipairs(Chosen(ui)) do
        local page = PAGES[m.key]
        if wanted[m.key] and page and not taken[page] then
            taken[page] = true
            list[#list + 1] = m
        end
    end
    if #list == 0 then
        ns.db.setupTour = nil
        return
    end
    _tour = _tour or BuildTour(ui)
    _tour.list, _tour.at = list, 1
    TourPage(ui)
    local options = MonraHub.frame
    _tour:ClearAllPoints()
    if options then
        _tour:SetPoint("TOP", options, "BOTTOM", 0, -6)
    else
        _tour:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 80)
    end
    _tour:Show()
    _tour:Raise()
    return _tour
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function BuildBody(f)
    local p = CreateFrame("Frame", nil, f)
    p:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -TOP)
    p:SetSize(W, 10)
    p.paints, p.y, p.pad = {}, 0, {}

    local hint = Dialog.Text(p, 11, "muted")
    hint:SetPoint("TOPLEFT", p, "TOPLEFT", PAD, p.y)
    hint:SetWidth(INNER_W)
    hint:SetWordWrap(true)
    hint:SetJustifyH("CENTER")
    hint:SetText(L("su_hint"))
    p.y = p.y - math.ceil(hint:GetStringHeight() or 12) - 14

    BuildFeatures(p)
    Heading(p, L("su_layout_title"))
    BuildViewTiles(p)
    BuildThemeButtons(p)
    Checks(p, {
        { "autoSellJunk", "auto_sell_junk", "auto_sell_junk_tip" },
        { "autoRepair", "auto_repair", "auto_repair_tip" },
        { "autoOpen", "auto_open", "auto_open_tip", "common", "off" },
    })
    p:SetHeight(-p.y)
    return p
end

-- Controller: up and down go from line to line, left and right along a line, A presses, B closes.
local function AttachPad(f)
    local pad = _G.MonraGamepad
    if not (type(pad) == "table" and type(pad.AttachNav) == "function") then return end
    local items, places = {}, {}
    local lines = {}
    for _, line in ipairs(f.body.pad) do lines[#lines + 1] = line end
    lines[#lines + 1] = { f.done }
    for y, line in ipairs(lines) do
        for x, widget in ipairs(line) do
            items[#items + 1] = widget
            places[#items] = { x = x, y = y }
        end
    end
    local bar = pad.CreatePromptBar and pad.CreatePromptBar(f, { { key = "A", label = _G.OKAY or "OK" },
        { key = "B", label = _G.CLOSE or "Close" } })
    if bar then bar:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", PAD, 20) end
    local nav
    nav = pad.AttachNav(f, {
        promptBar = bar,
        getItems = function() return items end,
        startIndex = function() return 1 end,
        onMove = function(dir)
            local at = places[nav.GetIndex()]
            if not at then return false end
            local x, y = at.x, at.y
            if dir == "LEFT" or dir == "RIGHT" then
                local count = #lines[y]
                x = (x - 1 + (dir == "RIGHT" and 1 or -1)) % count + 1
            else
                y = (y - 1 + (dir == "DOWN" and 1 or -1)) % #lines + 1
                x = math.min(x, #lines[y])
            end
            for i, place in ipairs(places) do
                if place.x == x and place.y == y then nav.SetIndex(i) end
            end
            return true
        end,
    })
end

local function Build()
    local f = Dialog.NewWindow(FRAME_NAME, W, 400, L("addon_name") .. " - " .. L("setup_title"))
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)

    f.body = BuildBody(f)
    f:SetHeight(TOP + f.body:GetHeight() + FOOT)

    f.done = Dialog.Button(f, L(Modules() and "su_tour_next" or "setup_finish"), 170, function()
        f:Hide()
        Setup.ShowExperimental() -- the last step; nothing without Monra UI
    end)
    f.done:SetPoint("BOTTOM", f, "BOTTOM", 0, 20)
    AttachPad(f)

    -- Closing the guide any way (button, X, Escape) counts as seen; a logout while it is open does not.
    f:HookScript("OnHide", function() -- a SetScript here would drop the pad's own hook
        if _leaving or not ns.accountDB then return end
        ns.accountDB.setupRev = REV
    end)
    -- Any restyle (a theme pick here or in /eb) repaints the choices at once.
    Theme.OnRestyle("setup", function()
        if f:IsShown() then Repaint(f.body) end
    end)
    return f
end

-- The guide sits left of the bag window when the screen has room, so every choice is visible as it is made.
local function PlaceBesideBag(win)
    local bag = ns.BagWindow and ns.BagWindow.GetFrame and ns.BagWindow.GetFrame()
    if not (bag and bag:IsShown() and bag:GetLeft()) then return end
    local scale = bag:GetEffectiveScale() / win:GetEffectiveScale()
    if bag:GetLeft() * scale < win:GetWidth() + 24 then return end
    win:ClearAllPoints()
    win:SetPoint("RIGHT", bag, "LEFT", -14 / scale, 0)
end

function Setup.Show()
    if not ns.db then return end
    if ns.BagWindow and ns.BagWindow.Show then ns.BagWindow.Show() end
    _win = _win or Build()
    Repaint(_win.body)
    _win:Show()
    PlaceBesideBag(_win)
    _win:Raise()
    return _win
end

function Setup.IsDue()
    return ns.accountDB ~= nil and (ns.accountDB.setupRev or 0) < REV
end

-- Opens the guide shortly after the login burst of chat and windows; never in combat.
function Setup.ShowSoon()
    C_Timer.After(LOGIN_DELAY, function()
        if not Setup.IsDue() or (_win and _win:IsShown()) then return end
        if InCombatLockdown() or (_G.MonraGuideOpen and _G.MonraGuideOpen()) then
            Setup.ShowSoon()
            return
        end
        Setup.Show()
    end)
end

local watcher = CreateFrame("Frame")
watcher:RegisterEvent("PLAYER_LOGOUT")
watcher:RegisterEvent("PLAYER_LOGIN")
watcher:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGOUT" then
        _leaving = true
    else
        C_Timer.After(LOGIN_DELAY + 1, Setup.ContinueTour)
    end
end)
