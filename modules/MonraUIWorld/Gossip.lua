-- New look: Gossip, what the common dressing (MonraUI/Skin.lua) does not reach.
-- The conversation with an NPC: the painted header (TalkWindow.lua), the greeting, each thing to pick on a stroke of
-- ink under "Quests" or "Talk", the NPC friendship bar; the window only as tall as what is said. The common dressing
-- does the Goodbye button and the scrollbar.
local UI = MonraUI.UI
local STYLE = UI.STYLE
local Shell, Talk = UI.Shell, UI.Talk

local made = setmetatable({}, { __mode = "k" }) -- game region or frame -> what we made for it

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

local function isType(object, kind)
    return type(object) == "table" and object.GetObjectType and object:GetObjectType() == kind
end

local function option(button)
    UI.Skin.NoBand(button)
    if made[button] then return end
    made[button] = true
    Talk.ink(button, 6, 8)
    Talk.light(button)
end

-- "Quests" over the first quest, "Talk" over the first thing to say. They are written in the gap the game leaves
-- before each group, on the row under it, so nothing is added to the game's list.
local heads = setmetatable({}, { __mode = "k" }) -- row -> its heading

local function group(row)
    local data = row.GetElementData and row:GetElementData()
    local kind = data and data.buttonType
    if kind == GOSSIP_BUTTON_TYPE_OPTION then return "talk" end
    if kind == GOSSIP_BUTTON_TYPE_AVAILABLE_QUEST or kind == GOSSIP_BUTTON_TYPE_ACTIVE_QUEST then return "quests" end
end

-- The game leaves an empty line between the quests on offer and those already taken: under one "Quests" they stand
-- together. The rows below that line are moved up by it; the game's list itself is not touched.
local GAP_HEIGHT, SPACING = 16, 16

local function gapAt(provider)
    if not (provider and provider.Enumerate) then return end
    local before, line, at
    for index, data in provider:Enumerate() do
        local kind = data.buttonType
        if before == GOSSIP_BUTTON_TYPE_AVAILABLE_QUEST and kind == GOSSIP_BUTTON_TYPE_DIVIDER then
            line = index
        elseif line == index - 1 and kind == GOSSIP_BUTTON_TYPE_ACTIVE_QUEST then
            at = line
        end
        before = kind
    end
    return at
end

-- Run once after each of the game's own layouts, which puts every row where it was: a row is never shifted twice.
-- TODO(pad): In WoW Forever gamepad mode, D-pad down could not move from the first talk option to
-- "I wish to unlearn my class or legacy talents." on Turak Runetotem. While using a controller, keep the
-- painted look but skip layout mutations (SetPadding, FullUpdate, closeGap, headings, fit, GoodbyeButton move)
-- that can desync or taint Blizzard's FrameControlsManager / ScrollBox navigation. Revisit with in-game dump.
local function gamepadStyle()
    return MonraGamepad and MonraGamepad.IsGamepadStyle and MonraGamepad.IsGamepadStyle() and true or false
end

local function closeGap(box)
    if gamepadStyle() then return end
    local provider = box.GetDataProvider and box:GetDataProvider()
    local line = gapAt(provider)
    if not (line and provider.FindIndex) then return end
    for _, row in ipairs(box:GetFrames() or {}) do
        local data = row.GetElementData and row:GetElementData()
        local index = data and provider:FindIndex(data)
        local _, _, _, _, y = row:GetPoint(1)
        if index and index > line and not UI.Secret(y) and y then
            local points = {}
            for i = 1, row:GetNumPoints() do points[i] = { row:GetPoint(i) } end
            row:ClearAllPoints()
            for _, at in ipairs(points) do
                row:SetPoint(at[1], at[2], at[3], at[4], at[5] + GAP_HEIGHT + SPACING)
            end
        end
    end
end

local function headings(box)
    local rows = box:GetFrames() or {}
    if gamepadStyle() then
        for _, row in ipairs(rows) do
            local head = heads[row]
            if head then head.holder:Hide() end
        end
        return
    end
    local first = {} -- group -> the number of its first row in the list
    local provider = box.GetDataProvider and box:GetDataProvider()
    if provider and provider.Enumerate then
        for index, data in provider:Enumerate() do
            local name = group({ GetElementData = function() return data end })
            if name and not first[name] then first[name] = index end
        end
    end
    for _, row in ipairs(rows) do
        local name = group(row)
        local data = name and row:GetElementData()
        local index = data and provider and provider.FindIndex and provider:FindIndex(data)
        local shown = name and index == first[name] or false
        local head = heads[row]
        if shown and not head then
            local holder = CreateFrame("Frame", nil, row)
            holder:SetPoint("BOTTOMLEFT", row, "TOPLEFT", -8, 9)
            holder:SetSize(290, 18)
            head = { holder = holder, section = Shell.section(holder) }
            head.section.Place(head.section, 0, 0, 286)
            heads[row] = head
        end
        if head then
            head.holder:SetShown(shown)
            if shown then head.section.Set(head.section, name == "talk" and "Talk" or "Quests") end
        end
    end
