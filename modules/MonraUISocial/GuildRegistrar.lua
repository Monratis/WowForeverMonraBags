-- New look: the guild registrar window, what the common dressing (MonraUI/Skin.lua) does not reach: the parchment and
-- the gold frame of its inset, the quest-style service rows, and the buttons and the name box of the charter page.
-- Only the art changes: every control stays the game's, and nothing is moved or hooked.
local UI = MonraUI.UI
local STYLE = UI.STYLE

local made = setmetatable({}, { __mode = "k" }) -- the game's region or frame -> what we made for it

-- the parchment and the metal of the game's art, by picture name (the gamepad art is never touched: it marks focus)
local PAPER = { "questbackground", "parchment", "questbg", "uiframe", "framegeneral" }
local PAPER_IDS = { [374154] = true, [374155] = true } -- the same parchment, as file ids (the inset and the background)

local function isPaper(region)
    if region.GetObjectType and region:GetObjectType() ~= "Texture" then return false end
    local atlas = region.GetAtlas and region:GetAtlas()
    local picture = region.GetTexture and region:GetTexture()
    if UI.Secret(atlas) or UI.Secret(picture) then return false end
    if type(picture) == "number" and PAPER_IDS[picture] then return true end
    for _, value in ipairs({ atlas, picture }) do
        if type(value) == "string" then
            local name = value:lower()
            if not name:find("gamepad", 1, true) then
                for _, word in ipairs(PAPER) do
                    if name:find(word, 1, true) then return true end
                end
            end
        end
    end
    return false
end

-- the game's named backgrounds and portrait (a texture called ...Bg or ...Portrait)
local function isNamedPaper(region)
    local name = region.GetName and region:GetName()
    if type(name) ~= "string" or UI.Secret(name) then return false end
    return name:find("Bg$") ~= nil or name:find("Portrait") ~= nil
end

-- the window and two levels of its parts: the parchment goes, the picture of the game's frame goes
local function sweep(frame, depth)
    for _, region in ipairs({ frame:GetRegions() }) do
        if region.SetAlpha and not MonraUI.UI.Skin.Ours[region] and (isPaper(region) or isNamedPaper(region)) then region:SetAlpha(0) end
    end
    if depth >= 2 then return end
    for _, child in ipairs({ frame:GetChildren() }) do
        if not (child.IsForbidden and child:IsForbidden()) then sweep(child, depth + 1) end
    end
end

-- a service row: a flat line with the game's quest mark kept in full colour; the hover and the controller's focus
-- (the game's highlight) stay visible, in the theme's accent
local function row(button)
    local ours = made[button]
    if not ours then
        ours = { bg = button:CreateTexture(nil, "BACKGROUND", nil, -6) }
        made[button] = ours
        ours.bg:SetPoint("TOPLEFT", 0, -1)
        ours.bg:SetPoint("BOTTOMRIGHT", 0, 1)
        local hover = button.GetHighlightTexture and button:GetHighlightTexture()
        if hover then
            hover:ClearAllPoints()
            hover:SetAllPoints(ours.bg)
            ours.hover = hover
        end
    end
    UI.Paint(ours.bg, STYLE.panel)
    UI.Skin.Band(button)
    if ours.hover then UI.Paint(ours.hover, STYLE.accent, 0.22) end
    local label = button.GetFontString and button:GetFontString()
    if label then UI.Color(label, button:IsEnabled() and STYLE.text or STYLE.dim) end
end

-- a button of the page: the flat look, its lettering dimmed while it cannot be pressed
local function button(b)
    if not b then return end
    UI.Skin.Button(b)
    local label = b.GetFontString and b:GetFontString()
    if label then UI.Color(label, b:IsEnabled() and STYLE.text or STYLE.dim) end
end

-- the name box of the charter: the game's stone edging goes, a flat field with a thin line stays
local function field(box)
    for _, region in ipairs({ box:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
    end
    UI.Skin.Plate(box, STYLE.field, nil, nil, STYLE.trim, 0.55)
end

local function dress(frame)
    local name = frame:GetName() or ""
    sweep(frame, 0)
    -- the inset (the list or the charter page) gets a flat field with a thin line
    local inset = _G[name .. "Inset"]
    if inset then UI.Skin.Plate(inset, STYLE.field, 0.6, nil, STYLE.trim, 0.25) end
    for _, service in ipairs({ _G.GuildRegistrarButton1, _G.GuildRegistrarButton2 }) do
        if service then row(service) end
    end
    button(_G.GuildRegistrarFrameGoodbyeButton)
    button(_G.GuildRegistrarFrameCancelButton)
    button(_G.GuildRegistrarFramePurchaseButton)
    local box = _G.GuildRegistrarFrameEditBox
    if box then
        field(box)
        UI.Color(box, STYLE.text)
    end
end

UI.Module("skinsocial", function()
    UI.Skin.Frame("GuildRegistrarFrame", dress)
end)
