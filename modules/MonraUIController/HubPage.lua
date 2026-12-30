-- Controller settings page in Monra Addons: back paddles (with Steam Input key learning + custom spell/item/macro),
-- tap/hold triggers, and the Quick Wheel.
local UI = MonraUI.UI

local selectedKey = "PADLSTICK"
local selectedPaddle = "L4"

local valueDialog
local function promptCustomValue(slotId, actionId)
    local P = UI.Paddles
    if not P then return end
    if not valueDialog then
        local f = CreateFrame("Frame", "MonraUIPaddleValueDialog", UIParent)
        f:SetSize(380, 132)
        f:SetPoint("CENTER", 0, 80)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:EnableMouse(true)
        f:Hide()
        local bg = UI.Painted.slice(f, "box6.tga", 8, "BACKGROUND", -6)
        bg:SetAllPoints()
        bg:SetVertexColor(0.06, 0.055, 0.052, 0.97)
        local line = UI.Painted.slice(f, "box6line.tga", 8, "BORDER", 0)
        line:SetAllPoints()
        line:SetVertexColor(0.89, 0.75, 0.47, 0.65)
        f.title = UI.Painted.words(f, 14, UI.Painted.CREAM, true, "CENTER")
        f.title:SetPoint("TOP", 0, -14)
        local box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        box.monraField = true -- the pad keyboard may fill it
        box:SetSize(324, 24)
        box:SetPoint("CENTER", 0, 4)
        box:SetAutoFocus(true)
        f.box = box
        local ok = UI.Painted.button(f, 92, 86, 92, 26, "Save", {
            main = true,
            click = function()
                local text = (f.box:GetText() or ""):match("^%s*(.-)%s*$")
                if P.Set(f.slotId, f.actionId, text) and not InCombatLockdown() then
                    UI.Say(f.slotId .. " [" .. P.KeyOf(f.slotId) .. "] -> " .. f.actionId
                        .. (text ~= "" and (": " .. text) or ""))
                end
                f:Hide()
            end,
        })
        local cancel = UI.Painted.button(f, 196, 86, 92, 26, "Cancel", {
            click = function() f:Hide() end,
        })
        f.ok, f.cancel = ok, cancel
        box:SetScript("OnEnterPressed", function() ok:Click() end)
        box:SetScript("OnEscapePressed", function() f:Hide() end)
        valueDialog = f
    end
    valueDialog.slotId = slotId
    valueDialog.actionId = actionId
    valueDialog.title:SetText(slotId .. " — " .. P.Preset(actionId).label)
    valueDialog.box:SetText(P.Value(slotId) or "")
    valueDialog:Show()
    valueDialog.box:SetFocus()
end

