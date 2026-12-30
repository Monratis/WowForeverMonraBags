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
    return yes(UnitExists(unit)) and yes(UnitCanAssist("player", unit)) and not yes(UnitIsDeadOrGhost(unit))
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

function body.buff()
    local Buffs = UI.Buffs
    local known = Buffs.Known()
    for _, unit in ipairs(inTurn()) do
        -- (Missing says nothing about one who is not there, out of reach or in need of nothing)
        local spell, list = Buffs.Missing(unit, known)
        spell = spell or (list and list[1])
        if spell then
            local when = unit == "player" and "@player" or ("@" .. unit .. ",help,nodead")
            return "#showtooltip\n/cast [" .. when .. "] " .. spell
        end
    end
    return "#showtooltip"
end

-- the item of the quest the arrow points at, else the first usable quest item in the bags
local function questItem()
    local tracked = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.GetSuperTrackedQuestID()
    if not UI.Secret(tracked) and tracked and tracked > 0 and C_QuestLog and C_QuestLog.GetLogIndexForQuestID
        and GetQuestLogSpecialItemInfo then
        local index = C_QuestLog.GetLogIndexForQuestID(tracked)
        local link
        if not UI.Secret(index) and index then link = GetQuestLogSpecialItemInfo(index) end
        if not UI.Secret(link) and link then
            local id = tonumber(link:match("item:(%d+)"))
            if id then return id end
        end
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
    return id and ("#showtooltip\n/use item:" .. id) or "#showtooltip"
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

function Smart.Update()
    if InCombatLockdown() or not EditMacro then return end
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

if CreateFrame then
    if MonraGamepad and MonraGamepad.OnStyleChanged then MonraGamepad.OnStyleChanged(placeLater) end
    local placing = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED" }) do placing:RegisterEvent(event) end
    placing:SetScript("OnEvent", placeLater)

    local watch, waiting = CreateFrame("Frame"), false
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED", "UNIT_AURA",
        "BAG_UPDATE_DELAYED", "QUEST_LOG_UPDATE", "SUPER_TRACKING_CHANGED", "SPELLS_CHANGED", "GROUP_ROSTER_UPDATE" }) do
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
    -- walking into reach has no event
    if C_Timer and C_Timer.NewTicker then
        C_Timer.NewTicker(2, function()
            if UI.Buffs and IsInGroup() and exists(KINDS[1].macro) then soon() end
        end)
    end
end
