-- New look: the confirmation boxes (StaticPopup1..4), dressed here whole: the painted panel, the buttons, the money
-- and item rows, the timer bar and the edit box.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin

local made = setmetatable({}, { __mode = "k" }) -- game frame or region -> what we made for it
local INK_OPT = { ink = true }
local COIN_KEYS = { "gold", "silver", "copper" }
local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"
local LIGHT, GOLD = { 1, 0.93, 0.73 }, { 0.89, 0.75, 0.47 }

local function ink(text, color)
    if text and text.SetTextColor then UI.Color(text, color) end
end

local function hide(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

-- The box itself: a dark painted panel with brushed edges, and behind the buttons a shaded band under a thin gold
-- line that runs out to both sides.
local painted = setmetatable({}, { __mode = "k" }) -- popup -> the regions of its big panel
local function layer(frame, sub, file)
    local t = frame:CreateTexture(nil, "BACKGROUND", nil, sub)
    Skin.Ours[t] = true
    t:SetTexture(file)
    return t
end

local function fading(frame, sub, height, r, g, bl, a)
    local halves = {}
    for _, side in ipairs({ "LEFT", "RIGHT" }) do
        local t = layer(frame, sub, UI.WHITE)
        t:SetHeight(height)
        t:SetGradient("HORIZONTAL", CreateColor(r, g, bl, side == "LEFT" and 0 or a),
            CreateColor(r, g, bl, side == "LEFT" and a or 0))
        halves[side] = t
    end
    return halves
end

local function paint(frame)
    for _, key in ipairs({ "BG", "Border", "NineSlice" }) do
        hide(frame[key])
    end
    if frame.Separator then hide(frame.Separator) end
    if painted[frame] then return end
    local panel = layer(frame, -6, MEDIA .. "popup.tga")
    panel:SetPoint("TOPLEFT", -8, 6)
    panel:SetPoint("BOTTOMRIGHT", 8, -6)
    painted[frame] = { panel }
    local row = frame.ButtonContainer
    if not row then return end
    local shade = fading(frame, -5, 40, 0, 0, 0, 0.5)
    local line = fading(frame, -4, 1, GOLD[1], GOLD[2], GOLD[3], 0.75)
    for side, t in pairs(shade) do
        table.insert(painted[frame], t)
        table.insert(painted[frame], line[side])
        local far = side == "LEFT" and "RIGHT" or "LEFT"
        t:SetPoint(side, frame, side, side == "LEFT" and 6 or -6, 0)
        t:SetPoint(far, frame, "CENTER")
        t:SetPoint("TOP", row, "TOP", 0, 8)
        t:SetPoint("BOTTOM", row, "BOTTOM", 0, -8)
        line[side]:SetPoint("BOTTOMLEFT", t, "TOPLEFT")
        line[side]:SetPoint("BOTTOMRIGHT", t, "TOPRIGHT")
    end
end

-- the game's timer bar (for a box that times out): its gold-edged art goes, a flat track and an accent fill stay
local function timer(frame)
    local border, fill = frame.ProgressBarBorder, frame.ProgressBarFill
    if not border then return end
    hide(border)
    local ours = made[frame]
    if not ours then
        ours = { track = frame:CreateTexture(nil, "BACKGROUND", nil, -7) }
        made[frame] = ours
        ours.track:SetPoint("TOPLEFT", border, "TOPLEFT")
        ours.track:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT")
        UI.Paint(ours.track, STYLE.field)
    end
    ours.track:SetShown(border:IsShown() and true or false)
    if fill then
        -- the green is the game's: greyed, then the theme's accent
        if fill.SetDesaturated then fill:SetDesaturated(true) end
        UI.Tint(fill, STYLE.accent, 1)
    end
end

-- the gold, silver and copper boxes of a money request: their rounded input art goes for a flat field, the coin
-- picture stays (it says which coin the box is). The game names them lowercase and their edges lowercase too.
local function money(frame)
    local row = frame.MoneyInputFrame
    if not (row and row:IsShown()) then return end
    for _, key in ipairs(COIN_KEYS) do
        local box = row[key]
        if box then
            for _, region in ipairs({ box:GetRegions() }) do
                if region ~= box.texture and region.GetObjectType and region:GetObjectType() == "Texture" then
                    hide(region)
                end
            end
            Skin.Plate(box, STYLE.field)
            ink(box, STYLE.text)
        end
    end
end

-- an item asked for: its name in the text colour, the parchment strip of the quest item is taken away, the slot is flat
local function item(frame)
    local row = frame.ItemFrame
    if not (row and row:IsShown()) then return end
    hide(row.NameFrame)
    ink(row.Text, STYLE.text)
    local slot = row.Item
    if slot then
        hide(slot.GetNormalTexture and slot:GetNormalTexture())
        Skin.Plate(slot, STYLE.field, nil, nil, STYLE.border, 1)
    end
end

-- The buttons: painted, green for yes and red for no with the game's own tick and cross, steel for anything else.
local TICK, CROSS = "Interface\\RaidFrame\\ReadyCheck-Ready", "Interface\\RaidFrame\\ReadyCheck-NotReady"
local YES_WORDS, NO_WORDS = { "ACCEPT", "YES", "OKAY", "SAVE" }, { "DECLINE", "CANCEL", "NO" }
local STEEL, GREEN, RED = { 0.34, 0.37, 0.45 }, { 0.26, 0.52, 0.20 }, { 0.58, 0.19, 0.16 }

local function says(text, words)
    for _, word in ipairs(words) do
        if _G[word] == text then return true end
    end
    return false
end

local function button(b)
    local ours = made[b]
    if not ours then
        for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture" }) do
            hide(b[get] and b[get](b))
        end
        for _, key in ipairs({ "Left", "Middle", "Center", "Right", "Flash" }) do hide(b[key]) end
        ours = { art = layer(b, 1, MEDIA .. "popup-button.tga"), mark = b:CreateTexture(nil, "OVERLAY") }
        made[b] = ours
        ours.art:SetAllPoints()
        ours.mark:SetSize(16, 16)
        ours.mark:SetPoint("LEFT", 8, 0)
        Skin.Ours[ours.mark] = true
        b:SetHighlightTexture(MEDIA .. "popup-button.tga", "ADD")
        local hover = b:GetHighlightTexture()
        hover:SetVertexColor(0.30, 0.30, 0.30)
        hover:SetAllPoints()
    end
    local label = b.GetText and b:GetText()
    local yes, no = says(label, YES_WORDS), says(label, NO_WORDS)
    local on = b.IsEnabled and b:IsEnabled()
    local c = on and (yes and GREEN or no and RED) or STEEL
    ours.art:SetVertexColor(c[1], c[2], c[3])
    if yes or no then ours.mark:SetTexture(yes and TICK or CROSS) end
    ours.mark:SetShown(yes or no)
    ink(b.GetFontString and b:GetFontString(), on and LIGHT or STYLE.dim)
end

local function buttons(frame)
    local container = frame.ButtonContainer
    local list = {}
    if frame.ExtraButton then list[#list + 1] = frame.ExtraButton end
    for i = 1, 4 do
        local b = container and container["Button" .. i]
        if b then list[#list + 1] = b end
    end
    for _, b in ipairs(list) do
        if b:IsShown() then button(b) end
    end
end

-- "You will be removed from the instance" needs no big box: a small card at the top of the popup says why, and the
-- seconds count down at its bottom. The game keeps rewriting and resizing its own box, so that one is only blanked.
local cards = setmetatable({}, { __mode = "k" }) -- popup -> its card

local function blank(frame, yes)
    frame.Text:SetAlpha(yes and 0 or 1)
    for _, region in ipairs(painted[frame]) do region:SetShown(not yes) end
end

local function words(parent, font, color, point, y)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetPoint(point, 0, y)
    text:SetWidth(280)
    UI.Color(text, color)
    return text
end

local function newCard(frame)
    local card = CreateFrame("Frame", nil, frame)
    card:SetSize(310, 92)
    card:SetPoint("TOP")
    local panel = layer(card, -6, MEDIA .. "popup.tga")
    panel:SetPoint("TOPLEFT", -8, 6)
    panel:SetPoint("BOTTOMRIGHT", 8, -6)
    local why = words(card, "GameFontHighlight", LIGHT, "TOP", -12)
    -- the first sentence of the game's own line, in the player's language; the rest of it is the countdown
    why:SetText((INSTANCE_BOOT_TIMER or ""):match("^(.-%.)") or "You are not in this instance's group.")
    words(card, "GameFontNormalSmall", STYLE.dim, "BOTTOM", 34):SetText("Teleport to the graveyard in")
    card.count = words(card, "GameFontNormalHuge", GOLD, "BOTTOM", 9)
    card:SetScript("OnUpdate", function(self)
        if frame.which ~= "INSTANCE_BOOT" then
            -- the game has given this popup to another question
            self:Hide()
            blank(frame, false)
            return
        end
        self.count:SetFormattedText("%d s", math.ceil(frame.timeleft or 0))
    end)
    return card
end

local function boot(frame)
    local card = cards[frame]
    if frame.which == "INSTANCE_BOOT" then
        card = card or newCard(frame)
        cards[frame] = card
        card:Show()
        blank(frame, true)
    elseif card and card:IsShown() then
        card:Hide()
        blank(frame, false)
    end
end

local function dress(frame)
    if not frame then return end
    paint(frame)
    boot(frame)
    -- hierarchy: the message in the light lettering, the question gold, the small print dim
    ink(frame.Text, LIGHT)
    ink(frame.ConfirmText, STYLE.heading)
    ink(frame.SubText, STYLE.dim)
    if frame.CloseButton then Skin.Close(frame.CloseButton) end
    local box = frame.EditBox
    if box and box:IsShown() then
        Skin.EditBox(box)
        ink(box, STYLE.text)
        ink(box.Instructions, STYLE.dim) -- the hint in an empty box was dark grey on dark: now readable
    end
    if frame.Dropdown and frame.Dropdown:IsShown() then Skin.Walk(frame.Dropdown, INK_OPT, 1) end
    timer(frame)
    money(frame)
    item(frame)
    buttons(frame)
end

UI.Module("skinsystem", function()
    for i = 1, 4 do UI.Skin.Frame("StaticPopup" .. i, dress) end
end)
