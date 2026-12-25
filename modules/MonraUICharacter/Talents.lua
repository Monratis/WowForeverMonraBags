-- New look: Talents, after the GW2 UI talent window (docs/ART_DIRECTION.md): a painted column per tree under a dark
-- head with the points spent, square icons in thin frames with their rank on them, gold only for what is maxed.
-- Only what is drawn changes: the game's buttons, lines, clicks and tooltips stay as they are.
local UI = MonraUI.UI
local STYLE = UI.STYLE
local OURS = UI.Skin.Ours

local made = setmetatable({}, { __mode = "k" }) -- the game's frame -> what we made for it
local iconCache = {}

local function forbidden(obj)
    return not obj or (obj.IsForbidden and obj:IsForbidden())
end

local function mine(region)
    OURS[region] = true
    return region
end

local function clear(region)
    if region and region.SetAlpha and not OURS[region] then region:SetAlpha(0) end
end

local function fill(parent, layer, level, r, g, b, a)
    local tex = mine(parent:CreateTexture(nil, layer, nil, level))
    tex:SetColorTexture(r, g, b, a)
    return tex
end

---------------------------------------------------------------------------
-- The three columns: a third of the class painting each, in colour once a point is in that tree
---------------------------------------------------------------------------
local function columns(talents)
    local ours = made[talents]
    if not ours then
        ours = {}
        made[talents] = ours
        for i = 1, 3 do
            local col = {
                ground = fill(talents, "BACKGROUND", -8, 0.045, 0.043, 0.048, 1),
                art = mine(talents:CreateTexture(nil, "BACKGROUND", nil, -7)),
                top = mine(talents:CreateTexture(nil, "BACKGROUND", nil, -6)),
                foot = mine(talents:CreateTexture(nil, "BACKGROUND", nil, -6)),
                head = fill(talents, "BACKGROUND", -5, 0, 0, 0, 0.6),
                line = mine(talents:CreateTexture(nil, "BACKGROUND", nil, -4)),
            }
            UI.Kit.Fade(col.top, "VERTICAL", 0.03, 0.03, 0.035, 0, 0.9)
            UI.Kit.Fade(col.foot, "VERTICAL", 0.03, 0.03, 0.035, 0.9, 0)
            local gold = UI.Kit.GOLD
            UI.Kit.Fade(col.line, "HORIZONTAL", gold[1], gold[2], gold[3], 0.9, 0.15)
            ours[i] = col
        end
    end

    local painting = talents.ClassBackground
    local atlas = painting and painting.GetAtlas and painting:GetAtlas()
    if UI.Secret(atlas) then atlas = nil end
    local info = atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
    clear(painting)

    local w = talents:GetWidth()
    local h = talents:GetHeight()
    local tTop = talents:GetTop()
    if UI.Secret(w) or not w or w <= 0 then return end
    if UI.Secret(h) or not h then h = 0 end
    if UI.Secret(tTop) then tTop = nil end
    local height = h - 40
    local heads = talents.treeHeaders or {}
    for i, col in ipairs(ours) do
        local left, right = (i - 1) * w / 3 + 3, i * w / 3 - 3
        local head = heads[i]
        local headTop = 76
        if head and not forbidden(head) and tTop then
            local hTop = head:GetTop()
            if not UI.Secret(hTop) and hTop then headTop = tTop - hTop end
        end
        if col.left ~= left or col.right ~= right or col.headTop ~= headTop or col.height ~= height then
            col.left, col.right, col.headTop, col.height = left, right, headTop, height
            local function span(tex, top, texH)
                tex:ClearAllPoints()
                tex:SetPoint("TOPLEFT", talents, "TOPLEFT", left, -top)
                tex:SetPoint("TOPRIGHT", talents, "TOPLEFT", right, -top)
                if texH then
                    tex:SetHeight(texH)
                else
                    tex:SetPoint("BOTTOM", talents, "BOTTOM", 0, 40)
                end
            end
            span(col.ground, headTop - 8)
            span(col.art, headTop - 8)
            span(col.top, headTop + 56, 90)
            span(col.foot, math.max(height - 140, 0), 140)
            span(col.head, headTop - 8, 64)
            span(col.line, headTop + 56, 1)
        end
        local artFile = info and (info.file or info.filename)
        if info and col.artFile ~= artFile or (info and col.atlas ~= atlas) then
            col.artFile, col.atlas = artFile, atlas
            local third = (info.rightTexCoord - info.leftTexCoord) / 3
            col.art:SetTexture(artFile)
            col.art:SetTexCoord(info.leftTexCoord + third * (i - 1), info.leftTexCoord + third * i,
                info.topTexCoord, info.bottomTexCoord)
        end
        local rawSpent = head and not forbidden(head) and head.Text and head.Text:GetText()
        local spent = (not UI.Secret(rawSpent) and rawSpent and tonumber(rawSpent)) or 0
        local dim = spent < 1
        if col.dim ~= dim then
            col.dim = dim
            col.art:SetDesaturated(dim)
            col.art:SetAlpha(dim and 0.22 or 0.5)
        end
    end
