-- The smaller windows and dialogs of the game that have no file of their own: the same surface, header and controls.
-- The small dialogs are painted (our canvas and button); only their art changes, everything stays where the game has it.
local UI = MonraUI.UI
local Skin, P = UI.Skin, UI.Painted
local MEDIA = "Interface\\AddOns\\MonraUI\\media\\"

local WINDOWS = { "PVPMatchScoreboard", "PVPMatchResults", "CurrencyTransferMenu",
    "ModelPreviewFrame", "ReportFrame" }

-- main: the buttons that hold the gold light. surface: the child that carries the art. art: textures of the dialog
-- that give way to the canvas.
local DIALOGS = {
    ReadyCheckFrame = { surface = "ReadyCheckListenerFrame", buttons = { "ReadyCheckFrameNoButton" },
        main = { "ReadyCheckFrameYesButton" }, art = { "ReadyCheckPortrait" }, centre = true },
    ColorPickerFrame = { main = { "ColorPickerFrame.Footer.OkayButton" },
        buttons = { "ColorPickerFrame.Footer.CancelButton" }, boxes = { "ColorPickerFrame.Content.HexBox" } },
    StackSplitFrame = { main = { "StackSplitFrame.OkayButton" }, buttons = { "StackSplitFrame.CancelButton" },
        art = { "SingleItemSplitBackground", "MultiItemSplitBackground" }, ground = true },
    RaidInfoFrame = { main = { "RaidInfoExtendButton" }, buttons = { "RaidInfoCancelButton" },
        art = { "RaidInfoDetailHeader", "RaidInfoDetailFooter" }, close = "RaidInfoCloseButton" },
    RolePollPopup = { main = { "RolePollPopupAcceptButton" } },
    QuickKeybindFrame = { main = { "QuickKeybindFrame.OkayButton" },
        buttons = { "QuickKeybindFrame.DefaultsButton", "QuickKeybindFrame.CancelButton" },
        checks = { "QuickKeybindFrame.UseCharacterBindingsButton" }, art = { "BG" } },
    CinematicFrameCloseDialog = { main = { "CinematicFrameCloseDialogConfirmButton" },
        buttons = { "CinematicFrameCloseDialogResumeButton" } },
}
-- Who Won That owns the loot rolls: with it on, the game's roll windows are left entirely alone
for i = 1, 4 do DIALOGS["GroupLootFrame" .. i] = { art = { "Background", "Border" }, yields = "WhoWonThat" } end

-- "Frame.Child.Button" from the globals; nil when this client has no such piece
local function find(path)
    local object = _G
    for key in path:gmatch("[^.]+") do
        object = object and object[key]
    end
    return object
end

local made = setmetatable({}, { __mode = "k" }) -- the game's frame or button -> our textures on it

local function hide(region)
    if region and region.SetAlpha then region:SetAlpha(0) end
end

local function ours(...)
    for i = 1, select("#", ...) do Skin.Ours[select(i, ...)] = true end
end

-- the painted button over one of the game's: hover is a HIGHLIGHT layer, so no script is set on it
local function button(b, main)
    if not b then return end
    local look = made[b]
    if not look then
        look = {}
        made[b] = look
        look.back = P.slice(b, "box4.tga", 6, "BACKGROUND", -6)
        look.back:SetAllPoints()
        look.back:SetVertexColor(0.09, 0.078, 0.07, 0.8)
        look.light = b:CreateTexture(nil, "BACKGROUND", nil, -5)
        look.light:SetPoint("TOPLEFT", 1, -1)
        look.light:SetPoint("BOTTOMRIGHT", -1, 1)
        P.fade(look.light, "HORIZONTAL", 0.46, 0.04)
        look.line = P.slice(b, "box4line.tga", 6, "BORDER", 0)
        look.line:SetAllPoints()
        local hover = P.slice(b, "box4bold.tga", 6, "HIGHLIGHT", 0)
        hover:SetAllPoints()
        hover:SetVertexColor(1, 0.886, 0.59, 1)
        ours(look.back, look.light, look.line, hover)
    end
    -- the game puts its own art back when a button is pressed or switched off
    hide(b.Left) hide(b.Middle) hide(b.Right) hide(b.Center)
    hide(b.GetHighlightTexture and b:GetHighlightTexture())
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture" }) do
        hide(b[get] and b[get](b))
    end
    local on = (not b.IsEnabled or b:IsEnabled()) and true or false
    look.light:SetShown(main and on)
    look.line:SetVertexColor(0.91, 0.76, 0.38, not on and 0.15 or main and 0.85 or 0.35)
    local words = b.GetFontString and b:GetFontString()
    if words then
        if on then P.color(words, P.CREAM) else words:SetTextColor(1, 1, 1, 0.32) end
    end
