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
local function Use(api)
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
--  Blizzard Settings Registration (native Esc > Options > AddOns > MonraBagSystem)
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
        Settings.CreateCheckbox(page, setting, L(tipKey))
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
        Settings.CreateDropdown(page, setting, Options, L(tipKey))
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
        Settings.CreateSlider(page, setting, opts, L(tipKey))
    end

    function b.Button(labelKey, tipKey, onClick)
        if CreateSettingsButtonInitializer and layout and layout.AddInitializer then
            layout:AddInitializer(CreateSettingsButtonInitializer(L(labelKey), L(labelKey), onClick, L(tipKey), true))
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
function Panel.RegisterGearSellPage(parent)
    if not Settings.RegisterVerticalLayoutSubcategory then return end
    local sub, subLayout = Settings.RegisterVerticalLayoutSubcategory(parent, L("gear_page_title"))
    if CreateSettingsListSectionHeaderInitializer and subLayout and subLayout.AddInitializer then
        subLayout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L("gear_page_header"), L("gear_page_tip")))
    end
    local b = PageBuilder(sub, subLayout)
    b.Checkbox("sellGreenGear", "sell_green_gear", "sell_green_gear_tip")
    b.Number("greenSellMargin", "green_sell_margin", "sell_margin_tip", 0, 300, 5, "unit_silver")
    b.Checkbox("sellBlueGear", "sell_blue_gear", "sell_blue_gear_tip")
    b.Number("blueSellMargin", "blue_sell_margin", "sell_margin_tip", 0, 300, 5, "unit_silver")
    b.Number("gearPriceMaxAge", "gear_price_age", "gear_price_age_tip", 1, 48, 1, "unit_hours")
    b.Checkbox("sellBoundGear", "sell_bound_gear", "sell_bound_gear_tip")
end

-- Subpage with one checkbox per built-in category that can be turned off; turned-off
-- categories are not in the sidebar, so this is where they come back.
function Panel.RegisterCategoriesPage(parent)
    if not Settings.RegisterVerticalLayoutSubcategory then return end
    local sub, subLayout = Settings.RegisterVerticalLayoutSubcategory(parent, L("cats_page_title"))
    if CreateSettingsListSectionHeaderInitializer and subLayout and subLayout.AddInitializer then
        subLayout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L("cats_page_header"), L("cats_page_tip")))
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

-- "Plain bag" is OneBag without sections; it is saved as the OneBag view plus oneBagPlain.
local VIEW_CHOICES = {
    { value = "all", label = "all_items" },
    { value = "onebag", label = "onebag" },
    { value = "plain", label = "view_plain" },
    { value = "multibag", label = "multibag" },
}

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
    b.Dropdown("defaultBagView", "default_view", "default_view_tip", function()
        local out = {}
        for _, choice in ipairs(VIEW_CHOICES) do out[#out + 1] = { value = choice.value, label = L(choice.label) } end
        return out
    end, nil, ViewAccess)
    b.Dropdown("theme", "theme", "theme_tip", Choices("theme_", ns.THEME_ORDER))
    b.Slider("bagScale", "bag_scale", "bag_scale_tip", 0.70, 1.40, 5)
    b.Checkbox("showFactionCrest", "show_faction_crest", "show_faction_crest_tip")
    b.Checkbox("showGuildCrest", "show_guild_crest", "show_guild_crest_tip")
    b.Checkbox("hideBagSlots", "hide_bag_slots", "hide_bag_slots_tip", function() ns.BagBar.Apply() end)
    b.Dropdown("autoOpen", "auto_open", "auto_open_tip", Choices("auto_open_", { "off", "common", "all" }))
    b.Checkbox("autoSellJunk", "auto_sell_junk", "auto_sell_junk_tip")
    b.Checkbox("autoRepair", "auto_repair", "auto_repair_tip")
    b.Dropdown("language", "language", "language_tip", LanguageChoices, function()
        Print(L("lang_reload"))
    end)
    b.Button("setup_btn", "setup_btn_tip", function()
        ns.Setup.Show()
    end)

    Panel.RegisterCategoriesPage(cat)
    Panel.RegisterColorsPage(cat)
    Panel.RegisterGearSellPage(cat)
    if not api then ns.RegisterIntegrationsPage(cat) end
    Settings.RegisterAddOnCategory(cat)
    if not api then _categoryID = cat.GetID and cat:GetID() or cat.ID end
    return cat
end

Panel.RefreshAllUI = RefreshAllUI
if MonraHub then MonraHub:Register("MonraBagSystem", Panel.Init) end

function Panel.Open()
    if MonraHub and MonraHub.OpenAt then return MonraHub:OpenAt("MonraBagSystem") end
    if Settings and Settings.OpenToCategory and _categoryID then
        Settings.OpenToCategory(_categoryID)
    else
        Print(L("no_panel"))
    end
end
