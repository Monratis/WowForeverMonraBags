-- New look: Macros, what the common dressing (MonraUI/Skin.lua) does not reach.
local UI = MonraUI.UI
local STYLE = UI.STYLE

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

-- The parchment emblem in the corner: its picture goes, the frame stays.
local function hidePicture(region)
    if region and region.GetObjectType and region:GetObjectType() == "Texture" then
        region:SetAlpha(0)
        region:SetTexture(nil)
    end
end

-- The macro window: the parchment emblem in its corner goes; the rest is the common look.
local function macroFrame(frame)
    hidePicture(frame.portrait)
    clear(frame.PortraitContainer)
    -- the emblem's picture as the window's own corner piece (our plate spans the whole window, so it is left alone)
    local left, top, width = frame:GetLeft(), frame:GetTop(), frame:GetWidth()
    if not (left and top and width) then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "Texture" then
            local l, t = region:GetLeft(), region:GetTop()
            if l and t and math.abs(l - left) < 30 and math.abs(t - top) < 30 and region:GetWidth() < width - 20 then
                clear(region)
            end
        end
    end
end

-- A wide, short bar inside the icon picker (the strip under the icons, the name row): the game's stone goes, the bar
-- takes the theme's bar colour with a thin line.
local function bars(frame, depth)
    for _, child in ipairs({ frame:GetChildren() }) do
        local w, h = child.GetWidth and child:GetWidth() or 0, child.GetHeight and child:GetHeight() or 0
        if w > 250 and h > 5 and h < 60 then
            for _, region in ipairs({ child:GetRegions() }) do
                if region:GetObjectType() == "Texture" then clear(region) end
            end
            UI.Skin.Plate(child, STYLE.bar, 1, nil, STYLE.trim, 0.5)
        elseif depth > 0 then
            bars(child, depth - 1)
        end
    end
end

-- The icon picker: its metal border and dark backdrop give way to the flat plate, its pieces are walked as the window's.
local function iconPicker(frame)
    clear(frame.BG) clear(frame.Bg) clear(frame.NineSlice) clear(frame.Border)
    UI.Skin.Plate(frame, STYLE.bg, 1, nil, STYLE.trim, 0.8)
    local box = frame.BorderBox
    if box then
        clear(box.NineSlice) clear(box.Bg) clear(box.Border)
    end
    bars(frame, 2)
    UI.Skin.Walk(frame, {}, 0)
end

UI.Module("skinchar", function()
    UI.Skin.Frame("MacroFrame", macroFrame)
    UI.Skin.Frame("MacroPopupFrame", iconPicker)
end)
