-- New look: the dressing room's side panels (outfit details, appearance sets) and the button that opens them. The
-- common dressing (MonraUI/Skin.lua) does the window itself; this takes the ornate frame and the class picture off the
-- side panels and makes the toggle flat. Only art changes: the frames, the toggle and the choices stay the game's.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin

local made = setmetatable({}, { __mode = "k" }) -- game frame or region -> what we made for it

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

local function isType(object, kind)
    return type(object) == "table" and object.GetObjectType and object:GetObjectType() == kind
end

-- a side panel: the gold filigree frame and the class picture go, a flat plate with a thin line stays
local function sidePanel(panel)
    if not panel then return end
    for _, region in ipairs({ panel:GetRegions() }) do
        if isType(region, "Texture") then
            local art = region.GetAtlas and region:GetAtlas()
            if type(art) == "string" and not UI.Secret(art) and art:find("dressingroom-sideframe", 1, true) then
                clear(region)
            end
        end
    end
    clear(panel.BlackBackground)
    clear(panel.ClassBackground)
    clear(panel.Border)
    Skin.Plate(panel, STYLE.bg, 1, 6, STYLE.trim, 0.5)
end

-- the button that opens the outfit details: a flat square with three lines, the lines and the edge lit while open
local function toggle(button, open)
    if not button then return end
    open = open and true or false
    local ours = made[button]
    if not ours then
        clear(button:GetNormalTexture())
        clear(button:GetPushedTexture())
        local plate = Skin.Plate(button, STYLE.panel, nil, 2, STYLE.trim, 0.55)
        ours = { plate = plate, lines = {} }
        made[button] = ours
        local hover = button:GetHighlightTexture()
        if hover then
            hover:SetColorTexture(1, 1, 1, 0.08)
            hover:ClearAllPoints()
            hover:SetAllPoints(plate.bg)
        end
        for i = 1, 3 do
            local line = button:CreateTexture(nil, "OVERLAY")
            line:SetSize(11, 1)
            line:SetPoint("CENTER", button, "CENTER", 0, (i - 2) * 4)
            ours.lines[i] = line
        end
    end
    if ours.open ~= open then
        ours.open = open
        for _, line in ipairs(ours.lines) do UI.Paint(line, open and STYLE.heading or STYLE.text) end
        for _, edge in ipairs(ours.plate.edges) do
            if open then UI.Paint(edge, STYLE.trim) else UI.Paint(edge, STYLE.border) end
        end
    end
end

-- runs every 0.2 s while the window is open, after the common dressing
local function dress(frame)
    -- the dressing room's painted hall: the figure stands on the plain ground of the window
    local painting = frame.ModelBackground
    if painting and painting.SetDesaturated then
        painting:SetDesaturated(true)
        painting:SetAlpha(0.5)
    end
    local details = frame.CustomSetDetailsPanel
    sidePanel(details)
    sidePanel(frame.SetSelectionPanel)
    toggle(frame.ToggleCustomSetDetailsButton, details and details:IsShown())
end

UI.Module("skinchar", function()
    UI.Skin.Frame("DressUpFrame", dress)
end)
