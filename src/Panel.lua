local _, ns = ...

local L = ns.L
local Print = ns.Print
local DEFAULTS = ns.DEFAULTS
local LANGUAGES = ns.LANGUAGES
local Theme = ns.Theme
local Categories = ns.CategoryManager

local Panel = {}
ns.Panel = Panel

local _category
local _categoryID

-- Where the panel is built: the game's Settings API, or the Monra Addons hub's model of it.
local Settings, CreateSettingsListSectionHeaderInitializer, CreateSettingsButtonInitializer
local CreatePictureChoiceInitializer -- the hub only, from Monra - Libraries 1.3
local function Use(api)
    CreatePictureChoiceInitializer = api and api.CreatePictureChoiceInitializer
    Settings = api and api.Settings or _G.Settings
    CreateSettingsListSectionHeaderInitializer = api and api.CreateSettingsListSectionHeaderInitializer
        or _G.CreateSettingsListSectionHeaderInitializer
    CreateSettingsButtonInitializer = api and api.CreateSettingsButtonInitializer
        or _G.CreateSettingsButtonInitializer
end

local function RefreshAllUI()
    Theme.Restyle()
    if ns.BagWindow and ns.BagWindow.RefreshIfShown then
        ns.BagWindow.RefreshIfShown()
    end
    if ns.BankWindow and ns.BankWindow.RefreshIfShown then
        ns.BankWindow.RefreshIfShown()
    end
    if ns.OfflineView and ns.OfflineView.RefreshIfShown then
        ns.OfflineView.RefreshIfShown()
    end
end

-- Shared color picker: r, g, b is the initial color, `store` receives a hex string,
-- and `onCancel` puts back what was there before the picker opened.
local function OpenColorPicker(r, g, b, store, onCancel)
    if not ColorPickerFrame then return end
    local function ApplyColor(nr, ng, nb)
        local hex = string.format("%02x%02x%02x",
            math.floor((nr or r) * 255 + 0.5),
            math.floor((ng or g) * 255 + 0.5),
            math.floor((nb or b) * 255 + 0.5))
        if ns.db then store(hex) end
        RefreshAllUI()
    end

    if ColorPickerFrame.SetupColorPickerAndShow then
        ColorPickerFrame:SetupColorPickerAndShow({
            r = r, g = g, b = b,
            hasOpacity = false,
            swatchFunc = function()
                local cr, cg, cb = ColorPickerFrame:GetColorRGB()
                ApplyColor(cr, cg, cb)
            end,
            cancelFunc = function(prev)
                if onCancel then
                    onCancel()
                    RefreshAllUI()
                elseif prev then
                    ApplyColor(prev.r, prev.g, prev.b)
                end
            end,
        })
    elseif ColorPickerFrame.Show then
        ColorPickerFrame.hasOpacity = false
        ColorPickerFrame.previousValues = { r, g, b }
        ColorPickerFrame.func = function()
            local cr, cg, cb = ColorPickerFrame:GetColorRGB()
            ApplyColor(cr, cg, cb)
        end
        ColorPickerFrame.cancelFunc = function(prev)
            if onCancel then
                onCancel()
                RefreshAllUI()
            elseif prev then
                ApplyColor(prev[1] or r, prev[2] or g, prev[3] or b)
            end
        end
        ColorPickerFrame:SetColorRGB(r, g, b)
        ColorPickerFrame:Show()
    end
end

-- Recolors one part of the windows (see Theme COLOR_PARTS); Cancel puts back what was there.
local function OpenPartPicker(part)
    local prev = part == "bg" and (ns.db and ns.db.bgCustom)
        or (ns.db and type(ns.db.colors) == "table" and ns.db.colors[part])
    local r, g, b = Theme.PartColor(part)
    OpenColorPicker(r, g, b, function(hex)
        Theme.SetPartColor(part, hex)
    end, function()
        Theme.SetPartColor(part, prev or nil)
    end)
