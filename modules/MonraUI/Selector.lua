-- Picking a unit with a controller, for the healer and the buffs. While the "hold" button is down the D-pad walks a
-- highlight over the frames (starting on the tank) and the four face buttons cast on the highlighted unit: the
-- healer's spells, with the other back buttons as modifiers, or out of combat the buffs that unit is missing.
-- All of it runs in restricted snippets, so it works in a fight.
local F = MonraUI
local UI = F.UI
local Selector = {}
UI.Selector = Selector

local FACE = { "PAD1", "PAD2", "PAD3", "PAD4" }
local MOVES = { PADDUP = "up", PADDDOWN = "down", PADDLEFT = "left", PADDRIGHT = "right", PADLSHOULDER = "tank" }
-- a trigger may also count as Shift or Ctrl for the game, so every key is bound with those too
local PREFIX = { "", "SHIFT-", "CTRL-", "CTRL-SHIFT-", "ALT-", "ALT-SHIFT-", "ALT-CTRL-", "ALT-CTRL-SHIFT-" }

local controller, holder, highlight, legend = nil, nil, nil, {}
local users, picks, list = {}, {}, {} -- who asked for it; unit frame -> buffs to give; the walk

-- (restricted snippets cannot define functions: `set` and `draw` say what is left to do at the end)
local SNIPPET = [=[
    local highlight = self:GetFrameRef("highlight")
    local set, draw
    if button == "redraw" then
        if highlight:IsShown() then set, draw = self:GetAttribute("set") or 1, true end
    elseif button == "layer" then
        if not down then
            self:ClearBindings()
            highlight:Hide()
            return
        end
        -- the first frame on screen: the tanks lead the list
        local first = 1
        for i = 1, self:GetAttribute("count") or 0 do
            local frame = self:GetFrameRef("u" .. i)
            if frame and frame:IsVisible() then first = i break end
        end
        self:SetAttribute("index", first)
        self:SetAttribute("first", first)
        for k = 1, self:GetAttribute("keys") or 0 do
            self:SetBindingClick(true, self:GetAttribute("key" .. k), self:GetAttribute("to" .. k),
                self:GetAttribute("as" .. k))
        end
        self:SetAttribute("mod1", 0)
        self:SetAttribute("mod2", 0)
        set, draw = 1, true
    elseif button == "mod1" or button == "mod2" then
        self:SetAttribute(button, down and 1 or 0)
        set = 1 + (self:GetAttribute("mod1") or 0) + 2 * (self:GetAttribute("mod2") or 0)
    elseif down then
        local count, index = self:GetAttribute("count") or 0, self:GetAttribute("index") or 1
        if button == "tank" then
            index = self:GetAttribute("first") or 1
        else
            -- in a raid left and right jump a whole group of five
            local step = (button == "up" or button == "left") and -1 or 1
            if self:GetAttribute("raid") and (button == "left" or button == "right") then step = step * 5 end
            local at = index
            for _ = 1, count do
                at = (at + step - 1) % count + 1
                local frame = self:GetFrameRef("u" .. at)
                if frame and frame:IsVisible() then index = at break end
                step = step > 0 and 1 or -1
            end
        end
        self:SetAttribute("index", index)
        draw = true
    end

    if set then self:SetAttribute("set", set) end
    if set or draw then
        set = self:GetAttribute("set") or 1
        local index = self:GetAttribute("index") or 1
        -- out of a fight a unit missing buffs gets them on the face buttons instead of the spells
        local buffs = set == 1 and not PlayerInCombat() and self:GetAttribute("buffs" .. index) or 0
        for i = 1, 4 do
            local kind, what = self:GetAttribute("kind" .. set .. "-" .. i), self:GetAttribute("what" .. set .. "-" .. i)
            if buffs > 0 then
                what = self:GetAttribute("buff" .. index .. "-" .. i)
                kind = what and "spell" or nil
            end
            local cast = self:GetFrameRef("cast" .. i)
            cast:SetAttribute("type", kind)
            cast:SetAttribute("spell", kind == "spell" and what or nil)
            cast:SetAttribute("item", kind == "item" and what or nil)
            cast:SetAttribute("macro", kind == "macro" and what or nil)
        end
        highlight:SetAttribute("legend", buffs > 0 and ("buff" .. index) or ("set" .. set))
    end
    if draw then
        local target = self:GetFrameRef("u" .. (self:GetAttribute("index") or 1))
        if not target then highlight:Hide() return end
        highlight:ClearAllPoints()
        highlight:SetPoint("TOPLEFT", target, "TOPLEFT", -3, 3)
        highlight:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 3, -3)
        highlight:Show()
        for i = 1, 4 do self:GetFrameRef("cast" .. i):SetAttribute("unit", target:GetAttribute("unit")) end
    end
]=]

