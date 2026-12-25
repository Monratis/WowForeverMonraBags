-- New look: the character sheet (CharacterFrame): the slots, the model, the stats and the side tabs. The common
-- dressing (MonraUI/Skin.lua) takes the stone and parchment; this makes the rest flat. Art only: nothing is moved and
-- no script or field is set on the game's frames.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin
local OURS = Skin.Ours

local made = setmetatable({}, { __mode = "k" }) -- game frame -> what we made for it

local function forbidden(obj)
    return not obj or (obj.IsForbidden and obj:IsForbidden())
end

local function clear(region)
    if region and not forbidden(region) and region.SetAlpha and not OURS[region] then region:SetAlpha(0) end
end

-- a texture whose atlas name holds one of the words goes (the game's own frame pieces)
local function clearAtlas(frame, words)
    if forbidden(frame) or not frame.GetRegions then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        local art = not forbidden(region) and region.GetAtlas and region:GetAtlas()
        if type(art) == "string" and not UI.Secret(art) then
            art = art:lower()
            for _, word in ipairs(words) do
                if art:find(word, 1, true) then clear(region) break end
            end
        end
    end
end

-- the one-pixel line round a flat plate: the theme's line, or the trim when the thing is picked
local function outline(state, picked)
    if state.picked == picked then return end
    state.picked = picked
    for _, edge in ipairs(state.plate.edges) do UI.Paint(edge, picked and STYLE.trim or STYLE.border) end
end

---------------------------------------------------------------------------
-- The equipment slots: the gear ring and its frame go, each slot is a flat square. The quality border stays as the
-- game draws it, and the highlight that marks the focused slot is left alone.
---------------------------------------------------------------------------
local SLOTS = { "CharacterHeadSlot", "CharacterNeckSlot", "CharacterShoulderSlot", "CharacterBackSlot",
    "CharacterChestSlot", "CharacterShirtSlot", "CharacterTabardSlot", "CharacterWristSlot", "CharacterHandsSlot",
    "CharacterWaistSlot", "CharacterLegsSlot", "CharacterFeetSlot", "CharacterFinger0Slot", "CharacterFinger1Slot",
    "CharacterTrinket0Slot", "CharacterTrinket1Slot", "CharacterMainHandSlot", "CharacterSecondaryHandSlot",
    "CharacterRangedSlot", "CharacterAmmoSlot" }

local function slots()
    for _, name in ipairs(SLOTS) do
        local slot = _G[name]
        if not forbidden(slot) and slot.GetNormalTexture then
            clear(slot:GetNormalTexture())
            if not made[slot] then
                if not forbidden(slot.BorderFrame) and slot.BorderFrame.GetRegions then
                    for _, region in ipairs({ slot.BorderFrame:GetRegions() }) do clear(region) end
                end
                made[slot] = Skin.Plate(slot, STYLE.field, 1, 0, STYLE.border, 0.9)
            end
        end
    end
end

---------------------------------------------------------------------------
-- The model: its backdrop pictures go; behind the figure stands the character's side - its colour rising from the
-- floor and its crest, large.
---------------------------------------------------------------------------
local function banner(scene)
    local art = made[scene]
    if not art then
        Skin.Plate(scene, STYLE.field, 1, 0, STYLE.trim, 0.35)
        art = { glow = scene:CreateTexture(nil, "BACKGROUND", nil, -6),
            paint = Skin.Paint(scene, -5, 1, 1, 1, 0), crest = scene:CreateTexture(nil, "BACKGROUND", nil, -4) }
        made[scene] = art
        Skin.Ours[art.glow], Skin.Ours[art.crest] = true, true
        art.glow:SetTexture(UI.WHITE)
        art.glow:SetPoint("TOPLEFT", 1, -1)
        art.glow:SetPoint("BOTTOMRIGHT", -1, 1)
        art.crest:SetPoint("CENTER", 0, 12)
    end
    local side = Skin.Side()
    local width = scene:GetWidth()
    if not width or UI.Secret(width) or type(width) ~= "number" then width = 0 end
    if art.side == side and art.width == width then return end
    art.side, art.width = side, width
    art.paint:SetShown(side and true or false)
    art.glow:SetShown(side and true or false)
    art.crest:SetShown(side and true or false)
    if not side then return end
    art.glow:SetGradient("VERTICAL", CreateColor(side.r, side.g, side.b, 0.55), CreateColor(side.r, side.g, side.b, 0.08))
    -- the strokes in the side's colour, lighter than the ground they lie on
    art.paint:SetVertexColor(side.r * 1.6 + 0.12, side.g * 1.6 + 0.10, side.b * 1.6 + 0.08, 0.45)
    art.crest:SetTexture(side.crest)
    local size = math.max(160, math.min(260, width * 0.8))
    art.crest:SetSize(size, size)
    art.crest:SetAlpha(0.6)
end

local function model()
    local scene = _G.PaperDollFrame and _G.PaperDollFrame.CharacterModelScene
    if not scene then return end
    for _, key in ipairs({ "BackgroundTopLeft", "BackgroundTopRight", "BackgroundBotLeft", "BackgroundBotRight",
        "BackgroundOverlay" }) do
        clear(scene[key])
    end
    banner(scene)
end

-- the level and class under the name: the rock picture goes, and the title bar's colour carries on down to the model,
-- so the name and the line under it are one heading
local function strip()
    local host = _G.PaperDollFrame and _G.PaperDollFrame.TopBackgroundStripHost
    if not host then return end
    clear(host.TopBackgroundStrip)
    clear(host.TopBackgroundStripBottomEdge)
    if not made[host] then
        local t = host:CreateTexture(nil, "BACKGROUND", nil, -6)
        made[host] = t
        Skin.Ours[t] = true
        t:SetPoint("TOPLEFT", 0, 2)
        t:SetPoint("BOTTOMRIGHT")
        UI.Paint(t, STYLE.bar, 1)
    end
end

-- the stone bar behind that heading is an unnamed frame of the page: its pictures (the stone, file 374155, and the
-- streaks over it) and any plate the common skin gave it go
local function bar()
    local page = _G.PaperDollFrame
    if forbidden(page) or not page.GetChildren then return end
    local found = made[page]
    if found then
        for _, region in ipairs(found) do clear(region) end
        return
    end
    for _, child in ipairs({ page:GetChildren() }) do
        if not forbidden(child) then
            local regions, stone = { child:GetRegions() }, false
            for _, region in ipairs(regions) do
                if not forbidden(region) and region:GetObjectType() == "Texture" then
                    local t = region:GetTexture()
                    if not UI.Secret(t) and tostring(t) == "374155" then stone = true end
                end
            end
            if stone then
                local list = {}
                for _, region in ipairs(regions) do
                    if not forbidden(region) and region:GetObjectType() == "Texture" then
                        list[#list + 1] = region
                        region:SetAlpha(0)
                    end
                end
                made[page] = list
                return
            end
        end
    end
end

-- the right pane (the stats) and its list: the stone and the class picture behind them go, a flat panel stays
local function pane()
    local host = _G.CharacterFrameRightPaneHost
    local box = _G.CharacterStatsPaneScrollBox
    for _, frame in ipairs({ host, box }) do
        if not forbidden(frame) and frame.GetRegions then
            local list = made[frame]
            if not list or type(list) ~= "table" or not list.tex then
                local texList = {}
                for _, region in ipairs({ frame:GetRegions() }) do
                    if not forbidden(region) and region.GetObjectType and region:GetObjectType() == "Texture"
                        and not OURS[region] then
                        texList[#texList + 1] = region
                    end
                end
                if frame == host then
                    if not made[host] then
                        made[host] = Skin.Plate(host, STYLE.field, 1, 0, STYLE.border, 0.5)
                        Skin.Paint(host, -6, 0.75, 0.70, 0.62, 0.10)
                    end
                    made[host].tex = texList
                else
                    made[box] = { tex = texList }
                end
                list = made[frame]
            end
            for _, region in ipairs(list.tex) do clear(region) end
        end
    end
    clear(box and box.ClassBackground)
end

---------------------------------------------------------------------------
-- The stats: section names in the heading gold on a brush stroke, every stat on a fading bar.
---------------------------------------------------------------------------
local function stats()
    local box = _G.CharacterStatsPaneScrollBox
    if forbidden(box) or not box:IsShown() or not box.GetChildren then return end
    -- the rows are the box's own children or those of its list: looked for two levels down
    local function rows(frame, depth)
        for _, row in ipairs({ frame:GetChildren() }) do
            if not forbidden(row) then
                if row.Title and row.Title.GetObjectType then
                    UI.Color(row.Title, STYLE.heading)
                    Skin.Heading(row)
                end
                if row.Label and row.Label.GetObjectType then
                    UI.Color(row.Label, STYLE.muted or STYLE.dim)
                    Skin.Band(row, 6)
                end
                if depth > 0 then rows(row, depth - 1) end
            end
        end
    end
    rows(box, 2)
end

---------------------------------------------------------------------------
-- The side tabs down the right edge (the six pages): flat, the picked one with the trim line round it.
---------------------------------------------------------------------------
local function modeTabs()
    for i = 1, 6 do
        local tab = _G["CharacterFrameModeTab" .. i]
        if tab and tab.SelectedTexture then Skin.SideTab(tab) end
    end
end

-- the three or four buttons at the top of the right pane (stats, enhancements, ...): the game's gold frame goes
local function sidebar()
    for i = 1, 4 do
        local tab = _G["PaperDollSidebarTab" .. i]
        if tab then
            clearAtlas(tab, { "ui-character-info-stattab" })
            if tab.GetCheckedTexture then clear(tab:GetCheckedTexture()) end
            local state = made[tab]
            if not state then
                state = { plate = Skin.Plate(tab, STYLE.panel, 1, 2, STYLE.border, 0.9) }
                made[tab] = state
            end
            outline(state, tab.GetChecked and tab:GetChecked() and true or false)
        end
    end
end

---------------------------------------------------------------------------
-- The skills page: the selected skill's row is the game's pale bar, with white lettering on it. It is tinted to the
-- theme's grey so the lettering reads; the game still shows which row is selected (its own frame and opacity).
---------------------------------------------------------------------------
local function skillRows(frame, depth)
    for _, child in ipairs({ frame:GetChildren() }) do
        if not forbidden(child) then
            local highlight = child.Content and child.Content.BackgroundHighlight
            if highlight then
                for _, key in ipairs({ "Left", "Middle", "Right" }) do
                    if highlight[key] then UI.Tint(highlight[key], STYLE.edge, 1) end
                end
            end
            if depth > 0 then skillRows(child, depth - 1) end
        end
    end
end

local function skills()
    local page = _G.SkillsFrame
    if not forbidden(page) and page:IsShown() and page.GetChildren then skillRows(page, 3) end
end

local function dress(frame)
    if forbidden(frame) or not frame:IsShown() then return end
    model()
    slots()
    strip()
    bar()
    pane()
    stats()
    modeTabs()
    sidebar()
    skills()
end

UI.Module("skinchar", function()
    UI.Skin.Frame("CharacterFrame", dress)
end)
