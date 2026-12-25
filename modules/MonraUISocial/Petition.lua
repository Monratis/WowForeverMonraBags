-- New look: Petition, what the common dressing (MonraUI/Skin.lua) does not reach.
local UI = MonraUI.UI

-- The charter's parchment sits in large picture regions of the window's pages, not in the named keys the common
-- dressing clears. Only big regions that show a picture (an atlas or a file) are taken away on the pages; our own
-- flat plates are colour textures and stay, and the window's own regions are the common dressing's.
local function picture(region)
    local art = region.GetAtlas and region:GetAtlas()
    if not UI.Secret(art) and type(art) == "string" and art ~= "" then return true end
    local file = region.GetTexture and region:GetTexture()
    if UI.Secret(file) then return false end
    if type(file) == "number" then return true end
    return type(file) == "string" and file ~= "" and file:lower() ~= UI.WHITE:lower()
end

local function big(region)
    local w, h = region:GetWidth(), region:GetHeight()
    if UI.Secret(w) or UI.Secret(h) then return false end
    return w and h and w >= 160 and h >= 120
end

local function flatten(frame, depth)
    if depth > 3 then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture"
            and not (UI.Skin.Ours and UI.Skin.Ours[region]) and big(region) and picture(region) then
            region:SetAlpha(0)
        end
    end
    for _, child in ipairs({ frame:GetChildren() }) do
        if child.GetObjectType and child:GetObjectType() ~= "Button" and child:IsShown()
            and not (child.IsForbidden and child:IsForbidden()) then
            flatten(child, depth + 1)
        end
    end
end

local function dress(frame)
    -- the window's own plate and gold title are the common dressing's; this takes the parchment off its pages
    flatten(frame, 1)
    -- the charter's picture in the top-left corner: decoration of the template, not the window's
    local portrait = _G.PetitionFramePortrait
    if portrait and portrait.SetAlpha then portrait:SetAlpha(0) end
    local ftop, fleft = frame:GetTop(), frame:GetLeft()
    if UI.Secret(ftop) or UI.Secret(fleft) or not (ftop and fleft) then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture"
            and not (UI.Skin.Ours and UI.Skin.Ours[region]) and picture(region) then
            local w, h = region:GetWidth(), region:GetHeight()
            local rtop, rleft = region:GetTop(), region:GetLeft()
            if not (UI.Secret(w) or UI.Secret(h) or UI.Secret(rtop) or UI.Secret(rleft))
                and w and h and w >= 40 and w <= 90 and h >= 40 and h <= 90
                and rtop and ftop - rtop < 40 and rleft and rleft - fleft < 40 then
                region:SetAlpha(0)
            end
        end
    end
end

UI.Module("skinsocial", function()
    UI.Skin.Frame("PetitionFrame", dress)
end)
