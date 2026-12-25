-- New look: Talents, what the common dressing (MonraUI/Skin.lua) does not reach.
local UI = MonraUI.UI
local STYLE = UI.STYLE

-- The three trees are drawn over the game's painted spec art (ClassBackground) and a backdrop of its own (Background).
-- Both go; the window's flat plate shows round the trees, and three flat columns take the place of the pictures.
local made = setmetatable({}, { __mode = "k" }) -- the game's frame -> what we made for it

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

local function columns(talents)
    local ours = made[talents]
    if not ours then
        ours = { cols = {}, lines = {} }
        made[talents] = ours
        for i = 1, 3 do
            ours.cols[i] = talents:CreateTexture(nil, "BACKGROUND", nil, -7)
            UI.Paint(ours.cols[i], STYLE.panel, 0.5)
        end
        for i = 1, 2 do
            ours.lines[i] = talents:CreateTexture(nil, "BACKGROUND", nil, -6)
            UI.Paint(ours.lines[i], STYLE.border, 0.8)
        end
    end
    local w, h = talents:GetWidth() or 0, talents:GetHeight() or 0
    if w <= 0 or h <= 0 or (ours.w == w and ours.h == h) then return end
    ours.w, ours.h = w, h
    local gap = 6
    for i = 1, 3 do
        local col = ours.cols[i]
        col:ClearAllPoints()
        col:SetPoint("TOPLEFT", talents, "TOPLEFT", (i - 1) * w / 3 + gap, 0)
        col:SetPoint("BOTTOMRIGHT", talents, "TOPLEFT", i * w / 3 - gap, -h)
    end
    for i = 1, 2 do
        local line = ours.lines[i]
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", talents, "TOPLEFT", i * w / 3, 0)
        line:SetPoint("BOTTOMLEFT", talents, "TOPLEFT", i * w / 3, -h)
        line:SetWidth(1)
    end
end

-- the painted spec art, its fog, the gold dividers and the stone inner frame, by the atlas or file the game gave them
local PAINTED = { "talent-background", "talents-background", "talents-divider", "talents-inner-frame",
    "talents-animations" }

local function painted(region)
    local art = region.GetAtlas and region:GetAtlas()
    if type(art) ~= "string" then art = region.GetTexture and region:GetTexture() end
    if type(art) ~= "string" then return false end
    art = art:lower()
    for _, pattern in ipairs(PAINTED) do
        if art:find(pattern, 1, true) then return true end
    end
    return false
end

-- the spec tabs (Primary / Secondary): the picked one in the heading colour, the other dim but readable
local function specTabs(talents)
    local system = talents.TabSystem
    if not system or not system.GetChildren then return end
    for _, tab in ipairs({ system:GetChildren() }) do
        if tab.LeftActive and tab.Text and tab.LeftActive.IsShown then
            local picked = tab.LeftActive:IsShown() and true or false
            UI.Color(tab.Text, picked and STYLE.heading or STYLE.dim)
        end
    end
end

local function dress(frame)
    local talents = frame and frame.TalentsFrame
    if not talents then return end
    -- the spec painting stays, grey and faint, behind the trees
    local painting = talents.ClassBackground
    if painting and painting.SetDesaturated then
        painting:SetDesaturated(true)
        painting:SetAlpha(0.3)
    end
    clear(talents.Background)
    for _, region in ipairs({ talents:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" and painted(region) then clear(region) end
    end
    columns(talents)
    specTabs(talents)
end

UI.Module("skinchar", function()
    UI.Skin.Frame("PlayerSpellsFrame", dress)
end)
