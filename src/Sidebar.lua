local _, ns = ...

local L = ns.L
local CreateInsetBorder = ns.CreateInsetBorder
local SetInsetBorderColor = ns.SetInsetBorderColor
local RegisterEscapeClose = ns.RegisterEscapeClose
local ShowWidgetTooltip = ns.ShowWidgetTooltip
local HideWidgetTooltip = ns.HideWidgetTooltip
local ShowConfirmPopup = ns.ShowConfirmPopup
local ShowInputPopup = ns.ShowInputPopup
local Theme = ns.Theme
local Categories = ns.CategoryManager
local Data = ns.Data
local Select = ns.Select

local Sidebar = {}
ns.Sidebar = Sidebar

local ADDON_MEDIA = "Interface\\AddOns\\MonraUIBags\\media\\"
local TEX_BAG_BTN = ADDON_MEDIA .. "bag-btn"
local TEX_ARROW_L = ADDON_MEDIA .. "arrow-left"
local TEX_CLOSE = ADDON_MEDIA .. "close"
-- The game's sharp settings gear (40px, 80px at high resolution); the old 16px button art is the
-- fallback for a client without the atlas.
local ATLAS_SETTINGS = "GM-icon-settings"
local ATLAS_SETTINGS_HOVER = "GM-icon-settings-hover"
local GEAR_ATLAS_SIZE = 38
local TEX_SETTINGS = "Interface\\Buttons\\UI-OptionsButton"

local function HasAtlas(name)
    return C_Texture ~= nil and C_Texture.GetAtlasInfo ~= nil and C_Texture.GetAtlasInfo(name) ~= nil
end

-- Uses the atlas when the client has it, otherwise the plain texture. True when it took the atlas.
local function SetGearArt(tex, atlas)
    if tex.SetAtlas and HasAtlas(atlas) then
        tex:SetAtlas(atlas)
        return true
    end
    tex:SetTexture(TEX_SETTINGS)
    return false
end
-- Height of the strip at the bottom of the rail that holds the settings button.
local DOCK_H = 32

local CURATED_ICONS = {
    134414, 134376, 133633, 132633, 133470, 135349, 132631, 134830,
    134071, 132996, 134939, 134400, 133784, 132596, 132761, 132794,
    132840, 133283, 133443, 133526, 133708, 133733, 133849, 134062,
    134169, 134232, 134420, 134514, 134712, 135274, 135468, 136058,
}

-------------------------------------------------------------------------------
--  Shared floating dark context menu & icon picker
-------------------------------------------------------------------------------

local _contextMenu
local _iconPicker

local function CloseMenus()
    if _contextMenu then _contextMenu:Hide() end
    if _iconPicker then _iconPicker:Hide() end
end
Sidebar.CloseMenus = CloseMenus

local function EnsureContextMenu()
    if _contextMenu then return _contextMenu end

    local menu = CreateFrame("Frame", "MonraBagSidebarMenu", UIParent)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetFrameLevel(150)
    menu:EnableMouse(true)
    -- a row low on the screen would open its menu past the bottom edge
    menu:SetClampedToScreen(true)
    menu:Hide()
    if MonraScale then MonraScale.Register(menu) end
    Theme.ApplyWindowBackground(menu, 0.96)
    menu._border = Theme.PaintBorder(CreateInsetBorder(menu, 1), "edge", 0.95)
    menu._rows = {}

    local blocker = CreateFrame("Button", nil, menu)
    blocker:SetAllPoints(UIParent)
    blocker:SetFrameStrata("FULLSCREEN_DIALOG")
    blocker:SetFrameLevel(148)
    blocker:EnableMouse(true)
    blocker:SetScript("OnClick", CloseMenus)
    menu._blocker = blocker

    menu:SetScript("OnHide", function(self)
        if self._blocker then self._blocker:Hide() end
    end)
    menu:SetScript("OnShow", function(self)
        if self._blocker then self._blocker:Show() end
    end)

    Theme.OnRestyle(function()
        Theme.ApplyWindowBackground(menu, 0.96)
    end)

    _contextMenu = menu
    return menu
end

-- Check box in front of a toggle entry: an empty outlined square, or the accent filled with a
-- check mark. Every entry of a menu with toggles leaves the same column free, so labels align.
local TEX_CHECK = "Interface\\Buttons\\UI-CheckBox-Check"
local BOX_SIZE, BOX_COLUMN = 12, 22

local function CreateCheckBox(row)
    local box = CreateFrame("Frame", nil, row)
    box:SetSize(BOX_SIZE, BOX_SIZE)
    box:SetPoint("LEFT", row, "LEFT", 7, 0)
    box._fill = box:CreateTexture(nil, "BACKGROUND")
    box._fill:SetAllPoints(box)
    box._border = CreateInsetBorder(box, 1)
    box._mark = box:CreateTexture(nil, "OVERLAY")
    box._mark:SetPoint("CENTER", 0, 0)
    box._mark:SetSize(BOX_SIZE + 4, BOX_SIZE + 4)
    box._mark:SetTexture(TEX_CHECK)
    box._mark:SetDesaturated(true)
    return box
end

-- state: checked, hover, pressed. Unchecked boxes outline in the text color so they hold 3:1 on any
-- window background; checked ones fill with the accent and draw the mark in black or white, whichever reads.
local function PaintCheckBox(box, checked, hover, pressed)
    local ar, ag, ab = Theme.Accent()
    local dim = pressed and 0.7 or 1
    if checked then
        box._fill:SetColorTexture(ar * dim, ag * dim, ab * dim, 1)
        local ir, ig, ib = Theme.InkOn(ar, ag, ab)
        box._mark:SetVertexColor(ir, ig, ib, 1)
        box._mark:Show()
        local br, bgc, bb = Theme.Role(hover and "text" or "muted")
        SetInsetBorderColor(box._border, br, bgc, bb, 1)
    else
        local fr, fg, fb = Theme.Role("field")
        box._fill:SetColorTexture(fr, fg, fb, pressed and 1 or 0.6)
        box._mark:Hide()
        if hover then
            SetInsetBorderColor(box._border, ar, ag, ab, 1)
        else
            local tr, tg, tb = Theme.Role("muted")
            SetInsetBorderColor(box._border, tr, tg, tb, 1)
        end
    end