-- A redraw asked for by the addon. A Click from addon code would run the snippet insecurely, which the game
-- refuses; SecureHandlerExecute runs it securely, but passes no button, so it is named here.
local REDRAW = 'local button, down = "redraw"\n' .. SNIPPET

-- the back buttons other than the one held serve as Shift and Ctrl do with the mouse
function Selector.DB()
    local db = UI.DB()
    db.heal = db.heal or {}
    db.heal.pad = db.heal.pad or {}
    -- No button is taken until the player picks one: the left trigger, the old default, is the game's own modifier.
    -- A saved one cannot be told from a picked one, so it is let go of once.
    if not db.heal.pad.ownHold then
        if db.heal.pad.hold == "PADLTRIGGER" then db.heal.pad.hold = nil end
        db.heal.pad.ownHold = true
    end
    for set = 1, 4 do db.heal.pad[set] = db.heal.pad[set] or {} end
    return db.heal.pad
end

function Selector.Modifiers()
    local hold, mods = Selector.DB().hold, {}
    for _, key in ipairs({ "PADLTRIGGER", "PADRTRIGGER", "PADRSHOULDER" }) do
        if key ~= hold and #mods < 2 then mods[#mods + 1] = key end
    end
    return mods
end

-- what the face buttons do now: "set<n>" the spells of a set, "buff<i>" the buffs of the i-th frame of the walk
local function paintLegend(what)
    local set = tonumber(what:match("^set(%d)"))
    local buffs = picks[list[tonumber(what:match("^buff(%d+)")) or 0] or false]
    for i, slot in ipairs(legend) do
        local icon
        if buffs then
            icon = buffs[i] and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(buffs[i])
        elseif set and UI.Healer then
            local name, _, picture = UI.Healer.Describe(Selector.DB()[set][i])
            -- a macro or a target has no picture of its own, but the button is not empty
            icon = picture or (name and 134400)
        end
        slot.glyph:SetText(MonraGamepad and MonraGamepad.ButtonGlyph(FACE[i], 18) or tostring(i))
        slot.icon:SetTexture(icon)
        slot.icon:SetShown(icon ~= nil)
        slot.glyph:SetShown(icon ~= nil)
        slot.back:SetShown(icon ~= nil)
    end
end

