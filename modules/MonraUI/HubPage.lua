-- Monra UI's pages in Monra Addons (Esc menu), the only place with its settings: General, Experimental (the unfinished
-- modules), Bags, Frames, one Controller page for everything about the pad, and the pages of loaded modules.
local F = MonraUI
local UI = F.UI

-- a loaded module adds its own pages: fn(api, the Monra UI page)
local modules = {}
function UI.HubPage(fn)
    modules[#modules + 1] = fn
end

-- a loaded module's settings for the controller: fn(api, page, layout) adds them to the one Controller page
local pads = {}
function UI.PadSettings(fn)
    pads[#pads + 1] = fn
end

-- "Frames": each part folded under its own title, the first one open
local framePages = setmetatable({}, { __mode = "k" })
function UI.FramesSection(api, parent, title, open)
    local at = framePages[api]
    if not at then
        local page, layout = api.Settings.RegisterVerticalLayoutSubcategory(parent, "Frames")
        at = { page = page, layout = layout }
        framePages[api] = at
    end
    local section = api.CreateModuleInitializer(title, nil, "mui.frames." .. title, true)
    section.open = open and true or false
    at.layout:AddInitializer(section)
    return at.page, at.layout
end

-- The bags' settings are theirs; here they are drawn as one page of ours, their pages folded into it.
local function bagsPage(api, parent)
    local build = MonraHub.builders and MonraHub.builders.MonraUIBags
    if not build then return end
    local S = api.Settings
    local page, layout
    local function one()
        if not page then page, layout = S.RegisterVerticalLayoutSubcategory(parent, "Bags") end
        return page, layout
    end
    local settings = setmetatable({ RegisterVerticalLayoutCategory = one, RegisterVerticalLayoutSubcategory = one,
        RegisterAddOnCategory = function() end }, { __index = S })
    build(setmetatable({ Settings = settings }, { __index = api }))
end

-- short ways to add a setting to a page (no defaults: "Reset this page" leaves these as they are)
function UI.HubControls(api, page)
    local S = api.Settings
    local function proxy(id, kind, label, get, set)
        return S.RegisterProxySetting(page, "MUI_" .. id, S.VarType[kind], label, nil, get, set)
    end
    local C = {}
    function C.check(id, label, get, set, tip)
        return S.CreateCheckbox(page, proxy(id, "Boolean", label, get, set), tip)
    end
    -- list: { { value, label }, ... }
    function C.choice(id, label, list, get, set, tip)
        return S.CreateDropdown(page, proxy(id, type(list[1][1]) == "number" and "Number" or "String", label, get, set),
            function()
                local out = S.CreateControlTextContainer()
                for _, entry in ipairs(list) do out:Add(entry[1], entry[2]) end
                return out:GetData()
            end, tip)
    end
    function C.number(id, label, low, high, step, get, set, tip)
        return S.CreateSlider(page, proxy(id, "Number", label, get, set), S.CreateSliderOptions(low, high, step), tip)
    end
    return C
end

-- a board that draws itself (build(parent) returns it, with Refresh) as a page of the hub
function UI.HubCanvas(api, parent, title, height, build)
    local host = CreateFrame("Frame", nil, UIParent)
    host:Hide()
    host:SetSize(660, height)
    local board = build(host)
    board:SetPoint("TOPLEFT", 12, -8)
    board:SetSize(468, height - 16)
    host:SetScript("OnShow", function() board.Refresh() end)
    api.Settings.RegisterCanvasLayoutSubcategory(parent, host, title)
end

-- /mui and every "settings" button in our windows. title: the page to show
function UI.OpenSettings(title)
    if not (MonraHub and MonraHub.OpenAt) then return UI.Say("Update Monra - Libraries to open the settings.") end
    if not title and MonraHub.frame and MonraHub.frame:IsShown() then return MonraHub.frame:Hide() end
    MonraHub:OpenAt("MonraUI")
    local model = title and MonraHub.Model and MonraHub:Model("MonraUI")
    for i, page in ipairs(model and model.pages or {}) do
        if page.title == title then return MonraHub:ShowPage(i) end
    end
end

---------------------------------------------------------------------------
-- Unit frames: one is picked, the rows below belong to it
---------------------------------------------------------------------------
local TEXTS = { { "percent", "Percent" }, { "value", "Health" }, { "both", "Health and percent" }, { "none", "Nothing" } }
local selected = "player"

local function framePreview(api, layout, name, unit)
    layout:AddInitializer(api.CreatePreviewInitializer(name, function(frame)
        local preview = UI.Units.Preview(frame)
        preview:SetPoint("TOP", 0, -24)
        local function paint() preview:Show_(unit and unit() or selected) end
        paint()
        return 110, paint
    end))
end

local function framesPage(api, parent)
    local page, layout = UI.FramesSection(api, parent, "One frame", true)
    local C = UI.HubControls(api, page)
    local units = {}
    for _, unit in ipairs(UI.Units.ORDER) do units[#units + 1] = { unit, UI.Units.SPECS[unit].label } end

    local function get(key)
        return function() return UI.Units.Settings(selected)[key] end
    end
    local function set(key)
        return function(value)
            if InCombatLockdown() then return UI.Say("Not in combat.") end
            UI.Units.Settings(selected)[key] = value
            UI.Units.Apply(selected)
        end
    end
    local function hasCast() return UI.Units.SPECS[selected].cast ~= nil end
    local function canBeElite() return selected ~= "player" and selected ~= "pet" end

    local pick = C.choice("unit", "Frame", units, function() return selected end, function(unit) selected = unit end)
    framePreview(api, layout, "The picked frame")
    local function number(key, label, step)
        local limit = UI.Units.LIMITS[key]
        return C.number("frame_" .. key, label, limit[1], limit[2], step, get(key), set(key))
    end
    local function check(key, label)
        return C.check("frame_" .. key, label, get(key), set(key))
    end
    number("w", "Width", 1)
    number("h", "Height", 1)
    number("power", "Power bar height (0 hides it)", 1)
    C.choice("frame_text", "Health text", TEXTS, get("text"), set("text"))
    check("name", "Name")
    check("level", "Level")
    check("portrait", "Portrait")
    check("cast", "Cast bar"):SetParentInitializer(pick, hasCast)
    number("castHeight", "Cast bar height", 1):SetParentInitializer(pick, hasCast)
    check("marker", "Raid marker")
    check("leader", "Group leader")
    check("combat", "In combat")
    check("elite", "Elite or rare"):SetParentInitializer(pick, canBeElite)
    layout:AddInitializer(api.CreateSettingsButtonInitializer("The picked frame", "Reset this frame", function()
        if not UI.Units.Reset(selected) then UI.Say("Not in combat.") end
    end, "Back to its size and choices from the start."))
end

local function lookPage(api, parent)
    local page, layout = UI.FramesSection(api, parent, "Look and theme")
    local C = UI.HubControls(api, page)
    local function get(key)
        return function() return UI.Frames.Look()[key] end
    end
    local function set(key)
        return function(value)
            UI.Frames.Look()[key] = value
            UI.Frames.ApplyLook()
        end
    end
    if UI.Units then framePreview(api, layout, "Your frame", function() return "player" end) end
    C.choice("look_texture", "Bar texture",
        { { "painted", "Painted" }, { "flat", "Flat" }, { "blizzard", "Classic" }, { "raid", "Raid" } },
        get("texture"), set("texture"))
    C.check("look_class", "Health in class colours", get("class"), set("class"))
    C.check("look_dark", "Dark health bars", get("dark"), set("dark"))
    C.check("look_portraits", "Show portraits", function() return UI.DB().portraits and true or false end,
        function(on)
            if InCombatLockdown() then return UI.Say("Not in combat.") end
            UI.DB().portraits = on
            UI.Frames.ShowPortraits(on)
        end, "Turns the portrait circles on or off on every unit frame.")
    C.number("look_border", "Border thickness", 0, 3, 1, get("border"), set("border"))
    C.number("look_font", "Font size change", -3, 5, 1, get("font"), set("font"))
    if UI.THEME and MonraTheme then
        local themes = { { "same", "Same as Monra Addons" } }
        for _, id in ipairs(MonraTheme.ORDER) do themes[#themes + 1] = { id, MonraTheme.THEMES[id].name } end
        C.choice("theme", "Theme of Monra UI", themes,
            function() return UI.THEME.Choice() or "same" end,
            function(id) UI.THEME.Choose(id ~= "same" and id or nil) end)
    end
    layout:AddInitializer(api.CreateSettingsButtonInitializer("The look of all frames", "Reset the look",
        function() UI.Frames.ResetLook() end))
end

-- a card of the experience bar's look: the game's own bar with sample numbers, its length in proportion
local function xpCard(style, label, note)
    return { value = style, label = label, note = note, build = function(frame, width)
        local bar = UI.XPBarArt(frame)
        bar:SetPoint("CENTER")
        local function paint()
            local longest = math.max(UI.XPWidth("full"), UI.XPWidth("light"))
            bar:Style(style)
            bar:SetWidth(math.max(60, ((width or 300) - 50) * UI.XPWidth(style) / longest))
            bar:Fill(620, 1000, 150, 24)
        end
        paint()
        return 46, paint
    end }
end

local function xpSetting(api, page, layout)
    local S = api.Settings
    local setting = S.RegisterProxySetting(page, "MUI_xpStyle", S.VarType.String, "Experience bar", "full",
        UI.XPStyle, function(style)
            UI.DB().xpStyle = style
            UI.ApplyXPStyle()
        end)
    local tip = "Its place, length and size: Edit UI."
    if api.CreatePictureChoiceInitializer and UI.Frames then
        layout:AddInitializer(api.CreatePictureChoiceInitializer(setting, {
            xpCard("full", "Full", "Level badge and percent"),
            xpCard("light", "Light", "Thin and quiet, numbers on hover"),
        }, tip))
    else
        S.CreateDropdown(page, setting, function()
            local out = S.CreateControlTextContainer()
            out:Add("full", "Full")
            out:Add("light", "Light")
            return out:GetData()
        end, tip)
    end
end

local function controllerPage(api, parent)
    local page, layout = api.Settings.RegisterVerticalLayoutSubcategory(parent, "Controller")
    local C = UI.HubControls(api, page)
    if MonraGamepad and MonraGamepad.SetOff then
        C.check("gamepad", "Gamepad support", function() return not UI.PadOff() end,
            function(on) MonraGamepad.SetOff(not on) end,
            "Off: no Monra addon handles the controller, so the game's own gamepad interface or another controller addon has it. Takes a reload.")
    end
    if not UI.PadOff() then
        C.check("aggroBuzz", "Controller vibrates when an enemy turns on you", UI.Aggro.BuzzOn, function(on)
            UI.DB().aggroBuzz = on
            if on then UI.Aggro.Buzz() end
        end, "Only with the Gamepad UI, in a group, and not while you tank.")
        C.number("aggroBuzzStrength", "Vibration strength (%)", 20, 100, 10, UI.Aggro.BuzzStrength, function(value)
            UI.DB().aggroBuzzStrength = value
            -- felt at once, to set it by hand
            UI.Aggro.Buzz()
        end)
        -- (on until switched off; kept in our settings also while the module is not loaded)
        C.check("padback", "Automatic Gamepad UI: back with the keyboard",
            function() return (UI.DB().inputMode or {}).back ~= false end,
            function(on)
                if UI.InputMode then return UI.InputMode.SetSwitchesBack(on) end
                local db = UI.DB()
                db.inputMode = db.inputMode or {}
                db.inputMode.back = on
            end, "Off: once a controller turns the Gamepad UI on it stays, whatever you do with the keyboard.")
        for _, fn in ipairs(pads) do UI.Try(fn, api, page, layout) end
    end
end

local function build(api)
    local Settings = api.Settings
    local cat, layout = Settings.RegisterVerticalLayoutCategory("Monra UI")
    -- the bags are finished; every other module is on the Experimental page
    local experimental, expLayout = Settings.RegisterVerticalLayoutSubcategory(cat, "Experimental")
    local function header(to, title, tip)
        to:AddInitializer(api.CreateSettingsListSectionHeaderInitializer(title, tip))
    end
    local function moduleCheck(page, module, label)
        local setting = Settings.RegisterProxySetting(page, "MUI_" .. module.key, Settings.VarType.Boolean, label,
            not module.flag,
            function() return UI.ModuleOn(module.key) end,
            function(on) UI.SwitchModule(module.key, on) end)
        Settings.CreateCheckbox(page, setting, "Off switches the module's whole addon off. Takes a reload.")
    end

    header(expLayout, "Not finished - use at your own risk", "These modules are still being worked on.")
    UI.HubControls(api, experimental).check("experimental", "Experimental: everything", UI.AllExperimentalOn,
        UI.SwitchExperimental, "Every module on this page at once. Takes a reload.")
    local skins = {}
    header(expLayout, "Modules")
    for _, module in ipairs(UI.MODULES) do
        if not module.flag then
            moduleCheck(cat, module, module.label)
        elseif module.key:find("^skin") then
            skins[#skins + 1] = module
        else
            moduleCheck(experimental, module, module.label)
        end
    end
    header(expLayout, "New look for the game's windows")
    for _, module in ipairs(skins) do
        local name = module.label:gsub("^New look: ", ""):gsub(": new look and helpers$", " and its helpers")
        moduleCheck(experimental, module, (name:gsub("^%l", string.upper)))
    end

    -- the unit frames and the action bars show it
    if UI.ModuleOn("units") or UI.ModuleOn("bars") then xpSetting(api, cat, layout) end
    layout:AddInitializer(api.CreateSettingsButtonInitializer("Moved frames", "Reset places",
        function() UI.ResetPlaces() end, "Every frame back where it started."))

    UI.Try(bagsPage, api, cat)
    if UI.Units then framesPage(api, cat) end
    if UI.ModuleOn("units") or UI.ModuleOn("group") then lookPage(api, cat) end
    for _, page in ipairs(modules) do UI.Try(page, api, cat) end
    controllerPage(api, cat)
end

if MonraHub then
    MonraHub:Register("MonraUI", build)
    -- the bags are a part of Monra UI: no tab of their own beside it
    if MonraHub.Fold then MonraHub:Fold("MonraUIBags", "MonraUI", "Bags") end
end
