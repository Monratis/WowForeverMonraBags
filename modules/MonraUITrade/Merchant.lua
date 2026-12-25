-- New look: Merchant, what the common dressing (MonraUI/Skin.lua) does not reach.
-- Flat item cards with names in the colour of their quality, a heading with the number of items, repair and junk
-- buttons in our art, page arrows drawn as text, those buttons and the money in a footer. The window is a little wider
-- than the game's: the game's own frames are sized and placed anew, their scripts, tooltips and clicks stay as they
-- are.
local UI = MonraUI.UI
local STYLE = UI.STYLE

local OURS = UI.Skin.Ours
local made = setmetatable({}, { __mode = "k" }) -- game frame or button -> what we made for it (once)
local layoutState = setmetatable({}, { __mode = "k" }) -- frame -> last arrange() signature

local function clear(region)
    if region and region.SetAlpha and not OURS[region] then region:SetAlpha(0) end
end

-- a frame's own art off (its textures and its NineSlice, not its children); the frame stays for a plate to go on
local function bare(frame)
    if not frame then return end
    clear(frame.NineSlice) clear(frame.Bg)
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "Texture" then clear(region) end
    end
end

-- the card behind one item: a flat panel with a thin line round it, as the bags' tiles are
local function card(row)
    local ours = made[row]
    if ours then return ours end
    ours = {}
    made[row] = ours
    ours.bg = row:CreateTexture(nil, "BACKGROUND", nil, -6)
    ours.bg:SetAllPoints()
    for i = 1, 4 do ours[i] = row:CreateTexture(nil, "BACKGROUND", nil, -5) end
    local top, bottom, left, right = ours[1], ours[2], ours[3], ours[4]
    top:SetPoint("TOPLEFT", ours.bg) top:SetPoint("TOPRIGHT", ours.bg) top:SetHeight(1)
    bottom:SetPoint("BOTTOMLEFT", ours.bg) bottom:SetPoint("BOTTOMRIGHT", ours.bg) bottom:SetHeight(1)
    left:SetPoint("TOPLEFT", ours.bg) left:SetPoint("BOTTOMLEFT", ours.bg) left:SetWidth(1)
    right:SetPoint("TOPRIGHT", ours.bg) right:SetPoint("BOTTOMRIGHT", ours.bg) right:SetWidth(1)
    for _, t in pairs(ours) do UI.Skin.Ours[t] = true end
    return ours
end

-- one item row (a MerchantItemN or the buyback row): a card while it holds something, nothing while it is empty
local function item(row)
    if not row or (row.IsForbidden and row:IsForbidden()) then return end
    local name = row:GetName() or ""
    clear(row.SlotTexture or _G[name .. "SlotTexture"])
    clear(_G[name .. "NameFrame"])
    local slot = row.ItemButton or _G[name .. "ItemButton"]
    local label = row.Name or _G[name .. "Name"]
    local text = label and label.GetText and label:GetText()
    local full = true
    if not text then
        full = false
    elseif not UI.Secret(text) then
        full = text ~= ""
    end
    local ours = card(row)
    local r, g, b = 1, 1, 1
    local border = slot and slot.IconBorder
    local ranked = border and border:IsShown() and true or false
    if ranked then
        local br, bg, bb = border:GetVertexColor()
        if br and bg and bb and not UI.Secret(br) and not UI.Secret(bg) and not UI.Secret(bb) then
            r, g, b = br, bg, bb
        end
    end
    -- a white or grey border is the common (or poor) quality: it stays as quiet as no border at all
    ranked = ranked and math.max(r, g, b) - math.min(r, g, b) > 0.2
    UI.Paint(ours.bg, STYLE.panel, 0.7)
    for i = 1, 4 do UI.Paint(ours[i], STYLE.border, 0.8) end
    for _, t in pairs(ours) do t:SetShown(full) end
    if label then
        if ranked then label:SetTextColor(r, g, b) else UI.Color(label, STYLE.text) end
    end
    if slot then
        clear(slot.GetNormalTexture and slot:GetNormalTexture())
        local box = UI.Skin.Plate(slot, STYLE.field, 1, 0, STYLE.border, 0.9)
        box:SetShown(full)
    end