end

-- the school's own picture from the spellbook: the game leaves a tree head without one
local function schoolIcon(name)
    if UI.Secret(name) or not name then return nil end
    local cached = iconCache[name]
    if cached ~= nil then return cached or nil end
    if not (C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines) then return nil end
    local count = C_SpellBook.GetNumSpellBookSkillLines()
    if UI.Secret(count) or not count then return nil end
    for i = 1, count do
        local line = C_SpellBook.GetSpellBookSkillLineInfo(i)
        if line and not UI.Secret(line.name) and line.name and line.name == name then
            iconCache[name] = line.iconID or false
            return line.iconID
        end
    end
    iconCache[name] = false
    return nil
end

-- a tree's head: square picture, its name, the points spent large at the far end
local function treeHeads(talents)
    local pool = talents.treeHeaderPool
    if not (pool and pool.EnumerateActive) then return end
    for head in pool:EnumerateActive() do
        if not forbidden(head) then
            local ours = made[head]
            if not ours then
                local back = fill(head, "BORDER", 0, 0, 0, 0, 1)
                back:SetPoint("CENTER", head, "CENTER", -3, 2)
                back:SetSize(44, 44)
                local icon = mine(head:CreateTexture(nil, "ARTWORK"))
                icon:SetPoint("CENTER", back)
                icon:SetSize(40, 40)
                icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
                local points = mine(head:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge"))
                points:SetPoint("RIGHT", head, "LEFT", 290, 2)
                ours = { back = back, icon = icon, points = points }
                made[head] = ours
            end
            clear(head.MainRing)
            clear(head.TextBackground)
            clear(head.Divider)
            clear(head.Icon)
            clear(head.Text)
            local name = head.Name and head.Name:GetText()
            local texID = (not UI.Secret(name) and name and schoolIcon(name))
                or (head.Icon and head.Icon:GetTexture()) or 134400
            if ours.texID ~= texID then
                ours.texID = texID
                ours.icon:SetTexture(texID)
            end
            local rawSpent = head.Text and head.Text:GetText()
            local spent = (not UI.Secret(rawSpent) and rawSpent and tonumber(rawSpent)) or 0
            if ours.spent ~= spent then
                ours.spent = spent
                ours.icon:SetDesaturated(spent < 1)
                ours.points:SetText(spent)
                UI.Color(ours.points, spent > 0 and UI.Kit.GOLD_TEXT or STYLE.dim)
            end
            if head.Name then UI.Color(head.Name, UI.Kit.GOLD_TEXT) end
        end
    end
end

---------------------------------------------------------------------------
-- A talent: thin square frame, rank "2/5" on a dark strip at its foot
---------------------------------------------------------------------------
local LEARNABLE = { 0.45, 0.85, 0.4 }
local SHUT_EDGE = { 0.22, 0.21, 0.23 }
local OPEN_EDGE = { 0.5, 0.47, 0.42 }

local function frameAround(button, size)
    local ours = { edges = {} }
    local anchor = button.Icon
    local outline = fill(button, "BACKGROUND", 1, 0, 0, 0, 0.9)
    outline:SetPoint("TOPLEFT", anchor, -size - 1, size + 1)
    outline:SetPoint("BOTTOMRIGHT", anchor, size + 1, -size - 1)
    for i, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local edge = fill(button, "OVERLAY", 3, 1, 1, 1, 1)
        for _, point in ipairs(side) do
            local x = point:find("LEFT") and -size or size
            local y = point:find("TOP") and size or -size
            edge:SetPoint(point, anchor, point, x, y)
        end
        if i <= 2 then edge:SetHeight(size) else edge:SetWidth(size) end
        ours.edges[i] = edge
    end
    ours.strip = fill(button, "OVERLAY", 4, 0, 0, 0, 0.82)
    ours.strip:SetPoint("BOTTOMLEFT", anchor)
    ours.strip:SetPoint("BOTTOMRIGHT", anchor)
    ours.strip:SetHeight(12)
    ours.rank = mine(button:CreateFontString(nil, "OVERLAY"))
    ours.rank:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    ours.rank:SetPoint("CENTER", ours.strip, "CENTER", 0, 0)
    return ours
end

local function node(button)
    if forbidden(button) or not (button.Icon and button.StateBorder and button.GetNodeInfo) then return end
    local ours = made[button]
    if not ours then
        ours = frameAround(button, 2)
        made[button] = ours
    end
    clear(button.StateBorder)
    clear(button.Glow)
    clear(button.SpendText)
    for _, shadow in ipairs(button.spendTextShadows or {}) do clear(shadow) end

    local info = button:GetNodeInfo()
    local rank = info and (info.currentRank or info.ranksPurchased)
    local most = info and info.maxRanks
    if UI.Secret(rank) or not rank or type(rank) ~= "number" then rank = 0 end
    if UI.Secret(most) or not most or type(most) ~= "number" then most = 1 end
    -- the game greys the picture of what cannot be taken yet: we follow it
    local shut = button.Icon:IsDesaturated() and rank == 0
    if ours.lastRank == rank and ours.lastMost == most and ours.lastShut == shut then return end
    ours.lastRank, ours.lastMost, ours.lastShut = rank, most, shut

    local edge, words
    if rank >= most and rank > 0 then
        edge, words = UI.Kit.GOLD, UI.Kit.GOLD_TEXT
    elseif rank > 0 then
        edge, words = LEARNABLE, LEARNABLE
    elseif shut then
        edge = SHUT_EDGE
    else
        edge, words = OPEN_EDGE, LEARNABLE
    end
    for _, line in ipairs(ours.edges) do line:SetColorTexture(edge[1], edge[2], edge[3], 1) end
    ours.strip:SetShown(words ~= nil)
    ours.rank:SetShown(words ~= nil)
    if words then
        ours.rank:SetText(rank .. "/" .. most)
        ours.rank:SetTextColor(words[1], words[2], words[3])
    end
end

---------------------------------------------------------------------------
-- The rest: the two spec tabs and the points left
---------------------------------------------------------------------------
-- flat plates, the picked one with a gold line under it
local function specTabs(talents)
    local system = talents.TabSystem
    if forbidden(system) or not system.GetChildren then return end
    for _, tab in ipairs({ system:GetChildren() }) do
        if not forbidden(tab) and tab.LeftActive and tab.Text and tab.LeftActive.IsShown then
            local ours = made[tab]
            if not ours then
                local plate = fill(tab, "BACKGROUND", -2, 0.11, 0.105, 0.11, 1)
                plate:SetPoint("TOPLEFT", 2, -6)
                plate:SetPoint("BOTTOMRIGHT", -2, 2)
                local line = fill(tab, "BORDER", 0, 1, 1, 1, 1)
                line:SetPoint("BOTTOMLEFT", plate)
                line:SetPoint("BOTTOMRIGHT", plate)
                line:SetHeight(2)
                ours = { plate = plate, line = line }
                made[tab] = ours
            end
            for _, region in ipairs({ tab:GetRegions() }) do
                -- the game's art and the common dressing's own, whatever is not this plate
                if region.GetObjectType and region:GetObjectType() == "Texture" and region ~= ours.plate
                    and region ~= ours.line then
                    region:SetAlpha(0)
                end
            end
            local picked = tab.LeftActive:IsShown() and true or false
            if ours.picked ~= picked then
                ours.picked = picked
                local gold = UI.Kit.GOLD
                ours.line:SetColorTexture(gold[1], gold[2], gold[3], picked and 1 or 0.25)
                UI.Color(tab.Text, picked and UI.Kit.GOLD_TEXT or STYLE.dim)
            end
        end
    end
end

local function pointsLeft(talents)
    local display = talents.ClassCurrencyDisplay
    if forbidden(display) then return end
    clear(display.Border)
    if display.UnspentLabel then UI.Color(display.UnspentLabel, STYLE.text) end
    local amount = display.CurrentAmountContainer and display.CurrentAmountContainer.CurrencyAmount
    if amount then UI.Color(amount, UI.Kit.GOLD_TEXT) end
end

-- the game's gold dividers, stone inner frame and drifting smoke, by the atlas or file the game gave them
local PAINTED = { "talent-background", "talents-background", "talents-divider", "talents-inner-frame",
    "talents-animations" }

local function painted(region)
    local art = region.GetAtlas and region:GetAtlas()
    if type(art) ~= "string" or UI.Secret(art) then
        art = region.GetTexture and region:GetTexture()
    end
    if type(art) ~= "string" or UI.Secret(art) then return false end
    art = art:lower()
    for _, pattern in ipairs(PAINTED) do
        if art:find(pattern, 1, true) then return true end
    end
    return false
end

local function redraw(talents)
    if not talents:IsShown() then return end
    clear(talents.Background)
    for _, region in ipairs({ talents:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" and not OURS[region]
            and painted(region) then
            clear(region)
        end
    end
    columns(talents)
    treeHeads(talents)
    specTabs(talents)
    pointsLeft(talents)
    if talents.EnumerateAllTalentButtons then
        for button in talents:EnumerateAllTalentButtons() do node(button) end
    end
end

-- Skin.Frame already ticks every 0.2s (and during burst) while PlayerSpellsFrame is visible
local function dress(frame)
    if forbidden(frame) then return end
    local talents = frame.TalentsFrame
    if not (UI.Kit and not forbidden(talents) and talents:IsShown()) then return end
    redraw(talents)
end

UI.Module("skinchar", function()
    local cacheEvents = CreateFrame("Frame")
    cacheEvents:RegisterEvent("SPELLS_CHANGED")
    cacheEvents:SetScript("OnEvent", function()
        for k in pairs(iconCache) do iconCache[k] = nil end
    end)
    UI.Skin.Frame("PlayerSpellsFrame", dress)
end)
