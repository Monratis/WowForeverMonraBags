-- The nameplates' page in Monra Addons (Esc menu): what most players change, each with a picture drawn by the very
-- code the game's plates use; everything else folded under "All options".
local UI = MonraUI.UI
local Plates = UI.Plates

local SIZES = {
    small = { width = 112, height = 12, castHeight = 10, aura = 18 },
    normal = { width = 132, height = 15, castHeight = 12, aura = 22 },
    large = { width = 164, height = 19, castHeight = 15, aura = 28 },
}

-- the settings as they would be with one choice made, for its picture
local function with(changes)
    local set = {}
    for key, value in pairs(Plates.Settings()) do set[key] = value end
    for key, value in pairs(changes) do set[key] = value end
    return set
end

local function card(value, label, note, tall, changes)
    return { value = value, label = label, note = note,
        build = function(frame, width)
            local plate = Plates.Preview(frame)
            plate:ClearAllPoints()
            plate:SetPoint("BOTTOM", 0, 30)
            local function paint()
                plate:Refresh(with(changes()), width, SIZES.large.width)
            end
            paint()
            return tall, paint
        end }
end

local function sizeName()
    local set = Plates.Settings()
    for name, size in pairs(SIZES) do
        if size.width == set.width and size.height == set.height then return name end
    end
    return "custom"
end

local function apply(changes)
    local set = Plates.Settings()
    for key, value in pairs(changes) do set[key] = value end
    Plates.Apply()
end

-- the light round an enemy that is on you, in any colour: the game's picker
local function pickAggroColour()
    if not (ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow) then return end
    local was = Plates.Settings().aggroColour
    local function take(r, g, b)
        Plates.Settings().aggroColour = { r, g, b }
        Plates.TintAggro()
    end
    ColorPickerFrame:SetupColorPickerAndShow({ r = was[1], g = was[2], b = was[3],
        swatchFunc = function() take(ColorPickerFrame:GetColorRGB()) end,
        cancelFunc = function() take(was[1], was[2], was[3]) end })
end

local ALL = {
    { "width", "Width", 80, 240, 4 }, { "height", "Height", 6, 32, 1 }, { "scale", "Scale (%)", 50, 200, 10, 100 },
    { "castHeight", "Cast bar height", 8, 24, 1 }, { "aura", "Debuff and buff size", 14, 36, 2 },
    { "fade", "Other plates while you have a target (%)", 20, 100, 5, 100 },
    { "text", "Health text", { "percent", "Percent" }, { "value", "Health" }, { "both", "Health and percent" },
        { "none", "Nothing" } },
    { "execute", "Finisher line at", { 0, "Off" }, { 20, "20%" }, { 25, "25%" }, { 35, "35%" } },
    { "name", "Name" }, { "level", "Level and elite sign" }, { "ink", "Ink stroke behind the bar" },
    { "absorb", "Shields and incoming healing on the bar" }, { "marker", "Raid marker" }, { "cast", "Cast bar" },
    { "castTarget", "Who a cast is aimed at" }, { "interrupter", "Who interrupted a cast" },
    { "debuffs", "Your debuffs" }, { "cc", "Crowd control, larger" }, { "buffs", "Enemy buffs" },
    { "dispel", "Mark buffs you can remove" }, { "threatText", "Who an enemy turned to, beside the plate" }, { "quest", "Quest progress" }, { "questColour", "Quest mobs in orange" },
    { "combo", "Combo points on the target" }, { "mobTarget", "Who the enemy is attacking" },
    { "class", "Enemy players in class colour" }, { "highlight", "Frame the target" }, { "focus", "Frame the focus" },
    { "mouseover", "Light up under the mouse" },
}

