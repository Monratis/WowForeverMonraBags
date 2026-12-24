-- MonraBagSystem: small themed building blocks for the addon's own dialogs (the full-bag prompt and the
-- setup guide), so they wear the same colors, fonts and window craft as the bag window.
local _, ns = ...

local Theme = ns.Theme
local CreateInsetBorder = ns.CreateInsetBorder
local SetInsetBorderColor = ns.SetInsetBorderColor
local RegisterEscapeClose = ns.RegisterEscapeClose
local ShowWidgetTooltip, HideWidgetTooltip = ns.ShowWidgetTooltip, ns.HideWidgetTooltip

local Dialog = {}
ns.Dialog = Dialog

local TEX_CLOSE = "Interface\\AddOns\\MonraBagSystem\\media\\close"
-- Dialogs sit over the game world and carry text: far less see-through than the bag window.
local MIN_OPACITY = 92

function Dialog.Text(parent, size, role, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    Theme.SetFont(fs, size or 12)
    Theme.PaintText(fs, role or "text", 1)
    fs:SetJustifyH("LEFT")
    return fs
end

-- A movable, escape-closable window in the current theme with a title and a close button.
function Dialog.NewWindow(name, width, height, title)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetSize(width, height)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    if MonraScale then MonraScale.Register(f, { fit = true }) end

    Theme.ApplyWindowBackground(f, MIN_OPACITY)
    Theme.CreateWindowSeam(f)

    f.title = f:CreateFontString(nil, "OVERLAY")
    Theme.SetTitleFont(f.title, 18)
    Theme.PaintText(f.title, "text", 1)
    f.title:SetPoint("TOP", f, "TOP", 0, -12)
    f.title:SetText(title or "")

    local close = ns.Header.MakeIconButton(f, TEX_CLOSE, 22, function() f:Hide() end, _G.CLOSE)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
    f.close = close

    RegisterEscapeClose(f)
    Theme.OnRestyle(function()
        Theme.ApplyWindowBackground(f, MIN_OPACITY)
    end)
    return f
end

-- Controller (Monra - Libraries' MonraGamepad): the D-pad walks the dialog's own buttons, A clicks, LT / RT scroll,
-- B closes. Call it once the dialog is built: a later SetScript on OnShow / OnHide would drop its hooks.
-- opts.beside: a pop-up that comes by itself takes the pad only when the player hands it over.
function Dialog.AttachPad(f, opts)
    local pad = _G.MonraGamepad
    if not (type(pad) == "table" and type(pad.AttachNav) == "function") then return end
    opts = opts or {}
    opts.auto = true
    f.close.padSkip = true -- B does that
    opts.promptBar = pad.CreatePromptBar and pad.CreatePromptBar(f, { { key = "A", label = _G.OKAY or "OK" },
        { key = "B", label = _G.CLOSE or "Close" } }, { height = 24, below = true })
    f.gamepadNav = pad.AttachNav(f, opts)
end

-- A flat card: darker plate with a faint edge, used to group content inside a dialog.
function Dialog.Card(parent, w, h)
    local c = CreateFrame("Frame", nil, parent)
    c:SetSize(w, h)
    local bg = c:CreateTexture(nil, "BACKGROUND", nil, 1)
    bg:SetAllPoints(c)
    Theme.Paint(bg, "field", 0.70)
    Theme.PaintBorder(CreateInsetBorder(c, 1), "edge", 0.55)
    return c
end

-- A text button framed like the header buttons; accent frame and text on hover.
function Dialog.Button(parent, label, width, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 100, 24)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(b)
    Theme.Paint(bg, "btn", 0.90)
    b._border = Theme.PaintBorder(CreateInsetBorder(b, 1), "edge", 0.80)
    b.label = Dialog.Text(b, 12, "text")
    b.label:SetPoint("CENTER")
    b.label:SetJustifyH("CENTER")
    b.label:SetText(label or "")
    b:SetScript("OnEnter", function(self)
        if not self:IsEnabled() then return end
        local r, g, bl = Theme.Accent()
        SetInsetBorderColor(self._border, r, g, bl, 1)
        self.label:SetTextColor(r, g, bl, 1)
    end)
    b:SetScript("OnLeave", function(self)
        Theme.PaintBorder(self._border, "edge", 0.80)
        Theme.PaintText(self.label, "text", 1)
    end)
    b:SetScript("OnDisable", function(self) self:SetAlpha(0.40) end)
    b:SetScript("OnEnable", function(self) self:SetAlpha(1) end)
    b:SetScript("OnClick", onClick)
    function b:SetLabel(text) self.label:SetText(text) end
    return b
end

-- A selectable tile: accent frame and tint while chosen. `onPaint(tile, chosen)` may restyle extras.
function Dialog.Tile(parent, w, h, onClick)
    local t = CreateFrame("Button", nil, parent)
    t:SetSize(w, h)
    t.fill = t:CreateTexture(nil, "BACKGROUND", nil, 1)
    t.fill:SetAllPoints(t)
    t._border = CreateInsetBorder(t, 1)
    local hover = t:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(t)
    hover:SetColorTexture(1, 1, 1, 0.06)
    function t:SetChosen(chosen)
        self._chosen = chosen
        if chosen then
            local r, g, b = Theme.Accent()
            self.fill:SetColorTexture(r, g, b, 0.18)
            SetInsetBorderColor(self._border, r, g, b, 1)
        else
            Theme.Paint(self.fill, "field", 0.70)
            Theme.PaintBorder(self._border, "edge", 0.55)
        end
    end
    t:SetScript("OnClick", onClick)
    t:SetChosen(false)
    return t
end

-- A small themed check box bound to a boolean setting. The label and tooltip reuse the settings panel's texts.
function Dialog.Check(parent, label, tip, get, set)
    local c = CreateFrame("Button", nil, parent)
    c:SetSize(220, 20)
    local box = CreateFrame("Frame", nil, c)
    box:SetSize(14, 14)
    box:SetPoint("LEFT", c, "LEFT", 0, 0)
    local boxBg = box:CreateTexture(nil, "BACKGROUND")
    boxBg:SetAllPoints(box)
    Theme.Paint(boxBg, "field", 1)
    c._box = Theme.PaintBorder(CreateInsetBorder(box, 1), "edge2", 1)
    local mark = box:CreateTexture(nil, "ARTWORK")
    mark:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -3)
    mark:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
    mark:SetTexture("Interface\\Buttons\\WHITE8X8")
    c.label = Dialog.Text(c, 12, "text")
    c.label:SetPoint("LEFT", box, "RIGHT", 8, 0)
    c.label:SetPoint("RIGHT", c, "RIGHT", 0, 0)
    c.label:SetWordWrap(false)
    c.label:SetText(label or "")

    function c:Sync()
        local on = get() == true
        local r, g, b = Theme.Accent()
        mark:SetVertexColor(r, g, b, 1)
        mark:SetShown(on)
        Theme.PaintText(self.label, on and "text" or "muted", 1)
    end
    c:SetScript("OnClick", function(self)
        set(get() ~= true)
        self:Sync()
    end)
    c:SetScript("OnEnter", function(self)
        local r, g, b = Theme.Accent()
        SetInsetBorderColor(self._box, r, g, b, 1)
        if tip then ShowWidgetTooltip(self, label, tip) end
    end)
    c:SetScript("OnLeave", function(self)
        Theme.PaintBorder(self._box, "edge2", 1)
        HideWidgetTooltip()
    end)
    c:Sync()
    return c
end

-- An item icon in a slot-like plate with a quality colored border.
function Dialog.ItemIcon(parent, size)
    local s = CreateFrame("Button", nil, parent)
    s:SetSize(size, size)
    local bg = s:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(s)
    bg:SetColorTexture(0, 0, 0, 0.85)
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetPoint("TOPLEFT", s, "TOPLEFT", 2, -2)
    s.icon:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -2, 2)
    s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    s._border = CreateInsetBorder(s, 2)
    s.count = s:CreateFontString(nil, "OVERLAY")
    Theme.SetFont(s.count, math.max(10, math.floor(size / 3.2)), "OUTLINE")
    s.count:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -3, 3)
    function s:SetItem(texture, quality, count)
        self.icon:SetTexture(texture or 134400)
        local r, g, b = ns.QualityColor(quality)
        SetInsetBorderColor(self._border, r, g, b, 1)
        self.count:SetText((count and count > 1) and tostring(count) or "")
    end
    return s
end
