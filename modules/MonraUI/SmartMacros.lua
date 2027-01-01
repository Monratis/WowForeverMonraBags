-- Two macros of the game that we keep up to date: "Smart buff" casts what someone is missing (the friendly target,
-- else the player, else the next of the group, so pressing it again and again buffs them all), "Quest item" uses the item of the quest in hand. Being real macros they go on any button, the game's
-- own slots included, so no button of the game has to be taken for them. Rewritten out of a fight only: in one they
-- hold what they last held.
local F = MonraUI
local UI = F.UI
local Smart = {}
UI.SmartMacros = Smart

local ICON = 134400 -- the question mark: the game then shows the picture of what the macro does
local KINDS = {
    { macro = "MonraBuff", label = "Smart buff (what is missing)", key = "buff" },
    { macro = "MonraQuest", label = "Use quest item", key = "quest" },
}

local function friend(unit)
    local function yes(value) return not UI.Secret(value) and value and true or false end
    -- an NPC is not somebody to buff: only a player
    return yes(UnitExists(unit)) and yes(UnitIsPlayer and UnitIsPlayer(unit)) and yes(UnitCanAssist("player", unit))
        and not yes(UnitIsDeadOrGhost(unit))
end

local body = {}

-- the target first, then the player, then the group in its order
local function inTurn()
    local units = { "player" }
    if friend("target") then table.insert(units, 1, "target") end
    local raid = IsInRaid()
    for i = 1, raid and 40 or 4 do units[#units + 1] = (raid and "raid" or "party") .. i end
    return units
end

-- A druid in a form that cannot cast it leaves the form with the same press: out of a fight and of stealth only, as
-- the lines stand unchanged through a fight.
-- `fight`: the spell the same press casts in a fight (a hunter's aspect); the rest is then for out of one only
local function inFight(fight)
    return fight and ("\n/cast [combat] !" .. fight) or ""
end

local function cast(unit, spell, fight)
    local when = unit == "player" and "@player" or ("@" .. unit .. ",help,nodead")
    if fight then when = when .. ",nocombat" end
    local out = "#showtooltip\n"
    local _, class = UnitClass("player")
    local usable = C_Spell.IsSpellUsable(spell)
    if class == "DRUID" and GetShapeshiftForm() > 0 and not UI.Secret(usable) and not usable then
        out = out .. "/cancelform [nocombat,nostealth]\n"
    end
    return out .. "/cast [" .. when .. "] " .. spell .. inFight(fight)
end

-- What is needed, by whom: the class's main buff goes to everyone who lacks it before the next one is started on
-- anyone. Who is offered what (Thorns: the tank, else oneself) and what counts as lacking is the buff module's to say.
-- Nothing is cast that nobody lacks (or is about to); only a friendly player picked by hand gets our own buff renewed.
-- Returns the lines, and whom they are for when that is somebody in need: a mere renewal is not worth a reminder.
function body.buff()
    local Buffs = UI.Buffs
    local known = Buffs.Known()
    local fight = Buffs.CombatSpell and Buffs.CombatSpell(known)
    local units = inTurn()
    local lacks = {}
    for i, unit in ipairs(units) do
        -- (Missing says nothing about one who is not there, out of reach or in need of nothing)
        local spell, list = Buffs.Missing(unit, known, { anyway = true, soon = true })
        lacks[i] = list or (spell and { spell }) or {}
    end
    for _, wanted in ipairs(Buffs.Order()) do
        for i, unit in ipairs(units) do
            for _, name in ipairs(lacks[i]) do
                if name == wanted then return cast(unit, name, fight), unit end
            end
        end
    end
    -- what the order does not name (a blessing, one of several armors)
    for i, unit in ipairs(units) do
        if lacks[i][1] then return cast(unit, lacks[i][1], fight), unit end
    end
    if units[1] == "target" then
        local spell, list = Buffs.Missing("target", known, { anyway = true, renew = true })
        spell = spell or (list and list[1])
        if spell then return cast("target", spell, fight) end
    end
    return "#showtooltip" .. inFight(fight)
end

-- the item of the quest the arrow points at, else the first usable quest item in the bags
local function questItem()
    local tracked = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.GetSuperTrackedQuestID()
    if not UI.Secret(tracked) and tracked and tracked > 0 and C_QuestLog and C_QuestLog.GetLogIndexForQuestID
        and GetQuestLogSpecialItemInfo then
        local index = C_QuestLog.GetLogIndexForQuestID(tracked)
        local link, itemID
        if not UI.Secret(index) and index then link, itemID = GetQuestLogSpecialItemInfo(index) end
        if not UI.Secret(link) and link then
            local id = tonumber(link:match("item:(%d+)"))
            if id then return id end
        end
        -- the link may be absent while the ID still says which item the quest wants
        if not UI.Secret(itemID) and type(itemID) == "number" then return itemID end
    end
    local bags = C_Container
    if not (bags and bags.GetContainerItemQuestInfo) then return nil end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, bags.GetContainerNumSlots(bag) or 0 do
            local item = bags.GetContainerItemID(bag, slot)
            if type(item) ~= "nil" and not UI.Secret(item) then
                local info = bags.GetContainerItemQuestInfo(bag, slot)
                if info and (info.isQuestItem or info.questID) and C_Item.GetItemSpell(item) then return item end
            end
        end
    end
end

function body.quest()
    local id = questItem()
    if not id then return "#showtooltip" end
    local ground = UI.GroundItems
    local command = ground and ground.Command(id)
    return "#showtooltip\n" .. (command or ("/use item:" .. id))
end

local function available(kind)
    return kind.key ~= "buff" or (UI.Buffs ~= nil and UI.Buffs.Missing ~= nil)
end

local function exists(name)
    local index = GetMacroIndexByName and GetMacroIndexByName(name)
    return index ~= nil and index > 0
end

-- the entries the binding screen lists ahead of the player's macros
function Smart.Entries()
    local out = {}
    if not CreateMacro then return out end
    for _, kind in ipairs(KINDS) do
        if available(kind) then
            out[#out + 1] = { kind = "macro", id = kind.macro, name = kind.macro, label = kind.label, icon = ICON,
                smart = kind.key }
        end
    end
    return out
end

function Smart.IsOurs(name)
    for _, kind in ipairs(KINDS) do
        if kind.macro == name then return true end
    end
    return false
end

-- Smart buff without a game macro, for the reminder, RB + RT and the player's own key: two secure buttons of ours
-- that carry the same lines as the macro. One is hidden and only ever clicked by a binding; the other is the reminder,
-- on screen while somebody lacks something (out of a fight), and a click on it casts.
local BUTTON = "MonraUISmartBuffButton"
local button, reminder

local function secureButton(name)
    local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyDown", "AnyUp")
    b:SetAttribute("type", "macro")
    return b
end

-- The reminder's look: a medallion (the picture cut round, in a gold ring, on a soft light), under it whose buff it
-- is and how to cast: the pad's two buttons, or the player's key.
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local GLOW = "Interface\\AddOns\\MonraUI\\media\\glow.tga"

function Smart.Dress(b)
    -- a small medallion with big letters under it: the reminder is read from the sofa, on a controller screen
    b:SetSize(52, 52)
    local function glow(size, layer, r, g, bl, a)
        local t = b:CreateTexture(nil, "BACKGROUND", nil, layer)
        t:SetPoint("CENTER")
        t:SetSize(size, size)
        t:SetTexture(GLOW)
        t:SetVertexColor(r, g, bl, a)
    end
    glow(130, -8, 0, 0, 0, 0.9)
    glow(92, -7, 0.89, 0.75, 0.47, 0.55)
    local function round(t, size)
        t:SetPoint("CENTER")
        t:SetSize(size, size)
        local mask = b.CreateMaskTexture and b:CreateMaskTexture()
        if mask then
            mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(t)
            t:AddMaskTexture(mask)
        end
        return t
    end
    local function disc(size, layer, sub, r, g, bl, a)
        local t = round(b:CreateTexture(nil, layer, nil, sub), size)
        t:SetColorTexture(r, g, bl, a)
        return t
    end
    -- the ring: a dark rim, gold, and dark again against the picture
    disc(52, "BORDER", 1, 0, 0, 0, 0.9)
    disc(50, "BORDER", 2, 0.89, 0.75, 0.47, 1)
    disc(46, "BORDER", 3, 0, 0, 0, 0.9)
    b.icon = round(b:CreateTexture(nil, "ARTWORK"), 42)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local hover = disc(42, "OVERLAY", 1, 1, 0.9, 0.6, 0.22)
    hover:SetBlendMode("ADD")
    b:SetHighlightTexture(hover)
    b:SetPushedTexture(disc(42, "OVERLAY", 2, 0, 0, 0, 0.35))
    local font = UI.ReadableFont and UI.ReadableFont() or "Fonts\\ARIALN.TTF"
    local function line(size, anchor, gap, r, g, bl)
        local text = b:CreateFontString(nil, "OVERLAY")
        text:SetFont(font, size, "OUTLINE")
        text:SetPoint("TOP", anchor, "BOTTOM", 0, gap)
        text:SetTextColor(r, g, bl)
        text:SetShadowColor(0, 0, 0, 1)
        text:SetShadowOffset(1, -1)
        return text
    end
    b.who = line(17, b, -5, 1, 0.93, 0.73)
    b.text = line(16, b.who, -2, 0.82, 0.8, 0.75)
end

-- whose buff it is, unless it is the player's own
local function nameOf(unit)
    local me = UnitIsUnit and UnitIsUnit(unit, "player")
    if unit == "player" or not UnitName or (not UI.Secret(me) and me) then return "" end
    local name = UnitName(unit)
    return not UI.Secret(name) and name or ""
end

local function howTo()
    local pad = MonraGamepad
    if pad and pad.IsGamepadStyle() then
        local function glyph(key, name)
            if pad.ButtonGlyph then
                local text, picture = pad.ButtonGlyph(key, 22)
                if picture then return text end
            end
            return name
        end
        return glyph("PADRSHOULDER", "RB") .. " + " .. glyph("PADRTRIGGER", "RT")
    end
    local key = UI.DB().smartKey
    return key and (key:gsub("SHIFT%-", "S-"):gsub("CTRL%-", "C-"):gsub("ALT%-", "A-"))
end

function Smart.Label(b, text)
    b.text:SetText(text or "")
end

local function buttons()
    if button then return true end
    if not (CreateFrame and UI.Movable and UI.Buffs and UI.Buffs.CanOffer()) or InCombatLockdown() then
        return false
    end
    button = secureButton(BUTTON)
    button:Hide()
    reminder = secureButton("MonraUI_SmartBuffReminder")
    Smart.Dress(reminder)
    reminder:Hide()
    UI.Movable(reminder, "smartbuff", "Smart buff reminder", 96, 0) -- (beside the middle: the crosshair and the character are there)
    return true
end

local function refresh()
    if InCombatLockdown() or not buttons() then
        if reminder and not InCombatLockdown() then reminder:Hide() end
        return
    end
    local text, unit = body.buff()
    button:SetAttribute("macrotext", text)
    reminder:SetAttribute("macrotext", text)
    local spell = text:match("/cast %b[] ([^\n]+)")
    local picture = spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spell)
    local db = UI.DB()
    if not picture or not unit or db.smartReminder == false then
        reminder:Hide()
        return
    end
    reminder.icon:SetTexture(picture)
    Smart.Label(reminder, howTo())
    reminder.who:SetText(nameOf(unit))
    reminder:Show()
end
Smart.Refresh = refresh

-- the player's own key, ours alone: the game's saved bindings are not written
local keys = CreateFrame and CreateFrame("Frame")
local function applyKey()
    if InCombatLockdown() or not (keys and SetOverrideBindingClick) then return end
    ClearOverrideBindings(keys)
    local key = UI.DB().smartKey
    if key and buttons() then SetOverrideBindingClick(keys, false, key, BUTTON, "LeftButton") end
end

function Smart.SetKey(key)
    UI.DB().smartKey = key
    applyKey()
    refresh()
end

local MODIFIER = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true }
local asking

