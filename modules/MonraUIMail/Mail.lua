-- Mail: the game's mail windows in Monra UI's look (the work is in MonraUI/Skin.lua) and the helpers of the mail
-- window. Everything is ours: no script is set on the game's frames and no field is written on them; we only call
-- the game's own mail functions, the way its buttons do.
local F = MonraUI
local UI = F.UI
local S = UI.STYLE

-- the API other addons may call (Send.lua: MonraUIMail.AttachBagItem)
MonraUIMail = MonraUIMail or {}
local ns = MonraUIMail
ns.UI = UI

-- one clock for every helper that looks at the open mail window (a helper is added once, when the module builds)
local tickers = {}
local clock = CreateFrame("Frame")
local wasOpen
local acc = 0
clock:SetScript("OnUpdate", function(_, elapsed)
    local open = _G.MailFrame ~= nil and MailFrame:IsShown() and true or false
    if not (open or wasOpen) then
        acc = 0
        return
    end
    acc = acc + elapsed
    if open == wasOpen and acc < 0.1 then return end
    local dt = acc
    acc = 0
    wasOpen = open
    for _, fn in ipairs(tickers) do
        local ok, err = pcall(fn, dt)
        if not ok then geterrorhandler()(err) end
    end
end)
function ns.Every(fn)
    tickers[#tickers + 1] = fn
end

local postyLoaded
function ns.HasPosty()
    if postyLoaded == nil then
        postyLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Posty_Forever")) and true or false
    end
    return postyLoaded
end

-- copper as "12g 3s 4c"; plain for a subject line, coloured for the chat
function ns.Money(copper, plain)
    copper = math.floor(tonumber(copper) or 0)
    local g, s, c = math.floor(copper / 10000), math.floor(copper % 10000 / 100), copper % 100
    if plain then return ("%dg %ds %dc"):format(g, s, c) end
    return ("|cffffd700%d|rg |cffc7c7cf%d|rs |cffeda55f%d|rc"):format(g, s, c)
end

-- a flat button of the theme, with a line of text and a tooltip
function ns.Button(parent, text, width, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height)
    UI.Skin.Button(b, "gold")
    b.label = UI.Font(b, 12, "CENTER")
    b.label:SetPoint("CENTER")
    b.label:SetText(text)
    UI.Color(b.label, S.text)
    return b
end

-- switches a button on or off: dimmed when it cannot be used
function ns.Enable(b, on)
    b:SetEnabled(on and true or false)
    UI.Skin.Button(b, "gold")
    UI.Color(b.label, on and S.text or S.dim)
end

function ns.Tip(b, title, text)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        if text then GameTooltip:AddLine(text, nil, nil, nil, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- the game's frames exist once its mail addon has loaded
function ns.WhenMailReady(fn)
    local function ready() return _G.MailFrame and _G.InboxFrame and _G.SendMailFrame and _G.OpenMailFrame end
    if ready() then return fn() end
    local waiter = CreateFrame("Frame")
    waiter:RegisterEvent("ADDON_LOADED")
    waiter:SetScript("OnEvent", function(self)
        if not ready() then return end
        self:UnregisterAllEvents()
        fn()
    end)
end

-- Our look of the game's mail windows, after the common skin. Art only: alpha, colours, the text's line limit and
-- the flat plates of the page buttons. Each thing is set once (or when it changes) and kept in `look`.
local look = setmetatable({}, { __mode = "k" }) -- region or button -> what we set on it
local ROW_WIDTH = 246
-- the window: the list (or the names, when writing) on the left, the open letter or the page being written on the right
local WIDTH, HEIGHT, LEFT = 600, 424, 262

local function setAlpha(region, alpha)
    if region and region.SetAlpha then region:SetAlpha(alpha) end
end

-- the page buttons of the inbox: the spellbook arrows are metal, so a flat plate with a text arrow in place of them
-- and of the game's "Prev" / "Next"
local function pageButton(b, arrow)
    if not b then return end
    local m = look[b]
    if not m then
        UI.Skin.PlainButton(b, "gold")
        m = { glyph = UI.Font(b, 18, "CENTER") }
        m.glyph:SetPoint("CENTER", 0, 1)
        m.glyph:SetText(arrow)
        for _, region in ipairs({ b:GetRegions() }) do
            if region:GetObjectType() == "FontString" and region ~= m.glyph then region:SetAlpha(0) end
        end
        look[b] = m
    end
    local on = b:IsEnabled() and true or false
    if m.on ~= on then
        m.on = on
        UI.Color(m.glyph, on and S.text or S.dim)
    end
end

-- an entry box of the send page: its rounded art (named after the box) off, a flat well in its place
local function field(name)
    local box = _G[name]
    if not box then return end
    for _, side in ipairs({ "Left", "Middle", "Right" }) do setAlpha(_G[name .. side], 0) end
    if not look[box] then look[box] = UI.Skin.Plate(box, S.field, 1, 0, S.border, 1) end
end

-- an attachment slot: the stone picture behind it off, a flat well; an attached item's icon is the button's own
local function slot(button)
    if not button or look[button] then return end
    -- everything but the parts an item is shown with (the client names textures by number, so not by picture)
    local keep = {}
    for _, part in pairs({ button.GetNormalTexture and button:GetNormalTexture(),
        button.GetPushedTexture and button:GetPushedTexture(),
        button.GetHighlightTexture and button:GetHighlightTexture(), button.IconBorder, button.IconOverlay,
        button.icon or button.Icon }) do
        keep[part] = true
    end
    for _, region in ipairs({ button:GetRegions() }) do
        if region:GetObjectType() == "Texture" and not keep[region] then region:SetAlpha(0) end
    end
    look[button] = UI.Skin.Plate(button, S.field, 1, 0, S.border, 1)
end

-- the send page: entry boxes, attachment slots and the money at the foot
local function send()
    for _, name in ipairs({ "SendMailNameEditBox", "SendMailSubjectEditBox", "SendMailMoneyGold", "SendMailMoneySilver",
        "SendMailMoneyCopper" }) do
        field(name)
    end
    -- the postage that stood beside the To box goes above it, clear of the RB picture at the end of the tabs
    local cost = _G.SendMailCostMoneyFrame
    if cost and not look[cost] then
        look[cost] = true
        cost:ClearAllPoints()
        cost:SetPoint("TOPLEFT", _G.SendMailFrame, "TOPLEFT", 96, -9)
    end
    for i = 1, ATTACHMENTS_MAX_SEND or 12 do slot(_G["SendMailAttachment" .. i]) end
    for _, name in ipairs({ "SendMailMoneyInset", "SendMailMoneyBg" }) do
        local frame = _G[name]
        if frame and frame.GetRegions and not look[frame] then
            look[frame] = true
            setAlpha(frame.NineSlice, 0) setAlpha(frame.Bg, 0)
            for _, region in ipairs({ frame:GetRegions() }) do
                if region:GetObjectType() == "Texture" then region:SetAlpha(0) end
            end
            UI.Skin.Unbox(frame)
        end
    end
end

-- the metal bars under a page's title (the send and the letter windows): their picture is off, once
local function metalBars(frame)
    if not frame or look[frame] then return end
    look[frame] = true
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "Texture" then
            local tex = region:GetTexture()
            if not UI.Secret(tex) and tex and tostring(tex) == "130968" then
                region:SetAlpha(0)
            end
        end
    end
end

-- The game lets only the letter's icon be clicked: its click area is stretched over the whole row, as in a mail
-- program, with a wash under the mouse. The expiry text keeps its tooltip but lets clicks through to the row.
local function wholeRow(i, row, width)
    local button = _G["MailItem" .. i .. "Button"]
    if not (button and button.SetHitRectInsets) then return end
    button:SetHitRectInsets(-4, -(width - 4 - button:GetWidth()), -3, -5)
    local expire = _G["MailItem" .. i .. "ExpireTime"]
    if expire and expire.SetMouseClickEnabled then expire:SetMouseClickEnabled(false) end
    if not look[button] then
        look[button] = button:CreateTexture(nil, "HIGHLIGHT")
        look[button]:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -2)
        look[button]:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -2, 2)
        look[button]:SetColorTexture(1, 0.93, 0.73, 0.08)
    end