end

-- The parts of the windows the Colors page recolors, top to bottom as they appear.
local COLOR_PART_BUTTONS = {
    { part = "bg", label = "bg_pick", tip = "bg_pick_tip" },
    { part = "bar", label = "color_bar", tip = "color_bar_tip" },
    { part = "edge", label = "color_edge", tip = "color_edge_tip" },
    { part = "text", label = "color_text", tip = "color_text_tip" },
    { part = "metal", label = "color_metal", tip = "color_metal_tip" },
    { part = "ribbon", label = "color_ribbon", tip = "color_ribbon_tip" },
}

-------------------------------------------------------------------------------
--  Blizzard Settings Registration (native Esc > Options > AddOns > MonraUIBags)
-------------------------------------------------------------------------------


-- Control builders for one settings page: `page` is the category or subcategory, `layout` its layout object.
local function PageBuilder(page, layout)
    local function DB()
        return ns.db or DEFAULTS
    end

    local b = {}

    function b.Checkbox(key, labelKey, tipKey, onChanged)
        local defVal = DEFAULTS[key] == true
        local setting = Settings.RegisterProxySetting(page, "MONRABAG_" .. key, Settings.VarType.Boolean, L(labelKey), defVal,
            function()
                return DB()[key] == true
            end,
            function(val)
                DB()[key] = val == true
                if onChanged then onChanged(val) end
                RefreshAllUI()
            end)
        return Settings.CreateCheckbox(page, setting, L(tipKey))
    end

    -- bagScale is saved as a fraction (1.0 = 100%); the slider shows percent.
    function b.Slider(key, labelKey, tipKey, minV, maxV, step)
        local rawDef = DEFAULTS[key]
        local function ToPercent(v)
            return math.floor(v * 100 + 0.5)
        end
        local setting = Settings.RegisterProxySetting(page, "MONRABAG_" .. key, Settings.VarType.Number, L(labelKey), ToPercent(rawDef),
            function()
                return ToPercent(DB()[key] or rawDef)
            end,
            function(val)
                DB()[key] = val / 100
                RefreshAllUI()
            end)
        local opts = Settings.CreateSliderOptions(ToPercent(minV), ToPercent(maxV), step)
        if MinimalSliderWithSteppersMixin and opts.SetLabelFormatter then
            opts:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
        end
        Settings.CreateSlider(page, setting, opts, L(tipKey))
    end

    -- `access` ({ get, set }) replaces the plain read and write of `DB()[key]` for a choice that is stored in two settings.
    function b.Dropdown(key, labelKey, tipKey, choicesFunc, onChanged, access)
        local defVal = DEFAULTS[key]
        local setting = Settings.RegisterProxySetting(page, "MONRABAG_" .. key, Settings.VarType.String, L(labelKey), defVal,
            function()
                if access then return access.get() end
                return DB()[key] or defVal
            end,
            function(val)
                if access then access.set(val) else DB()[key] = val end
                if onChanged then onChanged(val) end
                RefreshAllUI()
            end)
        local function Options()
            local container = Settings.CreateControlTextContainer()
            for _, item in ipairs(choicesFunc()) do
                container:Add(item.value, item.label)
            end
            return container:GetData()
        end
        return Settings.CreateDropdown(page, setting, Options, L(tipKey))
    end

    -- A string setting picked from pictures; `cards` returns them. Where there are none (the game's panel, an older
    -- library) it is the plain dropdown of the same choices.
    function b.Picture(key, labelKey, tipKey, cards, access)
        if not (CreatePictureChoiceInitializer and layout and layout.AddInitializer) then
            return b.Dropdown(key, labelKey, tipKey, cards, nil, access)
        end
        local defVal = DEFAULTS[key]
        local setting = Settings.RegisterProxySetting(page, "MONRABAG_" .. key, Settings.VarType.String, L(labelKey), defVal,
            function()
                if access then return access.get() end
                return DB()[key] or defVal
            end,
            function(val)
                if access then access.set(val) else DB()[key] = val end
                RefreshAllUI()
            end)
        layout:AddInitializer(CreatePictureChoiceInitializer(setting, cards(), L(tipKey)))
    end

    -- A whole-number slider; `unitKey` is the format text for its label (e.g. "%d s").
    function b.Number(key, labelKey, tipKey, minV, maxV, step, unitKey)
        local defVal = DEFAULTS[key]
        local setting = Settings.RegisterProxySetting(page, "MONRABAG_" .. key, Settings.VarType.Number, L(labelKey), defVal,
            function()
                return tonumber(DB()[key]) or defVal
            end,
            function(val)
                DB()[key] = math.floor((tonumber(val) or defVal) + 0.5)
                RefreshAllUI()
            end)
        local opts = Settings.CreateSliderOptions(minV, maxV, step)
        if MinimalSliderWithSteppersMixin and opts.SetLabelFormatter then
            opts:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(v)
                return L(unitKey, math.floor(v + 0.5))
            end)
        end
        return Settings.CreateSlider(page, setting, opts, L(tipKey))
    end

    -- `text`: what stands on the button, where it is not the label
    function b.Button(labelKey, tipKey, onClick, text)
        if CreateSettingsButtonInitializer and layout and layout.AddInitializer then
            layout:AddInitializer(CreateSettingsButtonInitializer(L(labelKey), text or L(labelKey), onClick, L(tipKey), true))
        end
    end

    return b