end

-- a repair or junk button: its empty-slot ring off, flat like the rest; dimmed while the game has it disabled
local function tool(b)
    if not b or (b.IsForbidden and b:IsForbidden()) then return end
    -- the game's empty-slot ring off once; after that the regions include our own plate, so no second pass
    if not made[b] then
        made[b] = true
        for _, region in ipairs({ b:GetRegions() }) do
            if region:GetObjectType() == "Texture" and region ~= b.Icon then clear(region) end
        end
    end
    UI.Skin.PlainButton(b)
    if b.Icon and b.Icon.SetAlpha then
        b.Icon:SetAlpha(b.IsEnabled and b:IsEnabled() and 1 or 0.4)
    end
end

-- a page button: a flat box with a text arrow in place of the game's art and its "Prev" / "Next", dimmed at the first
-- or last page
local function pager(b, glyph)
    if not b or (b.IsForbidden and b:IsForbidden()) then return end
    local ours = made[b]
    if not ours then
        ours = { bg = b:CreateTexture(nil, "BACKGROUND", nil, -4) }
        made[b] = ours
        ours.bg:SetAllPoints()
        for i = 1, 4 do ours[i] = b:CreateTexture(nil, "BACKGROUND", nil, -3) end
        local top, bottom, left, right = ours[1], ours[2], ours[3], ours[4]
        top:SetPoint("TOPLEFT") top:SetPoint("TOPRIGHT") top:SetHeight(1)
        bottom:SetPoint("BOTTOMLEFT") bottom:SetPoint("BOTTOMRIGHT") bottom:SetHeight(1)
        left:SetPoint("TOPLEFT") left:SetPoint("BOTTOMLEFT") left:SetWidth(1)
        right:SetPoint("TOPRIGHT") right:SetPoint("BOTTOMRIGHT") right:SetWidth(1)
        local hover = b:CreateTexture(nil, "HIGHLIGHT")
        hover:SetColorTexture(1, 1, 1, 0.07)
        hover:SetAllPoints()
        for _, t in pairs(ours) do UI.Skin.Ours[t] = true end
        UI.Skin.Ours[hover] = true
        ours.arrow = UI.Font(b, 20, "CENTER")
        ours.arrow:SetPoint("CENTER", 0, 1)
        ours.arrow:SetText(glyph)
    end
    for _, region in ipairs({ b:GetRegions() }) do
        if region ~= ours.arrow then
            -- the game's art and words; ours stay
            if region:GetObjectType() == "FontString" or not UI.Skin.Ours[region] then region:SetAlpha(0) end
        end
    end
    local enabled = b.IsEnabled and b:IsEnabled()
    UI.Paint(ours.bg, STYLE.panel)
    for i = 1, 4 do UI.Paint(ours[i], STYLE.edge, enabled and 1 or 0.35) end
    UI.Color(ours.arrow, enabled and STYLE.text or STYLE.dim)
    ours.arrow:SetAlpha(enabled and 1 or 0.35)
end

