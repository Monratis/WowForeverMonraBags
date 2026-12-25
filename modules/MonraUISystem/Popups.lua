-- New look: the confirmation boxes (StaticPopup1..4). The common dressing (MonraUI/Skin.lua, "popup", from System.lua)
-- already gives them the flat plate and the flat buttons. This adds what it does not reach: the money and item rows,
-- the timer bar, the hint of the edit box, the text hierarchy and the lettering of the buttons.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin

local made = setmetatable({}, { __mode = "k" }) -- game frame or region -> what we made for it
local INK_OPT = { ink = true }
local COIN_KEYS = { "gold", "silver", "copper" }

local function ink(text, color)
    if text and text.SetTextColor then UI.Color(text, color) end
end

local function hide(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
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

-- the buttons: lettering in the text colour, dim while they cannot be pressed; hover is the theme's accent
local function buttons(frame)
    local container = frame.ButtonContainer
    local list = {}
    if frame.ExtraButton then list[#list + 1] = frame.ExtraButton end
    for i = 1, 4 do
        local btn = container and container["Button" .. i]
        if btn then list[#list + 1] = btn end
    end
    for _, b in ipairs(list) do
        if b:IsShown() then
            Skin.PlainButton(b)
            hide(b.Flash) -- the gold glow the game pulses on a button
            local hover = b.GetHighlightTexture and b:GetHighlightTexture()
            if hover then UI.Paint(hover, STYLE.accent, 0.14) end
            ink(b.Text, (b.IsEnabled and b:IsEnabled()) and STYLE.text or STYLE.dim)
        end
    end
end

local function dress(frame)
    if not frame then return end
    -- hierarchy: the message in the text colour, the question gold, the small print dim
    ink(frame.Text, STYLE.text)
    ink(frame.ConfirmText, STYLE.heading)
    ink(frame.SubText, STYLE.dim)
    if frame.Separator then UI.Paint(frame.Separator, STYLE.border) end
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
