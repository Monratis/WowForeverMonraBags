local _, ns = ...

local L = ns.L
local ACCENTS = ns.ACCENTS
local Print = ns.Print
local DEFAULTS = ns.DEFAULTS
local LANGUAGES = ns.LANGUAGES
local Theme = ns.Theme
local Categories = ns.CategoryManager
local Data = ns.Data
local Offline = ns.Offline

local Panel = {}
ns.Panel = Panel

local _category
local _categoryID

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

-- Shared color picker: `start` is the initial color, `store` receives a hex string,
-- and optional `onCancel` restores pre-picker non-color fields (e.g. `accent`, `bgCustom = nil`).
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

local function OpenCustomAccentPicker()
    local prevAccent = ns.db and ns.db.accent
    local prevCustom = ns.db and ns.db.accentCustom
    local r, g, b = Theme.Accent()
    OpenColorPicker(r, g, b, function(hex)
        ns.db.accent = "custom"
        ns.db.accentCustom = hex
    end, function()
        if ns.db then
            ns.db.accent = prevAccent
            ns.db.accentCustom = prevCustom
        end
    end)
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
    AddButton("accent_pick", "accent_pick_tip", OpenCustomAccentPicker)
    AddButton("colors_reset", "colors_reset_tip", function()
        Theme.ResetPartColors()
        RefreshAllUI()
    end)
end

