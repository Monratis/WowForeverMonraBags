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
clock:SetScript("OnUpdate", function(_, elapsed)
    local open = _G.MailFrame ~= nil and MailFrame:IsShown() and true or false
    if not (open or wasOpen) then return end
    wasOpen = open
    for _, fn in ipairs(tickers) do
        local ok, err = pcall(fn, elapsed)
        if not ok then geterrorhandler()(err) end
    end
end)
function ns.Every(fn)
    tickers[#tickers + 1] = fn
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
    b.art = UI.ButtonArt(b)
    for _, t in ipairs(b.art.slices) do UI.Skin.Ours[t] = true end
    local hi = b:CreateTexture(nil, "HIGHLIGHT")
    hi:SetAllPoints()
    hi:SetColorTexture(0.89, 0.75, 0.47, 0.14)
    b:SetHighlightTexture(hi)
    b.label = UI.Font(b, 12, "CENTER")
    b.label:SetPoint("CENTER")
    b.label:SetText(text)
    UI.Color(b.label, S.text)
    return b
end

-- switches a button on or off: dimmed when it cannot be used
function ns.Enable(b, on)
    b:SetEnabled(on and true or false)
    if b.art then b.art.Set(on and "button" or "buttonoff") end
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

local function setAlpha(region, alpha)
    if region and region.SetAlpha then region:SetAlpha(alpha) end
end

-- the page buttons of the inbox: the spellbook arrows are metal, so a flat plate with a text arrow in its place
local function pageButton(b, arrow)
    if not b then return end
    UI.Skin.PlainButton(b)
    local m = look[b]
    if not m then
        m = { glyph = UI.Font(b, 16, "CENTER") }
        m.glyph:SetPoint("CENTER")
        m.glyph:SetText(arrow)
        look[b] = m
    end
    local on = b:IsEnabled() and true or false
    if m.on ~= on then
        m.on = on
        UI.Color(m.glyph, on and S.heading or S.dim)
    end
end

-- the metal bars under a page's title (the send and the letter windows): their picture is off, once
local function metalBars(frame)
    if not frame or look[frame] then return end
    look[frame] = true
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "Texture" and tostring(region:GetTexture()) == "130968" then
            region:SetAlpha(0)
        end
    end
end

-- the inbox: the brown strips between the rows in the line colour, one line per subject, the page buttons flat
local function inbox()
    metalBars(_G.SendMailFrame)
    for i = 1, INBOXITEMS_TO_DISPLAY or 7 do
        local row = _G["MailItem" .. i]
        if row and not look[row] then
            look[row] = true
            for _, region in ipairs({ row:GetRegions() }) do
                if region:GetObjectType() == "Texture" then
                    local art = tostring(region:GetTexture())
                    if art == "136383" then
                        UI.Paint(region, S.panel, 1) -- the dark ground of the row
                    elseif art == "nil" then
                        UI.Paint(region, S.border, 1) -- the line under the row: a plain colour from the game, no picture
                    end
                end
            end
        end
        local subject = _G["MailItem" .. i .. "Subject"]
        if subject and subject.SetMaxLines and not look[subject] then
            look[subject] = true
            subject:SetMaxLines(1) -- a long subject ends on its row, not over the next one
        end
    end
    local frame = _G.InboxFrame
    if frame then
        pageButton(frame.PrevPageButton, "<")
        pageButton(frame.NextPageButton, ">")
    end
end

-- the letter: the metal bar under its title is off; the auction and crafting labels of an invoice or a commission
-- are kept out of sight while no letter is open (with none, they lie on top of each other)
local function letter()
    metalBars(_G.OpenMailFrame)
    setAlpha(_G.OpenMailHorizontalBarLeft, 0)
    setAlpha(_G.OpenMailHorizontalBarRight, 0)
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
        tabs = true, ink = true,
        tint = { "130765" }, -- the empty slot ring (the brown strips of the rows are set in inbox())
        hide = { "530419", "136859", "136860", "ui-mailframebg", "mail-icon", "ui-classtrainer" }, -- the parchments: inbox 530419, letter body 136859/136860
    })
    UI.Skin.Window("OpenMailFrame", { ink = true, hide = { "stationery", "ui-classtrainer" } })
    UI.Skin.Frame("MailFrame", inbox)
    UI.Skin.Frame("OpenMailFrame", letter)
    ns.WhenMailReady(function()
        ns.Recipients.Build()
        ns.Inbox.Build()
        ns.Send.Build()
        ns.Letter.Build()
    end)
end

UI.Module("skinmail", build)