end

-- Inbox and Send Mail: the game's own tabs, dressed as the mail buttons under them and set in a row over the list.
-- The game sizes them and moves their words again when a page changes, so both are looked at on every pass.
local TAB_WIDTH, TAB_HEIGHT = 121, 22

local function paintTab(tab)
    if not tab then return end
    local m = look[tab]
    if not m then
        for _, region in ipairs({ tab:GetRegions() }) do
            if region:GetObjectType() == "Texture" then region:SetAlpha(0) end
        end
        m = { box = UI.Skin.Round(tab, 1) }
        look[tab] = m
        tab:SetHitRectInsets(0, 0, 0, 0)
    end
    if math.abs(tab:GetWidth() - TAB_WIDTH) > 0.5 then tab:SetSize(TAB_WIDTH, TAB_HEIGHT) end
    local label = tab:GetFontString()
    local picked = tab.LeftActive and tab.LeftActive:IsShown() and true or false
    if label then
        local point, to, _, x, y = label:GetPoint(1)
        if label:GetNumPoints() ~= 1 or point ~= "CENTER" or to ~= tab or x ~= 0 or y ~= 0 then
            label:ClearAllPoints()
            label:SetPoint("CENTER", tab, "CENTER", 0, 0)
        end
        UI.Color(label, picked and S.text or S.dim)
    end
    if m.picked ~= picked then
        m.picked = picked
        if picked then
            m.box.Set({ 0.27, 0.22, 0.12 }, { 0.89, 0.75, 0.47 }, 0.95)
        else
            m.box.Set({ 0.16, 0.15, 0.14 }, { 0.28, 0.26, 0.22 }, 0.85)
        end
    end