end

-- Dropdown choices from ids that each have an `<prefix><id>` text.
local function Choices(prefix, ids)
    return function()
        local out = {}
        for _, id in ipairs(ids) do
            out[#out + 1] = { value = id, label = L(prefix .. id) }
        end
        return out
    end
end

-- Subpage for selling green and blue gear by Who Won That prices (GearSell.lua).
-- (`sub`, `subLayout`: a page that is already there, for the hub's modules)
function Panel.RegisterGearSellPage(parent, sub, subLayout)
    if not sub then
        if not Settings.RegisterVerticalLayoutSubcategory then return end
        sub, subLayout = Settings.RegisterVerticalLayoutSubcategory(parent, L("gear_page_title"))
        if CreateSettingsListSectionHeaderInitializer and subLayout and subLayout.AddInitializer then
            subLayout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L("gear_page_header"), L("gear_page_tip")))
        end
    end
    local b = PageBuilder(sub, subLayout)
    local function Under(init, parent, applies)
        if init and init.SetParentInitializer and parent then init:SetParentInitializer(parent, applies) end
    end
    local function Green() return ns.db and ns.db.sellGreenGear and true or false end
    local function Blue() return ns.db and ns.db.sellBlueGear and true or false end
    local function Either() return Green() or Blue() end
    local green = b.Checkbox("sellGreenGear", "sell_green_gear", "sell_green_gear_tip")
    Under(b.Number("greenSellMargin", "green_sell_margin", "sell_margin_tip", 0, 300, 5, "unit_silver"), green, Green)
    local blue = b.Checkbox("sellBlueGear", "sell_blue_gear", "sell_blue_gear_tip")
    Under(b.Number("blueSellMargin", "blue_sell_margin", "sell_margin_tip", 0, 300, 5, "unit_silver"), blue, Blue)
    Under(b.Number("gearPriceMaxAge", "gear_price_age", "gear_price_age_tip", 1, 48, 1, "unit_hours"), green, Either)
    local bound = b.Checkbox("sellBoundGear", "sell_bound_gear", "sell_bound_gear_tip")
    if bound then bound.noSwitch = true end -- it only widens what the two above sell
    Under(bound, green, Either)
end

