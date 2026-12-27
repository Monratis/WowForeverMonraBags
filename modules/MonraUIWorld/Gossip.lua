-- New look: Gossip, what the common dressing (MonraUI/Skin.lua) does not reach.
-- The conversation with an NPC: their face in the header, the greeting, the options as flat plates (lit under the
-- pointer or the controller's cursor), the NPC friendship bar; the window only as tall as what is said. The common
-- dressing does the frame, the title, the Goodbye button and the scrollbar.
local UI = MonraUI.UI
local STYLE = UI.STYLE

local made = setmetatable({}, { __mode = "k" }) -- game region or frame -> what we made for it

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

local function isType(object, kind)
    return type(object) == "table" and object.GetObjectType and object:GetObjectType() == kind
end

-- one option: a flat plate with a gold edge on top; a gold wash and a bar at its side under the pointer
local function option(button)
    UI.Skin.NoBand(button)
    if made[button] then return end
    made[button] = true
    local function part(layer, r, g, b, a, level)
        local tex = button:CreateTexture(nil, layer, nil, level)
        tex:SetColorTexture(r, g, b, a)
        UI.Skin.Ours[tex] = true
        return tex
    end
    -- under the row's own icon, and a little taller than the row
    local plate = part("BACKGROUND", 0.11, 0.105, 0.11, 0.95, -8)
    plate:SetPoint("TOPLEFT", 0, 3)
    plate:SetPoint("BOTTOMRIGHT", 0, -3)
    local edge = part("BACKGROUND", 0.89, 0.75, 0.47, 0.4, -7)
    edge:SetPoint("TOPLEFT", plate)
    edge:SetPoint("TOPRIGHT", plate)
    edge:SetHeight(1)
    local hover = button.GetHighlightTexture and button:GetHighlightTexture()
    if hover then
        hover:SetColorTexture(0.89, 0.75, 0.47, 0.18)
        hover:ClearAllPoints()
        hover:SetAllPoints(plate)
    end
    local bar = part("HIGHLIGHT", 0.89, 0.75, 0.47, 1)
    bar:SetPoint("TOPLEFT", plate)
    bar:SetPoint("BOTTOMLEFT", plate)
    bar:SetWidth(2)
end

-- the NPC's face in a ring at the head, the name beside it
local function face(frame)
    local ours = made[frame]
    if not ours then
        local holder = CreateFrame("Frame", nil, frame)
        holder:SetSize(46, 46)
        holder:SetPoint("TOPLEFT", 10, -9)
        holder:SetFrameLevel(frame:GetFrameLevel() + 20)
        local ring = holder:CreateTexture(nil, "BACKGROUND")
        ring:SetAllPoints()
        ring:SetColorTexture(0.89, 0.75, 0.47, 0.9)
        local picture = holder:CreateTexture(nil, "ARTWORK")
        picture:SetPoint("TOPLEFT", 2, -2)
        picture:SetPoint("BOTTOMRIGHT", -2, 2)
        for _, tex in ipairs({ ring, picture }) do
            UI.Skin.Ours[tex] = true
            local mask = holder:CreateMaskTexture()
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE",
                "CLAMPTOBLACKADDITIVE")
            mask:SetAllPoints(tex)
            tex:AddMaskTexture(mask)
        end
        ours = { holder = holder, picture = picture }
        made[frame] = ours
    end
    local there = UnitExists("npc")
    ours.holder:SetShown(there)
    if there then SetPortraitTexture(ours.picture, "npc") end
    -- the name is the common dressing's own large copy of the title
    local title = UI.Skin.Title(frame)
    if title then
        title:ClearAllPoints()
        title:SetPoint("LEFT", frame, "TOPLEFT", there and 66 or 20, -32)
        title:SetPoint("RIGHT", frame, "TOPRIGHT", -36, -32)
        title:SetJustifyH("LEFT")
    end
    local bye = frame.GreetingPanel and frame.GreetingPanel.GoodbyeButton
    if bye then
        bye:ClearAllPoints()
        bye:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -10, 2)
        bye:SetSize(84, 21)
    end
end

-- as tall as what is said, within the game's own height: a single "I need a ride." needs no empty wall under it
local FULL, HEAD, FOOT, LEAST = 496, 65, 44, 150

-- air between the lines of the talk, so the plates do not touch
local function space(box)
    if made[box] then return end
    local view = box.GetView and box:GetView()
    if not (view and view.SetPadding) then return end
    made[box] = true
    view:SetPadding(0, 6, 0, 0, 9)
    if box.FullUpdate then box:FullUpdate(true) end
end

local function fit(frame)
    local panel = frame.GreetingPanel
    local box, scroll = panel and panel.ScrollBox, panel and panel.ScrollBar
    if not (box and box.GetDerivedExtent) then return end
    -- the length of the whole list, rows out of sight too (the list's own scroll target is only 1 high)
    local content = box:GetDerivedExtent()
    if UI.Secret(content) or not content or content <= 0 then return end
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
    if panel and not made[panel] then
        made[panel] = true
        UI.Skin.Painting(frame, { file = "Interface\\LFGFrame\\UI-LFG-BACKGROUND-Deadmines",
            coords = { 0.15, 0.85, 0, 1 }, height = 210 }, 0.3)
    end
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

-- the game fills the list after the window opens and again as the talk goes on
local pending = setmetatable({}, { __mode = "k" })

local function scheduleDress(frame)
    if pending[frame] then return end
    pending[frame] = true
    C_Timer.After(0, function()
        pending[frame] = nil
        if frame and frame:IsShown() then dress(frame) end
    end)
end

local function open(frame)
    face(frame)
    dress(frame)
    scheduleDress(frame)
end

UI.Module("skinworld", function()
    UI.Skin.Frame("GossipFrame", open)
    local talk = CreateFrame("Frame")
    talk:RegisterEvent("GOSSIP_SHOW")
    talk:SetScript("OnEvent", function()
        if GossipFrame and GossipFrame:IsShown() then
            face(GossipFrame)
            scheduleDress(GossipFrame)
        end
    end)
end)
