-- New look: the death recap. The game's window, its close buttons and its place stay; its rows give way to ours: the
-- killing blow large, and before it every hit with a bar of the health it left (green) and took (red).
local UI = MonraUI.UI
local Skin, P = UI.Skin, UI.Painted

local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"
local ROW, BAR_WIDTH = 40, 282
local RED = { 0.93, 0.36, 0.30 }

local view -- our own parts, made on the first look

-- a number the game lets us read, else nil
local function known(value)
    if UI.Secret(value) then return nil end
    return value
end

local function texture(parent, x, y, width, height, layer, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetPoint("TOPLEFT", x, -y)
    t:SetSize(width, height)
    return t
end

local function words(parent, x, y, width, size, color, head, justify)
    local t = P.words(parent, size, color, head, justify)
    t:SetPoint("TOPLEFT", x, -y)
    t:SetWidth(width)
    return t
end

-- what the game shows for a hit: the same names and pictures as its own rows
local function describe(event)
    local name, id, file = event.spellName, event.spellId, nil
    if event.event == "SWING_DAMAGE" then
        name, id = _G.ACTION_SWING, Constants.DeathRecapConsts.SWING_DAMAGE_SPELL_ID
    elseif event.event == "ENVIRONMENTAL_DAMAGE" then
        local kind = tostring(event.environmentalType):upper()
        name, id = _G["ACTION_ENVIRONMENTAL_DAMAGE_" .. kind], nil
        local icons = { DROWNING = "spell_shadow_demonbreath", FALLING = "ability_rogue_quickrecovery",
            FIRE = "spell_fire_fire", LAVA = "spell_fire_fire", SLIME = "inv_misc_slime_01" }
        file = "Interface\\Icons\\" .. (icons[kind] or "ability_creature_cursed_05")
    end
    if not file and id then file = C_Spell.GetSpellTexture(id) end
    -- a blow the game has no name for still gets its row
    if not UI.Secret(name) and not name then name = _G.UNKNOWN or "Unknown" end
    local caster = nil
    if not event.hideCaster then caster = event.sourceName or _G.COMBATLOG_UNKNOWN_UNIT end
    return name, caster, file, id
end

local function showTip(row)
    local hit = row.hit
    if not hit then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(hit.name, 1, 1, 1)
    if hit.amount then GameTooltip:AddLine("-" .. BreakUpLargeNumbers(hit.amount), RED[1], RED[2], RED[3]) end
    for _, part in ipairs(hit.parts) do GameTooltip:AddLine(part, 0.8, 0.8, 0.8) end
    if hit.share then GameTooltip:AddLine(("Health before the hit: %d%%"):format(math.floor(hit.share * 100 + 0.5)), 0.8, 0.8, 0.8) end
    GameTooltip:Show()
end

local function newRow(panel, x, y, width, height)
    local row = CreateFrame("Frame", nil, panel)
    row:SetPoint("TOPLEFT", x, -y)
    row:SetSize(width, height)
    row:EnableMouse(true)
    row:SetScript("OnEnter", showTip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function killerBlock(panel)
    local row = newRow(panel, 10, 32, 390, 58)
    local stroke = texture(row, 0, -4, 390, 66, "BACKGROUND")
    stroke:SetTexture(MEDIA .. "brush.tga")
    stroke:SetVertexColor(0.55, 0.10, 0.08, 0.8)
    row.icon = texture(row, 16, 8, 42, 42, "ARTWORK")
    row.name = words(row, 70, 8, 208, 18, P.CREAM, true)
    row.caster = words(row, 70, 33, 208, 12, P.TEXT)
    row.amount = words(row, 280, 16, 96, 24, { 1, 0.45, 0.38 }, true, "RIGHT")
    return row
end

local function hitRow(panel, index)
    local row = newRow(panel, 14, 116 + (index - 1) * ROW, 382, ROW)
    row.time = words(row, 0, 13, 44, 11, P.MUTED, false, "RIGHT")
    row.icon = texture(row, 52, 6, 28, 28, "ARTWORK")
    row.name = words(row, 90, 6, 122, 13, P.TEXT)
    row.caster = words(row, 216, 7, 100, 11, P.MUTED)
    row.amount = words(row, 316, 6, 56, 13, RED, false, "RIGHT")
    row.track = texture(row, 90, 25, BAR_WIDTH, 6, "BACKGROUND")
    row.track:SetColorTexture(0, 0, 0, 0.55)
    row.left = texture(row, 90, 25, 1, 6, "ARTWORK")
    row.left:SetTexture(MEDIA .. "bar.tga")
    row.left:SetVertexColor(0.25, 0.62, 0.24, 1)
    row.lost = texture(row, 90, 25, 1, 6, "ARTWORK")
    row.lost:SetTexture(MEDIA .. "bar.tga")
    row.lost:SetVertexColor(0.75, 0.18, 0.12, 1)
    return row
end

local function build(frame)
    view = { hits = {} }
    local canvas = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    canvas:SetTexture(MEDIA .. "canvas.tga")
    canvas:SetPoint("TOPLEFT", 0, 40)
    canvas:SetPoint("BOTTOMRIGHT")
    view.title = frame:CreateFontString(nil, "OVERLAY")
    P.face(view.title, 24, true)
    view.title:SetPoint("TOPLEFT", 18, 28)
    view.title:SetTextColor(0.91, 0.91, 0.93)
    view.title:SetText(frame.Title:GetText())
    view.ours = { [canvas] = true, [view.title] = true }

    local panel = CreateFrame("Frame", nil, frame)
    panel:SetPoint("TOPLEFT")
    panel:SetPoint("BOTTOMRIGHT", 0, 44)
    panel:SetFrameLevel(frame:GetFrameLevel() + 10)
    view.panel = panel
    view.killer = killerBlock(panel)
    view.before = words(panel, 24, 98, 100, 12, P.GOLD, true)
    view.before:SetText("Before that")
    view.rule = texture(panel, 110, 105, 280, 1, "BORDER")
    view.rule:SetColorTexture(1, 1, 1, 0.2)
    for i = 1, 4 do view.hits[i] = hitRow(panel, i) end
end

-- one hit as plain facts; what the game keeps secret is left out
local function read(event, maxHealth, deathTime)
    local name, caster, file = describe(event)
    local amount, health, stamp = known(event.amount), known(event.currentHP), known(event.timestamp)
    local hit = { name = name, caster = caster, file = file, amount = amount, parts = {} }
    if health and maxHealth and maxHealth > 0 then
        hit.share = math.max(0, math.min(1, health / maxHealth))
        hit.taken = amount and math.max(0, math.min(hit.share, amount / maxHealth)) or 0
    end
    if stamp and deathTime then hit.ago = deathTime - stamp end
    for _, kind in ipairs({ { "overkill", "OVERKILLING" }, { "absorbed", "ABSORB" }, { "resisted", "RESIST" },
        { "blocked", "BLOCK" } }) do
        local value, pattern = known(event[kind[1]]), _G["TEXT_MODE_A_STRING_RESULT_" .. kind[2]]
        if value and value > 0 and pattern then hit.parts[#hit.parts + 1] = pattern:format(value) end
    end
    return hit
end

local function fill(row, hit)
    row.hit = hit
    row:SetShown(hit ~= nil)
    if not hit then return end
    row.icon:SetTexture(hit.file)
    -- (the first is the blow that killed; SetFormattedText takes a name the game keeps secret)
    if row.track then row.name:SetText(hit.name) else row.name:SetFormattedText("Killed by %s", hit.name) end
    row.caster:SetText(hit.caster or "")
    row.amount:SetText(hit.amount and ("-" .. BreakUpLargeNumbers(hit.amount)) or "")
    if not row.track then return end
    row.time:SetText(hit.ago and ("%.1f s"):format(hit.ago) or "")
    local share, taken = hit.share, hit.taken
    row.track:SetShown(share ~= nil)
    local left = share and (share - taken) or 0
    row.left:SetShown(left > 0)
    row.left:SetWidth(math.max(1, left * BAR_WIDTH))
    row.lost:SetShown((taken or 0) > 0)
    row.lost:SetWidth(math.max(1, (taken or 0) * BAR_WIDTH))
    row.lost:ClearAllPoints()
    row.lost:SetPoint("TOPLEFT", 90 + left * BAR_WIDTH, -25)
end

local function refresh(recapID)
    local events = recapID and C_DeathRecap.GetRecapEvents(recapID) or {}
    local maxHealth = recapID and known(C_DeathRecap.GetRecapMaxHealth(recapID))
    local deathTime
    for _, event in ipairs(events) do
        local stamp = known(event.timestamp)
        if stamp and (not deathTime or stamp > deathTime) then deathTime = stamp end
    end
    local hits = {}
    for i, event in ipairs(events) do hits[i] = read(event, maxHealth, deathTime) end
    view.panel:SetShown(#hits > 0)
    fill(view.killer, hits[1])
    view.before:SetShown(#hits > 1)
    view.rule:SetShown(#hits > 1)
    for i, row in ipairs(view.hits) do fill(row, hits[i + 1]) end
end

local function dress(frame)
    if not view then build(frame) end
    -- the game's red border, title and line go; its words for "nothing to show" stay
    for _, region in ipairs({ frame:GetRegions() }) do
        if not view.ours[region] and region ~= frame.Unavailable then region:SetAlpha(0) end
    end
    frame.ScrollBox:SetAlpha(0)
    frame.ScrollBar:SetAlpha(0)
    Skin.Close(frame.CloseXButton)
    frame.CloseXButton:ClearAllPoints()
    frame.CloseXButton:SetPoint("TOPRIGHT", -4, 34)
    Skin.Primary[frame.CloseButton] = true
    Skin.Button(frame.CloseButton, "gold")
    local recapID = frame:GetRecapID()
    if view.recapID ~= recapID then
        view.recapID = recapID
        refresh(recapID)
    end
end

UI.Module("skinsystem", function()
    Skin.Frame("DeathRecapFrame", dress)
end)