end

-- the pages of the window lie over the tabs and would take their clicks
local function liftTabs()
    local frame = _G.MailFrame
    for _, tab in ipairs({ _G.MailFrameTab1, _G.MailFrameTab2 }) do
        if frame and tab and tab:GetFrameLevel() < frame:GetFrameLevel() + 20 then
            tab:SetFrameLevel(frame:GetFrameLevel() + 20)
        end
    end
end

local function paintTabs()
    liftTabs()
    paintTab(_G.MailFrameTab1)
    paintTab(_G.MailFrameTab2)
end

local seatLetter -- below, with the layout

-- a letter left open would lie over the page being written. (Kit.Dismiss, never HideUIPanel: that taints the game's
-- panels. With the controller the game's windows are its own to close.)
local function closeLetterOnSend()
    local page, open = _G.SendMailFrame, _G.OpenMailFrame
    if page and open and page:IsShown() and open:IsShown() and not InCombatLockdown() then UI.Kit.Dismiss(open) end
end

local daysText -- how long the open letter still stays, on the sender's line

-- a page arrow with nowhere to go is out of sight: the game only disables it (its own, and the controller's two
-- corner triangles). Alpha, so the game's own showing and hiding stays in charge.
local function pageArrows()
    local inbox = _G.InboxFrame
    if not inbox then return end
    for _, key in ipairs({ "PrevPageButton", "NextPageButton", "PageTurnIndicatorLeft", "PageTurnIndicatorRight" }) do
        local b = inbox[key]
        if b then
            local alpha = b:IsEnabled() and 1 or 0
            if math.abs(b:GetAlpha() - alpha) > 0.01 then b:SetAlpha(alpha) end
        end
    end
end

-- the card of the letter being read is lit, an unread one carries a gold bar; the open letter's days are written
local function markRows()
    closeLetterOnSend()
    seatLetter()
    paintTabs()
    pageArrows()
    local open = _G.OpenMailFrame and OpenMailFrame:IsShown() and _G.InboxFrame and InboxFrame.openMailID or 0
    for i = 1, INBOXITEMS_TO_DISPLAY or 7 do
        local row, button = _G["MailItem" .. i], _G["MailItem" .. i .. "Button"]
        local m = row and look[row]
        if m and button then
            local read = button:IsShown() and button.index and select(9, GetInboxHeaderInfo(button.index))
            m.unread:SetShown(button:IsShown() and not UI.Secret(read) and not read)
            local picked = open > 0 and button:IsShown() and button.index == open
            if m.picked ~= picked then
                m.picked = picked
                if picked then
                    m.Set({ 0.27, 0.22, 0.12 }, { 0.89, 0.75, 0.47 }, 0.95)
                else
                    m.Set({ 0.16, 0.15, 0.14 }, { 0.28, 0.26, 0.22 }, 0.85)
                end
            end
        end
    end
    if daysText then
        local days = open > 0 and select(7, GetInboxHeaderInfo(open))
        local text = ""
        if not UI.Secret(days) and days then
            text = days >= 1 and ("%d days left"):format(math.floor(days)) or "less than a day left"
        end
        if daysText:GetText() ~= text then daysText:SetText(text) end
    end
end

-- one letter's row as a flat card, wide as the window allows; an empty row shows nothing
local function letterRow(i)
    local row = _G["MailItem" .. i]
    if not row then return end
    local m = look[row]
    if not m then
        -- the game's dark ground and the strip under the row go
        for _, region in ipairs({ row:GetRegions() }) do
            if region:GetObjectType() == "Texture" then region:SetAlpha(0) end
        end
        m = UI.Skin.Round(row, 1)
        m.Set({ 0.16, 0.15, 0.14 }, { 0.28, 0.26, 0.22 }, 0.85)
        look[row] = m
        m.unread = row:CreateTexture(nil, "ARTWORK")
        m.unread:SetPoint("TOPLEFT", row, "TOPLEFT", -5, -4)
        m.unread:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", -5, 4)
        m.unread:SetWidth(3)
        m.unread:SetColorTexture(0.89, 0.75, 0.47, 1)
        m.unread:Hide()
    end
    -- Posty puts its own boxes left of the rows: they need the room
    local posty = ns.HasPosty()
    if m.posty ~= posty then
        m.posty = posty
        local width = posty and ROW_WIDTH - 24 or ROW_WIDTH
        row:SetWidth(width)
        wholeRow(i, row, width)
        -- the others hang under the first
        if i == 1 then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", _G.InboxFrame, "TOPLEFT", posty and 32 or 8, -56)
        end
    end
    local button = _G["MailItem" .. i .. "Button"]
    m:SetShown(button ~= nil and button:IsShown())
    local subject = _G["MailItem" .. i .. "Subject"]
    if subject and subject.SetMaxLines and not look[subject] then
        look[subject] = true
        subject:SetWidth(ROW_WIDTH - 82)
        subject:SetWordWrap(false)
        subject:SetMaxLines(1) -- a long subject ends on its row, not over the next one
    end
end

local function place(region, point, to, relative, x, y)
    if not region then return end
    region:ClearAllPoints()
    region:SetPoint(point, to, relative, x, y)
end

local hint, layoutDone

-- The letter as a mail program shows it: the actions on top, the subject large, the sender with the days left,
-- a line, then the text
local function letterHead(open)
    place(_G.OpenMailReplyButton, "TOPLEFT", open, "TOPLEFT", 10, -7)
    place(_G.OpenMailDeleteButton, "LEFT", _G.OpenMailReplyButton, "RIGHT", 4, 0)
    place(_G.OpenMailCancelButton, "LEFT", _G.OpenMailDeleteButton, "RIGHT", 4, 0)
    place(_G.OpenMailReportSpamButton, "LEFT", _G.OpenMailCancelButton, "RIGHT", 4, 0)
    local subject, from = _G.OpenMailSubject, _G.OpenMailSenderLabel
    if subject then
        setAlpha(_G.OpenMailSubjectLabel, 0)
        place(subject, "TOPLEFT", open, "TOPLEFT", 14, -37)
        subject:SetFontObject(GameFontNormalLarge)
        subject:SetJustifyH("LEFT") -- the new font brings its own, centred
        subject:SetWidth(304)
        subject:SetWordWrap(false)
        subject:SetMaxLines(1)
    end
    place(from, "TOPLEFT", open, "TOPLEFT", 14, -57)
    if from then UI.Color(from, S.dim) end
    -- the name is seated by the label: the game moves the frame round it about for its report button
    local sender = _G.OpenMailSender and _G.OpenMailSender.Name
    if sender and from then
        place(sender, "LEFT", from, "RIGHT", 5, 0)
        sender:SetWidth(170)
        sender:SetJustifyH("LEFT")
        sender:SetWordWrap(false)
    end
    daysText = UI.Font(open, 11, "RIGHT")
    daysText:SetPoint("TOPRIGHT", open, "TOPRIGHT", -14, -59)
    UI.Color(daysText, S.dim)
    local line = open:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", open, "TOPLEFT", 12, -76)
    line:SetPoint("TOPRIGHT", open, "TOPRIGHT", -12, -76)
    line:SetHeight(1)
    line:SetColorTexture(0.89, 0.75, 0.47, 0.35)
    local body = _G.OpenMailScrollFrame
    if body then UI.Skin.Plate(body, S.field, 0.7, -3, S.border, 0.9) end
    -- the game's sunken box round the text and the attachments: one box is enough
    local inset = _G.OpenMailFrameInset
    if inset then
        setAlpha(inset, 0)
        UI.Skin.Unbox(inset)
    end
end

-- The letter lies on the window's right half. The game's panel manager puts it beside the window on every opening,
-- where it has no ground of its own, so it is put back each time.
function seatLetter()
    local frame, open = _G.MailFrame, _G.OpenMailFrame
    if not (layoutDone and frame and open) then return end
    local _, to, _, x = open:GetPoint(1)
    if open:GetNumPoints() ~= 1 or to ~= frame or math.abs((x or 0) - LEFT) > 0.5 then
        place(open, "TOPLEFT", frame, "TOPLEFT", LEFT, -2)
    end
    if open:GetFrameStrata() ~= frame:GetFrameStrata() then open:SetFrameStrata(frame:GetFrameStrata()) end
    if open:GetFrameLevel() < frame:GetFrameLevel() + 10 then open:SetFrameLevel(frame:GetFrameLevel() + 10) end
end

-- the game's window made wide, its own frames moved into two halves (their scripts, and what other mail addons hang
-- on them, stay as they are)
local function layout()
    local frame, inboxFrame, sendFrame, open = _G.MailFrame, _G.InboxFrame, _G.SendMailFrame, _G.OpenMailFrame
    if not (frame and inboxFrame and sendFrame) then return end
    if not layoutDone then
        layoutDone = true
        frame:SetSize(WIDTH, HEIGHT)
        -- a "toplevel" window is lifted by every click in it, over the letter that lies on its right half
        frame:SetToplevel(false)
        place(inboxFrame, "TOPLEFT", frame, "TOPLEFT", 0, 0)
        inboxFrame:SetSize(LEFT, HEIGHT)
        place(sendFrame, "TOPLEFT", frame, "TOPLEFT", LEFT - 8, 0)
        sendFrame:SetSize(WIDTH - LEFT, HEIGHT)
        place(inboxFrame.PrevPageButton, "BOTTOMLEFT", inboxFrame, "BOTTOMLEFT", 10, 14)
        place(inboxFrame.NextPageButton, "BOTTOMLEFT", inboxFrame, "BOTTOMLEFT", LEFT - 42, 14)
        place(_G.OpenAllMail, "BOTTOM", inboxFrame, "BOTTOM", 0, 17)
        -- the tabs in a row of their own under the title, over Return selected
        place(_G.MailFrameTab1, "TOPLEFT", frame, "TOPLEFT", 10, -4)
        place(_G.MailFrameTab2, "LEFT", _G.MailFrameTab1, "RIGHT", 0, 0)
        if open then
            open:SetSize(WIDTH - LEFT - 6, HEIGHT - 6)
        end
        local name, subject = _G.SendMailNameEditBox, _G.SendMailSubjectEditBox
        if name then name:SetWidth(220) end
        if subject then subject:SetWidth(220) end
        -- the letter's own corner cross would lie on the window's: its Close button stays
        if _G.OpenMailFrameCloseButton then _G.OpenMailFrameCloseButton:Hide() end
        if open then letterHead(open) end
        -- the letter being written, in a well
        local body = _G.SendMailScrollFrame
        if body and not look[body] then
            look[body] = UI.Skin.Plate(body, S.field, 0.7, -5, S.border, 0.9)
        end
        if not hint then
            hint = UI.Font(inboxFrame, 13, "CENTER")
            hint:SetPoint("CENTER", frame, "TOPLEFT", LEFT + (WIDTH - LEFT) / 2, -HEIGHT / 2)
            hint:SetText("Pick a letter to read it here.")
            UI.Color(hint, S.dim)
        end
    end
    seatLetter()
    if hint then hint:SetShown(not (open and open:IsShown())) end
