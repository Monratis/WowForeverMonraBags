-- MonraBagSystem: the merchant list of what is sold only on the player's word - white junk, gear offered by
-- price, leftover quest items. A rule that is wrong about one of them is seen here before the sale, not after it.
local _, ns = ...

local L = ns.L
local Print = ns.Print
local FormatMoney = ns.FormatMoney
local Dialog = ns.Dialog
local ShowWidgetTooltip, HideWidgetTooltip = ns.ShowWidgetTooltip, ns.HideWidgetTooltip

local SellReview = {}
ns.SellReview = SellReview

-- The vendor keeps only the last 12 sales for buyback: one click never sells more, so each can be taken back.
local MAX_ROWS = 12
local WIDTH, ROW_H, ROW_STEP, TOP = 360, 26, 29, 84

local _win
local _shown = {}     -- entries of the visible rows
local _unticked = {}  -- [key] = true while its row is unticked
local _kept = {}      -- [key] = true once a sale left it out: not listed again during this visit
local _opened = false -- the list was already put up during this visit: closing it stays closed

local function Key(entry)
    return entry.bag .. ":" .. entry.slot .. ":" .. tostring(entry.link or entry.itemID)
end

local function Pending()
    local _, review = ns.Merchant.Scan()
    local list = {}
    for _, entry in ipairs(review) do
        if not _kept[Key(entry)] then list[#list + 1] = entry end
    end
    return list
end

local function TickedCount()
    local n = 0
    for _, entry in ipairs(_shown) do
        if not _unticked[Key(entry)] then n = n + 1 end
    end
    return n
end

local function PaintSellButton()
    local n = TickedCount()
    _win.sell:SetLabel(L("review_sell", n))
    _win.sell:SetEnabled(n > 0)
end

local function Toggle(row)
    local entry = row.entry
    if not entry then return end
    local key = Key(entry)
    _unticked[key] = not _unticked[key] or nil
    row:SetChosen(not _unticked[key])
    PaintSellButton()
end

local function BuildRow(parent, index)
    local row = Dialog.Tile(parent, WIDTH - 24, ROW_H, Toggle)
    row:SetPoint("TOP", parent, "TOP", 0, -(TOP + (index - 1) * ROW_STEP))

    row.slot = Dialog.ItemIcon(row, ROW_H - 4)
    row.slot:SetPoint("LEFT", row, "LEFT", 3, 0)
    row.slot:EnableMouse(false)
    row.price = Dialog.Text(row, 11, "muted")
    row.price:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    row.name = Dialog.Text(row, 12, "text")
    row.name:SetPoint("LEFT", row.slot, "RIGHT", 8, 0)
    row.name:SetPoint("RIGHT", row.price, "LEFT", -8, 0)
    row.name:SetWordWrap(false)

    row:SetScript("OnEnter", function(self)
        if not self.entry then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetBagItem(self.entry.bag, self.entry.slot)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

local function Build()
    local f = Dialog.NewWindow("MonraBagSellReview", WIDTH, 200, L("review_title"))
    f:SetPoint("TOP", UIParent, "TOP", 0, -140)

    f.hint = Dialog.Text(f, 11, "muted")
    f.hint:SetPoint("TOP", f.title, "BOTTOM", 0, -6)
    f.hint:SetWidth(WIDTH - 24)
    f.hint:SetJustifyH("CENTER")
    f.hint:SetText(L("review_hint"))

    f.rows = {}
    for i = 1, MAX_ROWS do f.rows[i] = BuildRow(f, i) end

    f.more = Dialog.Text(f, 11, "dim")
    f.more:SetPoint("BOTTOM", f, "BOTTOM", 0, 48)

    f.sell = Dialog.Button(f, "", 140, function() SellReview.Sell() end)
    f.sell:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -5, 14)
    f.keep = Dialog.Button(f, L("review_keep"), 140, function() f:Hide() end)
    f.keep:SetPoint("BOTTOMLEFT", f, "BOTTOM", 5, 14)
    f.keep:HookScript("OnEnter", function(self) ShowWidgetTooltip(self, L("review_keep"), L("review_keep_tip")) end)
    f.keep:HookScript("OnLeave", HideWidgetTooltip)

    f:SetScript("OnHide", function() GameTooltip:Hide() end)
    return f
end

local function Fill(list)
    wipe(_shown)
    for i, row in ipairs(_win.rows) do
        local entry = list[i]
        row.entry = entry
        row:SetShown(entry ~= nil)
        if entry then
            _shown[i] = entry
            row.slot:SetItem(entry.icon, entry.quality, entry.count)
            local r, g, b = ns.QualityColor(entry.quality)
            row.name:SetText(entry.name)
            row.name:SetTextColor(r, g, b, 1)
            row.price:SetText(FormatMoney(entry.copper))
            row:SetChosen(not _unticked[Key(entry)])
        end
    end
    local more = #list - #_shown
    _win.more:SetText(more > 0 and L("review_more", more) or "")
    _win:SetHeight(TOP + #_shown * ROW_STEP + 68)
    PaintSellButton()
end

function SellReview.IsShown()
    return _win ~= nil and _win:IsShown()
end

function SellReview.Hide()
    if _win then _win:Hide() end
end

-- A new visit, or the player asking again: everything may be listed again.
function SellReview.Reset()
    wipe(_unticked)
    wipe(_kept)
    _opened = false
end

-- Redraws an open list; bags change under it.
function SellReview.Refresh()
    if not SellReview.IsShown() then return end
    if not ns.Merchant.IsMerchantOpen() then
        _win:Hide()
        return
    end
    local list = Pending()
    if #list == 0 then
        _win:Hide()
        return
    end
    Fill(list)
end

-- Puts the list up once per visit (late item data may make that a moment after the merchant opens).
function SellReview.Offer()
    if SellReview.IsShown() then
        SellReview.Refresh()
        return
    end
    if _opened or not ns.Merchant.IsMerchantOpen() then return end
    local list = Pending()
    if #list == 0 then return end
    _opened = true
    _win = _win or Build()
    Fill(list)
    _win:Show()
end

-- Sells the ticked rows. Each is asked about again: the bags may have changed since the row was drawn.
function SellReview.Sell()
    if not SellReview.IsShown() or not ns.Merchant.IsMerchantOpen() then return end
    local current = {}
    for _, entry in ipairs(Pending()) do current[Key(entry)] = entry end

    local names, copper = {}, 0
    for _, entry in ipairs(_shown) do
        local key = Key(entry)
        if _unticked[key] then
            _kept[key] = true
        elseif current[key] then
            ns.Merchant.SellEntry(current[key])
            names[#names + 1] = current[key].link or current[key].name
            copper = copper + current[key].copper
        end
    end
    if #names > 0 then
        Print(L("sold_list", table.concat(names, " "), FormatMoney(copper)))
        ns.Merchant.AfterSale()
    end
    SellReview.Refresh()
end

local events = CreateFrame("Frame")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:SetScript("OnEvent", SellReview.Refresh)
