-- New look: the collections window. The game's pages stay where they are on our painted canvas; its side tabs stand
-- as words under the title, and toys and heirlooms, which the game shows as icons only, get a preview on the right.
local UI = MonraUI.UI
local Skin, P = UI.Skin, UI.Painted

local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"
local PANEL_WIDTH = 248
local PAGES = {
    { "MountJournal", _G.MOUNTS or "Mounts" },
    { "PetJournal", _G.PETS or "Pets" },
    { "ToyBox", _G.TOY_BOX or "Toy Box" },
    { "HeirloomsJournal", _G.HEIRLOOMS or "Heirlooms" },
    { "WardrobeCollectionFrame", _G.WARDROBE or "Appearances" },
}

local tabs = setmetatable({}, { __mode = "k" })  -- game tab -> our words
local rows = setmetatable({}, { __mode = "k" })  -- list row -> our hairline
local panel

-- The game's own tab keeps its click and tooltip; only its picture gives way to a word.
local function dressTab(tab, label, x)
    local ours = tabs[tab]
    if not ours then
        ours = { words = P.words(tab, 14, P.MUTED, true, "CENTER"), line = tab:CreateTexture(nil, "OVERLAY"),
            stroke = tab:CreateTexture(nil, "OVERLAY", nil, -1) }
        ours.words:SetText(label)
        ours.words:SetPoint("CENTER")
        ours.stroke:SetTexture(MEDIA .. "brush.tga")
        ours.stroke:SetVertexColor(0.78, 0.58, 0.28, 0.45)
        ours.stroke:SetPoint("TOPLEFT", -10, 2)
        ours.stroke:SetPoint("BOTTOMRIGHT", 10, -2)
        ours.line:SetColorTexture(P.GOLD[1], P.GOLD[2], P.GOLD[3], 1)
        ours.line:SetPoint("BOTTOMLEFT", 2, -2)
        ours.line:SetPoint("BOTTOMRIGHT", -2, -2)
        ours.line:SetHeight(2)
        tabs[tab] = ours
    end
    for _, region in ipairs({ tab:GetRegions() }) do
        if region ~= ours.words and region ~= ours.line and region ~= ours.stroke then region:SetAlpha(0) end
    end
    local width = math.ceil(ours.words:GetStringWidth()) + 12
    tab:ClearAllPoints()
    tab:SetPoint("TOPLEFT", CollectionsJournal, "TOPLEFT", x, 26)
    tab:SetSize(width, 22)
    return ours, width
end

local function dressTabs(frame)
    local x = 14
    for i, tab in ipairs(frame.TabContainer and frame.TabContainer.Tabs or {}) do
        local page = PAGES[i] and _G[PAGES[i][1]]
        if PAGES[i] and tab:IsShown() then
            local ours, width = dressTab(tab, PAGES[i][2], x)
            local open = page and page:IsShown() and true or false
            P.color(ours.words, open and P.CREAM or P.MUTED)
            ours.line:SetShown(open)
            ours.stroke:SetShown(open)
            x = x + width + 16
        end
    end
end

-- the soft light the model stands in, instead of the game's painted backdrop
local lit = setmetatable({}, { __mode = "k" })
local function light(card)
    if lit[card] then return end
    local glow = card:CreateTexture(nil, "BACKGROUND", nil, 1)
    glow:SetAllPoints()
    glow:SetTexture(MEDIA .. "glow.tga")
    glow:SetVertexColor(0.55, 0.45, 0.28, 0.5)
    Skin.Ours[glow] = true
    lit[card] = glow
end

-- the boxes round the list and the preview, and the picture behind the model, leave the canvas bare
local function bare(page)
    if not page then return end
    for _, key in ipairs({ "LeftInset", "RightInset", "BottomLeftInset" }) do
        local inset = page[key]
        if inset then
            Skin.Unbox(inset)
            if inset.NineSlice then inset.NineSlice:SetAlpha(0) end
            if inset.Bg then inset.Bg:SetAlpha(0) end
        end
    end
    local card = page.MountDisplay or page.PetCard
    if not card then return end
    for _, key in ipairs({ "YesMountsTex", "NoMountsTex", "PetBackground" }) do
        if card[key] then card[key]:SetAlpha(0) end
    end
    if card.ShadowOverlay then card.ShadowOverlay:SetAlpha(0) end
    light(card)
end

-- the pages of icons lie on a brown board with metal corners: the canvas is enough
local function clearBoard(board)
    if not board then return end
    for _, region in ipairs({ board:GetRegions() }) do
        if region:GetObjectType() == "Texture" then region:SetAlpha(0) end
    end
    if board.NineSlice then board.NineSlice:SetAlpha(0) end
end

local function boards()
    clearBoard(ToyBox and ToyBox.iconsFrame)
    clearBoard(HeirloomsJournal and HeirloomsJournal.iconsFrame)
    local wardrobe = WardrobeCollectionFrame
    clearBoard(wardrobe and wardrobe.ItemsCollectionFrame)
    clearBoard(wardrobe and wardrobe.SetsCollectionFrame)
    clearBoard(MountJournal and MountJournal.BottomLeftInset)
end