-- asks for the key, for the button on the Buffs page
function Smart.AskKey()
    if InCombatLockdown() then return UI.Say("Not in combat.") end
    if not asking then
        asking = CreateFrame("Frame", nil, UIParent)
        asking:SetAllPoints()
        asking:SetFrameStrata("TOOLTIP")
        local shade = asking:CreateTexture(nil, "BACKGROUND")
        shade:SetAllPoints()
        shade:SetColorTexture(0, 0, 0, 0.7)
        local text = asking:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        text:SetPoint("CENTER")
        text:SetText("Press the key for Smart buff.\nEsc cancels, Delete takes the key off.\n"
            .. "A click or a controller button cancels too.")
        asking:SetScript("OnKeyDown", function(self, key)
            if MODIFIER[key] then return end
            if key == "DELETE" then
                Smart.SetKey(nil)
            elseif key ~= "ESCAPE" then
                Smart.SetKey((IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
                    .. (IsShiftKeyDown() and "SHIFT-" or "") .. key)
            end
            self:Hide()
        end)
        -- a player with a controller or the mouse alone is not to be left behind the shade
        asking:EnableMouse(true)
        asking:SetScript("OnMouseDown", asking.Hide)
        asking:SetScript("OnGamePadButtonDown", asking.Hide)
        asking:RegisterEvent("PLAYER_REGEN_DISABLED")
        asking:SetScript("OnEvent", asking.Hide)
    end
    asking:Show()
    asking:EnableKeyboard(true)
    if asking.EnableGamePadButton then asking:EnableGamePadButton(true) end
end

if keys then
    keys:RegisterEvent("PLAYER_ENTERING_WORLD")
    keys:RegisterEvent("PLAYER_REGEN_ENABLED")
    -- (the first buff may be learnt, or the spellbook read in, after login)
    keys:RegisterEvent("SPELLS_CHANGED")
    keys:SetScript("OnEvent", applyKey)
end

function Smart.Update()
    if InCombatLockdown() then return end
    refresh()
    if not EditMacro then return end
    -- an edit makes the game's macro window reload its text, losing what the player is typing there
    local macros = _G.MacroFrame
    if macros and macros:IsShown() then return end
    for _, kind in ipairs(KINDS) do
        if available(kind) and exists(kind.macro) then
            local text = body[kind.key]()
            if GetMacroBody(kind.macro) ~= text then EditMacro(kind.macro, nil, nil, text) end
        end
    end
end

-- Makes the macro the first time it is put on a button. Returns false and why when the game has no room.
function Smart.Ensure(key)
    for _, kind in ipairs(KINDS) do
        if kind.key == key and not exists(kind.macro) then
            if InCombatLockdown() then return false, "Not in combat." end
            local ok = pcall(CreateMacro, kind.macro, ICON, body[key](), true)
            if not (ok and exists(kind.macro)) then return false, "No room for another character macro." end
        end
    end
    Smart.Update()
    return true
end

-- Where each stands from the start: LT + RT and B or X, as ids of the pad's bar; else the first free place of those.
local HOME = { quest = 31, buff = 29 }
local SPARE = { 31, 29, 30, 32, 25, 26, 27, 28 }
local NAMES = { [25] = "D-pad left", [26] = "D-pad up", [27] = "D-pad right", [28] = "D-pad down", [29] = "X",
    [30] = "Y", [31] = "B", [32] = "A" }

local function freeSlot(home)
    local Assign = UI.PadAssign
    local ids = { home }
    for _, id in ipairs(SPARE) do ids[#ids + 1] = id end
    for _, id in ipairs(ids) do
        local slot = Assign.Slot(1, id)
        if slot and not HasAction(slot) then return slot, id end
    end
end

-- Once a character, into empty places only: what the player moves or takes off stays that way.
function Smart.Place()
    local Assign, pad = UI.PadAssign, MonraGamepad
    if InCombatLockdown() or not (PickupMacro and PlaceAction) or GetCursorInfo() then return end
    if not (pad and pad.IsGamepadStyle() and Assign and Assign.Available()) then return end
    -- Controller Forever has its own things on LT + RT
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
    if loaded and loaded("ControllerForever") then return end
    local who = UnitGUID("player")
    if UI.Secret(who) or not who then return end
    local db = UI.DB()
    db.padSmartPlaced = db.padSmartPlaced or {}
    local done = db.padSmartPlaced[who] or {}
    db.padSmartPlaced[who] = done
    for _, kind in ipairs(KINDS) do
        -- a buff is offered from the day one is learnt
        local due = not done[kind.key] and available(kind) and (kind.key ~= "buff" or UI.Buffs.CanOffer())
        if due then
            local slot, id = freeSlot(HOME[kind.key])
            if slot and Smart.Ensure(kind.key) then
                ClearCursor()
                PickupMacro(kind.macro)
                if GetCursorInfo() then
                    PlaceAction(slot)
                    done[kind.key] = true
                    UI.Say(kind.label .. ": put on LT + RT + " .. NAMES[id] .. ". Move or remove it with /mui binds.")
                end
                ClearCursor()
            end
        end
    end
end

-- the game's bars are not read in yet at login: an early look would take a full slot for an empty one
local function placeLater()
    if C_Timer and C_Timer.After then C_Timer.After(5, Smart.Place) end
end

-- RB held and then RT: Smart buff, out of a fight only. RT is ours just while RB is held: RT alone stays the game's
-- layer, and in a fight nothing here binds. The pad is read, not listened to, so the game's own handling of RB is left
-- as it is.
local bumper, bound = CreateFrame and CreateFrame("Frame"), false

local padButtons, padIndex

local function padKeyHeld(key)
    local i = padIndex(key)
    return i ~= nil and padButtons[i + 1] == true
end

local function padHeld()
    local pad = C_GamePad and C_GamePad.GetDeviceMappedState and C_GamePad.GetDeviceMappedState()
    local held = pad and pad.buttons
    local index = held and C_GamePad.ButtonBindingToIndex
    if not index then return end
    padButtons, padIndex = held, index
    return padKeyHeld
end

local function wantsBumper()
    local pad = MonraGamepad
    if not (pad and pad.IsGamepadStyle()) or (UI.PadOff and UI.PadOff()) then return false end
    local held = padHeld()
    if not held or not held("PADRSHOULDER") or held("PADLSHOULDER") or held("PADLTRIGGER") then return false end
    -- a window of the game holds the buttons: RB turns its tabs there
    local shared = GamepadSharedUtility
    local manager = shared and shared.InputBindingManager
    if manager and manager.IsOnlyCoreBindingSetActive and not manager:IsOnlyCoreBindingSetActive() then return false end
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
    if loaded and loaded("ControllerForever") then return false end
    -- an RT already down is a layer the player is in
    if not bound and held("PADRTRIGGER") then return false end
    return UI.Buffs ~= nil and UI.Buffs.CanOffer()
end

function Smart.Bumper()
    if InCombatLockdown() or not (bumper and SetOverrideBindingClick) then return end
    local want = wantsBumper() and true or false
    if want == bound then return end
    if want then
        if not button then refresh() end
        if not button then return end
        SetOverrideBindingClick(bumper, true, "PADRTRIGGER", BUTTON, "LeftButton")
    else
        ClearOverrideBindings(bumper)
    end
    bound = want
end

if bumper then
    bumper:RegisterEvent("PLAYER_REGEN_DISABLED")
    bumper:SetScript("OnEvent", function()
        if reminder then reminder:Hide() end
        -- the last moment before the lockdown: RT goes back to the game for the whole fight
        if bound then
            ClearOverrideBindings(bumper)
            bound = false
        end
    end)
    bumper:SetScript("OnUpdate", function() Smart.Bumper() end)
end

if CreateFrame then
    if MonraGamepad and MonraGamepad.OnStyleChanged then MonraGamepad.OnStyleChanged(placeLater) end
    local placing = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED" }) do placing:RegisterEvent(event) end
    placing:SetScript("OnEvent", placeLater)

    local watch, waiting = CreateFrame("Frame"), false
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED", "UNIT_AURA",
        "BAG_UPDATE_DELAYED", "QUEST_LOG_UPDATE", "SUPER_TRACKING_CHANGED", "SPELLS_CHANGED", "GROUP_ROSTER_UPDATE",
        "UPDATE_SHAPESHIFT_FORM" }) do
        pcall(watch.RegisterEvent, watch, event)
    end
    local function soon()
        if waiting or InCombatLockdown() then return end
        if not (C_Timer and C_Timer.After) then return Smart.Update() end
        -- auras and bags come in bursts
        waiting = true
        C_Timer.After(0.2, function()
            waiting = false
            Smart.Update()
        end)
    end
    watch:SetScript("OnEvent", function(_, event, unit)
        -- nameplates and the like are not ours to buff
        if event == "UNIT_AURA" and (UI.Secret(unit) or not (unit == "player" or unit == "target"
            or unit:match("^party%d") or unit:match("^raid%d"))) then return end
        soon()
    end)
    -- what the result is for: the reminder, the player's key, the macro on a button or the pad's RB + RT
    local function wanted()
        local db = UI.DB()
        if db.smartReminder ~= false or db.smartKey then return true end
        for _, kind in ipairs(KINDS) do
            if kind.key == "buff" and exists(kind.macro) then return true end
        end
        return MonraGamepad and MonraGamepad.IsGamepadStyle() and true or false
    end
    -- walking into reach and a buff running low have no event
    if C_Timer and C_Timer.NewTicker then
        C_Timer.NewTicker(2, function()
            if UI.Buffs and wanted() then soon() end
        end)
    end
end
