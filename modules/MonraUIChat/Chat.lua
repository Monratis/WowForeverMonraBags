-- The chat: the game's own windows, tabs, menus, channels and typing line stay - only their look changes, and the
-- extras are added round them.
local F = MonraUI
local UI = F.UI
local STYLE = UI.STYLE
local Chat = UI.Chat
local unpack = unpack or table.unpack

local DEFAULTS = {
    -- panel
    alpha = 0.95, bg = "theme", texture = "flat", border = 1, borderColor = "subtle", show = "always",
    idle = false, idleDelay = 15, idleStrength = 0.6, wakeCombat = false, scrollOnPanel = false,
    -- text and typing line
    face = "clear", font = 0, outline = "shadow", spacing = 2, fade = true, top = false, editHeight = 32, editSize = 0,
    -- lines
    channels = "short", trade = true, stampAll = false, namesInText = false, hover = true, history = true, keep = 100,
    rolls = false, rollStarts = true,
    -- whispers
    whisper = "none", alert = false, alertText = true, alertTime = 5,
    -- tabs
    tabFace = "chat", tabSize = 13, tabColor = "white", tabActive = "white", tabBg = "none", underline = true,
    underlineColor = "accent", tabBorder = false, tabHeight = 0, tabPad = 0, tabGap = 0, tabTexture = "flat", tabsInside = true, tabBgColor = "theme",
    editFace = "chat", borderOut = 0, textureStrength = 1,
    -- side buttons
    sidebar = "always", side = "auto", sideBg = true, sideWidth = 26, sideApart = 0, iconColor = "grey",
    iconSize = 16, iconSpace = 5, freeIcons = false,
}
local filled -- the table that already has its defaults (asked for on every line and tick)

function Chat.Settings()
    local db = UI.DB()
    db.chat_look = db.chat_look or {}
    if filled == db.chat_look then return filled end
    -- the first build stood on a faint ground with small letters: who never changed them gets the readable ones
    local look = db.chat_look
    if look.alpha == 0.75 and not look.readable then look.alpha = nil end
    if look.font == 0 and not look.readable then look.font = nil end
    look.readable = true
    -- the game's title letters have no Polish (or other Central European) letters: a font that has them by default
    if look.face == "game" and not look.allLetters then look.face = "clear" end
    look.allLetters = true
    -- (two switches said how channel names read)
    if look.short then look.channels = look.letters and "short" or "number" end
    look.short, look.letters = nil, nil
    -- ("3. Trade" was the first default and still read long)
    if look.channels == "letter" or (look.channels == "zone" and not look.shorter) then look.channels = "short" end
    look.shorter = true
    -- (the first build had a switch here)
    if type(look.outline) == "boolean" then look.outline = look.outline and "outline" or "shadow" end
    for key, value in pairs(DEFAULTS) do
        if db.chat_look[key] == nil then db.chat_look[key] = value end
    end
    filled = db.chat_look
    return filled
end

local windows = {} -- chat frame -> what we made for it
local grip -- the corner that sizes the main window
local ensureFooterRoom
Chat.windows = windows
Chat.MEDIA = "Interface\\AddOns\\MonraUIChat\\media\\"
-- the panel round a window: how far it reaches past the game's frame; the tabs sit in the strip above the text
local PAD, HEAD, FOOT = 8, 31, 5
Chat.PAD, Chat.HEAD, Chat.FOOT = PAD, HEAD, FOOT

local WHITE = { 1, 1, 1 }
function Chat.ClassColor()
    local _, class = UnitClass("player")
    local c = class and (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS)[class]
    if c then return { c.r, c.g, c.b } end
    return WHITE
end

-- the named colours the settings offer
function Chat.Color(name, key)
    if name == "custom" then
        local own = Chat.Settings().custom
        return own and own[key] or WHITE
    end
    if name == "accent" then return STYLE.accent end
    if name == "gold" then return STYLE.heading end
    if name == "theme" then return STYLE.trim end
    if name == "class" then return Chat.ClassColor() end
    if name == "grey" then return STYLE.dim end
    return WHITE
end