local function dressRows(page)
    local target = page and page:IsShown() and page.ScrollBox and page.ScrollBox.ScrollTarget
    if not target then return end
    for _, row in ipairs({ target:GetChildren() }) do
        if row.background then
            row.background:SetAlpha(0)
            Skin.NoBand(row)
            if not rows[row] then
                local line = row:CreateTexture(nil, "BORDER")
                line:SetColorTexture(1, 1, 1, 0.07)
                line:SetPoint("BOTTOMLEFT", 2, 0)
                line:SetPoint("BOTTOMRIGHT", -2, 0)
                line:SetHeight(1)
                Skin.Ours[line] = true
                rows[row] = line
            end
            if row.selectedTexture then
                row.selectedTexture:SetTexture(UI.WHITE)
                P.fade(row.selectedTexture, "HORIZONTAL", 0.45, 0)
            end
            -- the game's gold names turn quiet; its grey (not yours) and red stay
            local r, g, b = row.name:GetTextColor()
            if not UI.Secret(r) and not UI.Secret(g) and not UI.Secret(b) and r and r > 0.98
                and math.abs(g - 0.82) < 0.02 and b < 0.02 then
                P.color(row.name, P.TEXT)
            end
        end
    end
end

---------------------------------------------------------------------------
-- Toys and heirlooms: what is under the pointer (or the controller's cursor), large, on the right
---------------------------------------------------------------------------
local function buildPanel(frame)
    panel = CreateFrame("Frame", nil, frame)
    panel.seen = 0
    panel:SetPoint("TOPLEFT", frame, "TOPRIGHT", 4, -60)
    panel:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 4, 26)
    panel:SetWidth(PANEL_WIDTH - 16)
    panel:EnableMouse(true)

    local glow = panel:CreateTexture(nil, "BACKGROUND")
    glow:SetAllPoints()
    glow:SetTexture(MEDIA .. "glow.tga")
    glow:SetVertexColor(0.55, 0.45, 0.28, 0.5)

    panel.model = CreateFrame("DressUpModel", nil, panel)
    panel.model:SetPoint("TOPLEFT")
    panel.model:SetPoint("BOTTOMRIGHT", 0, 60)

    panel.icon = panel:CreateTexture(nil, "ARTWORK")
    panel.icon:SetSize(96, 96)
    panel.icon:SetPoint("CENTER", 0, 30)
    panel.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    panel.name = P.words(panel, 17, P.CREAM, true, "CENTER")
    panel.name:SetPoint("BOTTOMLEFT", 0, 12)
    panel.name:SetPoint("BOTTOMRIGHT", 0, 12)
    panel.name:SetWordWrap(true)
    return panel
end

-- before anything was pointed at, the first one on the page
local function firstButton()
    if ToyBox and ToyBox:IsShown() and ToyBox.iconsFrame then return ToyBox.iconsFrame.spellButton1 end
    return HeirloomsJournal and (HeirloomsJournal.heirloomEntryFrames or {})[1]
end

local function hoveredButton()
    if ToyBox and ToyBox:IsShown() and ToyBox.iconsFrame then
        for i = 1, 18 do
            local b = ToyBox.iconsFrame["spellButton" .. i]
            if b and b:IsShown() and GameTooltip:IsOwned(b) then return b end
        end
    end
    if HeirloomsJournal and HeirloomsJournal:IsShown() then
        for _, b in ipairs(HeirloomsJournal.heirloomEntryFrames or {}) do
            if b:IsShown() and GameTooltip:IsOwned(b) then return b end
        end
    end
end

local function showItem(itemID)
    if panel.itemID == itemID then return end
    local name = C_Item.GetItemNameByID(itemID)
    -- the game may not have the item yet: asked again on the next look
    if not name then return end
    panel.itemID = itemID
    panel.name:SetText(name)
    local worn = C_Item.IsDressableItemByID(itemID)
    panel.model:SetShown(worn)
    panel.icon:SetShown(not worn)
    if worn then
        panel.model:SetUnit("player")
        panel.model:TryOn("item:" .. itemID)
    else
        panel.icon:SetTexture(C_Item.GetItemIconByID(itemID))
    end
end

local function preview(frame)
    local on = (ToyBox and ToyBox:IsShown()) or (HeirloomsJournal and HeirloomsJournal:IsShown()) or false
    Skin.Extend(frame, on and PANEL_WIDTH or 0)
    if not (on or panel) then return end
    if not panel then buildPanel(frame) end
    panel:SetShown(on)
    -- a model that was out of sight comes back empty: dress it again after a gap in our looks or on another page
    local page = HeirloomsJournal and HeirloomsJournal:IsShown() and "heirlooms" or "toys"
    if page ~= panel.page or GetTime() - panel.seen > 1 then panel.itemID = nil end
    panel.page, panel.seen = page, GetTime()
    local button = on and (hoveredButton() or not panel.itemID and firstButton())
    if button and button.itemID and button.itemID > 0 then showItem(button.itemID) end
end

local function dress(frame)
    dressTabs(frame)
    preview(frame)
    boards()
    bare(MountJournal)
    bare(PetJournal)
    dressRows(MountJournal)
    dressRows(PetJournal)
end

UI.Module("skinchar", function()
    Skin.Window("CollectionsJournal", { painted = 72, title = "Collections", wide = true, flat = true, ink = true,
        shared = { "TabContainer" }, primary = { "MountJournal.MountButton", "PetJournal.SummonButton" } })
    -- after the common dressing, on the same clock
    Skin.Frame("CollectionsJournal", dress)
end)
