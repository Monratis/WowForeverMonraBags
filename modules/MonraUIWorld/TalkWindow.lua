-- New look: what the two conversation windows (gossip and quest) share. The torn canvas, the NPC's face in a ring,
-- the name on a gold stroke with the place under it, and the stroke of ink each thing to pick lies on.
-- docs/ART_DIRECTION.md, "Conversation windows".
local UI = MonraUI.UI
local P, Shell = UI.Painted, UI.Shell

local Talk = {}
UI.Talk = Talk

local BOOK = "Interface\\QuestFrame\\UI-QuestLog-BookIcon" -- what the game shows when nobody is talking
local heads = setmetatable({}, { __mode = "k" }) -- window -> its header

local function ours(tex)
    UI.Skin.Ours[tex] = true
    return tex
end

local function newHead(frame)
    local before = { frame:GetRegions() }
    Shell.canvas(frame)
    local known = {}
    for _, region in ipairs(before) do known[region] = true end
    for _, region in ipairs({ frame:GetRegions() }) do
        if not known[region] then ours(region) end
    end

    local holder = CreateFrame("Frame", nil, frame)
    holder:SetPoint("TOPLEFT")
    holder:SetSize(1, 1)
    holder:SetFrameLevel(frame:GetFrameLevel() + 20)
    ours(Shell.img(holder, Shell.ROUND, 8, 8, 50, 50, { 0.03, 0.04, 0.06 }, 0.95, "BORDER", 0))
    local face = ours(Shell.img(holder, BOOK, 10, 10, 46, 46, nil, 1, "BORDER", 1))
    local mask = holder:CreateMaskTexture()
    mask:SetTexture(Shell.ROUND, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(face)
    face:AddMaskTexture(mask)
    ours(Shell.img(holder, "ring.tga", 2, 2, 62, 62, nil, 1, "ARTWORK", 0))
    ours(Shell.img(holder, "brush.tga", 66, 29, 230, 20, Shell.BRUSH, 0.75, "BACKGROUND", 0))

    local width = frame:GetWidth()
    local room = (not UI.Secret(width) and width and width > 0 and width or 338) - 106
    return {
        face = face,
        title = Shell.words(holder, 18, 72, 17, P.TEXT, true, room),
        sub = Shell.words(holder, 11, 72, 46, P.MUTED, false, room),
    }
end

local function place()
    local zone, sub = GetRealZoneText(), GetSubZoneText()
    if UI.Secret(zone) or UI.Secret(sub) then return "" end
    if not sub or sub == "" or sub == zone then return zone or "" end
    return (zone or "") .. " \194\183 " .. sub
end

-- unit: who is talking. The name is the game's own title of the window (which the common dressing hides).
-- plain: something of the game's lies where the place would be written
function Talk.head(frame, unit, plain)
    local head = heads[frame]
    if not head then
        head = newHead(frame)
        heads[frame] = head
    end
    if UnitExists(unit) then
        SetPortraitTexture(head.face, unit)
    else
        head.face:SetTexture(BOOK)
    end
    -- the sunken box round the talk: the words lie straight on the canvas
    if frame.Inset then frame.Inset:SetAlpha(0) end
    local container = frame.TitleContainer
    local text = (container and container.TitleText) or frame.TitleText
    local name = text and text:GetText()
    if UI.Secret(name) or name ~= nil then head.title:SetText(name) end
    head.sub:SetText(plain and "" or place())
end

-- a stroke of ink under a thing to pick, reaching a little past it
function Talk.ink(button, out, up)
    local t = ours(button:CreateTexture(nil, "BACKGROUND", nil, -8))
    t:SetTexture("Interface\\AddOns\\MonraUI\\media\\ink.tga")
    t:SetPoint("TOPLEFT", -out, up)
    t:SetPoint("BOTTOMRIGHT", out, -up)
    return t
end

-- the gold stroke under the thing pointed at (or under the controller's cursor)
function Talk.light(button)
    local hover = button.GetHighlightTexture and button:GetHighlightTexture()
    if not hover then return end
    hover:SetTexture("Interface\\AddOns\\MonraUI\\media\\stroke.tga")
    hover:SetVertexColor(P.GOLD[1], P.GOLD[2], P.GOLD[3], 0.95)
    hover:ClearAllPoints()
    hover:SetPoint("BOTTOMLEFT", 20, -8)
    hover:SetPoint("BOTTOMRIGHT", -20, -8)
    hover:SetHeight(9)
end