end

local function canvas(surface)
    if made[surface] then return end
    local back = surface:CreateTexture(nil, "BACKGROUND", nil, -8)
    back:SetTexture(MEDIA .. "canvas.tga")
    back:SetPoint("TOPLEFT", -7, 7)
    back:SetPoint("BOTTOMRIGHT", 7, -7)
    ours(back)
    made[surface] = { back = back }
end

-- the game's title, on a brush stroke
local function title(surface)
    local header = surface.Header
    if header then
        hide(header.LeftBG) hide(header.CenterBG) hide(header.RightBG)
    end
    local text = (header and header.Text) or (surface.TitleContainer and surface.TitleContainer.TitleText)
    if not text then return end
    P.color(text, P.CREAM)
    Skin.Heading(header or surface.TitleContainer, text)
end

-- without the portrait, the title and the question stand in the middle instead of beside it
local function centre(surface)
    if made[surface].centred then return end
    made[surface].centred = true
    local bar, question = surface.TitleContainer, surface.Text
    if bar then
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", surface, "TOPLEFT", 24, -1)
        bar:SetPoint("TOPRIGHT", surface, "TOPRIGHT", -24, -1)
    end
    if question then
        question:ClearAllPoints()
        question:SetPoint("TOP", surface, "TOP", 0, -37)
    end
end

local function paint(frame, look)
    if look.yields and C_AddOns.IsAddOnLoaded(look.yields) then return end
    local surface = look.surface and _G[look.surface] or frame
    canvas(surface)
    Skin.Border(surface)
    hide(surface.Border) hide(surface.Bg)
    -- the metal frame's pieces one by one: a title may stand on the same frame
    local slice = surface.NineSlice
    for _, region in ipairs(slice and { slice:GetRegions() } or {}) do
        if region:GetObjectType() == "Texture" then hide(region) end
    end
    for _, key in ipairs(look.art or {}) do hide(frame[key] or _G[key]) end
    if look.centre then centre(surface) end
    title(surface)
    for _, path in ipairs(look.main or {}) do button(find(path), true) end
    for _, path in ipairs(look.buttons or {}) do button(find(path), false) end
    for _, path in ipairs(look.boxes or {}) do
        local box = find(path)
        if box then Skin.EditBox(box, true) end
    end
    for _, path in ipairs(look.checks or {}) do
        local check = find(path)
        if check then Skin.Check(check) end
    end
    Skin.Close(surface.CloseButton or (look.close and _G[look.close]))
    if look.ground and frame.StackSplitText and not made[frame.StackSplitText] then
        local box = P.slice(frame, "box6.tga", 9, "BACKGROUND", -1)
        box:SetPoint("CENTER", frame, "CENTER", 0, 18)
        box:SetSize(106, 26)
        box:SetVertexColor(0.015, 0.018, 0.03, 0.9)
        ours(box)
        made[frame.StackSplitText] = box
    end
end

UI.Module("skinsystem", function()
    for _, name in ipairs(WINDOWS) do
        Skin.Window(name, {})
    end
    for name, look in pairs(DIALOGS) do
        Skin.Frame(name, function(frame) paint(frame, look) end)
    end
end)