UI.PadSettings(function(api, page, layout)
    local C = UI.HubControls(api, page)
    local function header(title) layout:AddInitializer(api.CreateSettingsListSectionHeaderInitializer(title)) end
    header("Buttons and layers")

    layout:AddInitializer(api.CreateSettingsButtonInitializer("All controller bindings", "Open", function()
        if MonraHub and MonraHub.frame then MonraHub.frame:Hide() end
        UI.PadBinds.Show()
    end, "Every button on every layer on one screen (/mui binds).", true))

    for _, side in ipairs({ { "L", "LB" }, { "R", "RB" } }) do
        C.check("pad_layer_" .. side[1], side[2] .. " held is a layer of its own",
            function() return UI.PadLayers.On(side[1]) end,
            function(on)
                if not UI.PadLayers.SetOn(side[1], on) then UI.Say("Not in combat.") end
            end,
            "The D-pad and X/Y/B/A do what you put there while " .. side[2] .. " is held, in a fight too. "
                .. side[2] .. " then no longer targets.")
    end

    layout:AddInitializer(api.CreateSettingsButtonInitializer("Reset all buttons to default", "Reset", function()
        UI.PadBinds.AskReset()
    end, "Press twice. Clears our face buttons, LB / RB layers, form sets, back buttons, L3 / R3 and bar layout. The game's LT / RT slots stay. Undo is on /mui binds.", true))

    header("Wheel and face buttons")

    if UI.QuickWheel then
        layout:AddInitializer(api.CreateSettingsButtonInitializer("Quick Wheel", "Open", function()
            if MonraHub and MonraHub.frame then MonraHub.frame:Hide() end
            UI.QuickWheel.Show()
        end, "Raid marks, party shortcuts, and quick consumables (/mui wheel).", true))
    end

    if UI.PadAssign and UI.PadAssign.BareModeChoices then
        C.choice("bare_face_mode", "Face buttons (X/Y/B/A) activate", UI.PadAssign.BareModeChoices(),
            function() return UI.PadAssign.BareMode() end,
            function(value)
                UI.PadAssign.SetBareMode(value)
                if InCombatLockdown() then
                    UI.Say("Face button mode saved; will apply after combat.")
                end
            end,
            "Always: a button with a spell casts it. Out of a fight A jumps, and X loots and talks.")
    end

    if UI.SoftEnemy then
        C.check("no_soft_enemy", "Disable gamepad auto-targeting",
            function() return UI.SoftEnemy.Disabled() end,
            function(on)
                UI.SoftEnemy.SetDisabled(on)
                if UI.Aim then UI.Aim.Apply() end
            end,
            "Sets SoftTargetEnemy, TargetEnemyAttacker and TargetAutoEnemy to 0 in Gamepad UI so the game does not pick enemies for you. Does not disable reticle mouseover.")
    end

    if UI.Aim then
        local A = UI.Aim
        header("Aiming")
        C.check("aim_cross", "Crosshair",
            function() return A.CrosshairOn() end, function(on) A.Set("aimCross", on) end,
            "In place of the game's dot: gold, red on an enemy, green on a friend. Left to Controller Forever while it runs.")
        C.choice("aim_style", "Crosshair look", A.StyleChoices(),
            function() return A.Style() end, function(value) A.SetStyle(value) end,
            "Four fantasy looks for the crosshair.")
        C.check("aim_cast", "Spells go to what is under the crosshair",
            function() return A.CastOn() end, function(on) A.Set("aimCast", on) end,
            "The game's Mouseover Cast while the pad is used: harmful spells to the enemy there, helpful ones to the friend. Nothing there: your target, as before.")
        C.check("aim_marker", "Mark the enemy an attack would take",
            function() return A.MarkerOn() end, function(on) A.Set("aimMarker", on) end,
            "A red arrow over the nameplate of the enemy an attack would go to while nothing is targeted.")
        C.check("aim_melee", "Melee classes pick only nearby enemies",
            function() return A.MeleeRangeOn() end, function(on) A.Set("aimMelee", on) end,
            "Warrior and druid forms 25 yards (charge), paladin and rogue 10. Others keep the game's distance.")
    end

    if UI.Paddles then
        local P = UI.Paddles
        local actions = P.ChoiceList()
        header("Back paddles")

        C.check("view_map", "A button opens the World Map",
            function() return P.ViewMap() end,
            function(on) P.SetViewMap(on) end,
            "The same as M. Yields to invites, popups, combat, bags, loot rolls and Edit Mode.")
        C.choice("map_button", "World Map button", P.MAP_BUTTONS, P.MapButton,
            function(value) P.SetShortcut("mapButton", value) end, "View as shipped.")
        C.choice("tools_combo", "Party tools", P.TOOL_COMBOS, P.ToolsChoice,
            function(value) P.SetShortcut("toolsCombo", value) end,
            "In a group, out of combat: hold the trigger and press the button. In a fight View opens them, as the game has it.")

        if api.CreatePreviewInitializer then
            layout:AddInitializer(api.CreatePreviewInitializer("Current paddle assignments", function(frame)
                local rows = {}
                for i, slot in ipairs(P.SLOTS) do
                    local line = UI.Painted.words(frame, 11.5, UI.Painted.TEXT, false, "LEFT")
                    line:SetPoint("TOPLEFT", 10, -4 - (i - 1) * 18)
                    line:SetPoint("RIGHT", -10, 0)
                    rows[i] = { slot = slot.id, text = line }
                end
                local function paint()
                    for _, row in ipairs(rows) do
                        local cfg = P.Config(row.slot)
                        local action = P.Preset(cfg.action).label
                        if P.Preset(cfg.action).custom and cfg.value then
                            action = cfg.action .. ": " .. cfg.value
                        end
                        row.text:SetText(string.format("%s  [%s]  ->  %s", row.slot, P.KeyOf(row.slot), action))
                        local active = cfg.action ~= "none"
                        UI.Painted.color(row.text, active and UI.Painted.CREAM or UI.Painted.MUTED)
                    end
                end
                paint()
                return 116, paint
            end))
        end

        C.choice("paddle_slot", "Back paddle / button", P.SlotChoices(),
            function() return selectedPaddle end,
            function(value) selectedPaddle = value end)

        layout:AddInitializer(api.CreateSettingsButtonInitializer("Learn key (native or F13-F16)", "Learn", function()
            if MonraHub and MonraHub.frame then MonraHub.frame:Hide() end
            P.StartCapture(selectedPaddle)
        end, "Press the paddle once to bind it. Supports PADPADDLE1-4 and Steam Input keys.", true))

        layout:AddInitializer(api.CreateSettingsButtonInitializer("Reset paddle key to default", "Reset", function()
            P.SetKey(selectedPaddle, nil)
            UI.Say(selectedPaddle .. " key reset to " .. P.KeyOf(selectedPaddle) .. ".")
        end, "Restores the default PADPADDLE key for the selected slot.", true))

        C.choice("paddle_action", "Action", actions,
            function() return P.Get(selectedPaddle) end,
            function(value)
                P.Set(selectedPaddle, value)
                if P.Preset(value).custom then
                    promptCustomValue(selectedPaddle, value)
                end
            end)

        layout:AddInitializer(api.CreateSettingsButtonInitializer("Set custom spell / item / macro", "Edit", function()
            local actionId = P.Get(selectedPaddle)
            if not P.Preset(actionId).custom then
                UI.Say("Select a Custom action (Spell, Item, Macro, or Keybind) first.")
                return
            end
            promptCustomValue(selectedPaddle, actionId)
        end, "Or use /mui paddle L4 spell|item|macro|bind <value>.", true))
    end

    if UI.SmartTriggers then
        local S = UI.SmartTriggers
        local actions = S.ActionChoices()
        header("Tap / hold")
        local toggle = C.check("smart_enabled", "Tap / hold triggers",
            function() return S.Enabled() end,
            function(on) S.SetEnabled(on) end,
            "Short press runs Tap; holding past the threshold runs Hold (non-combat shortcuts).")
        C.number("smart_threshold", "Hold threshold (ms)", 200, 700, 50,
            function() return math.floor(S.Threshold() * 1000 + 0.5) end,
            function(ms) S.SetThreshold(ms / 1000) end):SetParentInitializer(toggle, S.Enabled)
        C.choice("smart_key", "Button to configure", S.KEYS,
            function() return selectedKey end,
            function(value) selectedKey = value end):SetParentInitializer(toggle, S.Enabled)
        C.choice("smart_tap", "Tap action", actions,
            function() return S.Slot(selectedKey).tap or "none" end,
            function(value) S.SetSlot(selectedKey, "tap", value) end):SetParentInitializer(toggle, S.Enabled)
        C.choice("smart_hold", "Hold action", actions,
            function() return S.Slot(selectedKey).hold or "none" end,
            function(value) S.SetSlot(selectedKey, "hold", value) end):SetParentInitializer(toggle, S.Enabled)
    end
end)