end

local function ShowContextMenu(anchorFrame, items)
    CloseMenus()
    local menu = EnsureContextMenu()
    local rowH = 22
    local pad = 6
    local width = 168
    local labelLeft = 8
    for _, spec in ipairs(items) do
        if spec.checked ~= nil then labelLeft = 8 + BOX_COLUMN end
    end

    for _, row in ipairs(menu._rows) do row:Hide() end

    local y = -pad
    for i, spec in ipairs(items) do
        local row = menu._rows[i]
        if not row then
            row = CreateFrame("Button", nil, menu)
            row:SetHeight(rowH)
            local hl = row:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints(row)
            Theme.Paint(hl, "text", 0.10)
            local lbl = row:CreateFontString(nil, "OVERLAY")
            lbl:SetPoint("LEFT", 8, 0)
            lbl:SetPoint("RIGHT", -8, 0)
            lbl:SetJustifyH("LEFT")
            Theme.SetFont(lbl, 11, "")
            row._lbl = lbl
            menu._rows[i] = row
        end

        if row._box then row._box:Hide() end
        -- Only the left edge for now: a label still bound to the last menu's width would measure
        -- its text cut short, and the menu would not grow to fit it.
        row._lbl:ClearAllPoints()
        row._lbl:SetPoint("LEFT", labelLeft, 0)
        if spec.separator then
            row:SetHeight(6)
            row:EnableMouse(false)
            row._lbl:SetText("")
            row:SetScript("OnEnter", nil)
            row:SetScript("OnLeave", nil)
            row:SetScript("OnMouseDown", nil)
            row:SetScript("OnMouseUp", nil)
        else
            row:SetHeight(rowH)
            row:EnableMouse(true)
            Theme.SetFont(row._lbl, 11, "")
            row._lbl:SetText(spec.text or "")
            local sw = row._lbl.GetStringWidth and row._lbl:GetStringWidth() or 0
            -- Rows sit inside the menu's padding on both sides.
            local need = sw + labelLeft + 8 + 2 * pad
            if need > width then width = math.ceil(need) end
            if spec.checked ~= nil then
                local box = row._box or CreateCheckBox(row)
                row._box = box
                local checked = spec.checked == true
                PaintCheckBox(box, checked, false, false)
                box:Show()
                row:SetScript("OnEnter", function() PaintCheckBox(box, checked, true, false) end)
                row:SetScript("OnLeave", function() PaintCheckBox(box, checked, false, false) end)
                row:SetScript("OnMouseDown", function() PaintCheckBox(box, checked, true, true) end)
                row:SetScript("OnMouseUp", function() PaintCheckBox(box, checked, true, false) end)
            else
                row:SetScript("OnEnter", nil)
                row:SetScript("OnLeave", nil)
                row:SetScript("OnMouseDown", nil)
                row:SetScript("OnMouseUp", nil)
            end
            if spec.danger then
                -- Bright red on dark windows, deep red when the background is light.
                local br, bg, bb = Theme.Role("bg")
                if Theme.Luminance(br, bg, bb) > 0.3 then
                    row._lbl:SetTextColor(0.62, 0.08, 0.08, 1)
                else
                    row._lbl:SetTextColor(0.95, 0.36, 0.36, 1)
                end
            elseif spec.dim then
                Theme.PaintText(row._lbl, "muted", 1)
            else
                Theme.PaintText(row._lbl, "text", 1)
            end
            row:SetScript("OnClick", function()
                CloseMenus()
                if spec.onClick then spec.onClick() end
            end)
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", menu, "TOPLEFT", pad, y)
        row._lbl:SetPoint("RIGHT", -8, 0)
        row:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -pad, y)
        row:Show()
        y = y - row:GetHeight()
    end

    menu:SetSize(width, math.abs(y) + pad)
    menu:ClearAllPoints()
    if anchorFrame then
        menu:SetPoint("TOPLEFT", anchorFrame, "TOPRIGHT", 4, 0)
    else
        menu:SetPoint("CENTER", UIParent, "CENTER")
    end
    menu:Show()
end
Sidebar.ShowContextMenu = ShowContextMenu

