-- New look: Settings, what the common dressing (MonraUI/Skin.lua) does not reach. The game still does the work: the
-- categories, rows, check boxes, sliders, dropdowns and key bindings are its own frames, only their art and text colour
-- change. Nothing is moved, no script is set and no field is written on the game's frames.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin

local made = setmetatable({}, { __mode = "k" }) -- frame or region -> what we set on it last

local function isKind(object, kind)
    return type(object) == "table" and object.GetObjectType and object:GetObjectType() == kind or false
end

local SLIDER_PARTS = { "Left", "Middle", "Right" }
local STEPPER_KEYS = { "Back", "Forward" }

-- the art of a texture in lower case ("" when it has none)
local function artOf(texture)
    local art = texture.GetAtlas and texture:GetAtlas()
    if UI.Secret(art) or type(art) ~= "string" then art = texture.GetTexture and texture:GetTexture() end
    if UI.Secret(art) or (type(art) ~= "string" and type(art) ~= "number") then return "" end
    return tostring(art):lower()
end

local function clear(texture)
    if isKind(texture, "Texture") and not (Skin.Ours and Skin.Ours[texture]) then texture:SetAlpha(0) end
end

-- a texture greyed, then in the theme's colour: the game's gold and metal go
local function flat(texture, color, alpha)
    if not isKind(texture, "Texture") then return end
    texture:SetDesaturated(true)
    UI.Tint(texture, color, alpha or 1)
end

-- Text roles: "heading" (gold), "text" (body), "label" (a row's name: dimmed when the game greys it, a disabled row).
-- What we set last is remembered, so a colour we set is recognised next look and not read as the game's.
local function ink(text, role)
    if not isKind(text, "FontString") then return end
    local r, g, b = text:GetTextColor()
    if UI.Secret(r) or r == nil or UI.Secret(g) or UI.Secret(b) then return end
    local last = made[text]
    local ours = last and math.abs(r - last.r) + math.abs(g - last.g) + math.abs(b - last.b) < 0.02
    local state = role
    if role == "label" then
        if ours then
            state = last.state
        elseif math.max(r, g, b) < 0.75 then
            state = "dim" -- the game's grey for a row it has switched off
        else
            state = "text"
        end
    end
    local color = state == "heading" and STYLE.heading or state == "dim" and STYLE.dim or STYLE.text
    UI.Color(text, color)
    if last then
        last.r, last.g, last.b, last.state = color[1], color[2], color[3], state
    else
        made[text] = { r = color[1], g = color[2], b = color[3], state = state }
    end
end

-- a check box, drawn like everywhere else
local function checkbox(box)
    if box and box.GetCheckedTexture then Skin.Check(box) end
end

-- a slider: the rail greyed, the thumb in the accent
local function slider(bar)
    for _, key in ipairs(SLIDER_PARTS) do flat(bar[key], STYLE.border) end
    flat(bar.GetThumbTexture and bar:GetThumbTexture(), STYLE.accent)
end

-- the arrows at the ends of a slider with steppers
local function stepper(parent)
    for _, key in ipairs(STEPPER_KEYS) do
        local button = parent[key]
        if isKind(button, "Button") then
            for _, region in ipairs({ button:GetRegions() }) do
                if isKind(region, "Texture") and artOf(region):find("minimal_sliderbar", 1, true) then
                    flat(region, STYLE.dim)
                end
            end
        end
    end
end

-- a row of the page: its name, and a section's heading
local function row(frame)
    ink(frame.Title, "heading")
    ink(frame.Text or frame.Label, "label")
    if frame.Title or frame.Text then Skin.Band(frame) end
end

local function control(frame)
    local kind = frame:GetObjectType()
    if kind == "CheckButton" then
        checkbox(frame)
    elseif kind == "Slider" then
        slider(frame)
    end
    if frame.Back and frame.Forward and frame.Slider then stepper(frame) end
    row(frame)
end

-- the frames below a frame, down to a depth, the shown ones only
local function each(frame, depth, fn)
    fn(frame)
    if depth <= 0 then return end
    for _, child in ipairs({ frame:GetChildren() }) do
        if not (child.IsForbidden and child:IsForbidden()) and child:IsShown() then
            each(child, depth - 1, fn)
        end
    end
end

-- a category: the selected one in its own bar with a gold name, the others in body text; a heading of the list gold
local function category(frame)
    local label = frame.Label
    if not isKind(label, "FontString") then return end
    if frame.Toggle then
        local picked = frame.Texture and frame.Texture.IsShown and frame.Texture:IsShown()
        flat(frame.Texture, STYLE.border)
        ink(label, picked and "heading" or "text")
    elseif frame.Background then
        flat(frame.Background, STYLE.bar)
        ink(label, "heading")
        Skin.Heading(frame, label)
    end
end

local function header(list)
    local bar = list and list.Header
    if not bar then return end
    ink(bar.Title, "heading")
    if bar.Title then Skin.Heading(bar, bar.Title) end
    -- the rule under the page's title, greyed
    for _, region in ipairs({ bar:GetRegions() }) do
        if isKind(region, "Texture") and artOf(region):find("options_horizontaldivider", 1, true) then
            flat(region, STYLE.border)
        end
    end
end

local function dress(frame)
    if not frame then return end
    -- the window's stone inner frame goes; the category column and the page are two flat panels
    for _, region in ipairs({ frame:GetRegions() }) do
        if isKind(region, "Texture") and artOf(region):find("options_innerframe", 1, true) then clear(region) end
    end
    local categories = frame.CategoryList
    local body = frame.Container
    if categories then Skin.Plate(categories, STYLE.field, 0.6, nil, STYLE.border, 0.6) end
    if body then Skin.Plate(body, STYLE.field, 0.6, nil, STYLE.border, 0.6) end

    if categories then each(categories, 3, category) end
    local list = body and body.SettingsList
    header(list)
    if list and list.ScrollBox then each(list.ScrollBox, 5, control) end
    -- pages the game draws itself (key bindings): the same rules
    if body and body.SettingsCanvas then each(body.SettingsCanvas, 5, control) end
end

UI.Module("skinsystem", function()
    UI.Skin.Frame("SettingsPanel", dress)
end)