end

-- the inbox: letters as cards with no box round the list, the page buttons flat
local postyHidden
local function inbox()
    metalBars(_G.SendMailFrame)
    layout()
    paintTabs()
    send()
    local inset = _G.MailFrameInset or (_G.MailFrame and _G.MailFrame.Inset)
    if inset and not look[inset] then
        look[inset] = true
        UI.Skin.Unbox(inset)
    end
    for i = 1, INBOXITEMS_TO_DISPLAY or 7 do letterRow(i) end
    -- and it has Open and Return for what is picked: ours would be the same twice
    if ns.Inbox and ns.HasPosty() and not postyHidden then
        postyHidden = true
        for _, part in ipairs({ ns.Inbox.openBtn, ns.Inbox.openFace, ns.Inbox.returnBtn }) do
            if part then part:Hide() end
        end
        for _, box in ipairs(ns.Inbox.boxes or {}) do box:SetAlpha(0) box:EnableMouse(false) end
    end
    local frame = _G.InboxFrame
    if frame then
        pageButton(frame.PrevPageButton, "<")
        pageButton(frame.NextPageButton, ">")
        pageArrows()
    end
    -- our Open all stands in the place of the game's button (Posty keeps the game's)
    local openAll = _G.OpenAllMail
    if openAll and ns.Inbox and not ns.HasPosty() then
        setAlpha(openAll, 0)
        openAll:EnableMouse(false)
    end