local function ShowIconPicker(catIndex, onChosen)
    CloseMenus()
    if not _iconPicker then
        local f = CreateFrame("Frame", "MonraBagIconPicker", UIParent)
        f:SetSize(256, 232)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:SetFrameLevel(160)
        f:EnableMouse(true)
        f:Hide()
        if MonraScale then MonraScale.Register(f) end
        Theme.ApplyWindowBackground(f, 0.97)
        f._border = CreateInsetBorder(f, 1, Theme.Accent())

        local title = f:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(title, 12, "")
        title:SetPoint("TOPLEFT", 12, -10)
        title:SetText(L("pick_icon"))
        Theme.PaintText(title, "text", 1)

        local closeBtn = ns.Header.MakeIconButton(f, TEX_CLOSE, 20, function() f:Hide() end, _G.CLOSE)
        closeBtn:SetPoint("TOPRIGHT", -6, -6)

        f._tiles = {}
        local cols = 8
        local tileSize = 24
        local gap = 4
        for idx, texID in ipairs(CURATED_ICONS) do
            local b = CreateFrame("Button", nil, f)
            b:SetSize(tileSize, tileSize)
            local col = (idx - 1) % cols
            local row = math.floor((idx - 1) / cols)
            b:SetPoint("TOPLEFT", 16 + col * (tileSize + gap), -34 - row * (tileSize + gap))
            local tex = b:CreateTexture(nil, "ARTWORK")
            tex:SetAllPoints(b)
            tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            tex:SetTexture(texID)
            local hl = b:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints(b)
            hl:SetColorTexture(1, 1, 1, 0.25)
            b._texID = texID
            b:SetScript("OnClick", function(self)
                if f._catIndex then
                    Categories:SetCategoryIcon(f._catIndex, self._texID)
                end
                f:Hide()
                if f._onChosen then f._onChosen() end
            end)
            f._tiles[idx] = b
        end

        local customLbl = f:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(customLbl, 10, "")
        customLbl:SetPoint("BOTTOMLEFT", 16, 42)
        customLbl:SetText(L("custom_icon_id"))
        Theme.PaintText(customLbl, "muted", 1)

        local eb = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        eb.monraField = true -- the pad keyboard may fill it
        eb:SetSize(136, 22)
        eb:SetPoint("BOTTOMLEFT", 18, 14)
        eb:SetAutoFocus(false)
        Theme.SetFont(eb, 11, "")
        f._edit = eb

        local applyBtn = CreateFrame("Button", nil, f)
        applyBtn:SetSize(72, 22)
        applyBtn:SetPoint("LEFT", eb, "RIGHT", 8, 0)
        applyBtn._bg = applyBtn:CreateTexture(nil, "BACKGROUND")
        applyBtn._bg:SetAllPoints(applyBtn)
        applyBtn._bg:SetColorTexture(Theme.Accent())
        local aTxt = applyBtn:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(aTxt, 11, "")
        aTxt:SetPoint("CENTER")
        aTxt:SetText(L("apply"))
        aTxt:SetTextColor(Theme.InkOn(Theme.Accent()))
        local function ApplyCustomIcon()
            local raw = eb:GetText()
            local num = tonumber(raw)
            local val = num or (raw ~= "" and raw or nil)
            if val and f._catIndex then
                Categories:SetCategoryIcon(f._catIndex, val)
                f:Hide()
                if f._onChosen then f._onChosen() end
            end
        end
        applyBtn:SetScript("OnClick", ApplyCustomIcon)
        eb:SetScript("OnEnterPressed", ApplyCustomIcon)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)

        RegisterEscapeClose(f)
        Theme.OnRestyle(function()
            Theme.ApplyWindowBackground(f, 0.97)
            SetInsetBorderColor(f._border, Theme.Accent())
            applyBtn._bg:SetColorTexture(Theme.Accent())
            aTxt:SetTextColor(Theme.InkOn(Theme.Accent()))
        end)

        _iconPicker = f
    end

    _iconPicker._catIndex = catIndex
    _iconPicker._onChosen = onChosen
    _iconPicker._edit:SetText("")
    _iconPicker:ClearAllPoints()
    _iconPicker:SetPoint("CENTER", UIParent, "CENTER")
    _iconPicker:Show()
end

-------------------------------------------------------------------------------
--  Sidebar instance factory
-------------------------------------------------------------------------------

-- The painted look's side tabs: the rail is a column of brush strokes standing out of the window's left edge.
-- It is TABS_W wide, ends TABS_IN inside the window, and takes TABS_ROOM of the window's width (with its margins).
local TABS_W, TABS_IN, TABS_ROOM, TAB_H = 100, 28, 46, 41

local function PaintTab(row, idx, active)
    local Painted = ns.Painted
    local ink, gold = Painted.INK, Painted.TINT
    local file = Painted.OWN .. "ink_soft.tga"
    if not row._ink then
        row._ink = Painted.Stroke(row, file, "BACKGROUND", 1, ink[1], ink[2], ink[3], 0.96)
        row._gold = Painted.Stroke(row, file, "BACKGROUND", 2, gold[1], gold[2], gold[3], 0.5)
        row._gold:SetPoint("LEFT", row, "LEFT", 12, 0)
        row._gold:SetSize(78, 34)
        row:SetHitRectInsets(16, TABS_IN, 1, 1)
    end
    row._ink:ClearAllPoints()
    row._ink:SetPoint("LEFT", row, "LEFT", active and 6 or 16, 0)
    row._ink:SetSize(active and 98 or 76, 38)
    if idx % 2 == 0 then row._ink:SetTexCoord(1, 0, 0, 1) else row._ink:SetTexCoord(0, 1, 0, 1) end
    row._gold:SetShown(active)
    row._bar:ClearAllPoints()
    row._bar:SetPoint("LEFT", row, "LEFT", 16, 0)
    row._bar:SetSize(3, 28)
    row._bar:SetColorTexture(Painted.CREAM[1], Painted.CREAM[2], Painted.CREAM[3], 1)
    row._activeBg:Hide()
    row._icon:SetSize(26, 26)
    row._icon:ClearAllPoints()
    row._icon:SetPoint("CENTER", row, "LEFT", 47, 0)
end