-- Subpage with one checkbox per built-in category that can be turned off; turned-off
-- categories are not in the sidebar, so this is where they come back.
function Panel.RegisterCategoriesPage(parent, sub)
    if not sub then
        if not Settings.RegisterVerticalLayoutSubcategory then return end
        local subLayout
        sub, subLayout = Settings.RegisterVerticalLayoutSubcategory(parent, L("cats_page_title"))
        if CreateSettingsListSectionHeaderInitializer and subLayout and subLayout.AddInitializer then
            subLayout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L("cats_page_header"), L("cats_page_tip")))
        end
    end
    for _, entry in ipairs(Categories:GetToggleableCategories()) do
        local key = entry.key
        local var = "MONRABAG_cat_" .. key:gsub("%W", "")
        local setting = Settings.RegisterProxySetting(sub, var, Settings.VarType.Boolean, entry.label, entry.defaultOn,
            function()
                return Categories:IsCategoryEnabled(key)
            end,
            function(val)
                Categories:SetCategoryEnabled(key, val == true)
                RefreshAllUI()
            end)
        Settings.CreateCheckbox(sub, setting, L("cat_toggle_tip"))
    end
end

-- Subpage with a color picker for each part of the windows, on top of the chosen theme.
function Panel.RegisterColorsPage(parent)
    if not (Settings.RegisterVerticalLayoutSubcategory and CreateSettingsButtonInitializer) then return end
    local _, subLayout = Settings.RegisterVerticalLayoutSubcategory(parent, L("colors_page_title"))
    if not (subLayout and subLayout.AddInitializer) then return end
    local function AddButton(label, tip, onClick)
        subLayout:AddInitializer(CreateSettingsButtonInitializer(L(label), L(label), onClick, L(tip), true))
    end
    if CreateSettingsListSectionHeaderInitializer then
        subLayout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L("colors_page_header"), L("colors_page_tip")))
    end
    for _, entry in ipairs(COLOR_PART_BUTTONS) do
        AddButton(entry.label, entry.tip, function() OpenPartPicker(entry.part) end)
    end
    AddButton("colors_reset", "colors_reset_tip", function()
        Theme.ResetPartColors()
        RefreshAllUI()
    end)
end

-- Colors offered in the hub as they are: the game's color picker cannot be worked with a controller.
local SWATCHES = { "101014", "3a2a1c", "1f3352", "24422b", "4a1f24", "3b2450", "8a8f99", "c9a227", "e8e2d0" }

local function Swatch(hex)
    local r, g, b = hex:match("^(%x%x)(%x%x)(%x%x)$")
    if not r then return hex end
    return ("|TInterface\\Buttons\\WHITE8X8:12:56:0:0:8:8:0:8:0:8:%d:%d:%d|t")
        :format(tonumber(r, 16), tonumber(g, 16), tonumber(b, 16))
end

local function PickedColor(part)
    local db = ns.db
    if not db then return nil end
    if part == "bg" then return db.bgCustom end
    return type(db.colors) == "table" and db.colors[part] or nil
end

-- One dropdown per part of the windows: the theme's color, a swatch, or (with a mouse) the color picker.
function Panel.AddColorChoices(page)
    for _, entry in ipairs(COLOR_PART_BUTTONS) do
        local part = entry.part
        local setting = Settings.RegisterProxySetting(page, "MONRABAG_color_" .. part, Settings.VarType.String,
            L(entry.label), "",
            function() return PickedColor(part) or "" end,
            function(val)
                if val == "pick" then
                    OpenPartPicker(part)
                    return
                end
                Theme.SetPartColor(part, val ~= "" and val or nil)
                RefreshAllUI()
            end)
        Settings.CreateDropdown(page, setting, function()
            local container = Settings.CreateControlTextContainer()
            container:Add("", L("color_theme"))
            local picked, listed = PickedColor(part), false
            for _, hex in ipairs(SWATCHES) do
                container:Add(hex, Swatch(hex))
                listed = listed or hex == picked
            end
            if picked and not listed then container:Add(picked, Swatch(picked)) end
            if not ns.IsPadStyle() then
                container:Add("pick", L("color_custom"))
            end
            return container:GetData()
        end, L(entry.tip))
    end
