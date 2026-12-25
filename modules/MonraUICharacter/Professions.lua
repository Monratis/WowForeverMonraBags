-- New look: Professions, what the common dressing (MonraUI/Skin.lua) does not reach.
-- The recipe list and the schematic are flat panels, the dividers are one thin line, the page's own paper goes.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin
local OURS = Skin.Ours

local made = setmetatable({}, { __mode = "k" }) -- game region or frame -> what we made for it

local function forbidden(obj)
    return not obj or (obj.IsForbidden and obj:IsForbidden())
end

local function clear(region)
    if region and not forbidden(region) and region.SetAlpha and not OURS[region] then region:SetAlpha(0) end
end

-- the game's own paper and frame pieces of a part: gone, the part's panel shows instead. The part's own pictures are
-- listed once, before our panel is made, so the panel is never cleared with them.
local function bare(part)
    if forbidden(part) then return end
    local info = made[part]
    if not info then
        local pictures, slices = {}, {}
        for _, region in ipairs({ part:GetRegions() }) do
            if not forbidden(region) and region.GetObjectType and region:GetObjectType() == "Texture" then
                pictures[#pictures + 1] = region
            end
        end
        for _, child in ipairs({ part:GetChildren() }) do
            if not forbidden(child) and type(child.NineSlice) == "table" and child.NineSlice.SetAlpha then
                slices[#slices + 1] = child.NineSlice
            end
        end
        info = { pictures = pictures, slices = slices }
        made[part] = info
    end
    for _, region in ipairs(info.pictures) do clear(region) end
    for _, key in ipairs({ "Background", "MinimalBackground", "BackgroundNineSlice", "Bg" }) do clear(part[key]) end
    local slice = part.NineSlice
    if type(slice) == "table" and not forbidden(slice) and slice.SetAlpha then slice:SetAlpha(0) end
    for _, childSlice in ipairs(info.slices) do
        if not forbidden(childSlice) then childSlice:SetAlpha(0) end
    end
end

-- a flat panel behind a part of the page, with a thin line round it (made once, the common plate keeps its own state)
local function panel(part, color, alpha)
    if forbidden(part) or not part.CreateTexture then return end
    Skin.Plate(part, color, alpha, 0, STYLE.border, 0.9)
end

-- a divider the game draws as a picture: one thin line in the theme's border colour
local function divider(line, vertical)
    if forbidden(line) then return end
    -- the game's picture goes on every look (it may come back), our line is made once
    local info = made[line]
    if not info then
        local pictures = {}
        for _, region in ipairs({ line:GetRegions() }) do
            if not forbidden(region) and region.GetObjectType and region:GetObjectType() == "Texture" then
                pictures[#pictures + 1] = region
            end
        end
        local own = line:CreateTexture(nil, "ARTWORK")
        OURS[own] = true
        UI.Paint(own, STYLE.border, 0.9)
        if vertical then
            own:SetWidth(1)
            own:SetPoint("TOP") own:SetPoint("BOTTOM")
        else
            own:SetHeight(1)
            own:SetPoint("LEFT") own:SetPoint("RIGHT")
        end
        info = { own = own, pictures = pictures }
        made[line] = info
    end
    for _, region in ipairs(info.pictures) do clear(region) end
end

local function dress(frame)
    if forbidden(frame) or not frame:IsShown() then return end
    local crafting = frame.CraftingPage
    if crafting then
        -- the recipe list and the schematic sit on flat panels of the same colour
        bare(crafting)
        local list = crafting.RecipeList
        bare(list)
        panel(list, STYLE.field, 0.6)
        local form = crafting.SchematicForm
        bare(form)
        panel(form, STYLE.bg, 0.6)
        divider(crafting.VerticalDivider, true)
        divider(crafting.TopDivider, false)
        divider(crafting.GearSlotDivider, false)
    end
    local orders = frame.OrdersPage
    if orders then
        bare(orders.OrderView)
        panel(orders.OrderView, STYLE.bg, 0.6)
    end
    local spec = frame.SpecPage
    if spec then
        bare(spec.TreeView)
        panel(spec.TreeView, STYLE.field, 0.6)
    end
end

UI.Module("skinchar", function()
    UI.Skin.Frame("ProfessionsFrame", dress)
end)