function Sidebar.Create(parent, opts)
    opts = opts or {}
    local collapsedKey = opts.collapsedKey or "sidebarCollapsed"
    local onViewChanged = opts.onViewChanged
    local onSelectCategory = opts.onSelectCategory
    local onRefresh = opts.onRefresh
    local isBankSidebar = opts.isBank == true

    -- A dark rail down the whole left edge, from under the title row to the window's bottom.
    local sb = CreateFrame("Frame", nil, parent)
    sb:SetPoint("TOPLEFT", parent, "TOPLEFT", 1, -Data.TITLE_ROW_H)
    sb:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 1, 1)
    sb:SetFrameLevel(parent:GetFrameLevel() + 4)
    local tabs = ns.Painted.On()
    if tabs then
        sb:ClearAllPoints()
        sb:SetPoint("TOPLEFT", parent, "TOPLEFT", TABS_IN - TABS_W, -Data.TITLE_ROW_H)
        sb:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", TABS_IN - TABS_W, 1)
        sb._tabsReach = TABS_IN - TABS_W + 6
        parent._tabsReach = sb._tabsReach -- (windows kept beside this one stay off the tabs)
    end

    local bg = sb:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(sb)
    Theme.Paint(bg, "bar", 0.90)
    sb._bg = bg

    -- Darker than the grid, deepest at the window edge, like a recessed column.
    local shade = sb:CreateTexture(nil, "BACKGROUND", nil, 1)
    shade:SetAllPoints(sb)
    Theme.Shade(shade, "HORIZONTAL", 0.60, 0.35)
    local topFade = sb:CreateTexture(nil, "BACKGROUND", nil, 2)
    topFade:SetPoint("TOPLEFT", sb, "TOPLEFT", 0, 0)
    topFade:SetPoint("TOPRIGHT", sb, "TOPRIGHT", 0, 0)
    topFade:SetHeight(24)
    Theme.Shade(topFade, "VERTICAL", 0, 0.35)

    -- A dark seam with a faint light edge beside it separates the rail from the grid.
    local seam = sb:CreateTexture(nil, "BORDER")
    seam:SetPoint("TOPRIGHT", sb, "TOPRIGHT", 0, 0)
    seam:SetPoint("BOTTOMRIGHT", sb, "BOTTOMRIGHT", 0, 0)
    seam:SetWidth(1)
    seam:SetColorTexture(0, 0, 0, 0.75)
    local sep = Theme.CreateFadeLine(sb, "edge2", 0.45, true)
    sep:SetPoint("TOPLEFT", sb, "TOPRIGHT", 0, 0)
    sep:SetPoint("BOTTOMLEFT", sb, "BOTTOMRIGHT", 0, 0)
    sep:SetWidth(1)
    sb._sep = sep

    -- Collapse / expand toggle row
    local toggleBtn = CreateFrame("Button", nil, sb)
    toggleBtn:SetHeight(24)
    toggleBtn:SetPoint("TOPLEFT", sb, "TOPLEFT", 4, -4)
    toggleBtn:SetPoint("TOPRIGHT", sb, "TOPRIGHT", -4, -4)
    local tIcon = toggleBtn:CreateTexture(nil, "ARTWORK")
    tIcon:SetSize(14, 14)
    tIcon:SetPoint("RIGHT", -4, 0)
    tIcon:SetTexture(TEX_ARROW_L)
    Theme.PaintVertex(tIcon, "muted", 0.9)
    local tLabel = toggleBtn:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(tLabel, 11, "")
    tLabel:SetPoint("LEFT", 6, 0)
    tLabel:SetText(L("sidebar_title"))
    Theme.PaintText(tLabel, "muted", 1)
    if tabs then
        for _, piece in ipairs({ bg, shade, topFade, seam, sep, toggleBtn }) do piece:Hide() end
    end

    -- Scroll frame for categories
    local scroll = CreateFrame("ScrollFrame", nil, sb)
    scroll:SetPoint("TOPLEFT", sb, "TOPLEFT", 0, tabs and 0 or -30)
    scroll:SetPoint("BOTTOMRIGHT", sb, "BOTTOMRIGHT", 0, tabs and 68 or DOCK_H)
    scroll:EnableMouseWheel(true)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetWidth(Data.SIDEBAR_W_EXPANDED - 2)
    content:SetHeight(1)
    scroll:SetScrollChild(content)

    scroll:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = math.max(0, content:GetHeight() - self:GetHeight())
        local nextVal = math.max(0, math.min(maxScroll, self:GetVerticalScroll() - delta * 24))
        self:SetVerticalScroll(nextVal)
    end)

    -- "+ Add Category" footer button (bags only)
    local addCatBtn
    if not isBankSidebar then
        addCatBtn = CreateFrame("Button", nil, sb)
        addCatBtn:SetHeight(24)
        addCatBtn:SetPoint("BOTTOMLEFT", sb, "BOTTOMLEFT", 6, 4)
        addCatBtn:SetPoint("BOTTOMRIGHT", sb, "BOTTOMRIGHT", -(DOCK_H + 2), 4)
        local aBg = addCatBtn:CreateTexture(nil, "BACKGROUND")
        aBg:SetAllPoints(addCatBtn)
        Theme.Paint(aBg, "btn", 0.85)
        local aBorder = Theme.PaintBorder(CreateInsetBorder(addCatBtn, 1), "edge", 0.85)
        local aLbl = addCatBtn:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(aLbl, 11, "")
        aLbl:SetPoint("CENTER")
        aLbl:SetText(L("add_category"))
        Theme.PaintText(aLbl, "text", 1)
        if tabs then
            aBg:Hide()
            ns.Painted.Rounded(addCatBtn)
            ns.Painted.RimBorder(aBorder)
            aLbl:SetText("+")
            Theme.SetFont(aLbl, 15, "")
        end

        addCatBtn:SetScript("OnEnter", function()
            local ar, ag, ab = Theme.Accent()
            SetInsetBorderColor(aBorder, ar, ag, ab, 0.95)
            aLbl:SetTextColor(ar, ag, ab, 1)
        end)
        addCatBtn:SetScript("OnLeave", function()
            Theme.PaintBorder(aBorder, "edge", 0.85)
            Theme.PaintText(aLbl, "text", 1)
        end)
        addCatBtn:SetScript("OnClick", function()
            ShowInputPopup({
                message = L("new_category") .. "\n" .. L("cat_name_hint"),
                confirmText = L("create"),
                cancelText = L("cancel"),
                onConfirm = function(name)
                    Categories:AddCustomCategory(name)
                    if onRefresh then onRefresh() end
                end,
            })
        end)
        sb._addCatBtn = addCatBtn
    end

    -- Settings at the foot of the rail, where a bag column keeps its lock.
    local settingsBtn = CreateFrame("Button", nil, sb)
    settingsBtn:SetSize(24, 24)
    -- The atlas gear sits in a padded square, so its art is drawn larger than the button.
    local gear = settingsBtn:CreateTexture(nil, "ARTWORK")
    gear:SetPoint("CENTER")
    local gearSize = SetGearArt(gear, ATLAS_SETTINGS) and GEAR_ATLAS_SIZE or 24
    gear:SetSize(gearSize, gearSize)
    Theme.PaintVertex(gear, "muted", 0.9)
    -- On hover the game's lit gear covers the resting one; the old art just glows.
    local gearHl = settingsBtn:CreateTexture(nil, "HIGHLIGHT")
    gearHl:SetPoint("CENTER")
    gearHl:SetSize(gearSize, gearSize)
    if not SetGearArt(gearHl, ATLAS_SETTINGS_HOVER) then
        gearHl:SetBlendMode("ADD")
        gearHl:SetAlpha(0.35)
    end
    if tabs then
        local Painted = ns.Painted
        local plate = Painted.Stroke(settingsBtn, Painted.OWN .. "ink_soft.tga", "BACKGROUND", 1,
            Painted.INK[1], Painted.INK[2], Painted.INK[3], 0.9)
        plate:SetPoint("CENTER", 6, 0)
        plate:SetSize(60, 30)
    end
    settingsBtn:SetScript("OnClick", function()
        if ns.Panel and ns.Panel.Open then ns.Panel.Open() end
    end)
    settingsBtn:SetScript("OnEnter", function(self)
        ShowWidgetTooltip(self, _G.SETTINGS or "Settings")
    end)
    settingsBtn:SetScript("OnLeave", HideWidgetTooltip)

    sb._rows = {}
    sb._collapsedGroups = {}
    sb._activeView = isBankSidebar
        and ((Data.GetSetting("bankGroupByCategory") ~= false) and Data.VIEW_ALL or Data.VIEW_MULTIBAG)
        or Data.GetSetting("defaultBagView")
    sb._selectedCat = nil
    sb._draggingIdx = nil

    -- Drop indicator line for category drag-reorder
    local dropLine = content:CreateTexture(nil, "OVERLAY")
    dropLine:SetHeight(2)
    dropLine:SetColorTexture(Theme.Accent())
    dropLine:Hide()
    sb._dropLine = dropLine

    function sb:IsCollapsed()
        return tabs or Data.GetSetting(collapsedKey) == true
    end

    function sb:GetWidthPx()
        if tabs then return TABS_ROOM end
        return self:IsCollapsed() and Data.SIDEBAR_W_COLLAPSED or Data.SIDEBAR_W_EXPANDED
    end

    local function UpdateCollapseVisual()
        local collapsed = sb:IsCollapsed()
        local w = tabs and TABS_W or sb:GetWidthPx()
        sb:SetWidth(w)
        content:SetWidth(tabs and w or w - 2)
        tLabel:SetShown(not collapsed)
        tIcon:SetTexCoord(collapsed and 1 or 0, collapsed and 0 or 1, 0, 1)
        if addCatBtn then
            addCatBtn:SetShown(tabs or not collapsed)
            if tabs then
                addCatBtn:ClearAllPoints()
                addCatBtn:SetSize(28, 24)
                addCatBtn:SetPoint("BOTTOM", sb, "BOTTOM", -3, 36)
            end
        end
        settingsBtn:ClearAllPoints()
        if tabs then
            settingsBtn:SetPoint("BOTTOM", sb, "BOTTOM", -3, 6)
        elseif collapsed then
            settingsBtn:SetPoint("BOTTOM", sb, "BOTTOM", 0, 5)
        else
            settingsBtn:SetPoint("BOTTOMRIGHT", sb, "BOTTOMRIGHT", -6, 4)
        end
    end

    toggleBtn:SetScript("OnClick", function()
        if ns.db then
            ns.db[collapsedKey] = not sb:IsCollapsed()
        end
        UpdateCollapseVisual()
        sb:Rebuild(sb._lastCounts or {}, sb._lastTotal or 0)
        if onRefresh then onRefresh() end
    end)

    toggleBtn:SetScript("OnEnter", function(self)
        ShowWidgetTooltip(self, sb:IsCollapsed() and L("expand_sidebar") or L("collapse_sidebar"))
    end)
    toggleBtn:SetScript("OnLeave", HideWidgetTooltip)

    -- Row scripts are made once and read the row's current spec, so a rebuild (every bag
    -- refresh) creates no new functions for the rows.
    local function RowOnClick(self, btn)
        if ns.Header and ns.Header.ClearActiveSearchFocus then
            ns.Header.ClearActiveSearchFocus(false)
        end
        local spec = self._spec
        if spec and spec.onClick then spec.onClick(self, btn) end
    end

    local function RowOnEnter(self)
        local spec = self._spec
        if spec and (self._collapsed or spec.tooltip) then
            ShowWidgetTooltip(self, spec.tooltip or spec.label)
        end
    end

    local function RowDragUpdate(self)
        if not sb._draggingIdx then
            self:SetScript("OnUpdate", nil)
            dropLine:Hide()
            return
        end
        local _, cy = GetCursorPosition()
        local scale = self:GetEffectiveScale() or 1
        cy = cy / scale
        local bestRow, bestDist, lowestRow, lowestBot
        for _, r in ipairs(sb._rows) do
            if r:IsVisible() and r._catIndex and r._catIndex ~= sb._draggingIdx then
                local top, bot = r:GetTop(), r:GetBottom()
                if top then
                    local dist = math.abs(cy - top)
                    if not bestDist or dist < bestDist then
                        bestDist = dist
                        bestRow = r
                    end
                end
                if bot and (not lowestBot or bot < lowestBot) then
                    lowestBot = bot
                    lowestRow = r
                end
            end
        end
        dropLine:ClearAllPoints()
        if lowestBot and cy < lowestBot and lowestRow then
            dropLine:SetPoint("TOPLEFT", lowestRow, "BOTTOMLEFT", 0, 0)
            dropLine:SetPoint("TOPRIGHT", lowestRow, "BOTTOMRIGHT", 0, 0)
            dropLine:Show()
        elseif bestRow then
            dropLine:SetPoint("BOTTOMLEFT", bestRow, "TOPLEFT", 0, 0)
            dropLine:SetPoint("BOTTOMRIGHT", bestRow, "TOPRIGHT", 0, 0)
            dropLine:Show()
        else
            dropLine:Hide()
        end
    end

    local function RowOnDragStart(self)
        sb._draggingIdx = self._catIndex
        dropLine:SetColorTexture(Theme.Accent())
        self:SetScript("OnUpdate", RowDragUpdate)
    end

    local function RowOnDragStop(self)
        self:SetScript("OnUpdate", nil)
        local fromIdx = sb._draggingIdx
        sb._draggingIdx = nil
        dropLine:Hide()
        if not fromIdx then return end
        local _, cy = GetCursorPosition()
        local scale = self:GetEffectiveScale() or 1
        cy = cy / scale
        local bestIdx, bestDist
        for _, r in ipairs(sb._rows) do
            if r:IsVisible() and r._catIndex and r._catIndex ~= fromIdx then
                local top = r:GetTop()
                if top then
                    local dist = math.abs(cy - top)
                    if not bestDist or dist < bestDist then
                        bestDist = dist
                        bestIdx = r._catIndex
                    end
                end
            end
        end
        -- Dropping below the last row moves the section to the very end.
        local lowest
        for _, r in ipairs(sb._rows) do
            if r:IsVisible() and r._catIndex and r._catIndex ~= fromIdx then
                local bottom = r:GetBottom()
                if bottom and (not lowest or bottom < lowest) then lowest = bottom end
            end
        end
        if lowest and cy < lowest then
            bestIdx = #Categories:GetCategories() + 1
        end
        if bestIdx then
            Categories:ReorderCategory(fromIdx, bestIdx)
            if onRefresh then onRefresh() end
        end
    end

    local function AcquireRow(idx)
        local row = sb._rows[idx]
        if row then return row end

        row = CreateFrame("Button", nil, content)
        row:SetHeight(Data.SIDEBAR_BTN_H)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", RowOnClick)
        row:SetScript("OnEnter", RowOnEnter)
        row:SetScript("OnLeave", HideWidgetTooltip)

        local bar = row:CreateTexture(nil, "OVERLAY")
        bar:SetWidth(3)
        bar:SetPoint("TOPLEFT", row, "TOPLEFT", 1, -2)
        bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 1, 2)
        bar:Hide()
        row._bar = bar

        local hl = row:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(row)
        hl:SetColorTexture(1, 1, 1, 0.06)

        local activeBg = row:CreateTexture(nil, "BACKGROUND")
        activeBg:SetAllPoints(row)
        activeBg:SetColorTexture(1, 1, 1, 0.07)
        activeBg:Hide()
        row._activeBg = activeBg

        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(Data.SIDEBAR_ICON_SIZE, Data.SIDEBAR_ICON_SIZE)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row._icon = icon

        -- Group rows only: a real arrow instead of a letter in the label.
        local chevron = Theme.CreateChevron(row, 9)
        chevron:SetPoint("LEFT", row, "LEFT", 6, 0)
        chevron:Hide()
        row._chevron = chevron

        local text = row:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(text, 11, "")
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
        row._text = text

        local count = row:CreateFontString(nil, "OVERLAY")
        Theme.SetFont(count, 10, "")
        count:SetJustifyH("RIGHT")
        row._count = count

        sb._rows[idx] = row
        return row
    end

    local function OpenCategoryContextMenu(row, catIndex, cat)
        local cats = Categories:GetCategories()
        local menu = {}

        if Categories:CanAssignToCategory(catIndex) or cat.isPinned or cat.isJunk then
            menu[#menu + 1] = {
                text = cat.isPinned and L("pin_plus_tip") or L("assign_plus_tip"),
                onClick = function()
                    Select.EnterAssignSelectMode(catIndex)
                end,
            }
        end

        if not cat.isPinned and not cat.isRecent and not cat.isReagentBag and not cat.isSpecialBag then
            menu[#menu + 1] = {
                text = L("rename"),
                onClick = function()
                    ShowInputPopup({
                        message = L("enter_new_name"),
                        placeholder = cat.name,
                        confirmText = L("confirm"),
                        cancelText = L("cancel"),
                        onConfirm = function(txt)
                            Categories:RenameCategory(catIndex, txt)
                            if onRefresh then onRefresh() end
                        end,
                    })
                end,
            }
            menu[#menu + 1] = {
                text = L("change_icon"),
                onClick = function()
                    ShowIconPicker(catIndex, function()
                        if onRefresh then onRefresh() end
                    end)
                end,
            }
        end

        if cat.isPinned then
            menu[#menu + 1] = {
                text = L("clear"),
                onClick = function()
                    Data.ClearAllPins()
                    if onRefresh then onRefresh() end
                end,
            }
        elseif cat.isRecent then
            menu[#menu + 1] = {
                text = L("clear"),
                onClick = function()
                    Data.ClearRecentItems()
                    if onRefresh then onRefresh() end
                end,
            }
        end

        -- Turned-off categories leave the sidebar; Settings > Categories brings them back.
        if not cat.isUserCreated and Categories:CanDisableCategory(cat) then
            menu[#menu + 1] = {
                text = L("cat_turn_off"),
                onClick = function()
                    Categories:DisableDefaultCategory(catIndex, true)
                    if sb._selectedCat == catIndex then sb._selectedCat = nil end
                    if onRefresh then onRefresh() end
                end,
            }
        end

        if not cat.noGroup then
            if cat.groupName then
                menu[#menu + 1] = {
                    text = L("ungroup", Categories:GroupDisplayName(cat.groupName)),
                    onClick = function()
                        Categories:UngroupCategory(catIndex)
                        if onRefresh then onRefresh() end
                    end,
                }
            else
                local groupNames = Categories:GetGroupNames()
                for _, gn in ipairs(groupNames) do
                    menu[#menu + 1] = {
                        text = L("add_to_group") .. ": " .. Categories:GroupDisplayName(gn),
                        onClick = function()
                            Categories:AddToGroup(catIndex, gn)
                            if onRefresh then onRefresh() end
                        end,
                    }
                end
                if #cats >= 2 then
                    menu[#menu + 1] = {
                        text = L("create_group_with"),
                        onClick = function()
                            ShowInputPopup({
                                message = L("create_group_with") .. "\n" .. L("cat_name_hint"),
                                confirmText = L("create"),
                                cancelText = L("cancel"),
                                onConfirm = function(gn)
                                    if type(gn) == "string" and not gn:match("^%s*$") then
                                        gn = gn:match("^%s*(.-)%s*$")
                                        Categories:AddToGroup(catIndex, gn)
                                        Categories:SetGroupNameCustom(gn, true)
                                        if onRefresh then onRefresh() end
                                    end
                                end,
                            })
                        end,
                    }
                end
            end
        end

        if cat.isUserCreated then
            menu[#menu + 1] = {
                text = L("set_auto_rule"),
                onClick = function()
                    ShowInputPopup({
                        message = L("auto_rule_prompt"),
                        placeholder = cat.rule or "",
                        maxLetters = 160,
                        confirmText = L("apply"),
                        cancelText = L("cancel"),
                        onConfirm = function(txt)
                            Categories:SetCustomCategoryRule(catIndex, txt)
                            if onRefresh then onRefresh() end
                        end,
                    })
                end,
            }
            if cat.rule and cat.rule ~= "" then
                menu[#menu + 1] = {
                    text = L("clear_auto_rule"),
                    onClick = function()
                        Categories:SetCustomCategoryRule(catIndex, nil)
                        if onRefresh then onRefresh() end
                    end,
                }
            end
            menu[#menu + 1] = {
                text = L("delete"),
                danger = true,
                onClick = function()
                    ShowConfirmPopup({
                        message = L("delete_custom_confirm", cat.name),
                        confirmText = L("delete"),
                        cancelText = L("cancel"),
                        onConfirm = function()
                            Categories:RemoveCustomCategory(catIndex)
                            if sb._selectedCat == catIndex then sb._selectedCat = nil end
                            if onRefresh then onRefresh() end
                        end,
                    })
                end,
            }
        end

        if #menu > 0 then
            ShowContextMenu(row, menu)
        end
    end

    local function OpenGroupContextMenu(row, groupName)
        ShowContextMenu(row, {
            {
                text = L("rename_group"),
                onClick = function()
                    ShowInputPopup({
                        message = L("enter_new_name"),
                        placeholder = Categories:GroupDisplayName(groupName),
                        confirmText = L("confirm"),
                        cancelText = L("cancel"),
                        onConfirm = function(txt)
                            Categories:RenameGroup(groupName, txt)
                            if onRefresh then onRefresh() end
                        end,
                    })
                end,
            },
            {
                text = L("disband_group"),
                danger = true,
                onClick = function()
                    Categories:DisbandGroup(groupName)
                    if onRefresh then onRefresh() end
                end,
            },
        })
    end

    function sb:SetActiveView(view)
        self._activeView = view
        self._selectedCat = nil
    end

    function sb:GetActiveView()
        return self._activeView
    end

    function sb:GetSelectedCategory()
        return self._selectedCat
    end

    function sb:Rebuild(counts, totalCount)
        sb._lastCounts = counts or {}
        sb._lastTotal = totalCount or 0
        UpdateCollapseVisual()

        for _, r in ipairs(sb._rows) do r:Hide() end
        dropLine:Hide()

        local collapsed = sb:IsCollapsed()
        local rowH = collapsed and Data.SIDEBAR_BTN_H_COLLAPSED or Data.SIDEBAR_BTN_H
        if tabs then rowH = TAB_H end
        local ar, ag, ab = Theme.Accent()
        local rowIdx = 0
        local y = -2
        local dc = ns.accountDB and ns.accountDB.disabledCategories

        local function AddRow(spec)
            rowIdx = rowIdx + 1
            local row = AcquireRow(rowIdx)
            local indent = (not collapsed and spec.indent) or 0
            local pad = tabs and 0 or (collapsed and 3 or Data.SIDEBAR_PAD)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", content, "TOPLEFT", pad + indent, y)
            row:SetPoint("TOPRIGHT", content, "TOPRIGHT", -pad, y)
            row:SetHeight(rowH)

            row._bar:SetColorTexture(ar, ag, ab, 1)
            row._bar:SetShown(spec.active == true)
            row._activeBg:SetShown(spec.active == true)

            if collapsed then
                row._icon:SetSize(Data.SIDEBAR_ICON_SIZE_COLLAPSED, Data.SIDEBAR_ICON_SIZE_COLLAPSED)
                row._icon:ClearAllPoints()
                row._icon:SetPoint("CENTER", row, "CENTER", 0, 0)
                row._text:Hide()
                row._count:Hide()
            else
                row._icon:SetSize(Data.SIDEBAR_ICON_SIZE, Data.SIDEBAR_ICON_SIZE)
                row._icon:ClearAllPoints()
                row._icon:SetPoint("LEFT", row, "LEFT", spec.isGroup and 19 or 6, 0)
                row._text:ClearAllPoints()
                row._text:SetPoint("LEFT", row._icon, "RIGHT", 6, 0)
                row._text:SetPoint("RIGHT", row._count, "LEFT", -4, 0)
                row._text:Show()
                row._count:ClearAllPoints()
                row._count:SetPoint("RIGHT", row, "RIGHT", -6, 0)
                row._count:Show()
            end

            row._icon:SetTexture(spec.icon or 134400)
            row._chevron:SetShown(spec.isGroup == true and not collapsed)
            if spec.isGroup then
                row._chevron:SetCollapsed(spec.groupCollapsed == true)
                row._chevron:SetVertexColor(ar, ag, ab, 0.95)
            end

            row._text:SetText(spec.label or "")
            if spec.active then
                row._text:SetTextColor(1, 1, 1, 1)
            elseif spec.isGroup then
                row._text:SetTextColor(ar, ag, ab, 0.95)
            else
                Theme.PaintText(row._text, "text", 1)
            end

            if spec.countText then
                row._count:SetText(spec.countText)
                Theme.PaintText(row._count, "muted", 1)
            else
                row._count:SetText("")
            end

            row._spec = spec
            row._collapsed = collapsed
            row:SetScript("OnReceiveDrag", spec.onReceiveDrag)
            if tabs then PaintTab(row, rowIdx, spec.active == true) end
            row._catIndex = spec.catIndex
            if spec.movable then
                row:RegisterForDrag("LeftButton")
                row:SetScript("OnDragStart", RowOnDragStart)
                row:SetScript("OnDragStop", RowOnDragStop)
            else
                row:RegisterForDrag()
                row:SetScript("OnUpdate", nil)
                row:SetScript("OnDragStart", nil)
                row:SetScript("OnDragStop", nil)
            end

            row:Show()
            y = y - (rowH + 1)
        end

        -- Fixed top views
        AddRow({
            label = L("all_items"),
            icon = TEX_BAG_BTN,
            countText = tostring(sb._lastTotal),
            active = (sb._activeView == Data.VIEW_ALL and sb._selectedCat == nil),
            onClick = function()
                sb._activeView = Data.VIEW_ALL
                sb._selectedCat = nil
                if onViewChanged then onViewChanged(Data.VIEW_ALL) end
            end,
        })

        AddRow({
            label = isBankSidebar and L("onebank") or L("onebag"),
            icon = 133633,
            active = (sb._activeView == Data.VIEW_ONEBAG),
            onClick = function()
                sb._activeView = Data.VIEW_ONEBAG
                sb._selectedCat = nil
                if onViewChanged then onViewChanged(Data.VIEW_ONEBAG) end
            end,
        })

        AddRow({
            label = isBankSidebar and L("all_bank_tabs") or L("multibag"),
            icon = 132761,
            active = (sb._activeView == Data.VIEW_MULTIBAG),
            onClick = function()
                sb._activeView = Data.VIEW_MULTIBAG
                sb._selectedCat = nil
                if onViewChanged then onViewChanged(Data.VIEW_MULTIBAG) end
            end,
        })

        y = y - 6 -- small divider space before categories

        -- Categories & groups
        local cats = Categories:GetCategories()
        local seenGroups = {}
        local seenCats = {}

        local function IsCatVisible(cat, ci)
            local cnt = (sb._lastCounts and sb._lastCounts[ci]) or 0
            if Categories:IsCategoryOff(cat, dc) then return false end
            if cnt == 0 and not cat.isPinned and not cat.isRecent and not cat.isUserCreated then
                return false
            end
            return true
        end

        local function AddCategoryRow(cat, ci, gn)
            local cnt = (sb._lastCounts and sb._lastCounts[ci]) or 0
            AddRow({
                catIndex = ci,
                label = cat.name,
                icon = cat.icon or 134400,
                countText = tostring(cnt),
                indent = (gn and not collapsed) and Data.SIDEBAR_INDENT or 0,
                movable = not cat.noMove,
                tooltip = (cat.isUserCreated and cat.rule and cat.rule ~= "" and (cat.name .. " [" .. cat.rule .. "]"))
                    or nil,
                active = (sb._activeView == Data.VIEW_ALL and sb._selectedCat == ci),
                onClick = function(self, btn)
                    if CursorHasItem and CursorHasItem() then
                        if Select.HandleCursorDropOnCategory(ci) then return end
                    end
                    if btn == "RightButton" then
                        OpenCategoryContextMenu(self, ci, cat)
                        return
                    end
                    sb._activeView = Data.VIEW_ALL
                    if sb._selectedCat == ci then
                        sb._selectedCat = nil
                    else
                        sb._selectedCat = ci
                    end
                    if onSelectCategory then onSelectCategory(sb._selectedCat) end
                end,
                onReceiveDrag = function()
                    Select.HandleCursorDropOnCategory(ci)
                end,
            })
        end

        for ci, cat in ipairs(cats) do
            if not seenCats[ci] and IsCatVisible(cat, ci) then
                local gn = cat.groupName
                if gn and not collapsed and not seenGroups[gn] then
                    seenGroups[gn] = true
                    local isGrpCollapsed = sb._collapsedGroups[gn] == true
                    local grpCount = 0
                    for gi, gc in ipairs(cats) do
                        if gc.groupName == gn then
                            grpCount = grpCount + ((sb._lastCounts and sb._lastCounts[gi]) or 0)
                        end
                    end
                    AddRow({
                        label = Categories:GroupDisplayName(gn),
                        groupCollapsed = isGrpCollapsed,
                        icon = 132596,
                        countText = tostring(grpCount),
                        isGroup = true,
                        onClick = function(self, btn)
                            if btn == "RightButton" then
                                OpenGroupContextMenu(self, gn)
                            else
                                sb._collapsedGroups[gn] = not isGrpCollapsed
                                sb:Rebuild(sb._lastCounts, sb._lastTotal)
                            end
                        end,
                    })
                    for gi, gc in ipairs(cats) do
                        if gc.groupName == gn and IsCatVisible(gc, gi) then
                            seenCats[gi] = true
                            if not isGrpCollapsed then
                                AddCategoryRow(gc, gi, gn)
                            end
                        end
                    end
                else
                    seenCats[ci] = true
                    if not gn or collapsed or not sb._collapsedGroups[gn] then
                        AddCategoryRow(cat, ci, gn)
                    end
                end
            end
        end

        content:SetHeight(math.max(1, math.abs(y) + 8))
    end

    UpdateCollapseVisual()
    return sb
end