end

-- "Plain bag" is OneBag without sections; it is saved as the OneBag view plus oneBagPlain.
local VIEW_CHOICES = {
    { value = "all", label = "all_items" },
    { value = "onebag", label = "onebag" },
    { value = "plain", label = "view_plain" },
    { value = "multibag", label = "multibag" },
}

-- The line under each view's picture.
local VIEW_NOTES = {
    all = "su_view_all_sub",
    onebag = "su_view_onebag_sub",
    plain = "view_plain_note",
    multibag = "su_view_multi_sub",
}

-- A card's picture: the bag window itself, scaled to the card. The crests stick out above the window, and a
-- card of a wide row must not grow as tall as the window itself.
local CREST_ROOM, PICTURE_MAX_H = 24, 250

local function BagPicture(frame, width, opts)
    opts.maxHeight = PICTURE_MAX_H
    local picture, height = ns.BagWindow.Picture(frame, width, opts)
    picture:SetPoint("TOP", frame, "TOP", 0, -CREST_ROOM)
    return height + CREST_ROOM * picture:GetScale()
end

local function ViewCards()
    local out = {}
    for _, choice in ipairs(VIEW_CHOICES) do
        local plain = choice.value == "plain"
        local view = plain and "onebag" or choice.value
        out[#out + 1] = { value = choice.value, label = L(choice.label), note = L(VIEW_NOTES[choice.value]),
            build = function(frame, width)
                return BagPicture(frame, width, { view = view, plain = plain })
            end }
    end
    return out
end

