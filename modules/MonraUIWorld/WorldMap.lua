-- New look: WorldMap, what the common dressing (MonraUI/Skin.lua) does not reach.
-- The map picture itself is not touched. Round it: the red home button, the dropdowns and the square buttons over and
-- beside the map become flat panels, and the quest log beside the map loses its brown page and ornate frame.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin

local made = setmetatable({}, { __mode = "k" }) -- game frame -> what we made for it

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

-- a flat panel on a game button: its own art goes (every look, the game may put it back), our panel and the game's
-- hover wash stay. With `icons` the button's pictures stay instead (a dropdown's arrow, a collapse arrow): greyed and
-- in the theme's text colour.
local function flat(button, color, alpha, inset, line, lineAlpha, icons)
    if not button then return end
    local ours = Skin.Plate(button, color, alpha, inset, line, lineAlpha)
    local keep = { [ours.bg] = true }
    for _, edge in ipairs(ours.edges) do keep[edge] = true end
    local hover = button.GetHighlightTexture and button:GetHighlightTexture()
    if hover then
        keep[hover] = true
        if not made[hover] then
            made[hover] = true
            hover:SetColorTexture(1, 1, 1, 0.08)
            hover:ClearAllPoints()
            hover:SetAllPoints(ours.bg)
        end
    end
    for _, region in ipairs({ button:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" and not keep[region] and not MonraUI.UI.Skin.Ours[region] then
            if icons then
                keep[region] = true
                region:SetDesaturated(true)
                UI.Tint(region, STYLE.text, 1)
            else
                clear(region)
            end
        end
    end
end

-- the quest log's page: the game's brown ground is hidden and a flat ground of the theme goes behind the rows, with a
-- line where it meets the map
local function logPage(log)
    local page = made[log]
    if not page then
        page = {}
        made[log] = page
        page.bg = log:CreateTexture(nil, "BACKGROUND", nil, -8)
        page.bg:SetAllPoints()
        UI.Paint(page.bg, STYLE.bg)
        page.line = log:CreateTexture(nil, "BACKGROUND", nil, -7)
        page.line:SetPoint("TOPLEFT")
        page.line:SetPoint("BOTTOMLEFT")
        page.line:SetWidth(1)
        UI.Paint(page.line, STYLE.border)
    end
end

-- the bar above the map: the red home button and the square ones beside it
local function bar(map)
    local nav = map.NavBar
    if not nav then return end
    flat(nav.home or _G.WorldMapFrameHomeButton, STYLE.panel, nil, nil, STYLE.trim, 0.55)
    for _, child in ipairs({ nav:GetChildren() }) do
        if child.GetObjectType and child:GetObjectType() == "Button" then
            flat(child, STYLE.panel, nil, nil, STYLE.trim, 0.55)
        end
    end
    for _, region in ipairs({ nav:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" then clear(region) end
    end
end

-- The buttons on the map's frame and over the map (not its picture): the red expand button, the quest log's
-- collapse arrow, the dropdowns and the square buttons beside the map. Found by their art, once; each is then made
-- flat, its icon greyed in the theme's text colour.
local SIGNS = { "redbutton-expand", "questcollapse-hide", "common-dropdown", "squarebutton" }

local function artOf(region)
    local name = region.GetAtlas and region:GetAtlas()
    if type(name) ~= "string" then name = region.GetTexture and region:GetTexture() end
    return type(name) == "string" and name:lower() or ""
end

-- the buttons whose art (their normal texture, or a texture the game drew on them) is one of SIGNS
local function findButtons(frame, depth, out)
    for _, child in ipairs({ frame:GetChildren() }) do
        if child.GetObjectType and child:GetObjectType() == "Button" then
            local arts = { child.GetNormalTexture and child:GetNormalTexture() or nil }
            for _, region in ipairs({ child:GetRegions() }) do
                if region.GetObjectType and region:GetObjectType() == "Texture" then arts[#arts + 1] = region end
            end
            for _, art in ipairs(arts) do
                local name = artOf(art)
                for _, sign in ipairs(SIGNS) do
                    if name:find(sign, 1, true) then
                        out[#out + 1] = { button = child, sign = sign }
                        break
                    end
                end
            end
        end
        if depth > 0 then findButtons(child, depth - 1, out) end
    end
    return out
end

local function corners(map)
    local state = made[map]
    if not state then
        local found = findButtons(map, 3, {})
        if #found > 0 then
            state = { found = found }
            made[map] = state
        end
    end
    for _, item in ipairs(state and state.found or {}) do
        local b = item.button
        if item.sign == "redbutton-expand" then
            -- a red square with an arrow: flat, with a plus in the theme's text colour
            flat(b, STYLE.panel, nil, nil, STYLE.trim, 0.55)
            local sign = made[b] or UI.Font(b, 14, "CENTER")
            made[b] = sign
            sign:ClearAllPoints()
            sign:SetPoint("CENTER", b, "CENTER", 0, 0)
            sign:SetText("+")
            UI.Color(sign, STYLE.text)
        else
            flat(b, STYLE.panel, nil, nil, STYLE.trim, 0.55, true)
        end
    end
end

local function dress(map)
    -- the common dressing has the map's frame; this adds what sits in it
    if not map or not map:IsShown() then return end
    bar(map)
    corners(map)
    local log = _G.QuestMapFrame
    if log and log:IsShown() then
        logPage(log)
        Skin.Walk(log, {
            ink = true,
            hide = { "questlog-main-background", "questlog-frame", "questbg" },
        }, 1)
    end
end

UI.Module("skinworld", function()
    UI.Skin.Frame("WorldMapFrame", dress)
end)