function Panel.Init()
    if _category then return _category end
    if not Settings or not Settings.RegisterVerticalLayoutCategory then return nil end

    local cat, layout = Settings.RegisterVerticalLayoutCategory(L("addon_name"))
    _category = cat

    local function DB()
        return ns.db or DEFAULTS
    end

    local function AddHeader(titleKey)
        if CreateSettingsListSectionHeaderInitializer and layout and layout.AddInitializer then
            layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L(titleKey)))
        end
    end

    local function AddCheckbox(key, labelKey, tipKey, onChanged)
        local var = "MONRABAG_" .. key
        local defVal = DEFAULTS[key] == true
        local setting = Settings.RegisterProxySetting(cat, var, Settings.VarType.Boolean, L(labelKey), defVal,
            function()
                return DB()[key] == true
            end,
            function(val)
                DB()[key] = val == true
                if onChanged then onChanged(val) end
                RefreshAllUI()
            end)
        Settings.CreateCheckbox(cat, setting, L(tipKey))
    end

    local function AddSlider(key, labelKey, tipKey, minV, maxV, step, isPercent)
        local var = "MONRABAG_" .. key
        local rawDef = DEFAULTS[key]
        local storedAsHundred = (key == "bgOpacity")
        local function ToSlider(v)
            if not isPercent then return v end
            -- bgOpacity is saved as 0-100, but older profiles may still hold a 0-1 fraction.
            if storedAsHundred and v > 1 then return math.floor(v + 0.5) end
            return math.floor(v * 100 + 0.5)
        end
        local defVal = ToSlider(rawDef)
        local setting = Settings.RegisterProxySetting(cat, var, Settings.VarType.Number, L(labelKey), defVal,
            function()
                local v = DB()[key]
                if v == nil then v = rawDef end
                return ToSlider(v)
            end,
            function(val)
                if isPercent and not storedAsHundred then
                    DB()[key] = val / 100
                else
                    DB()[key] = val
                end
                RefreshAllUI()
            end)
        local opts = Settings.CreateSliderOptions(isPercent and math.floor(minV * 100 + 0.5) or minV,
            isPercent and math.floor(maxV * 100 + 0.5) or maxV, step)
        if MinimalSliderWithSteppersMixin and opts.SetLabelFormatter then
            opts:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
        end
        Settings.CreateSlider(cat, setting, opts, L(tipKey))
    end

    local function AddDropdown(key, labelKey, tipKey, choicesFunc, onChanged)
        local var = "MONRABAG_" .. key
        local defVal = DEFAULTS[key]
        local setting = Settings.RegisterProxySetting(cat, var, Settings.VarType.String, L(labelKey), defVal,
            function()
                return DB()[key] or defVal
            end,
            function(val)
                DB()[key] = val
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
        Settings.CreateDropdown(cat, setting, Options, L(tipKey))
    end

    local function AddButton(labelKey, tipKey, onClick)
        if CreateSettingsButtonInitializer and layout and layout.AddInitializer then
            layout:AddInitializer(CreateSettingsButtonInitializer(L(labelKey), L(labelKey), onClick, L(tipKey), true))
        end
    end

    -- 1. General
    AddHeader("hdr_general")
    AddDropdown("language", "language", "language_tip", function()
        local out = { { value = "auto", label = L("lang_auto") } }
        for _, pair in ipairs(LANGUAGES) do
            out[#out + 1] = { value = pair[1], label = pair[2] }
        end
        return out
    end, function()
        Print(L("lang_reload"))
    end)
    AddDropdown("defaultBagView", "default_view", "default_view_tip", function()
        return {
            { value = "all", label = L("all_items") },
            { value = "onebag", label = L("onebag") },
            { value = "multibag", label = L("multibag") },
        }
    end)
    AddCheckbox("oneBagPlain", "one_bag_plain", "one_bag_plain_tip")
    AddCheckbox("holdLayout", "hold_layout", "hold_layout_tip")
    AddButton("setup_btn", "setup_btn_tip", function()
        ns.Setup.Show()
    end)
    AddButton("open_bags_btn", "open_bags_tip", function()
        if ns.BagWindow and ns.BagWindow.Toggle then ns.BagWindow.Toggle() end
    end)
    AddButton("open_snapshot_btn", "open_snapshot_tip", function()
        if ns.OfflineView and ns.OfflineView.Show then ns.OfflineView.Show() end
    end)
    AddButton("reset_pos_btn", "reset_pos_tip", function()
        if ns.Slash and ns.Slash.ResetPositions then ns.Slash.ResetPositions() end
    end)

    -- 2. Appearance & Grid
    AddHeader("hdr_appearance")
    AddDropdown("theme", "theme", "theme_tip", function()
        local out = {}
        for _, id in ipairs(ns.THEME_ORDER) do
            out[#out + 1] = { value = id, label = L("theme_" .. id) }
        end
        return out
    end)
    AddDropdown("windowTexture", "window_texture", "window_texture_tip", function()
        local out = {}
        for _, id in ipairs(ns.BACKDROP_ORDER) do
            out[#out + 1] = { value = id, label = L("backdrop_" .. id) }
        end
        return out
    end)
    AddSlider("textureStrength", "texture_strength", "texture_strength_tip", 0, 100, 5, false)
    AddCheckbox("windowVignette", "window_vignette", "window_vignette_tip")
    AddCheckbox("ornateTitles", "ornate_titles", "ornate_titles_tip")
    AddCheckbox("showEmblems", "show_emblems", "show_emblems_tip")
    AddDropdown("accent", "accent", "accent_tip", function()
        local out = {}
        for _, entry in ipairs(ACCENTS) do
            -- "Match <companion>" only while that addon is loaded (or still chosen, so the list can show it).
            if not entry.requires or type(_G[entry.requires]) == "table" or (ns.db and ns.db.accent == entry.id) then
                out[#out + 1] = { value = entry.id, label = L("accent_" .. entry.id) }
            end
        end
        return out
    end)
    AddButton("accent_pick", "accent_pick_tip", OpenCustomAccentPicker)
    AddSlider("barOpacity", "bar_opacity", "bar_opacity_tip", 0.30, 1.00, 5, true)
    AddSlider("bagScale", "bag_scale", "bag_scale_tip", 0.70, 1.40, 5, true)
    AddSlider("slotSize", "slot_size", "slot_size_tip", 28, 48, 1, false)
    AddSlider("slotSpacing", "slot_spacing", "slot_spacing_tip", 2, 10, 1, false)
    AddSlider("bagColumns", "bag_columns", "bag_columns_tip", 6, 18, 1, false)
    AddSlider("bankColumns", "bank_columns", "bank_columns_tip", 6, 20, 1, false)
    AddSlider("bgOpacity", "bg_opacity", "bg_opacity_tip", 0.50, 1.00, 5, true)
    AddCheckbox("qualityBorder", "quality_border", "quality_border_tip")
    AddDropdown("qualityBorderMin", "quality_border_min", "quality_border_min_tip", function()
        return {
            { value = "1", label = L("quality_common") },
            { value = "2", label = L("quality_uncommon") },
            { value = "3", label = L("quality_rare") },
            { value = "4", label = L("quality_epic") },
        }
    end)
    AddCheckbox("questBorder", "quest_border", "quest_border_tip")
    AddCheckbox("setBorder", "set_border", "set_border_tip")
    AddCheckbox("unusableBorder", "unusable_border", "unusable_border_tip")
    AddCheckbox("usableQuestGlow", "usable_quest_glow", "usable_quest_glow_tip")
    AddCheckbox("tradeDungeonHighlight", "trade_dungeon_highlight", "trade_dungeon_highlight_tip")
    AddCheckbox("totemRuneBorder", "totem_rune_border", "totem_rune_border_tip")
    AddCheckbox("materialBorder", "material_border", "material_border_tip")
    AddCheckbox("showItemLevel", "show_ilvl", "show_ilvl_tip")
    AddCheckbox("showBindType", "show_bind", "show_bind_tip")
    AddCheckbox("showUncollected", "show_uncollected", "show_uncollected_tip")
    AddCheckbox("showNewItemGlow", "show_new_glow", "show_new_glow_tip")
    AddCheckbox("colorEmptySlots", "color_empty_slots", "color_empty_slots_tip")
    AddCheckbox("flashFind", "flash_find", "flash_find_tip")
    AddCheckbox("unusableTint", "unusable_tint", "unusable_tint_tip")
    AddDropdown("slotCountFormat", "slot_count_format", "slot_count_format_tip", function()
        return {
            { value = "free_total", label = L("fmt_free_total") },
            { value = "used_total", label = L("fmt_used_total") },
            { value = "free", label = L("fmt_free") },
        }
    end)
    AddCheckbox("separateFifthSlot", "separate_fifth", "separate_fifth_tip")

    -- 3. Categories & Pins
    AddHeader("hdr_categories")
    AddCheckbox("showPinnedItems", "show_pinned", "show_pinned_tip")
    AddCheckbox("pinnedInOneBag", "pinned_onebag", "pinned_onebag_tip")
    AddCheckbox("hidePinnedInCategories", "hide_pinned_cats", "hide_pinned_cats_tip")
    AddCheckbox("pinsPerCharacter", "pins_per_char", "pins_per_char_tip")
    AddCheckbox("showRecentItems", "show_recent", "show_recent_tip")
    AddCheckbox("hideEmptyCategories", "hide_empty_cats", "hide_empty_cats_tip")
    AddCheckbox("mergeDuplicates", "merge_duplicates", "merge_duplicates_tip")
    AddCheckbox("splitSetGear", "split_set_gear", "split_set_gear_tip", function()
        Categories:InvalidateCategories()
    end)
    AddCheckbox("showBagsIcon", "show_bags_icon", "show_bags_icon_tip")
    AddCheckbox("showSortIcon", "show_sort_icon", "show_sort_icon_tip")
    AddCheckbox("sortToBottom", "sort_to_bottom", "sort_to_bottom_tip")
    AddCheckbox("useClientSorter", "sort_use_client", "sort_use_client_tip")
    AddCheckbox("autoSortFirstOpen", "auto_sort_first_open", "auto_sort_first_open_tip")
    AddCheckbox("routeToSpecialBags", "route_special_bags", "route_special_bags_tip")
    AddCheckbox("showKeyringIcon", "show_keyring_icon", "show_keyring_icon_tip")
    local function ApplyBagBar() ns.BagBar.Apply() end
    AddCheckbox("hideBagSlots", "hide_bag_slots", "hide_bag_slots_tip", ApplyBagBar)
    AddCheckbox("hideReagentSlot", "hide_reagent_slot", "hide_reagent_slot_tip", ApplyBagBar)
    AddCheckbox("hideBagBarToggle", "hide_bag_toggle", "hide_bag_toggle_tip", ApplyBagBar)
    AddButton("reset_cats_btn", "reset_cats_tip", function()
        Categories:ResetCategories()
        Print(L("cats_reset_done"))
        RefreshAllUI()
    end)

    -- 4. Bank & Snapshot
    AddHeader("hdr_bank")
    AddCheckbox("bankGroupByCategory", "bank_default_cat", "bank_default_cat_tip")
    AddCheckbox("bankAutoBags", "bank_auto_bags", "bank_auto_bags_tip")
    AddCheckbox("bankTooltipCount", "bank_tooltip_count", "bank_tooltip_count_tip")
    AddCheckbox("tooltipExtraCounts", "tooltip_extra_counts", "tooltip_extra_counts_tip")
    AddCheckbox("antiMoneyTaint", "anti_money_taint", "anti_money_taint_tip")
    AddButton("clear_snapshot_btn", "clear_snapshot_tip", function()
        Offline.ClearSnapshot()
    end)

    -- 5. Junk, Vendor & Auto-Repair
    AddHeader("hdr_vendor")
    AddCheckbox("showJunkIcon", "show_junk_icon", "show_junk_icon_tip")
    AddCheckbox("desaturateJunk", "desaturate_junk", "desaturate_junk_tip")
    AddSlider("junkDesaturation", "junk_desaturation", "junk_desaturation_tip", 0.10, 1.00, 5, true)
    AddCheckbox("showJunkCoin", "show_junk_coin", "show_junk_coin_tip")
    AddCheckbox("autoSellJunk", "auto_sell_junk", "auto_sell_junk_tip")
    AddCheckbox("autoSellReport", "auto_sell_report", "auto_sell_report_tip")
    AddCheckbox("autoRepair", "auto_repair", "auto_repair_tip")
    AddCheckbox("autoRepairGuild", "auto_repair_guild", "auto_repair_guild_tip")
    AddCheckbox("autoRepairReport", "auto_repair_report", "auto_repair_report_tip")
    AddCheckbox("fullBagPrompt", "full_prompt", "full_prompt_tip")

    -- 6. Auto Open & Close Bags
    AddHeader("hdr_auto_bags")
    AddCheckbox("autoOpenMerchant", "auto_open_merchant", "auto_open_merchant_tip")
    AddCheckbox("autoOpenMail", "auto_open_mail", "auto_open_mail_tip")
    AddCheckbox("autoOpenAH", "auto_open_ah", "auto_open_ah_tip")
    AddCheckbox("autoOpenGuildBank", "auto_open_guild", "auto_open_guild_tip")
    AddCheckbox("autoOpenCrafting", "auto_open_crafting", "auto_open_crafting_tip")
    AddCheckbox("autoOpenSocketing", "auto_open_socketing", "auto_open_socketing_tip")
    AddCheckbox("autoOpenCharacter", "auto_open_character", "auto_open_character_tip")
    AddCheckbox("autoCloseCombat", "auto_close_combat", "auto_close_combat_tip")
    AddCheckbox("autoCloseVehicle", "auto_close_vehicle", "auto_close_vehicle_tip")
    AddCheckbox("autoCloseMap", "auto_close_map", "auto_close_map_tip")

    -- 7. Companion addons: only the options of the ones that are loaded.
    local hasQTP = ns.Companions.HasQTP()
    local hasWWT = ns.Companions.HasWWT()
    if hasQTP or hasWWT then
        AddHeader("hdr_integrations")
    end
    if hasQTP then
        AddCheckbox("qtpQuestBadges", "qtp_badges", "qtp_badges_tip")
        AddCheckbox("qtpQuestCategory", "qtp_category", "qtp_category_tip")
        AddCheckbox("qtpBankGlow", "qtp_bank_glow", "qtp_bank_glow_tip")
        AddCheckbox("qtpCleanup", "qtp_cleanup", "qtp_cleanup_tip")
    end
    if hasWWT then
        AddCheckbox("wwtBagValue", "wwt_bag_value", "wwt_bag_value_tip")
        AddCheckbox("wwtSuggestJunk", "wwt_suggest_junk", "wwt_suggest_junk_tip")
        AddSlider("wwtJunkThreshold", "wwt_junk_threshold", "wwt_junk_threshold_tip", 1, 500, 1, false)
    end

    Panel.RegisterCategoriesPage(cat)
    Panel.RegisterColorsPage(cat)
    ns.Integrations.RegisterPage(cat)
    Settings.RegisterAddOnCategory(cat)
    _categoryID = cat.GetID and cat:GetID() or cat.ID
    return cat
end

Panel.RefreshAllUI = RefreshAllUI

function Panel.Open()
    if Settings and Settings.OpenToCategory and _categoryID then
        Settings.OpenToCategory(_categoryID)
    else
        Print(L("no_panel"))
    end
end
