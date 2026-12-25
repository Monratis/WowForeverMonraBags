-- New look: Merchant, what the common dressing (MonraUI/Skin.lua) does not reach.
-- Flat item rows and slots, flat repair and junk buttons, page arrows drawn as text, the metal round the money and
-- currency areas gone. Art only: the game's buttons, tooltips and clicks stay as they are.
local UI = MonraUI.UI
local STYLE = UI.STYLE

local made = setmetatable({}, { __mode = "k" }) -- game frame or button -> what we made for it (once)

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

-- a frame's own art off (its textures and its NineSlice, not its children); the frame stays for a plate to go on
local function bare(frame)
    if not frame then return end
    clear(frame.NineSlice) clear(frame.Bg)
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetObjectType() == "Texture" then clear(region) end
    end
end

-- one item row (a MerchantItemN or the buyback row): a flat panel while it holds something, nothing while it is empty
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
    local panel = UI.Skin.Plate(row, STYLE.field, 0.75, 0, STYLE.trim, 0.3)
    panel:SetShown(full)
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

-- a page arrow: the game's arrow art is replaced by a flat box and a text arrow, dimmed at the first or last page
local function pager(b, glyph)
    if not b or (b.IsForbidden and b:IsForbidden()) then return end
    UI.Skin.PlainButton(b)
    local box = UI.Skin.Plate(b, STYLE.panel, nil, nil, STYLE.trim, 0.55)
    local arrow = made[b]
    if not arrow then
        arrow = UI.Font(b, 16, "CENTER")
        arrow:SetPoint("CENTER", box.bg)
        arrow:SetText(glyph)
        UI.Color(arrow, STYLE.heading)
        made[b] = arrow
    end
    arrow:SetAlpha(b.IsEnabled and b:IsEnabled() and 1 or 0.35)
end

local function merchant(frame)
    -- the metal, parchment and gold pieces of the window and its money and currency boxes
    for _, name in ipairs({ "BuybackBG", "MerchantFramePortrait", "MerchantFrameBottomLeftBorder" }) do
        clear(_G[name])
    end
    bare(_G.MerchantExtraCurrencyInset)
    bare(_G.MerchantMoneyInset)
    for _, name in ipairs({ "MerchantExtraCurrencyBg", "MerchantMoneyBg" }) do
        local box = _G[name]
        if box then
            bare(box)
            UI.Skin.Plate(box, STYLE.field, 0.8, 0, STYLE.border, 0.6)
        end
    end

    for i = 1, 12 do item(_G["MerchantItem" .. i]) end
    item(_G.MerchantBuyBackItem)

    tool(_G.MerchantSellAllJunkButton)
    tool(_G.MerchantRepairAllButton)
    tool(_G.MerchantRepairItemButton)
    tool(_G.MerchantGuildBankRepairButton)

    pager(_G.MerchantPrevPageButton, "<")
    pager(_G.MerchantNextPageButton, ">")
end

UI.Module("skintrade", function()
    UI.Skin.Window("MerchantFrame", { tabs = true, ink = true })
    UI.Skin.Frame("MerchantFrame", merchant)
end)