local function build(api, parent)
    local S = api.Settings
    local page, layout = S.RegisterVerticalLayoutSubcategory(parent, "Nameplates")

    local function proxy(id, label, default, get, set)
        local kind = type(default) == "number" and S.VarType.Number
            or type(default) == "string" and S.VarType.String or S.VarType.Boolean
        return S.RegisterProxySetting(page, "MUI_PLATES_" .. id, kind, label, default, get, set)
    end
    local function options(list)
        return function()
            local container = S.CreateControlTextContainer()
            for _, entry in ipairs(list) do container:Add(entry[1], entry[2]) end
            return container:GetData()
        end
    end

    -- the whole plate as it is now
    layout:AddInitializer(api.CreatePreviewInitializer("Your nameplate", function(frame, width)
        local plate = Plates.Preview(frame)
        plate:ClearAllPoints()
        plate:SetPoint("BOTTOM", 0, 30)
        local function paint() plate:Refresh(nil, width) end
        paint()
        return 120, paint
    end))

    layout:AddInitializer(api.CreatePictureChoiceInitializer(
        proxy("SIZE", "Size", "normal", sizeName, function(name) apply(SIZES[name]) end),
        {
            card("small", "Small", "More mobs fit", 110, function() return SIZES.small end),
            card("normal", "Normal", "The default", 110, function() return SIZES.normal end),
            card("large", "Large", "Easy to read", 110, function() return SIZES.large end),
        }))

    layout:AddInitializer(api.CreateSettingsButtonInitializer("Threat light colour", "Pick colour",
        pickAggroColour, "Damage and healers: full when the enemy is on you, weaker as you get close. Tanks: faint while held, bright when getting away."))

    -- one switch for several settings that belong together
    local function both(id, label, tip, keys)
        S.CreateCheckbox(page, proxy(id, label, true,
            function() return Plates.Settings()[keys[1]] end,
            function(on)
                local changes = {}
                for _, key in ipairs(keys) do changes[key] = on end
                apply(changes)
            end), tip)
    end
    both("EFFECTS", "Effects on enemies", "Your debuffs, crowd control and the buffs an enemy has.",
        { "debuffs", "cc", "buffs", "dispel" })
    both("COMBAT", "Enemy plates on in combat",
        "With enemy nameplates switched off, a fight switches them on and its end switches them off again.",
        { "combatShow" })
    both("CASTS", "Casts", "The cast bar, who it is aimed at and who interrupted it.",
        { "cast", "castTarget", "interrupter" })
    both("QUESTS", "Quest progress", "The count on a quest mob's bar, and its colour.", { "quest", "questColour" })
    S.CreateDropdown(page, proxy("FRIENDS", "Friendly units", "name",
        function() return Plates.Settings().friends end,
        function(value) apply({ friends = value }) end),
        options({ { "name", "Name only" }, { "bar", "Full bar" }, { "game", "The game's own" } }),
        "In dungeons, Name only uses the game's name-only mode, class colors and an outlined readable font.")

    layout:AddInitializer(api.CreateModuleInitializer("All options", "Every detail of the plates.", "mui.plates.all",
        true))
    for _, info in ipairs(ALL) do
        local key, label = info[1], info[2]
        if type(info[3]) == "number" then
            local factor = info[6] or 1
            local function get() return math.floor(Plates.Settings()[key] * factor + 0.5) end
            local range = S.CreateSliderOptions(info[3], info[4], info[5])
            S.CreateSlider(page, proxy(key, label, get(), get, function(value) apply({ [key] = value / factor }) end),
                range)
        elseif info[3] then
            local list = {}
            for i = 3, #info do list[#list + 1] = info[i] end
            local function get() return Plates.Settings()[key] end
            S.CreateDropdown(page, proxy(key, label, get(), get, function(value) apply({ [key] = value }) end),
                options(list))
        else
            local function get() return Plates.Settings()[key] end
            S.CreateCheckbox(page, proxy(key, label, true, get, function(on) apply({ [key] = on }) end))
        end
    end
    layout:AddInitializer(api.CreateSettingsButtonInitializer("Back to how they started", "Reset nameplates",
        function() Plates.Reset() end, "Every nameplate setting back to its default."))
end

if UI.HubPage then UI.HubPage(build) end