-- "Items (20)" (or the buyback tab's name) over the items, on a line that stops before the game's filter choice
local function heading(frame, buyback)
    local ours = made[frame]
    if not ours then
        ours = { text = UI.Font(frame, 12), line = frame:CreateTexture(nil, "ARTWORK") }
        made[frame] = ours
        ours.text:SetPoint("LEFT", frame, "TOPLEFT", 12, -44)
        UI.Color(ours.text, STYLE.dim)
        UI.Paint(ours.line, STYLE.edge, 0.55)
        ours.line:SetHeight(1)
        ours.line:SetPoint("LEFT", ours.text, "RIGHT", 8, 0)
        UI.Skin.Ours[ours.text], UI.Skin.Ours[ours.line] = true, true
    end
    local name, count
    if buyback then
        name = _G.MerchantFrameTab2 and _G.MerchantFrameTab2:GetText()
        count = GetNumBuybackItems and GetNumBuybackItems()
    else
        name = _G.ITEMS
        count = GetMerchantNumItems and GetMerchantNumItems()
    end
    local safeName = (name and not UI.Secret(name)) and name or ""
    local safeCount = (count and not UI.Secret(count) and type(count) == "number") and count or nil
    ours.text:SetText(safeCount and ("%s (%d)"):format(safeName, math.floor(safeCount)) or safeName)
    -- both ends at the same height: the choice sits at the right and takes its width off the line
    local choice = frame.FilterDropdown
    local right = choice and choice:IsShown() and -(choice:GetWidth() + 19) or -12
    ours.line:SetPoint("RIGHT", frame, "TOPRIGHT", right, -44)
end

-- the window: two columns of cards under the heading, the pager under them, the footer at the foot
local WIDTH, HEIGHT = 384, 414 -- five rows, the page buttons and the footer; the buyback page's six rows fit too
local CARD_W, CARD_H, STEP_X, STEP_Y, LEFT, TOP = 178, 48, 184, 52, 11, 56
local ICON = 37 -- the game's own size
local PAGER = 318
local CURRENCY = 23 -- more, at a vendor who takes other currencies: their row is at the very foot

local function put(region, point, to, relative, x, y)
    if not region then return end
    region:ClearAllPoints()
    region:SetPoint(point, to, relative, x, y)
end

local function row(index, frame)
    local name = "MerchantItem" .. index
    local holder = _G[name]
    if not holder then return end
    local column, line = (index - 1) % 2, math.floor((index - 1) / 2)
    holder:SetSize(CARD_W, CARD_H)
    put(holder, "TOPLEFT", frame, "TOPLEFT", LEFT + column * STEP_X, -(TOP + line * STEP_Y))
    local button = _G[name .. "ItemButton"]
    if button then
        local scale = ICON / 37
        button:SetScale(scale)
        put(button, "TOPLEFT", holder, "TOPLEFT", 6 / scale, -6 / scale)
    end
    local label = _G[name .. "Name"]
    if label then
        put(label, "TOPLEFT", holder, "TOPLEFT", 49, -3)
        label:SetSize(CARD_W - 53, 28)
    end
    local price, other = _G[name .. "MoneyFrame"], _G[name .. "AltCurrencyFrame"]
    put(price, "BOTTOMLEFT", holder, "BOTTOMLEFT", 49, 3)
    if price and price:IsShown() then
        put(other, "LEFT", price, "RIGHT", -8, 0)
    else
        put(other, "BOTTOMLEFT", holder, "BOTTOMLEFT", 49, 3)
    end
end

-- everything in its place; the game places some of it again on each of its updates
local function arrange(frame)
    if not frame or (frame.IsForbidden and frame:IsForbidden()) or not frame:IsShown() or not UI.DB().skintrade then
        return 0
    end
    local currency = _G.MerchantToken1 and _G.MerchantToken1:IsShown() and CURRENCY or 0
    local toolMask = 0
    for i, name in ipairs({ "MerchantSellAllJunkButton", "MerchantRepairAllButton", "MerchantRepairItemButton",
        "MerchantGuildBankRepairButton" }) do
        local b = _G[name]
        if b and b:IsShown() then toolMask = toolMask + (2 ^ (i - 1)) end
    end
    local priceMask = 0
    for i = 1, 12 do
        local price = _G["MerchantItem" .. i .. "MoneyFrame"]
        if price and price:IsShown() then priceMask = priceMask + (2 ^ (i - 1)) end
    end
    local coins = _G.MerchantMoneyFrame and _G.MerchantMoneyFrame:GetWidth()
    if not coins or UI.Secret(coins) or type(coins) ~= "number" then coins = 110 end
    coins = math.floor(coins + 0.5)
    local tab = frame.selectedTab or 1
    local key = ("%d:%d:%d:%d:%d"):format(currency, tab, toolMask, priceMask, coins)
    if layoutState[frame] == key then return currency end
    layoutState[frame] = key

    frame:SetSize(WIDTH, HEIGHT + currency)
    for i = 1, 12 do row(i, frame) end

    put(_G.MerchantPrevPageButton, "TOPLEFT", frame, "TOPLEFT", LEFT, -PAGER)
    put(_G.MerchantNextPageButton, "TOPRIGHT", frame, "TOPRIGHT", -LEFT, -PAGER)
    put(_G.MerchantPageText, "TOP", frame, "TOP", 0, -(PAGER + 10))

    -- the footer: the buttons the vendor has from the left, the last sold item after them, the money at the right
    local x = 14
    for _, name in ipairs({ "MerchantSellAllJunkButton", "MerchantRepairAllButton", "MerchantRepairItemButton",
        "MerchantGuildBankRepairButton" }) do
        local b = _G[name]
        if b and b:IsShown() then
            put(b, "BOTTOMLEFT", frame, "BOTTOMLEFT", x, 11 + currency)
            x = x + 38
        end
    end
    local last = _G.MerchantBuyBackItem
    if last then
        put(last, "BOTTOMLEFT", frame, "BOTTOMLEFT", x + 8, 10 + currency)
        -- what is left before the money: the name on one line over its price, or the picture alone when the money and
        -- the buttons leave no room for words
        local width = math.min(160, WIDTH - (x + 8) - coins - 12)
        local words = width >= 90
        width = words and width or 37
        last:SetSize(width, 37)
        local bbName = _G.MerchantBuyBackItemName
        local bbMoney = _G.MerchantBuyBackItemMoneyFrame
        if bbName then
            bbName:SetAlpha(words and 1 or 0)
            put(bbName, "TOPLEFT", last, "TOPLEFT", 43, -3)
            bbName:SetSize(width - 46, 12)
            bbName:SetWordWrap(false)
        end
        if bbMoney then
            bbMoney:SetAlpha(words and 1 or 0)
            put(bbMoney, "BOTTOMLEFT", last, "BOTTOMLEFT", 43, 4)
        end
    end
    put(_G.MerchantMoneyFrame, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -8, (tab == 2 and 8 or 23) + currency)
    return currency
end

local function merchant(frame)
    -- the metal, parchment and gold pieces of the window and its money and currency boxes
    for _, name in ipairs({ "BuybackBG", "MerchantFramePortrait", "MerchantFrameBottomLeftBorder" }) do
        clear(_G[name])
    end
    -- the repair and junk buttons, the last sold item and the money sit in one footer: no boxes of their own, and none
    -- round the items either. The buyback page fills the window with items: its footer holds the money alone.
    local buyback = frame.selectedTab == 2
    local currency = arrange(frame)
    UI.Skin.Footer(frame, (buyback and 27 or 57) + currency)
    heading(frame, buyback)
    for _, name in ipairs({ "MerchantExtraCurrencyInset", "MerchantMoneyInset" }) do
        bare(_G[name])
        UI.Skin.Unbox(_G[name])
    end
    bare(_G.MerchantExtraCurrencyBg)
    bare(_G.MerchantMoneyBg)
    UI.Skin.Unbox(frame.Inset)

    for i = 1, 12 do item(_G["MerchantItem" .. i]) end
    item(_G.MerchantBuyBackItem)

    tool(_G.MerchantSellAllJunkButton)
    tool(_G.MerchantRepairAllButton)
    tool(_G.MerchantRepairItemButton)
    tool(_G.MerchantGuildBankRepairButton)

    pager(_G.MerchantPrevPageButton, "‹")
    pager(_G.MerchantNextPageButton, "›")
    if _G.MerchantPageText then UI.Color(_G.MerchantPageText, STYLE.dim) end
end

UI.Module("skintrade", function()
    UI.Skin.Window("MerchantFrame", { tabs = true, ink = true })
    UI.Skin.Frame("MerchantFrame", merchant)
    -- at once after the game has drawn a page, not a moment later
    for _, name in ipairs({ "MerchantFrame_UpdateMerchantInfo", "MerchantFrame_UpdateBuybackInfo",
        "MerchantFrame_UpdateRepairButtons" }) do
        if _G[name] then
            hooksecurefunc(name, function()
                if MerchantFrame and not (MerchantFrame.IsForbidden and MerchantFrame:IsForbidden())
                    and MerchantFrame:IsShown() and UI.DB().skintrade then
                    layoutState[MerchantFrame] = nil
                    merchant(MerchantFrame)
                end
            end)
        end
    end
end)
