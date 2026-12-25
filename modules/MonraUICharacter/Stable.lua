-- New look: the pet stable (PetStableFrame, the Forever client's window), what the common dressing (MonraUI/Skin.lua)
-- does not reach: the game's stone and wood go, flat panels take their place, and the three pet slots get a thin line
-- that shows the picked pet. Nothing is moved and no script is set on the game's frames.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin
local OURS = Skin.Ours

local made = setmetatable({}, { __mode = "k" }) -- game region/frame -> what we made for it

-- the game's art by atlas name: stone, wood, inset frames, coin boxes and the gold dividers go
local GONE = { "ui-stables-", "common-insideframe", "perks-char-shadow", "common-coinbox", "horz-divider", "shadowoverlay" }
local SLOTS = { "PetStableCurrentPet", "PetStableStabledPet1", "PetStableStabledPet2" }

local function forbidden(obj)
    return not obj or (obj.IsForbidden and obj:IsForbidden())
end

local function hide(region)
    if region and not forbidden(region) and region.SetAlpha and not OURS[region] then region:SetAlpha(0) end
end

local function paint(region, color, alpha)
    if region and not forbidden(region) and region.SetAlpha then
        region:SetAlpha(1)
        UI.Paint(region, color, alpha)
    end
end

-- the atlas name, or the file of a texture that has none
local function atlasOf(region)
    local art = region.GetAtlas and region:GetAtlas()
    if type(art) ~= "string" or UI.Secret(art) then art = region.GetTexture and region:GetTexture() end
    if type(art) ~= "string" or UI.Secret(art) then return nil end
    return art:lower()
end

local function goneArt(art)
    for _, pattern in ipairs(GONE) do
        if art:find(pattern, 1, true) then return true end
    end
    return false
end

-- every texture of the window that carries one of the game's stone, wood or shadow pictures, except the ones we paint
local function sweep(frame, keep, depth, out)
    if forbidden(frame) or depth > 10 then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if not forbidden(region) and region.GetObjectType and region:GetObjectType() == "Texture"
            and not keep[region] and not OURS[region] then
            local art = atlasOf(region)
            if art and goneArt(art) then
                out[#out + 1] = region
                hide(region)
            end
        end
    end
    for _, child in ipairs({ frame:GetChildren() }) do
        if not forbidden(child) then sweep(child, keep, depth + 1, out) end
    end
end

-- the two footer pictures are the frame's own textures: found once, then painted each look (the atlas is gone by then)
local function footers(frame)
    local m = made[frame]
    if m then return m end
    m = {}
    made[frame] = m
    for _, region in ipairs({ frame:GetRegions() }) do
        local art = region.GetObjectType and region:GetObjectType() == "Texture" and atlasOf(region)
        if art == "ui-stables-subheader-bg" then m.top = region
        elseif art == "ui-stables-footer-bg" then m.bottom = region end
    end
    return m
end

-- a slot: a flat square with a thin line, trim when the pet is picked (the game checks it)
local function dressSlot(slot)
    local plate = Skin.Plate(slot, STYLE.field, 1, 0, STYLE.border, 1)
    local picked = slot.GetChecked and slot:GetChecked() and true or false
    hide(slot.lockedBackground)
    hide(slot.unlockedBackground)
    hide(slot.currentBackground)
    hide(slot.currentGlow)
    for _, edge in ipairs(plate.edges) do UI.Paint(edge, picked and STYLE.trim or STYLE.border, 1) end
    local pushed = slot.GetPushedTexture and slot:GetPushedTexture()
    local hover = slot.GetHighlightTexture and slot:GetHighlightTexture()
    local checked = slot.GetCheckedTexture and slot:GetCheckedTexture()
    paint(pushed, STYLE.trim, 0.25)
    paint(hover, STYLE.trim, 0.2)
    paint(checked, STYLE.trim, 0.25)
end

-- every texture of a frame goes (the inset's corners and the shadow, some of them picture ids), a thin line stays
local function bare(frame)
    if not frame then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" then hide(region) end
    end
    Skin.Border(frame)
end

local function dress(frame)
    if forbidden(frame) or not frame:IsShown() then return end
    local model = frame.modelScene
    local bottom = frame.BottomDividerFrame
    local top = frame.TopDividerFrame
    local m = footers(frame)

    if not m.swept then
        -- what we paint is kept out of the sweep, and so are the pet's icon of an empty slot and its lock
        local keep = {}
        for _, name in ipairs(SLOTS) do
            local slot = _G[name]
            if slot then
                if slot.genericPetIcon then keep[slot.genericPetIcon] = true end
                if slot.lockIcon then keep[slot.lockIcon] = true end
            end
        end
        if model and model.Background then keep[model.Background] = true end
        if m.top then keep[m.top] = true end
        if m.bottom then keep[m.bottom] = true end
        m.swept = {}
        sweep(frame, keep, 0, m.swept)
    else
        for _, region in ipairs(m.swept) do hide(region) end
    end

    hide(frame.insideFrameBottom)
    hide(bottom and bottom.horzDivider)
    hide(top and top.horzDivider)
    if model then
        hide(model.PetShadow)
        paint(model.Background, STYLE.field, 0.9)
        bare(model.PetModelSceneShadow)
        if model.Inset then
            bare(model.Inset)
            Skin.Plate(model.Inset, STYLE.field, 0, nil, STYLE.border, 1)
        end
    end
    paint(m.top, STYLE.bar, 1)
    paint(m.bottom, STYLE.panel, 1)
    for _, name in ipairs(SLOTS) do
        local slot = _G[name]
        if not forbidden(slot) then dressSlot(slot) end
    end
end

UI.Module("skinchar", function()
    UI.Skin.Frame("PetStableFrame", dress)
end)