end

-- as tall as what is said, within the game's own height: a single "I need a ride." needs no empty wall under it
local FULL, HEAD, FOOT, LEAST = 496, 65, 50, 150

-- air between the lines of the talk, so the plates do not touch
local function space(box)
    if made[box] or gamepadStyle() then return end
    local view = box.GetView and box:GetView()
    if not (view and view.SetPadding) then return end
    made[box] = true
    -- rows are reused as the list scrolls: their headings are set again with them
    if box.Layout then hooksecurefunc(box, "Layout", closeGap) end
    if box.Update then hooksecurefunc(box, "Update", headings) end
    view:SetPadding(0, 10, 4, 4, SPACING)
    if box.FullUpdate then box:FullUpdate(true) end
end

local function fit(frame)
    if gamepadStyle() then return end
    local panel = frame.GreetingPanel
    local box, scroll = panel and panel.ScrollBox, panel and panel.ScrollBar
    if not (box and box.GetDerivedExtent) then return end
    -- the length of the whole list, rows out of sight too (the list's own scroll target is only 1 high)
    local content = box:GetDerivedExtent()
    if UI.Secret(content) or not content or content <= 0 then return end
    if gapAt(box.GetDataProvider and box:GetDataProvider()) then content = content - GAP_HEIGHT - SPACING end
    local room = math.min(math.max(content + 12, LEAST), FULL - HEAD - FOOT)
    local current = frame:GetHeight()
    if UI.Secret(current) then return end
    if math.abs((current or 0) - (room + HEAD + FOOT)) > 1 then
        box:SetHeight(room)
        frame:SetHeight(room + HEAD + FOOT)
    end
    if scroll then scroll:SetAlpha(content > room + 1 and 1 or 0) end
end

local function dress(frame)
    -- the game's parchment ground and the stone of the greeting panel
    clear(frame.Background)
    local panel = frame.GreetingPanel
    if panel then
        for _, region in ipairs({ panel:GetRegions() }) do
            if isType(region, "Texture") then clear(region) end
        end
        local box = panel.ScrollBox
        if box then space(box) end
        local rows = box and box.GetFrames and box:GetFrames() or {}
        for _, child in ipairs(rows) do
            if isType(child, "Button") then option(child) end
        end
        fit(frame)
        if box then headings(box) end
    end
    -- the friendship bar with an NPC: its own red-gold edges go, the plate stays
    local bar = frame.FriendshipStatusBar
    if bar and bar:IsShown() then
        for _, region in ipairs({ bar:GetRegions() }) do
            if isType(region, "Texture") then clear(region) end
        end
        if not made[bar] then
            made[bar] = true
            UI.Skin.Plate(bar, STYLE.field, nil, 0, STYLE.trim, 0.5)
        end
    end
end

-- the friendship bar lies where the place would be written
local function head(frame)
    local bar = frame.FriendshipStatusBar
    Talk.head(frame, "npc", bar and bar:IsShown())
    local bye = frame.GreetingPanel and frame.GreetingPanel.GoodbyeButton
    if bye and not gamepadStyle() then
        bye:ClearAllPoints()
        bye:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, 8)
        bye:SetSize(96, 24)
    end
end

-- the game fills the list after the window opens and again as the talk goes on
local pending = setmetatable({}, { __mode = "k" })

local function scheduleDress(frame)
    if pending[frame] then return end
    pending[frame] = true
    C_Timer.After(0, function()
        pending[frame] = nil
        if frame and frame:IsShown() then
            head(frame) -- (the game writes the name with the list)
            dress(frame)
        end
    end)
end

local function open(frame)
    head(frame)
    dress(frame)
    scheduleDress(frame)
end

UI.Module("skinworld", function()
    UI.Skin.Frame("GossipFrame", open)
    local talk = CreateFrame("Frame")
    talk:RegisterEvent("GOSSIP_SHOW")
    talk:SetScript("OnEvent", function()
        if GossipFrame and GossipFrame:IsShown() then
            scheduleDress(GossipFrame)
        end
    end)
end)
