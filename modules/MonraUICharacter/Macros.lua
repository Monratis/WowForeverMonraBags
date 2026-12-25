-- New look: Macros, what the common dressing (MonraUI/Skin.lua) does not reach.
local UI = MonraUI.UI
local STYLE = UI.STYLE
local OURS = UI.Skin.Ours

local function forbidden(obj)
    return not obj or (obj.IsForbidden and obj:IsForbidden())
end

local function clear(region)
    if region and not forbidden(region) and region.SetAlpha and not OURS[region] then region:SetAlpha(0) end
end

-- The parchment emblem in the corner: faded out rather than clearing its texture.
local function hidePicture(region)
    if region and not forbidden(region) and region.GetObjectType and region:GetObjectType() == "Texture"
        and not OURS[region] then
        region:SetAlpha(0)
    end
end

-- The macro window: the parchment emblem in its corner goes; the rest is the common look.
local function macroFrame(frame)
    if forbidden(frame) then return end
    hidePicture(frame.portrait)
    clear(frame.PortraitContainer)
    -- the emblem's picture as the window's own corner piece (our plate spans the whole window, so it is left alone)
    local left, top, width = frame:GetLeft(), frame:GetTop(), frame:GetWidth()
    if not (left and top and width) or UI.Secret(left) or UI.Secret(top) or UI.Secret(width) then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if not forbidden(region) and region:GetObjectType() == "Texture" then
            local l, t, rw = region:GetLeft(), region:GetTop(), region:GetWidth()
            if l and t and rw and not UI.Secret(l) and not UI.Secret(t) and not UI.Secret(rw)
                and math.abs(l - left) < 30 and math.abs(t - top) < 30 and rw < width - 20 then
                clear(region)
            end
        end
    end
end

-- A wide, short bar inside the icon picker (the strip under the icons, the name row): the game's stone goes, the bar
-- takes the theme's bar colour with a thin line.
local function bars(frame, depth)
    for _, child in ipairs({ frame:GetChildren() }) do
        if not forbidden(child) then
            local w = child.GetWidth and child:GetWidth() or 0
            local h = child.GetHeight and child:GetHeight() or 0
            if not UI.Secret(w) and not UI.Secret(h) and type(w) == "number" and type(h) == "number" then
                if w > 250 and h > 5 and h < 60 then
                    for _, region in ipairs({ child:GetRegions() }) do
                        if not forbidden(region) and region:GetObjectType() == "Texture" then clear(region) end
                    end
                    UI.Skin.Plate(child, STYLE.bar, 1, nil, STYLE.trim, 0.5)
                elseif depth > 0 then
                    bars(child, depth - 1)
                end
            end
        end
    end
end

-- The icon picker: its metal border and dark backdrop give way to the flat plate, its pieces are walked as the window's.
local function iconPicker(frame)
    if forbidden(frame) then return end
    clear(frame.BG) clear(frame.Bg) clear(frame.NineSlice) clear(frame.Border)
    UI.Skin.Plate(frame, STYLE.bg, 1, nil, STYLE.trim, 0.8)
    local box = frame.BorderBox
    if box and not forbidden(box) then
        clear(box.NineSlice) clear(box.Bg) clear(box.Border)
    end
    bars(frame, 2)
    UI.Skin.Walk(frame, {}, 0)
end

UI.Module("skinchar", function()
    UI.Skin.Frame("MacroFrame", macroFrame)
    UI.Skin.Frame("MacroPopupFrame", iconPicker)
end)