-- A plain list: a picture is a whole drawn bag window, and one for each of the many themes stalled the page.
local function ThemeChoices()
    local out = {}
    for _, id in ipairs(ns.THEME_ORDER) do
        out[#out + 1] = { value = id, label = ns.ThemeName(id) }
    end
    return out
end

local ViewAccess = {
    get = function()
        local db = ns.db or DEFAULTS
        local view = db.defaultBagView or DEFAULTS.defaultBagView
        if view == "onebag" and db.oneBagPlain == true then return "plain" end
        return view
    end,
    set = function(val)
        local db = ns.db or DEFAULTS
        db.oneBagPlain = val == "plain"
        db.defaultBagView = val == "plain" and "onebag" or val
    end,
}

local ThemeAccess = {
    get = function() return (ns.db or DEFAULTS).theme or DEFAULTS.theme end,
    set = function(val) ns.Theme.SetTheme(val) end,
}

local function LanguageChoices()
    local out = { { value = "auto", label = L("lang_auto") } }
    for _, pair in ipairs(LANGUAGES) do
        out[#out + 1] = { value = pair[1], label = pair[2] }
    end
    return out
end

function Panel.Init(api)
    if _category and not api then return _category end
    if not api and MonraHub and MonraHub.OpenAt then return nil end -- the hub is the only settings window then
    Use(api)
    if not Settings or not Settings.RegisterVerticalLayoutCategory or not Settings.RegisterVerticalLayoutSubcategory then
        return nil
    end

    local cat, layout = Settings.RegisterVerticalLayoutCategory(L("addon_name"))
    if not api then _category = cat end

    -- Only what players change in their first week; everything else is fixed to its best value.
    local b = PageBuilder(cat, layout)
    b.Picture("defaultBagView", "default_view", "default_view_tip", ViewCards, ViewAccess)
    b.Dropdown("theme", "theme", "theme_tip", ThemeChoices, nil, ThemeAccess)
    b.Slider("bagScale", "bag_scale", "bag_scale_tip", 0.70, 1.40, 5)
    local function WindowRows(rows)
        rows.Checkbox("showFactionCrest", "show_faction_crest", "show_faction_crest_tip")
        rows.Checkbox("showGuildCrest", "show_guild_crest", "show_guild_crest_tip")
        rows.Checkbox("hideBagSlots", "hide_bag_slots", "hide_bag_slots_tip", function() ns.BagBar.Apply() end)
        rows.Checkbox("padWindow", "pad_window", "pad_window_tip")
        rows.Dropdown("autoOpen", "auto_open", "auto_open_tip", Choices("auto_open_", { "off", "common", "all" }))
        rows.Checkbox("sortToBottom", "sort_to_bottom", "sort_to_bottom_tip")
        rows.Button("window_reset", "window_reset_tip", function() ns.Slash.ResetPositions() end, _G.RESET or "Reset")
    end
    local function VendorRows(rows)
        rows.Checkbox("autoSellJunk", "auto_sell_junk", "auto_sell_junk_tip")
        rows.Checkbox("autoRepair", "auto_repair", "auto_repair_tip")
    end
    local function LanguageAndSetup()
        local language = b.Dropdown("language", "language", "language_tip", LanguageChoices, function()
            Print(L("lang_reload"))
        end)
        if language then language.reload = true end
        b.Button("setup_btn", "setup_btn_tip", function()
            -- from the hub: the hub makes room (and gives up the controller), and comes back after
            local hub = api and MonraHub and MonraHub.frame
            if hub then hub:Hide() end
            local win = ns.Setup.Show()
            if hub and win then
                Panel.reopenHub = true
                if not win.mbsHubHook then
                    win.mbsHubHook = true
                    win:HookScript("OnHide", function()
                        if Panel.reopenHub then
                            Panel.reopenHub = nil
                            MonraHub.frame:Show()
                        end
                    end)
                end
            end
        end, L("open_button"))
    end

    -- With the hub: what changes the look on top, the rest as modules folded until clicked.
    if api and api.CreateModuleInitializer then
        LanguageAndSetup()
        local page, pageLayout = Settings.RegisterVerticalLayoutSubcategory(cat, L("modules_page_title"))
        local function Module(title, key, plain, tip)
            pageLayout:AddInitializer(api.CreateModuleInitializer(title, tip, "mbs." .. key, plain))
        end
        local rows = PageBuilder(page, pageLayout)
        Module(L("mod_window"), "window", true)
        WindowRows(rows)
        Module(L("mod_vendor"), "vendor")
        VendorRows(rows)
        Module(L("gear_page_title"), "gear", false, L("gear_page_tip"))
        Panel.RegisterGearSellPage(cat, page, pageLayout)
        Module(L("cats_page_title"), "categories", true, L("cats_page_tip"))
        Panel.RegisterCategoriesPage(cat, page)
        rows.Button("cats_reset", "cats_reset_tip", function()
            ns.CategoryManager:ResetCategories()
            Print(L("cats_reset_done"))
            RefreshAllUI()
        end, _G.RESET or "Reset")
        Module(L("colors_page_title"), "colors", true)
        Panel.AddColorChoices(page)
        rows.Button("colors_reset", "colors_reset_tip", function()
            Theme.ResetPartColors()
            RefreshAllUI()
        end, _G.RESET or "Reset")
    else
        WindowRows(b)
        VendorRows(b)
        LanguageAndSetup()
        Panel.RegisterCategoriesPage(cat)
        Panel.RegisterColorsPage(cat)
        Panel.RegisterGearSellPage(cat)
    end
    if not api then ns.RegisterIntegrationsPage(cat) end
    Settings.RegisterAddOnCategory(cat)
    if not api then _categoryID = cat.GetID and cat:GetID() or cat.ID end
    return cat
end

Panel.RefreshAllUI = RefreshAllUI
if MonraHub then MonraHub:Register("MonraUIBags", Panel.Init) end

function Panel.Open()
    if MonraHub and MonraHub.OpenAt then return MonraHub:OpenAt("MonraUIBags") end
    if Settings and Settings.OpenToCategory and _categoryID then
        Settings.OpenToCategory(_categoryID)
    else
        Print(L("no_panel"))
    end
end
