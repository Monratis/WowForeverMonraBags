-- New look: Trainer, what the common dressing (MonraUI/Skin.lua) does not reach.
-- The skill rows and the category headers of the list, the rank bar, the money strip and the Train button. Only the art
-- and the lettering colour change: the game still fills, selects and trains. No script is set on the game's frames and
-- no field is written on them; what we make is kept in `made`.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin
local OURS = Skin.Ours

local made = setmetatable({}, { __mode = "k" }) -- game region or frame -> what we made for it

local function forbidden(obj)
    return not obj or (obj.IsForbidden and obj:IsForbidden())
end

local function clear(region)
    if region and region.SetAlpha and not OURS[region] then region:SetAlpha(0) end
end

local function isType(object, kind)
    return type(object) == "table" and object.GetObjectType and object:GetObjectType() == kind
end

-- the game writes its red and grey words into the names and requirements: grey (unavailable) takes the theme's dim
-- colour, red (not met) the theme's bad colour, which reads on our panels where the game's pure red does not
local RED, GREY = "|cffff0000", "|cff808080"

local function hex(color)
    return string.format("|cff%02x%02x%02x", math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5),
        math.floor(color[3] * 255 + 0.5))
end

local function recolourWords(text)
    local words = text:GetText()
    if UI.Secret(words) or not words then return end
    if words:find(RED, 1, true) or words:find(GREY, 1, true) then
        local bad = hex(STYLE.bad or { 1, 0.38, 0.32 })
        local fixed = words:gsub("|cff808080(.-)|r", "%1"):gsub("|cffff0000", function() return bad end)
        text:SetText(fixed)
    end
end

-- a flat row with a thin line, the game's own selection and hover kept visible on it
local function plateRow(row, color, inset)
    local frame = Skin.Plate(row, color, nil, inset)
    local state = made[row]
    if not state then
        state = {}
        made[row] = state
        local hover = row.GetHighlightTexture and row:GetHighlightTexture()
        if hover then
            hover:SetColorTexture(1, 1, 1, 0.07)
            hover:ClearAllPoints()
            hover:SetAllPoints(frame.bg)
        end
    end
    return frame, state
end

-- inside our trainer window the list is as light as the panel beside it: no boxes, a thin line under each row
local function inOurs()
    local ours = _G.MonraTrainerFrame
    return ours and UI.TrainerDock.Docked(ours) or false
end

local function lighten(panel, state, row, box)
    local flat = inOurs()
    panel:SetAlpha(flat and box or 1)
    if not state.rule then
        state.rule = row:CreateTexture(nil, "BORDER")
        state.rule:SetColorTexture(1, 1, 1, 0.08)
        state.rule:SetHeight(1)
        state.rule:SetPoint("BOTTOMLEFT", 8, 0)
        state.rule:SetPoint("BOTTOMRIGHT", -8, 0)
    end
    state.rule:SetShown(flat)
    return flat
end

-- a skill row: its picture and name are the game's, the picked one gets a bright bar and a lighter panel
local function skillRow(row)
    -- the game's red-brown row picture goes; the dimming of an unavailable row stays (its own, multiplied on our panel)
    clear(row.GetNormalTexture and row:GetNormalTexture())
    clear(row.background)
    local band = UI.Skin.Band(row, 2)

    local panel, state = plateRow(row, STYLE.panel, 2)
    local picked = row.selectedTex and row.selectedTex:IsShown() and true or false
    if state.picked ~= picked then
        state.picked = picked
        UI.Paint(panel.bg, picked and STYLE.panelHi or STYLE.panel)
        for _, edge in ipairs(panel.edges) do UI.Paint(edge, picked and STYLE.trim or STYLE.border, picked and 1 or nil) end
    end
    clear(row.selectedTex) -- the game's lit picture of the pick: our bar and panel say it instead
    if not state.mark then
        state.mark = row:CreateTexture(nil, "OVERLAY")
        state.mark:SetPoint("TOPLEFT", panel.bg, "TOPLEFT", 0, 0)
        state.mark:SetPoint("BOTTOMLEFT", panel.bg, "BOTTOMLEFT", 0, 0)
        state.mark:SetWidth(3)
    end
    UI.Paint(state.mark, STYLE.accent)
    state.mark:SetShown(picked)

    -- only the picked row keeps a box there; the grey sheet over an unavailable one would be a box too
    local flat = lighten(panel, state, row, picked and 0.5 or 0)
    if row.disabledBG then row.disabledBG:SetAlpha(flat and 0 or 1) end
    if band then band:SetShown(not flat) end

    -- TODO(pad): Verify in-game why a selected skill row in the 2nd slot (e.g. Challenging Roar) lost its icon.
    -- Defensive restore until we have the runtime dump: keep row.icon visible and refill from service info if empty.
    local icon = row.icon
    if icon and not forbidden(icon) and isType(icon, "Texture") and not OURS[icon] then
        local tex = icon.GetTexture and icon:GetTexture()
        if not UI.Secret(tex) and (not tex or tex == "") then
            local id = row.GetID and row:GetID()
            if not UI.Secret(id) and id and id > 0 and GetTrainerServiceInfo then
                local _, _, serviceIcon = GetTrainerServiceInfo(id)
                if not UI.Secret(serviceIcon) and serviceIcon then
                    icon:SetTexture(serviceIcon)
                end
            end
        end
        local alpha = icon.GetAlpha and icon:GetAlpha()
        if not UI.Secret(alpha) and alpha and alpha < 0.01 then icon:SetAlpha(1) end
        if icon.IsShown and not icon:IsShown() then icon:Show() end
    end

    local unavailable = row.disabledBG and row.disabledBG:IsShown() and true or false
    if row.name then
        recolourWords(row.name)
        UI.Color(row.name, unavailable and STYLE.dim or STYLE.text)
    end
    if row.subText then
        recolourWords(row.subText)
        UI.Color(row.subText, STYLE.dim)
    end
    if row.nameSubText then UI.Color(row.nameSubText, STYLE.dim) end
    if row.alternateCost then recolourWords(row.alternateCost) end