-- the letters on offer: the clear face (all letters: Polish, Cyrillic, and the game's own for CJK clients),
-- the narrow one, the game's titles, and whatever other addons registered
local FACES = { { "clear", "Clear (all letters)" }, { "narrow", "Clear (narrow)", "Fonts\\ARIALN.TTF" },
    { "game", "The game's titles" }, { "morpheus", "Morpheus", "Fonts\\MORPHEUS.TTF" },
    { "skurri", "Skurri", "Fonts\\skurri.ttf" } }

function Chat.Faces()
    local list = {}
    for i, entry in ipairs(FACES) do list[i] = entry end
    local media = LibStub and LibStub("LibSharedMedia-3.0", true)
    if media then
        for _, name in ipairs(media:List("font")) do list[#list + 1] = { "lsm:" .. name, name, media:Fetch("font", name) } end
    end
    return list
end

local FACE_PATHS = {}
for _, entry in ipairs(FACES) do
    FACE_PATHS[entry[1]] = entry[3] or false
end
local faceCache = {}

function Chat.FacePath(key)
    if not key then return STANDARD_TEXT_FONT end
    if key == "clear" then return (UI.ReadableFont and UI.ReadableFont()) or "Fonts\\ARIALN.TTF" end
    local cached = faceCache[key]
    if cached then return cached end
    local built = FACE_PATHS[key]
    if built ~= nil then
        local path = built or STANDARD_TEXT_FONT
        faceCache[key] = path
        return path
    end
    if type(key) == "string" and key:sub(1, 4) == "lsm:" then
        local media = LibStub and LibStub("LibSharedMedia-3.0", true)
        if media then
            local path = media:Fetch("font", key:sub(5), true)
            if path then
                faceCache[key] = path
                return path
            end
        end
    end
    return STANDARD_TEXT_FONT
end

local function face() return Chat.FacePath(Chat.Settings().face) end
local function tabFace()
    local key = Chat.Settings().tabFace
    return key == "chat" and face() or Chat.FacePath(key)
end

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

-- The game fades its own window art back in under the pointer, but only art that is shown: so it stays hidden.
local function hide(region)
    clear(region)
    region:Hide()
    hooksecurefunc(region, "Show", region.Hide)
    hooksecurefunc(region, "SetShown", function(self, shown) if shown then self:Hide() end end)
end

local function lines(frame, over, color, alpha)
    local edges = UI.Border(frame)
    for _, edge in ipairs(edges) do
        UI.Paint(edge, color, alpha)
        edge:SetDrawLayer(over)
    end
    return edges
end

---------------------------------------------------------------------------
-- A window: flat plate, tab, typing line
---------------------------------------------------------------------------
local TAB_ART = { "Left", "Middle", "Right", "ActiveLeft", "ActiveMiddle", "ActiveRight", "HighlightLeft",
    "HighlightMiddle", "HighlightRight" }
local BOX_ART = { "Left", "Mid", "Right", "FocusLeft", "FocusMid", "FocusRight" }

local function dressTab(tab)
    for _, key in ipairs(TAB_ART) do clear(tab[key]) end
    local made = { back = tab:CreateTexture(nil, "BACKGROUND", nil, -7), line = tab:CreateTexture(nil, "OVERLAY"),
        edges = UI.Border(tab) }
    made.back:SetPoint("TOPLEFT", 1, -4)
    made.back:SetPoint("BOTTOMRIGHT", -1, 3)
    made.line:SetPoint("BOTTOMLEFT", 8, 4)
    made.line:SetPoint("BOTTOMRIGHT", -8, 4)
    made.line:SetHeight(2)
    for _, edge in ipairs(made.edges) do edge:Hide() end
    return made
end

-- the game fades tabs away when the pointer leaves: ours stay readable, and fade only with the whole panel
local function keepTab(frame, tab)
    local holding
    local function hold()
        if holding then return end
        holding = true
        tab:SetAlpha(windows[frame] and windows[frame].alpha or 1)
        holding = false
    end
    hooksecurefunc(tab, "SetAlpha", hold)
    hold()
    return hold
end

-- The name on a tab: the game writes its own colours on it whenever it likes, so ours go on right after.
local function keepName(frame, tab)
    local text = tab.Text or (tab.GetFontString and tab:GetFontString())
    if not text or frame.isTemporary then return end -- whisper windows keep their colour
    local holding
    local function paintName()
        if holding then return end
        holding = true
        local set = Chat.Settings()
        local read = frame:IsShown()
        local c = Chat.Color(read and set.tabActive or set.tabColor, read and "tabActive" or "tabColor")
        text:SetTextColor(c[1], c[2], c[3], (read or set.tabColor ~= "white") and 1 or 0.7)
        text:SetAlpha(1)
        local path, size = tabFace(), set.tabSize
        local font, now = text:GetFont()
        if font ~= path or math.abs((now or 0) - size) > 0.1 then text:SetFont(path, size, "") end
        text:SetShadowColor(0, 0, 0, 1)
        text:SetShadowOffset(1, -1)
        holding = false
    end
    hooksecurefunc(text, "SetTextColor", paintName)
    paintName()
    return paintName
end

local function paintTab(frame, made)
    local set, parts = Chat.Settings(), made.parts
    if not parts then return end
    local read = frame:IsShown() and true or false
    parts.line:SetShown(set.underline and read)
    local c = Chat.Color(set.underlineColor, "underlineColor")
    parts.line:SetColorTexture(c[1], c[2], c[3], 1)
    local showBg = set.tabBg ~= "none"
    parts.back:SetShown(showBg)
    if showBg then
        local fill = read and STYLE.panelHi or STYLE.panel
        if set.tabBgColor == "custom" then fill = Chat.Color("custom", "tabBgColor") end
        local alpha = set.tabBg == "faint" and 0.5 or 1
        if set.tabTexture == "bar" then
            parts.back:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
            parts.back:SetVertexColor(fill[1] * 2.5, fill[2] * 2.5, fill[3] * 2.5, alpha)
        else
            parts.back:SetColorTexture(1, 1, 1, 1)
            parts.back:SetVertexColor(1, 1, 1, 1)
            local low = CreateColor(fill[1], fill[2], fill[3], alpha)
            local high = set.tabTexture == "gradient" and CreateColor(fill[1] + 0.1, fill[2] + 0.1, fill[3] + 0.12, alpha) or low
            parts.back:SetGradient("VERTICAL", low, high)
        end
    end
    for _, edge in ipairs(parts.edges) do
        edge:SetColorTexture(1, 1, 1, 0.2)
        edge:SetShown(set.tabBorder and read)
    end
end

-- height, room round the name and the space between: only when asked, the game lays its tabs out itself
local function layoutTabs()
    local set = Chat.Settings()
    if set.tabHeight == 0 and set.tabPad == 0 and set.tabGap == 0 then return end
    local dock = GENERAL_CHAT_DOCK
    local previous
    for _, frame in ipairs(dock and dock.DOCKED_CHAT_FRAMES or {}) do
        local fname = frame:GetName()
        local tab = fname and _G[fname .. "Tab"]
        if tab then
            if set.tabHeight > 0 then tab:SetHeight(set.tabHeight) end
            local text = tab.Text
            if set.tabPad > 0 and text then
                local w = text:GetStringWidth()
                if not UI.Secret(w) and w then tab:SetWidth(w + 2 * set.tabPad) end
            end
            if set.tabGap > 0 and previous and tab:GetParent() == previous:GetParent() then
                tab:ClearAllPoints()
                tab:SetPoint("LEFT", previous, "RIGHT", set.tabGap, 0)
            end
            previous = tab
        end
    end
end

-- Tabs past the first two live in the dock's scrolling part, which the game keeps low: in play our plate was drawn
-- over them and they all but vanished. The whole row stands above the plate.
local function raiseTabs()
    local dock = GENERAL_CHAT_DOCK
    local scroll = dock and dock.scrollFrame
    if not scroll or scroll:GetFrameStrata() == "MEDIUM" then return end
    dock:SetFrameStrata("MEDIUM")
    scroll:SetFrameStrata("MEDIUM")
    local child = scroll:GetScrollChild()
    if child then child:SetFrameStrata("MEDIUM") end
end

-- the typing line closes the panel: as wide as it (the button strip included) and sharing its border
local function placeBox(frame, box)
    local set = Chat.Settings()
    local out = set.borderOut
    local left, right = 0, 0
    if Chat.SideReach then left, right = Chat.SideReach() end
    left, right = -PAD - out - left, PAD + out + right
    box:ClearAllPoints()
    box:SetHeight(set.editHeight)
    if set.top then
        -- (tabs standing above the panel keep their place under the line)
        local y = set.tabsInside and HEAD + out - 1 or HEAD - 1
        box:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", left, y)
        box:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", right, y)
    else
        local y = -FOOT - out + 1
        box:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", left, y)
        box:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", right, y)
    end
end

local function wheel(frame, delta)
    if IsControlKeyDown() then
        if delta > 0 then frame:ScrollToTop() else frame:ScrollToBottom() end
    elseif IsShiftKeyDown() then
        if delta > 0 then frame:PageUp() else frame:PageDown() end
    end
end

local function hover(frame, link)
    if type(link) ~= "string" or UI.Secret(link) then return end
    local channel = Chat.FullChannel and Chat.FullChannel(link)
    if channel then
        GameTooltip:SetOwner(frame, "ANCHOR_CURSOR")
        GameTooltip:SetText(channel)
        GameTooltip:Show()
        return
    end
    if not Chat.Settings().hover then return end
    local kind = link:match("^(%a+):")
    if kind ~= "item" and kind ~= "spell" and kind ~= "quest" and kind ~= "enchant" then return end
    GameTooltip:SetOwner(frame, "ANCHOR_CURSOR")
    if pcall(GameTooltip.SetHyperlink, GameTooltip, link) then
        GameTooltip:Show()
    else
        GameTooltip:Hide()
    end
end

-- our own quiet patterns, laid over the ground colour: white and black specks, so any colour takes them
Chat.PATTERNS = { { "linen", "Linen" }, { "brushed", "Brushed metal" }, { "carbon", "Carbon weave" },
    { "leather", "Leather" }, { "stone", "Stone" }, { "wood", "Dark wood" }, { "stripes", "Stripes" },
    { "studs", "Studs" } }

local function isPattern(key)
    for _, entry in ipairs(Chat.PATTERNS) do
        if entry[1] == key then return true end
    end
    return false
end

-- lays the picked pattern on `parent` over `over` (nil when the background is not a pattern)
function Chat.Pattern(parent, over, holder)
    local set = Chat.Settings()
    local layer = holder.pattern
    if not isPattern(set.texture) then
        if layer then
            layer[1]:Hide()
            layer[2]:Hide()
        end
        return
    end
    if not layer then
        -- two layers: the second makes the pattern stronger than one can be
        layer = { parent:CreateTexture(nil, "BACKGROUND", nil, 0), parent:CreateTexture(nil, "BACKGROUND", nil, 0) }
        holder.pattern = layer
    end
    local strength = set.textureStrength
    for i, texture in ipairs(layer) do
        texture:SetAllPoints(over)
        texture:SetTexture(Chat.MEDIA .. "bg_" .. set.texture, "REPEAT", "REPEAT")
        -- repeated at its own size, never stretched over the panel
        texture:SetTexCoord(0, math.max(1, over:GetWidth()) / 256, 0, math.max(1, over:GetHeight()) / 256)
        local part = math.max(0, math.min(1, strength - (i - 1)))
        texture:SetAlpha(part * math.min(1, set.alpha + 0.05))
        texture:SetShown(part > 0)
    end
end

-- bar textures other addons registered can lie under the chat too
function Chat.Textures()
    local values = { "flat", "gradient" }
    for _, entry in ipairs(Chat.PATTERNS) do values[#values + 1] = entry[1] end
    values[#values + 1], values[#values + 2] = "bar", "raid"
    local media = LibStub and LibStub("LibSharedMedia-3.0", true)
    if media then
        for _, name in ipairs(media:List("statusbar")) do values[#values + 1] = "lsm:" .. name end
    end
    return values
end

local TEXTURES = { bar = "Interface\\TargetingFrame\\UI-StatusBar", raid = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill" }
local GROUNDS = { slate = { 0.03, 0.045, 0.05 }, black = { 0, 0, 0 } }

local function ground(texture, set)
    local c = set.bg == "custom" and Chat.Color("custom", "bg") or GROUNDS[set.bg] or STYLE.bg
    texture:SetVertexColor(1, 1, 1, 1)
    local file = TEXTURES[set.texture]
    local media = not file and set.texture:find("^lsm:") and LibStub and LibStub("LibSharedMedia-3.0", true)
    if media then file = media:Fetch("statusbar", set.texture:sub(5)) end
    if file then
        texture:SetTexture(file)
        texture:SetVertexColor(c[1] * 3, c[2] * 3, c[3] * 3, set.alpha)
    else
        texture:SetColorTexture(1, 1, 1, 1)
        local low = CreateColor(c[1], c[2], c[3], set.alpha)
        local high = low
        if set.texture == "gradient" then high = CreateColor(c[1] + 0.09, c[2] + 0.09, c[3] + 0.11, set.alpha) end
        texture:SetGradient("VERTICAL", low, high)
    end
end

function Chat.EdgeColor()
    local set = Chat.Settings()
    if set.borderColor == "subtle" then return 1, 1, 1, 0.14 end
    local c = Chat.Color(set.borderColor, "borderColor")
    return c[1], c[2], c[3], 0.85
end

local function paint(frame, made)
    local set = Chat.Settings()
    -- the strip behind the tabs, or tabs standing above the panel
    local head, out = set.tabsInside and HEAD or FOOT + 1, set.borderOut
    made.back:ClearAllPoints()
    made.back:SetPoint("TOPLEFT", frame, "TOPLEFT", -PAD - out, head + out)
    made.back:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", PAD + out, -FOOT - out)
    made.head:SetShown(set.tabsInside)
    made.rule:SetShown(set.tabsInside)
    ground(made.bg, set)
    Chat.Pattern(made.back, made.bg, made)
    UI.Paint(made.head, STYLE.bar, set.alpha * 0.8)
    UI.Paint(made.rule, STYLE.border, set.alpha)
    local r, g, b, a = Chat.EdgeColor()
    local thick = math.max(1, set.border)
    for i, edge in ipairs(made.edges) do
        edge:SetColorTexture(r, g, b, a)
        edge:SetShown(set.border > 0 and set.alpha > 0)
        if i <= 2 then edge:SetHeight(thick) else edge:SetWidth(thick) end
    end
    local _, size = frame:GetFont()
    made.size = made.size or math.floor((size or 14) + 0.5)
    local flags = set.outline == "outline" and "OUTLINE" or set.outline == "thick" and "THICKOUTLINE" or ""
    frame:SetFont(face(), made.size + set.font, flags)
    frame:SetShadowColor(0, 0, 0, 1)
    frame:SetShadowOffset(1, -1)
    frame:SetIndentedWordWrap(true) -- a long message stays one block
    frame:SetSpacing(set.spacing)
    frame:SetFading(set.fade)
    local box = made.box
    if box then
        placeBox(frame, box)
        -- the panel's own ground and border, with the tint of the tab strip
        ground(made.boxBg, set)
        UI.Paint(made.boxTint, STYLE.bar, set.alpha * 0.8)
        for i, edge in ipairs(made.boxEdges) do
            edge:SetColorTexture(r, g, b, a)
            edge:SetShown(set.border > 0 and set.alpha > 0)
            if i <= 2 then edge:SetHeight(thick) else edge:SetWidth(thick) end
        end
        local typed = set.editSize > 0 and set.editSize or made.size + set.font
        local letters = set.editFace == "chat" and face() or Chat.FacePath(set.editFace)
        box:SetFont(letters, typed, "")
        local boxName = box:GetName()
        local header = box.header or (boxName and _G[boxName .. "Header"])
        if header then header:SetFont(letters, typed, "") end
    end
    if made.name then made.name() end
    paintTab(frame, made)
end

local function dress(frame)
    local name = frame and frame:GetName()
    if not name or windows[frame] then return end
    local made = {}
    windows[frame] = made

    -- the game's own background and buttons: unseen and not clickable
    for _, region in ipairs({ frame:GetRegions() }) do
        local region_name = region.GetName and region:GetName()
        if region:GetObjectType() == "Texture" and region_name and region_name:find(name, 1, true) then hide(region) end
    end
    local buttons = _G[name .. "ButtonFrame"]
    if buttons then
        buttons:SetAlpha(0)
        buttons:EnableMouse(false)
        buttons:Hide()
        buttons:HookScript("OnShow", buttons.Hide)
    end
    local bar = frame.ScrollBar
    if bar then -- the game brings it back with alpha: hidden for good, the wheel and our button scroll
        bar:Hide()
        hooksecurefunc(bar, "Show", bar.Hide)
        hooksecurefunc(bar, "SetShown", function(self, shown) if shown then self:Hide() end end)
    end
    local newest = frame.ScrollToBottomButton
    if newest then -- our strip has this button
        newest:SetAlpha(0)
        newest:EnableMouse(false)
        newest:Hide()
        hooksecurefunc(newest, "Show", newest.Hide)
        hooksecurefunc(newest, "SetShown", function(self, shown) if shown then self:Hide() end end)
    end

    local back = CreateFrame("Frame", nil, frame)
    back:SetPoint("TOPLEFT", -PAD, HEAD)
    back:SetPoint("BOTTOMRIGHT", PAD, -FOOT)
    -- under everything of the chat: at the chat's own strata the plate was drawn over the tabs and greyed their names
    back:SetFrameStrata("BACKGROUND")
    back:SetFrameLevel(0)
    made.back = back
    made.bg = back:CreateTexture(nil, "BACKGROUND")
    made.bg:SetAllPoints()
    back:HookScript("OnSizeChanged", function()
        if made.pattern then
            local w, h = math.max(1, made.bg:GetWidth()) / 256, math.max(1, made.bg:GetHeight()) / 256
            for _, texture in ipairs(made.pattern) do
                texture:SetTexCoord(0, w, 0, h)
            end
        end
    end)
    made.edges = lines(back, "BORDER", STYLE.border)
    made.head = back:CreateTexture(nil, "BACKGROUND", nil, 1)
    made.head:SetPoint("TOPLEFT", 1, -1)
    made.head:SetPoint("TOPRIGHT", -1, -1)
    made.head:SetHeight(HEAD - 7) -- a little air between the tabs and the first line
    made.rule = back:CreateTexture(nil, "BORDER")
    made.rule:SetPoint("TOPLEFT", made.head, "BOTTOMLEFT")
    made.rule:SetPoint("TOPRIGHT", made.head, "BOTTOMRIGHT")
    made.rule:SetHeight(1)

    local box = _G[name .. "EditBox"]
    if box then
        made.box = box
        for _, piece in ipairs(BOX_ART) do clear(_G[name .. "EditBox" .. piece]) end
        clear(box.focusLeft) clear(box.focusMid) clear(box.focusRight)
        made.boxBg = box:CreateTexture(nil, "BACKGROUND", nil, -2)
        made.boxBg:SetAllPoints()
        made.boxTint = box:CreateTexture(nil, "BACKGROUND", nil, -1)
        made.boxTint:SetAllPoints()
        made.boxEdges = lines(box, "BORDER", STYLE.border)
        box:SetAltArrowKeyMode(false) -- arrows walk what was typed before, without Alt
        box:HookScript("OnEditFocusGained", function()
            if frame == _G.ChatFrame1 then ensureFooterRoom(frame) end
        end)
    end

    -- the small arrow back down, when the player wants it on the panel
    local down = CreateFrame("Button", nil, frame)
    down:SetSize(18, 18)
    down:SetPoint("BOTTOMRIGHT", 2, 0)
    local arrow = down:CreateTexture(nil, "OVERLAY")
    arrow:SetAllPoints()
    arrow:SetTexture(Chat.MEDIA .. "down")
    UI.Tint(arrow, STYLE.accent)
    down:SetScript("OnClick", function() frame:ScrollToBottom() end)
    down:Hide()
    made.down = down

    local tab = _G[name .. "Tab"]
    if tab then
        made.tab, made.parts = tab, dressTab(tab)
        made.fadeTab = keepTab(frame, tab)
        tab:SetFrameStrata("MEDIUM") -- above the plate: under it the names were greyed out
        made.name = keepName(frame, tab)
    end

    frame:EnableMouseWheel(true)
    frame:HookScript("OnMouseWheel", wheel)
    frame:HookScript("OnHyperlinkEnter", hover)
    frame:HookScript("OnHyperlinkLeave", function(self)
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end)
    paint(frame, made)
    if Chat.Watch then Chat.Watch(frame) end
end

local function all(fn)
    for i = 1, NUM_CHAT_WINDOWS or 10 do
        local frame = _G["ChatFrame" .. i]
        if frame then fn(frame) end
    end
    for _, name in ipairs(CHAT_FRAMES or {}) do
        if _G[name] then fn(_G[name]) end
    end
end

function Chat.Apply()
    for frame, made in pairs(windows) do paint(frame, made) end
    raiseTabs()
    layoutTabs()
    if Chat.Sidebar then Chat.Sidebar() end
end

---------------------------------------------------------------------------
-- When the panel is to be seen: always, under the pointer, in a fight or out of one, and dimmed after a quiet while
---------------------------------------------------------------------------
local lastLine = 0
function Chat.Woke() lastLine = GetTime() end

local function typing()
    for _, made in pairs(windows) do
        if made.box and made.box:IsShown() and made.box:HasFocus() then return true end
    end
    return false
end

local function pointed()
    for frame, made in pairs(windows) do
        if frame:IsVisible() and (frame:IsMouseOver(HEAD, -FOOT, -PAD, PAD) or (made.tab and made.tab:IsMouseOver())) then
            return true
        end
    end
    local side = Chat.side
    return side ~= nil and side:IsShown() and side:IsMouseOver() or false
end

function Chat.PanelAlpha(over, busy)
    local set = Chat.Settings()
    if over or busy then return 1 end
    local fight = InCombatLockdown() and true or false
    if set.show == "mouseover" or (set.show == "combat" and not fight) or (set.show == "peace" and fight) then return 0 end
    if set.idle and not (set.wakeCombat and fight) and GetTime() - lastLine > set.idleDelay then
        return 1 - set.idleStrength
    end
    return 1
end

local clock = CreateFrame("Frame")
local wait, ticks = 0, 0
local function tick()
    ticks = ticks + 1
    raiseTabs()
    -- tabs are painted when one is picked, and every two seconds for what the game or the theme changed
    local again = ticks % 10 == 1
    local over, busy = pointed(), typing()
    local alpha = Chat.PanelAlpha(over, busy)
    for frame, made in pairs(windows) do
        made.alpha = alpha
        if made.appliedAlpha ~= alpha then
            made.appliedAlpha = alpha
            frame:SetAlpha(alpha)
            if made.fadeTab then made.fadeTab() end
        end
        local read = frame:IsShown() and true or false
        if again or made.read ~= read then
            made.read = read
            paintTab(frame, made)
            if made.name then made.name() end
        end
        -- (the game may lay the dock out again and take the tab back down)
        if made.tab and made.tab:GetFrameStrata() ~= "MEDIUM" then made.tab:SetFrameStrata("MEDIUM") end
        made.down:SetShown(Chat.Settings().scrollOnPanel and frame.AtBottom and not frame:AtBottom() or false)
    end
    if grip then
        grip:SetShown((grip.dragging or (over and alpha > 0 and not InCombatLockdown())) and true or false)
    end
    if Chat.SidebarTick then Chat.SidebarTick(alpha, over) end
end

---------------------------------------------------------------------------
-- Loot rolls: in a group only who won
---------------------------------------------------------------------------
local ROLLS = { "LOOT_ROLL_ROLLED_NEED", "LOOT_ROLL_ROLLED_GREED", "LOOT_ROLL_NEED", "LOOT_ROLL_NEED_SELF",
    "LOOT_ROLL_GREED", "LOOT_ROLL_GREED_SELF", "LOOT_ROLL_PASSED", "LOOT_ROLL_PASSED_SELF",
    "LOOT_ROLL_PASSED_AUTO", "LOOT_ROLL_PASSED_SELF_AUTO" }

local patterns
function Chat.IsRollLine(msg)
    if not patterns then
        patterns = {}
        for _, key in ipairs(ROLLS) do
            local text = _G[key]
            if type(text) == "string" then
                text = text:gsub("%%%d?%$?[sd]", "\1"):gsub("%p", "%%%0"):gsub("\1", ".-")
                patterns[#patterns + 1] = "^" .. text .. "$"
            end
        end
    end
    for _, pattern in ipairs(patterns) do
        if msg:find(pattern) then return true end
    end
    return false
end

local starts
local function isRollStart(msg)
    if not starts then
        local text = LOOT_ROLL_STARTED
        starts = type(text) == "string" and ("^" .. text:gsub("%%%d?%$?[sd]", "\1"):gsub("%p", "%%%0"):gsub("\1", ".-")) or false
    end
    return starts and msg:find(starts) ~= nil or false
end

local function rollFilter(_, _, msg)
    local set = Chat.Settings()
    if UI.Secret(msg) or type(msg) ~= "string" then return false end
    if set.rolls and Chat.IsRollLine(msg) then return true end
    return not set.rollStarts and isRollStart(msg)
end

-- class colours in names are the game's own setting per kind of chat
local CLASS_KINDS = { "SAY", "YELL", "EMOTE", "GUILD", "OFFICER", "PARTY", "PARTY_LEADER", "RAID", "RAID_LEADER",
    "RAID_WARNING", "WHISPER", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER", "CHANNEL1", "CHANNEL2", "CHANNEL3",
    "CHANNEL4", "CHANNEL5", "CHANNEL6", "CHANNEL7", "CHANNEL8", "CHANNEL9", "CHANNEL10" }

function Chat.ClassNames()
    local info = ChatTypeInfo and ChatTypeInfo.SAY
    return info and info.colorNameByClass or false
end

function Chat.SetClassNames(on)
    if not SetChatColorNameByClass then return end
    for _, kind in ipairs(CLASS_KINDS) do SetChatColorNameByClass(kind, on) end
end

---------------------------------------------------------------------------
-- The chat in the Monra edit mode. The game's window stays where the game put it until the player drags it; then it
-- hangs on a block of ours, which is what the edit mode moves.
---------------------------------------------------------------------------
local WIDTHS, HEIGHTS = { 240, 900 }, { 80, 600 }

-- The size the player gave the chat, kept by us with the game's own beside it: the game lays its window out again
-- at every login and screen change, and ours is put back over that.
local function resize(chat, w, h)
    local db = UI.DB()
    local kept = db.chatSize
    local ownW, ownH = kept and kept.ownW or chat:GetWidth(), kept and kept.ownH or chat:GetHeight()
    w = math.floor(math.max(WIDTHS[1], math.min(WIDTHS[2], w)) + 0.5)
    h = math.floor(math.max(HEIGHTS[1], math.min(HEIGHTS[2], h)) + 0.5)
    local own = math.abs(w - ownW) < 1 and math.abs(h - ownH) < 1
    db.chatSize = not own and { w = w, h = h, ownW = ownW, ownH = ownH } or nil
    chat:SetSize(own and ownW or w, own and ownH or h)
end

function Chat.ResetSize()
    local kept = UI.DB().chatSize
    if kept and _G.ChatFrame1 then resize(_G.ChatFrame1, kept.ownW, kept.ownH) end
end

-- Room reserved under the bottom typing line for WoW Forever's Gamepad chat footer prompt bar (44 px tall:
-- 10 px padding + 24 px icons + 10 px padding). Because the footer is clamped to the screen and sits behind the
-- DIALOG-strata edit box, a chat placed at the very bottom edge cuts off the top half of its prompts.
local function footerSpace()
    local G = MonraGamepad
    if not (G and G.IsGamepadStyle and (G.IsPadInterface or G.IsGamepadStyle)()) then return 0 end
    local chat = _G.ChatFrame1
    local legend = chat and chat.footer and chat.footer.inputLegend
    local h = legend and legend.GetHeight and legend:GetHeight()
    if not UI.Secret(h) and type(h) == "number" and h > 0 then
        return math.ceil(h) + 2
    end
    return 46
end

-- How far everything that belongs to the chat reaches past the game's text window: the tabs, the side strip and the
-- typing line (plus the Gamepad prompt footer under it when at the bottom). Units: left, right, top, bottom.
local function margins()
    local set = Chat.Settings()
    local out = set.borderOut
    local sideLeft, sideRight = 0, 0
    if Chat.SideSpace then sideLeft, sideRight = Chat.SideSpace() end
    local top, bottom = HEAD + out, FOOT + out
    if set.top then
        top = (set.tabsInside and HEAD + out or HEAD) - 1 + set.editHeight
    else
        bottom = bottom - 1 + set.editHeight + footerSpace()
    end
    return PAD + out + sideLeft, PAD + out + sideRight, top, bottom
end

---------------------------------------------------------------------------
-- The corner of the panel, dragged to size the chat without opening the edit mode
---------------------------------------------------------------------------
local function stopSizing()
    grip.dragging = nil
    grip:SetScript("OnUpdate", nil)
end

-- the lower left corner stays where it is while the window grows or shrinks
local function sizeTo(chat, w, h, left, bottom)
    resize(chat, w, h)
    local x, y = chat:GetLeft(), chat:GetBottom()
    local moved = x and y and (math.abs(x - left) > 0.5 or math.abs(y - bottom) > 0.5)
    -- (hanging on our block it grows from the middle, and so it does on some of the game's own places)
    if not (UI.DB().pos.chat or moved) then return end
    local k = chat:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local cx, cy = UIParent:GetCenter()
    local l, r, t, b = margins()
    UI.MoveTo("chat", (left + (chat:GetWidth() + r - l) / 2) * k - cx,
        (bottom + (chat:GetHeight() + t - b) / 2) * k - cy)
end

local function startSizing(chat)
    if InCombatLockdown() then return end
    local left, bottom, w, h = chat:GetLeft(), chat:GetBottom(), chat:GetWidth(), chat:GetHeight()
    if not (left and bottom) then return end
    local scale = chat:GetEffectiveScale()
    local x, y = GetCursorPosition()
    grip.dragging = true
    grip:SetScript("OnUpdate", function()
        if InCombatLockdown() then return stopSizing() end
        local cx, cy = GetCursorPosition()
        sizeTo(chat, w + (cx - x) / scale, h + (cy - y) / scale, left, bottom)
    end)
end

local function buildGrip(chat)
    -- not a child of the window: the game hides that one when another tab is picked
    grip = CreateFrame("Button", nil, UIParent)
    grip:SetSize(16, 16)
    grip:SetFrameStrata("HIGH")
    grip:SetPoint("TOPRIGHT", chat, "TOPRIGHT", PAD, HEAD)
    local mark = grip:CreateTexture(nil, "OVERLAY")
    mark:SetAllPoints()
    mark:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    mark:SetTexCoord(0, 1, 1, 0) -- the game's mark is drawn for a lower corner
    grip:RegisterForClicks("RightButtonUp")
    grip:RegisterForDrag("LeftButton")
    grip:SetScript("OnDragStart", function() startSizing(chat) end)
    grip:SetScript("OnDragStop", stopSizing)
    grip:SetScript("OnHide", stopSizing)
    grip:SetScript("OnClick", function()
        if not InCombatLockdown() then Chat.ResetSize() end
    end)
    grip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Drag to resize the chat")
        GameTooltip:AddLine("Right-click: the game's size", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    grip:Hide()
end

local follow -- puts the edit mode's block and the window together, once there is a block

-- Raises ChatFrame1 slightly when in Gamepad UI mode with the typing line at the bottom and there is not enough
-- room below the edit box for Blizzard's clamped prompt footer (A Send / X Chat Channels / Y Tab Settings / B Back).
local lifting
ensureFooterRoom = function(chat)
    if lifting or not chat or UI.DB().pos.chat or InCombatLockdown() then return end
    if Chat.Settings().top then return end
    local space = footerSpace()
    if space <= 0 then return end
    local made = windows[chat]
    local box = made and made.box
    local cs, us = chat:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if UI.Secret(cs) or UI.Secret(us) or not cs or cs <= 0 or not us or us <= 0 then return end
    local uiBottom
    local bb = box and box:GetBottom()
    if not UI.Secret(bb) and bb then
        local bs = box:GetEffectiveScale()
        if not UI.Secret(bs) and bs and bs > 0 then uiBottom = bb * bs / us end
    end
    if not uiBottom then
        local cb = chat:GetBottom()
        if UI.Secret(cb) or not cb then return end
        local set = Chat.Settings()
        local under = FOOT + set.borderOut - 1 + set.editHeight
        uiBottom = (cb - under) * cs / us
    end
    local need = space - uiBottom
    if need <= 0.5 then return end
    if chat:GetNumPoints() ~= 1 then return end
    local p, rel, rp, x, y = chat:GetPoint(1)
    if not p or type(y) ~= "number" or UI.Secret(y) then return end
    lifting = true
    pcall(chat.SetPoint, chat, p, rel, rp, x, y + need * us / cs)
    lifting = nil
end

-- The game keeps room round its chat for art we hide: its Edit Mode frame and the edge of the screen it stops at
-- are drawn round our panel instead.
function Chat.Bounds()
    local chat = _G.ChatFrame1
    if not chat then return end
    local l, r, t, b = margins()
    if chat.Selection then
        chat.Selection:ClearAllPoints()
        chat.Selection:SetPoint("TOPLEFT", chat, "TOPLEFT", -l, t)
        chat.Selection:SetPoint("BOTTOMRIGHT", chat, "BOTTOMRIGHT", r, -b)
    end
    chat:SetClampRectInsets(-l, r, t, -b)
    ensureFooterRoom(chat)
    if follow then follow() end
end

-- Made as the file loads: the game's Edit Mode keeps the chat anchored to it by name and lays it out before our
-- modules start. Until then it stands where the chat does by default.
local anchor = CreateFrame("Frame", "MonraUI_ChatBlock", UIParent)
anchor:SetSize(430, 190)
anchor:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 30, 40)

local made
local function movable()
    local chat = _G.ChatFrame1
    if not chat or made then return end
    made = true
    local block = anchor
    block:SetClampedToScreen(true)
    local home, busy -- the game's own points, to go back to on a reset

    function follow()
        if busy then return end
        busy = true
        local ok, err = pcall(function()
            local cs = chat:GetEffectiveScale()
            local bs = block:GetEffectiveScale()
            if not cs or cs <= 0 or not bs or bs <= 0 then return end
            local kept = UI.DB().chatSize
            if kept and (math.abs(chat:GetWidth() - kept.w) > 0.5 or math.abs(chat:GetHeight() - kept.h) > 0.5) then
                chat:SetSize(kept.w, kept.h)
            end
            local k = cs / bs
            -- the block is the whole panel, so the window stands a little off its middle
            local l, r, t, b = margins()
            local dx, dy = (l - r) / 2, (b - t) / 2
            local w, h = (chat:GetWidth() + l + r) * k, (chat:GetHeight() + t + b) * k
            if math.abs((block:GetWidth() or 0) - w) > 0.1 or math.abs((block:GetHeight() or 0) - h) > 0.1 then
                block:SetSize(w, h)
            end
            if UI.DB().pos.chat then
                if not home then
                    home = {}
                    for i = 1, chat:GetNumPoints() do home[i] = { chat:GetPoint(i) } end
                end
                local space = not Chat.Settings().top and footerSpace() or 0
                if space > 0 then
                    local bb = block:GetBottom()
                    if not UI.Secret(bb) and type(bb) == "number" and bb < 0 then
                        dy = dy - bb / k
                    end
                end
                local p, rel, rp, x, y = chat:GetPoint(1)
                if not (chat:GetNumPoints() == 1 and p == "CENTER" and rel == block and rp == "CENTER"
                    and math.abs((x or 0) - dx) < 0.1 and math.abs((y or 0) - dy) < 0.1) then
                    chat:ClearAllPoints()
                    chat:SetPoint("CENTER", block, "CENTER", dx, dy)
                end
            else
                if home then
                    chat:ClearAllPoints()
                    for _, point in ipairs(home) do chat:SetPoint(unpack(point)) end
                    home = nil
                end
                local x, y = chat:GetCenter()
                if x then
                    -- still hung on the block by the game's saved layout: let go, or each would follow the other
                    local _, on = chat:GetPoint(1)
                    if on == block then
                        chat:ClearAllPoints()
                        chat:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
                    end
                    local bx, by = (x - dx) * k, (y - dy) * k
                    local p, rel, rp, ox, oy = block:GetPoint(1)
                    if not (block:GetNumPoints() == 1 and p == "CENTER" and rel == UIParent and rp == "BOTTOMLEFT"
                        and math.abs((ox or 0) - bx) < 0.1 and math.abs((oy or 0) - by) < 0.1) then
                        block:ClearAllPoints()
                        block:SetPoint("CENTER", UIParent, "BOTTOMLEFT", bx, by)
                    end
                end
            end
        end)
        busy = false
        if not ok then geterrorhandler()(err) end
    end

    -- the edit mode's sizes are in the screen's units, the chat's in its own
    local function side(wide)
        return {
            step = 20, -- the edit mode's buttons, keys and D-pad
            -- (the block is scaled down on a low screen)
            get = function() return (wide and block:GetWidth() or block:GetHeight()) * block:GetScale() end,
            set = function(value)
                local k = chat:GetEffectiveScale() / UIParent:GetEffectiveScale()
                local l, r, t, b = margins()
                resize(chat, wide and value / k - l - r or chat:GetWidth(),
                    wide and chat:GetHeight() or value / k - t - b)
                follow()
            end,
        }
    end
    UI.Movable(block, "chat", "Chat", 0, 0, { width = side(true), height = side(false), grip = true })
    -- the mover has put the block somewhere (a drag, a reset, a new screen size)
    hooksecurefunc(block, "SetPoint", follow)
    -- and the game puts its window back when it lays the screen out again
    hooksecurefunc(chat, "SetPoint", follow)
    chat:HookScript("OnSizeChanged", follow)
    if MonraEditMode and MonraEditMode.OnToggle then MonraEditMode.OnToggle(follow) end
    follow()
    buildGrip(chat)
end

UI.Module("chat", function()
    movable()
    Chat.StartLinks()
    local add = ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter or ChatFrame_AddMessageEventFilter
    if add then add("CHAT_MSG_LOOT", rollFilter) end
    if Chat.StartLines then Chat.StartLines() end
    all(dress)
    Chat.Apply()
    if Chat.SkinGameWindows then Chat.SkinGameWindows() end
    -- whisper windows and new windows come later
    for _, name in ipairs({ "FCF_OpenTemporaryWindow", "FCF_OpenNewWindow" }) do
        if _G[name] then
            hooksecurefunc(name, function()
                all(dress)
                if Chat.WatchLines then all(Chat.WatchLines) end
            end)
        end
    end
    if FCFDock_UpdateTabs then hooksecurefunc("FCFDock_UpdateTabs", layoutTabs) end
    if MonraGamepad and MonraGamepad.OnStyleChanged then
        MonraGamepad.OnStyleChanged(function() if Chat.Bounds then Chat.Bounds() end end)
    end
    Chat.Woke()
    clock:SetScript("OnUpdate", function(_, elapsed)
        wait = wait + elapsed
        if wait < 0.2 then return end
        wait = 0
        tick()
    end)
    tick()
end)