end

-- the letter: the metal bar under its title is off; the auction and crafting labels of an invoice or a commission
-- are kept out of sight while no letter is open (with none, they lie on top of each other)
local function letter()
    seatLetter()
    metalBars(_G.OpenMailFrame)
    setAlpha(_G.OpenMailHorizontalBarLeft, 0)
    setAlpha(_G.OpenMailHorizontalBarRight, 0)
    -- the parchment behind the text
    setAlpha(_G.OpenStationeryBackgroundLeft, 0)
    setAlpha(_G.OpenStationeryBackgroundRight, 0)
    local open = _G.InboxFrame and _G.InboxFrame.openMailID or 0
    local alpha = (open > 0 and open <= (GetInboxNumItems() or 0)) and 1 or 0
    setAlpha(_G.OpenMailInvoiceFrame, alpha)
    setAlpha(_G.ConsortiumMailFrame, alpha)
    setAlpha(_G.OpenMailArithmeticLine, alpha)
    local line = _G.OpenMailArithmeticLine -- the sum line of an invoice: brown art, now grey like the other lines
    if line and not look[line] then
        look[line] = true
        line:SetDesaturated(true)
        UI.Tint(line, S.edge, 1)
    end
end

local function build()
    UI.Skin.Window("MailFrame", {
        painted = 40, title = _G.MAIL_LABEL or "Mail", flat = true, tabs = true, ink = true, primary = { "SendMailMailButton", "OpenAllMail" },
        tint = { "130765" }, -- the empty slot ring (the brown strips of the rows are set in inbox())
        hide = { "530419", "136859", "136860", "ui-mailframebg", "mail-icon", "ui-classtrainer" }, -- the parchments: inbox 530419, letter body 136859/136860
    })
    UI.Skin.Window("OpenMailFrame", { pane = true, flat = true, ink = true, hide = { "stationery", "ui-classtrainer" } })
    UI.Skin.Frame("MailFrame", inbox)
    UI.Skin.Frame("OpenMailFrame", letter)
    ns.WhenMailReady(function()
        UI.Skin.OwnTab(_G.MailFrameTab1)
        UI.Skin.OwnTab(_G.MailFrameTab2)
        ns.Recipients.Build()
        ns.Inbox.Build()
        ns.Send.Build()
        ns.Every(markRows)
        -- the game shows the letter from here: put it back in the same frame, not a moment later
        if _G.InboxFrame_OnClick then
            hooksecurefunc("InboxFrame_OnClick", function()
                seatLetter()
                markRows()
            end)
        end
        -- Send Mail, and Reply, which goes through it: in the same frame
        if _G.MailFrameTab_OnClick then hooksecurefunc("MailFrameTab_OnClick", closeLetterOnSend) end
    end)
end

UI.Module("skinmail", build)