end

-- a category header: a bar, the gold name and the arrow in the theme's colour
local function categoryRow(row)
    clear(row.LeftPiece) clear(row.CenterPiece) clear(row.RightPiece)
    local panel, state = plateRow(row, STYLE.bar, 2)
    lighten(panel, state, row, 0)
    if row.Label then
        UI.Color(row.Label, STYLE.heading)
        UI.Skin.Heading(row, row.Label)
    end
    if row.CollapseIcon then UI.Tint(row.CollapseIcon, STYLE.heading) end
end

-- the list: its rows are the children of the scroll target
local function rows(list)
    if forbidden(list) then return end
    for _, child in ipairs({ list:GetChildren() }) do
        if not forbidden(child) then
            if child.buttonContext == "ButtonContext_TrainerUISkill" then
                skillRow(child)
            elseif child.buttonContext == "ButtonContext_TrainerUICategory" then
                categoryRow(child)
            end
        end
    end
end

-- the rank bar: the game's blue bar and its guild-frame edges become one flat bar on a plate
local function rankBar(bar)
    if forbidden(bar) then return end
    local fill = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    for _, region in ipairs({ bar:GetRegions() }) do
        if isType(region, "Texture") and region ~= fill then clear(region) end
    end
    if not made[bar] then
        made[bar] = true
        bar:SetStatusBarTexture(UI.WHITE)
        UI.Skin.Plate(bar, STYLE.field)
    end
    fill = bar:GetStatusBarTexture()
    -- a deep fill, so the count laid over it reads
    if fill then UI.Paint(fill, STYLE.accent, 0.4) end
    if bar.rankText then
        UI.Color(bar.rankText, STYLE.text)
        bar.rankText:SetShadowColor(0, 0, 0, 1)
    end
end

-- the Train button: lit while there is something to train, its lettering dim while not
local function trainButton(b)
    if forbidden(b) or not isType(b, "Button") then return end
    local state = made[b]
    if not state then
        state = {}
        made[b] = state
    end
    Skin.Button(b)
    local frame = Skin.Plate(b, STYLE.panel, nil, nil, STYLE.trim, 0.55)
    local on = b:IsEnabled() and true or false
    -- Skin.Button(b) wipes frame.edges every pass, so repaint them unconditionally
    for _, edge in ipairs(frame.edges) do UI.Paint(edge, on and STYLE.trim or STYLE.border, on and 1 or nil) end
    if state.on ~= on then
        state.on = on
    end
    local text = b.GetFontString and b:GetFontString()
    if text then UI.Color(text, on and STYLE.heading or STYLE.dim) end
end

local function trainer(frame)
    if forbidden(frame) then return end
    clear(frame.BG)
    clear(_G.ClassTrainerFrameMoneyBg)
    -- the money strip: a plate behind the coins
    if frame.money and not forbidden(frame.money) then Skin.Plate(frame.money, STYLE.field, nil, -6, STYLE.border, 0.6) end
    rankBar(_G.ClassTrainerStatusBar)
    local list = frame.ScrollBox and frame.ScrollBox.ScrollTarget
    if list then rows(list) end
    local step = frame.skillStepButton
    if step and not forbidden(step) and step:IsShown() then skillRow(step) end
    trainButton(frame.TrainButton or _G.ClassTrainerTrainButton)
end

-- the common dressing of this window is Trade.lua's Skin.Window (same group); this only adds the parts above
UI.Module("skintrade", function()
    UI.Skin.Frame("ClassTrainerFrame", trainer)
end)
