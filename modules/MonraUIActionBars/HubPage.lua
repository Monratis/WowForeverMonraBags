-- The action bars' page in Monra Addons.
local UI = MonraUI.UI
local Bars = UI.Bars
local Glow = MonraActionGlow

local SAMPLES = { { "interrupt", 132219 }, { "stun", 135963 }, { "purge", 136075 }, { "cleanse", 135949 },
    { "free", 136009 } }
local picked = 1

local function adviceRows(api, page, layout, C)
    local function on() return UI.DB().advice ~= false end
    C.check("advice", "Light up what works on the target now", on, function(value)
        UI.DB().advice = value
        Glow.Update()
    end, "Interrupts and stuns during a cast, purges, dispels and ways out of fear or a root.")
    layout:AddInitializer(api.CreatePreviewInitializer("Yellow interrupts, orange stuns, violet purges, "
        .. "green cleanses, gold breaks free", function(frame)
        local shown = {}
        for i, sample in ipairs(SAMPLES) do
            local b = CreateFrame("Frame", nil, frame)
            b:SetSize(40, 40)
            b:SetPoint("TOP", (i - 3) * 56, -4)
            local icon = b:CreateTexture(nil, "ARTWORK")
            icon:SetAllPoints()
            icon:SetTexture(sample[2])
            shown[i] = b
        end
        local function paint()
            for i, b in ipairs(shown) do Glow.Sample(b, on() and SAMPLES[i][1] or nil) end
        end
        paint()
        return 48, paint
    end))
end

UI.PadSettings(function(api, page, layout)
    local C = UI.HubControls(api, page)
    layout:AddInitializer(api.CreateSettingsListSectionHeaderInitializer("Action bars"))
    C.check("pad", "Gamepad cross bar", function() return UI.DB().pad and true or false end,
        function(on) UI.Command("pad " .. (on and "on" or "off")) end, "Takes a reload.")
    C.check("padAll", "Show every layer of the gamepad bar",
        function() return UI.DB().padAll and true or false end,
        function(on) UI.DB().padAll = on and true or false end,
        "Small copies of the LT, RT and LT + RT layers above the bar. Takes a reload.")
    local Layout = UI.PadLayout
    C.choice("pad_layout", "Gamepad bar layout", Layout.PRESETS, Layout.Preset,
        function(value) Layout.Set("padLayout", value) end, "Takes a reload.")
    C.choice("pad_shape", "Gamepad button shape", Layout.SHAPES, Layout.Shape,
        function(value) Layout.Set("padShape", value) end, "Takes a reload.")
    layout:AddInitializer(api.CreateSettingsButtonInitializer("Move and size each button", "Arrange", function()
        if MonraHub.frame then MonraHub.frame:Hide() end
        Layout.Edit()
    end, "Mouse or controller. The whole bar is moved with Move frames.", true))
    layout:AddInitializer(api.CreateSettingsButtonInitializer("Keyboard skills to the gamepad", "Open", function()
        if not UI.PadCopy then return end
        if MonraHub.frame then MonraHub.frame:Hide() end
        UI.PadCopy.Show()
    end, "Shows where each skill would land before it moves it.", true))
end)

UI.HubPage(function(api, parent)
    local page, layout = api.Settings.RegisterVerticalLayoutSubcategory(parent, "Action bars")
    local C = UI.HubControls(api, page)
    local list = {}
    for n = 1, Bars.COUNT do list[n] = { n, "Bar " .. n } end
    list[#list + 1] = { "pet", "Pet bar" }
    list[#list + 1] = { "stance", "Stances" }

    local function set(what, value)
        if InCombatLockdown() then return UI.Say("Not in combat.") end
        Bars.Set(picked, what, value)
    end
    -- (a dropdown of one value type: the numbers go through it as text)
    for _, entry in ipairs(list) do entry[1] = tostring(entry[1]) end
    C.choice("bar", "Which bar", list, function() return tostring(picked) end,
        function(value) picked = tonumber(value) or value end)
    -- the pet and stance bars show by themselves, and have one size: only turning and reversing apply to them
    C.check("bar_shown", "Shown",
        function() return type(picked) ~= "number" or Bars.Settings(picked).shown and true or false end,
        function(on) if type(picked) == "number" then set(on and "on" or "off") end end)
    for _, info in ipairs({ { "buttons", "Buttons", 1, 12, 1 }, { "row", "In a row", 1, 12, 1 },
        { "size", "Size", 20, 64, 2 } }) do
        local what = info[1]
        C.number("bar_" .. what, info[2], info[3], info[4], info[5],
            function() return Bars.Settings(picked)[what] or info[3] end,
            function(value) set(what, value) end)
    end
    C.check("bar_vertical", "Rotated (rows become columns)",
        function() return Bars.Settings(picked).vertical or false end,
        function(on) set("vertical", on) end, "Also a button in Edit UI, with the bar picked.")
    C.check("bar_reverse", "Reverse order", function() return Bars.Settings(picked).reverse or false end,
        function(on) set("reverse", on) end, "The last button stands first.")
    if Glow then adviceRows(api, page, layout, C) end
    if UI.SpellRanks then
        C.check("spell_ranks_auto", "Warn about lower spell ranks on bars",
            function() return UI.SpellRanks.AutoEnabled() end,
            function(on) UI.SpellRanks.SetAutoEnabled(on) end,
            "Checks your bars after login and when learning new spells.")
        layout:AddInitializer(api.CreateSettingsButtonInitializer("Spell rank check", "Check", function()
            UI.SpellRanks.Report()
        end, "Lists action bar slots that use an older rank (/mui ranks).", true))
    end
end)
