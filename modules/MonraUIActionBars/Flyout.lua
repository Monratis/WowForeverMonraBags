-- Teleports, portals and other spell groups on our own bars. The game's SpellFlyout casts from Lua and reads fields of
-- the button it opened from: on a button an addon made, that taints the click and the cast is forbidden. This list is
-- our own: secure buttons, filled by a restricted snippet, so it casts and also opens in a fight.
local F = MonraUI
local UI = F.UI
local Flyout = {}
UI.Flyout = Flyout

local SIZE, GAP = 36, 3

local holder
local rows = {} -- the list's buttons
local owners = {} -- the action buttons which can open it

-- Runs on every click of an action button. A slot with a spell group opens the list and casts nothing.
local OPEN = [=[
    local action = self:GetAttribute("action")
    local kind, id = GetActionInfo(action)
    if kind ~= "flyout" then
        owner:Hide()
        return
    end
    if down then return false end
    local same = owner:IsShown() and owner:GetAttribute("open") == action
    owner:Hide()
    if same then return false end
    local count = owner:GetAttribute("count-" .. id) or 0
    if count == 0 then return false end

    local aim = self:GetAttribute("monra-aim") or "UP"
    local size, step = owner:GetAttribute("size"), owner:GetAttribute("step")
    local long = count * step - (step - size)
    local point, to, x, y = "BOTTOM", "TOP", 0, step - size
    if aim == "DOWN" then
        point, to, y = "TOP", "BOTTOM", -(step - size)
    elseif aim == "LEFT" then
        point, to, x, y = "RIGHT", "LEFT", -(step - size), 0
    elseif aim == "RIGHT" then
        point, to, x, y = "LEFT", "RIGHT", step - size, 0
    end
    local sideways = aim == "LEFT" or aim == "RIGHT"
    owner:SetWidth(sideways and long or size)
    owner:SetHeight(sideways and size or long)
    owner:ClearAllPoints()
    owner:SetPoint(point, self, to, x, y)

    for i = 1, owner:GetAttribute("rows") do
        local row = owner:GetFrameRef("row" .. i)
        if i <= count then
            row:SetAttribute("spell", owner:GetAttribute("spell-" .. id .. "-" .. i))
            row:ClearAllPoints()
            local far = (i - 1) * step
            if aim == "DOWN" then
                row:SetPoint("TOP", owner, "TOP", 0, -far)
            elseif aim == "LEFT" then
                row:SetPoint("RIGHT", owner, "RIGHT", -far, 0)
            elseif aim == "RIGHT" then
                row:SetPoint("LEFT", owner, "LEFT", far, 0)
            else
                row:SetPoint("BOTTOM", owner, "BOTTOM", 0, far)
            end
            row:Show()
        else
            row:Hide()
        end
    end
    owner:SetAttribute("open", action)
    owner:Show()
    return false
]=]

local function showRow(row)
    local spell = row:GetAttribute("spell")
    if not spell then return end
    row.icon:SetTexture(C_Spell.GetSpellTexture(spell))
    local cooldown = C_Spell.GetSpellCooldownDuration and C_Spell.GetSpellCooldownDuration(spell)
    if cooldown then
        row.cooldown:SetCooldownFromDurationObject(cooldown)
    else
        row.cooldown:Clear()
    end
end

local function addRow(i)
    local row = CreateFrame("Button", "MonraUI_Flyout" .. i, holder, "SecureActionButtonTemplate")
    UI.Bars.Dress(row, SIZE)
    row:RegisterForClicks("AnyUp", "AnyDown")
    row:SetAttribute("type", "spell")
    row:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    row:Hide()
    SecureHandlerSetFrameRef(holder, "row" .. i, row)
    -- closed once the click is over: hiding on the press would swallow the release which may be what casts
    SecureHandlerWrapScript(row, "OnClick", holder, [[return nil, true]], [[if not down then owner:Hide() end]])
    row:HookScript("OnShow", showRow)
    row:HookScript("OnAttributeChanged", function(self, attribute)
        if attribute == "spell" then showRow(self) end
    end)
    row:SetScript("OnEnter", function(self)
        GameTooltip_SetDefaultAnchor(GameTooltip, self)
        GameTooltip:SetSpellByID(self:GetAttribute("spell"))
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = row
end

-- The known spells of a group, one for each name: a later rank takes the place of the earlier one.
local function known(id)
    local spells, place = {}, {}
    local _, _, slots, isKnown = GetFlyoutInfo(id)
    if not isKnown then return spells end
    for slot = 1, slots do
        local spell, _, isKnownSlot, name = GetFlyoutSlotInfo(id, slot)
        if isKnownSlot then
            local at = place[name] or #spells + 1
            place[name], spells[at] = at, spell
        end
    end
    return spells
end

-- The restricted snippet cannot ask what a group holds, so it is told beforehand.
local function learn()
    for i = 1, GetNumFlyouts() do
        local id = GetFlyoutID(i)
        local spells = known(id)
        holder:SetAttribute("count-" .. id, #spells)
        for n, spell in ipairs(spells) do
            holder:SetAttribute("spell-" .. id .. "-" .. n, spell)
            if not rows[n] then addRow(n) end
        end
    end
    holder:SetAttribute("rows", #rows)
end

-- Away from the edge of the screen the button's bar is near, across the way the bar runs.
local function aim(button)
    local x, y = button:GetCenter()
    if not x then return end
    local header, scale = button:GetParent(), button:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if header:GetHeight() > header:GetWidth() then
        button:SetAttribute("monra-aim", x * scale > UIParent:GetWidth() / 2 and "LEFT" or "RIGHT")
    else
        button:SetAttribute("monra-aim", y * scale > UIParent:GetHeight() / 2 and "DOWN" or "UP")
    end
end

local function create()
    holder = CreateFrame("Frame", "MonraUI_Flyout", UIParent, "SecureHandlerBaseTemplate")
    holder:SetFrameStrata("DIALOG")
    holder:SetClampedToScreen(true)
    holder:SetAttribute("size", SIZE)
    holder:SetAttribute("step", SIZE + GAP)
    holder:SetAttribute("rows", 0)
    holder:Hide()
    holder:RegisterEvent("SPELLS_CHANGED")
    holder:RegisterEvent("PLAYER_REGEN_ENABLED")
    holder:RegisterEvent("PLAYER_REGEN_DISABLED") -- the last moment the aim can still be set
    holder:SetScript("OnEvent", function()
        if InCombatLockdown() then return end
        UI.Try(learn)
        for _, button in ipairs(owners) do UI.Try(aim, button) end
    end)
    UI.Try(learn)
end

-- An action button of ours whose slot may hold a spell group.
function Flyout.Attach(button)
    if not holder then create() end
    owners[#owners + 1] = button
    SecureHandlerWrapScript(button, "OnClick", holder, OPEN)
    button:HookScript("PreClick", function(self)
        if not InCombatLockdown() then UI.Try(aim, self) end
    end)
end