local function writePicks()
    -- a healer may keep the heals on the face buttons out of a fight too
    local keepHeals = users.healer and Selector.DB().buffs == false
    for i, f in ipairs(list) do
        local spells = not keepHeals and picks[f] or nil
        controller:SetAttribute("buffs" .. i, spells and #spells or 0)
        for k = 1, 4 do controller:SetAttribute("buff" .. i .. "-" .. k, spells and spells[k]) end
    end
end

-- the buffs a frame's unit is missing, from the buff module (never in a fight)
function Selector.SetPicks(f, spells)
    picks[f] = spells
end

function Selector.PicksChanged()
    if not controller or InCombatLockdown() then return end
    writePicks()
    -- only while the hold button is down is there anything on screen to change
    if highlight:IsShown() then SecureHandlerExecute(controller, REDRAW) end
end

local function create()
    controller = CreateFrame("Button", "MonraUI_HealPad", UIParent, "SecureHandlerClickTemplate")
    controller:RegisterForClicks("AnyDown", "AnyUp")
    controller:SetAttribute("_onclick", SNIPPET)
    -- the hold button's own binding has another owner: letting go clears everything the controller bound
    holder = CreateFrame("Frame", nil, UIParent)

    highlight = CreateFrame("Frame", "MonraUI_HealTarget", UIParent, "SecureHandlerBaseTemplate")
    highlight:SetFrameStrata("HIGH")
    highlight:SetSize(10, 10)
    highlight:SetPoint("CENTER")
    for i, edge in ipairs(UI.Border(highlight)) do
        UI.Paint(edge, UI.STYLE.accent)
        if i <= 2 then edge:SetHeight(3) else edge:SetWidth(3) end
    end
    highlight:Hide()
    highlight:HookScript("OnAttributeChanged", function(_, name, value)
        if name == "legend" and value then paintLegend(value) end
    end)
    -- what each face button casts, next to the highlight
    for i = 1, 4 do
        local slot = {}
        -- a dark plate behind each, readable over the fight
        slot.back = highlight:CreateTexture(nil, "ARTWORK")
        slot.back:SetColorTexture(0, 0, 0, 0.75)
        slot.back:SetSize(52, 34)
        -- beside the frame: under it they would hide the next one in the party's column
        slot.back:SetPoint("LEFT", highlight, "RIGHT", 4 + (i - 1) * 54, 0)
        slot.icon = highlight:CreateTexture(nil, "OVERLAY")
        slot.icon:SetSize(30, 30)
        slot.icon:SetPoint("TOPRIGHT", slot.back, "TOPRIGHT", -2, -2)
        slot.glyph = UI.Font(highlight, 12, "RIGHT")
        slot.glyph:SetPoint("RIGHT", slot.icon, "LEFT", -1, 0)
        legend[i] = slot
    end
    SecureHandlerSetFrameRef(controller, "highlight", highlight)

    for i = 1, 4 do
        local b = CreateFrame("Button", "MonraUI_HealCast" .. i, UIParent, "SecureActionButtonTemplate")
        -- keep click registration and useOnKeyDown aligned so casts fire once on release
        b:RegisterForClicks("AnyUp")
        b:SetAttribute("useOnKeyDown", false)
        SecureHandlerSetFrameRef(controller, "cast" .. i, b)
    end
end

local bind
local fighting = false

function Selector.Refresh()
    if not controller or InCombatLockdown() then return end
    local pad = Selector.DB()
    ClearOverrideBindings(controller)
    highlight:Hide()
    ClearOverrideBindings(holder)

    -- the walk: the tanks first, then the group as it stands on screen; alone, the unit frames
    wipe(list)
    for _, f in ipairs(UI.Healer and UI.Healer.tankButtons or {}) do
        if f:GetAttribute("unit") then list[#list + 1] = f end
    end
    local group = UI.GroupButtons
    for _, f in ipairs(group and (users.healer or IsInGroup()) and (IsInRaid() and group.raid or group.party) or {}) do list[#list + 1] = f end
    if not IsInGroup() or not group then
        -- the unit frames offer no buffs: only the healer's spells are cast on them
        for _, unit in ipairs(users.healer and { "player", "target", "focus", "pet" } or {}) do
            list[#list + 1] = _G["MonraUI_" .. unit]
        end
        -- (buffs of one's own have a held button of their own, then the small bar is empty)
        if not _G.MonraUI_player and (users.healer or not (UI.Buffs and UI.Buffs.PadKey())) then
            list[#list + 1] = _G.MonraUI_SelfBuffs
        end
    end
    for i, f in ipairs(list) do SecureHandlerSetFrameRef(controller, "u" .. i, f) end
    controller:SetAttribute("count", #list)
    controller:SetAttribute("raid", IsInRaid() and true or nil)

    for set = 1, 4 do
        for i = 1, 4 do
            local kind, what
            if UI.Healer then
                local action, _, value = UI.Healer.Action(pad[set][i])
                kind, what = action, value
            end
            controller:SetAttribute("kind" .. set .. "-" .. i, kind)
            controller:SetAttribute("what" .. set .. "-" .. i, what)
        end
    end

    -- what the hold button binds while it is down
    local n = 0
    local function while_held(key, to, as)
        for _, prefix in ipairs(PREFIX) do
            n = n + 1
            controller:SetAttribute("key" .. n, prefix .. key)
            controller:SetAttribute("to" .. n, to)
            controller:SetAttribute("as" .. n, as)
        end
    end
    for key, move in pairs(MOVES) do
        if key ~= pad.hold then while_held(key, "MonraUI_HealPad", move) end
    end
    for i, key in ipairs(FACE) do while_held(key, "MonraUI_HealCast" .. i, "LeftButton") end
    for i, key in ipairs(Selector.Modifiers()) do while_held(key, "MonraUI_HealPad", "mod" .. i) end
    controller:SetAttribute("keys", n)

    writePicks()
    bind()
end

function bind()
    if InCombatLockdown() and not fighting then return end
    ClearOverrideBindings(holder)
    -- buffs alone have nothing to do in a fight: the button stays the game's then
    if not users.healer and (fighting or #list == 0) then return end
    local pad = Selector.DB()
    if pad.hold and MonraGamepad and MonraGamepad.IsGamepadStyle() then
        for _, prefix in ipairs(PREFIX) do
            SetOverrideBindingClick(holder, true, prefix .. pad.hold, "MonraUI_HealPad", "layer")
        end
    end
end

-- "healer" or "buffs", once each at build (out of combat)
function Selector.Use(who)
    users[who] = true
    if not controller then
        create()
        local events = CreateFrame("Frame")
        for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED",
            "PLAYER_REGEN_ENABLED" }) do
            events:RegisterEvent(event)
        end
        events:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_DISABLED" then
                -- attributes and bindings can still be written during this event
                fighting = true
                if not users.healer then
                    ClearOverrideBindings(controller)
                    highlight:Hide()
                end
                bind()
                return
            end
            fighting = false
            Selector.Refresh()
        end)
        if MonraGamepad and MonraGamepad.OnStyleChanged then
            MonraGamepad.OnStyleChanged(function()
                if not InCombatLockdown() then bind() end
            end)
        end
    end
    Selector.Refresh()
end
