-- New look: AuctionHouse, what the common dressing (MonraUI/Skin.lua) does not reach: the categories drawn like the
-- bags' sidebar (caption, icon, name, an accent bar on the picked one), result rows without grey slabs, a flat Search
-- button outlined in the accent, the Filter button as tall as it, and the money in a footer. Art only: the game's
-- buttons, clicks and tooltips stay as they are, and nothing is moved: other addons hang their own buttons on the
-- title's close button and beside the money.
local UI = MonraUI.UI
local STYLE = UI.STYLE
local ICON = "Interface\\Icons\\"

-- a category's picture by the class of the items in it, so it holds in every language
local ICONS = {
    [0] = "INV_Potion_51", [1] = "INV_Misc_Bag_08", [2] = "INV_Sword_04", [4] = "INV_Chest_Chain",
    [6] = "INV_Ammo_Arrow_02", [7] = "INV_Fabric_Linen_01", [9] = "INV_Scroll_03", [12] = "INV_Misc_Book_08",
    [15] = "INV_Misc_QuestionMark",
}
-- where a name starts, by depth
local INDENT = { category = 27, subCategory = 34, subSubCategory = 44 }

local WASH = "Interface\\AddOns\\MonraUI\\media\\wash.tga"
local AMBER, BRONZE = { 0.91, 0.70, 0.29 }, { 0.42, 0.37, 0.28 }
local AMBERBTN, DARKBTN = { 0.55, 0.39, 0.12 }, { 0.16, 0.14, 0.12 }
local made = setmetatable({}, { __mode = "k" }) -- game frame -> what we made for it (once)

local function forbidden(frame)
    return not frame or (frame.IsForbidden and frame:IsForbidden())
end

local function off(region)
    if region and region.SetAlpha then region:SetAlpha(0) end
end

local function children(list)
    local target = list and list.ScrollBox and list.ScrollBox.ScrollTarget
    if forbidden(target) then return {} end
    return { target:GetChildren() }
end

-- an empty scroll bar is only an outlined tube
local function quietBar(list)
    local bar, box = list and list.ScrollBar, list and list.ScrollBox
    if bar and box and box.HasScrollableExtent then bar:SetAlpha(box:HasScrollableExtent() and 1 or 0) end
end

local function categoryRow(row)
    local ours = made[row]
    if not ours then
        ours = {}
        made[row] = ours
        ours.wash = row:CreateTexture(nil, "BACKGROUND", nil, -3)
        ours.wash:SetAllPoints()
        ours.bar = row:CreateTexture(nil, "ARTWORK")
        ours.bar:SetPoint("TOPLEFT", 0, -1)
        ours.bar:SetPoint("BOTTOMLEFT", 0, 1)
        ours.bar:SetWidth(3)
        ours.icon = row:CreateTexture(nil, "ARTWORK")
        ours.icon:SetSize(16, 16)
        ours.icon:SetPoint("LEFT", 7, 0)
        ours.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local hover = row:CreateTexture(nil, "HIGHLIGHT")
        hover:SetColorTexture(1, 1, 1, 0.07)
        hover:SetAllPoints()
    end
    -- the game sets its bevelled art again on every refresh and pools the rows: looked at every pass
    off(row.NormalTexture) off(row.SelectedTexture) off(row.HighlightTexture)
    UI.Skin.NoBand(row)
    local picked = row.SelectedTexture and row.SelectedTexture:IsShown() and true or false
    ours.wash:SetTexture(WASH)
    ours.wash:SetShown(picked)
    UI.Paint(ours.bar, AMBER)
    ours.bar:SetShown(picked)

    local icon
    local rowType = row.type
    local catIndex = row.categoryIndex
    if not UI.Secret(rowType) and rowType and rowType == "category"
        and not UI.Secret(catIndex) and catIndex then
        local info = AuctionCategories and AuctionCategories[catIndex]
        local first = info and info.filters and info.filters[1]
        icon = first and ICONS[first.classID]
    end
    if icon then ours.icon:SetTexture(ICON .. icon) end
    ours.icon:SetShown(icon ~= nil)

    local text = row.Text
    if text then
        local safeType = (not UI.Secret(rowType) and rowType) and rowType or nil
        text:ClearAllPoints()
        text:SetPoint("LEFT", row, "LEFT", (safeType and INDENT[safeType]) or 8, 0)
        text:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        text:SetJustifyH("LEFT")
        UI.Color(text, picked and AMBER or safeType == "category" and STYLE.text or STYLE.dim)
    end
end

-- the sidebar's ground runs from under the title to the window's foot, its caption left of the search bar. Both are
-- the window's own regions (under the list, the money and every button), shown while the list is.
local function sidebarGround(frame, list)
    local ours = made[frame]
    if not ours then
        ours = {}
        made[frame] = ours
        ours.ground = CreateFrame("Frame", nil, frame)
        ours.ground:SetFrameLevel(frame:GetFrameLevel())
        ours.ground:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, -37)
        ours.ground:SetPoint("BOTTOM", frame, "BOTTOM", 0, 6)
        ours.ground:SetPoint("RIGHT", list, "RIGHT", -2, 0)
        UI.Skin.Round(ours.ground).Set({ 0.04, 0.04, 0.045 }, { 0.2, 0.18, 0.15 }, 0.55)
        ours.caption = UI.Font(frame, 13)
        ours.caption:SetPoint("LEFT", frame, "TOPLEFT", 20, -53)
        ours.caption:SetText(_G.CATEGORIES or _G.CATEGORY or "")
        UI.Color(ours.caption, STYLE.dim)
        UI.Skin.Ours[ours.ground], UI.Skin.Ours[ours.caption] = true, true
    end
    local shown = list:IsVisible()
    for _, region in pairs(ours) do region:SetShown(shown) end
    if not ours.tabRule then
        local rule = frame:CreateTexture(nil, "ARTWORK", nil, 0)
        rule:SetColorTexture(0.91, 0.76, 0.38, 0.59)
        rule:SetHeight(1)
        rule:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -34)
        rule:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -34)
        ours.tabRule = rule
        UI.Skin.Ours[rule] = true
    end
    ours.tabRule:SetShown(true)
end

local function sidebar(list)
    if forbidden(list) then return end
    UI.Skin.Unbox(list)
    for _, row in ipairs(children(list)) do
        if not forbidden(row) then categoryRow(row) end
    end
    quietBar(list)
end

-- a flat button with a thin line round it over the common button art; `grow`: that far above and below the button
local function flat(button, edgeColour, textColour, grow)
    local ours = made[button]
    if not ours then
        -- a round box, `grow` higher than the button above and below
        ours = { box = UI.Skin.Round(button, 0, grow) }
        made[button] = ours
    end
    local enabled = not button.IsEnabled or button:IsEnabled()
    ours.box.Set(edgeColour == AMBER and AMBERBTN or DARKBTN, edgeColour, enabled and 1 or 0.5)
    local text = button.Text or (button.GetFontString and button:GetFontString())
    if text then UI.Color(text, enabled and textColour or STYLE.dim) end
end

-- one line of a list of auctions: a hairline under it instead of the game's stripes
local function resultRow(row)
    if not made[row] then
        local rule = row:CreateTexture(nil, "BACKGROUND", nil, -4)
        rule:SetColorTexture(1, 0.94, 0.82, 0.07)
        rule:SetHeight(1)
        rule:SetPoint("BOTTOMLEFT")
        rule:SetPoint("BOTTOMRIGHT")
        if row.HighlightTexture then row.HighlightTexture:SetColorTexture(1, 1, 1, 0.07) end
        local bar = row:CreateTexture(nil, "ARTWORK")
        bar:SetPoint("TOPLEFT", 0, -1)
        bar:SetPoint("BOTTOMLEFT", 0, 1)
        bar:SetWidth(3)
        made[row] = bar
    end
    local picked = row.SelectedHighlight
    if picked then picked:SetTexture(WASH) end
    UI.Paint(made[row], AMBER)
    made[row]:SetShown(picked and picked:IsShown() and true or false)
    off(row.GetNormalTexture and row:GetNormalTexture())
    UI.Skin.NoBand(row)
    -- the summary at the side of your auctions names its rows itself
    if row.Text then UI.Color(row.Text, STYLE.text) end
end

-- the game's small square buttons (refresh, favourites): a flat box round their picture
local function square(button)
    if forbidden(button) then return end
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture" }) do
        off(button[get] and button[get](button))
    end
    flat(button, BRONZE, STYLE.text, 0)
    if button.Icon and button.Icon.SetDesaturated then button.Icon:SetDesaturated(true) end
end

local function results(list)
    if forbidden(list) then return end
    UI.Skin.Unbox(list)
    for _, row in ipairs(children(list)) do
        if not forbidden(row) then resultRow(row) end
    end
    if list.ResultsText then UI.Color(list.ResultsText, STYLE.dim) end
    square(list.RefreshFrame and list.RefreshFrame.RefreshButton)
    quietBar(list)
end

-- the game's Filter is lower than Search beside it: ours reaches 2 above and below it
local function filter(button)
    if forbidden(button) then return end
    UI.Skin.Unbox(button)
    flat(button, BRONZE, STYLE.text, 2)
end

local function search(button)
    if forbidden(button) then return end
    UI.Skin.Unbox(button)
    flat(button, AMBER, STYLE.text, 0)
end

-- the tabs stand in a row under the title: the game's first one is moved, the others (other addons' too) hang on it
local function topTabs(frame)
    if InCombatLockdown() then return end
    local first = _G.AuctionHouseFrameBuyTab or frame.BuyTab
    if forbidden(first) then return end
    local point, _, _, _, y = first:GetPoint(1)
    if not UI.Secret(point) and point and not UI.Secret(y) and y
        and point == "TOPLEFT" and math.abs(y + 2) < 0.5 then return end
    first:ClearAllPoints()
    first:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -2)
end

local function money(frame)
    UI.Skin.Unbox(frame.MoneyFrameInset)
    local border = frame.MoneyFrameBorder
    if forbidden(border) then return end
    off(border.NineSlice)
    for _, region in ipairs({ border:GetRegions() }) do
        if region:GetObjectType() == "Texture" then off(region) end
    end
end

-- the pages of the window that hold a list of auctions
local LISTS = {
    { "BrowseResultsFrame", "ItemList" }, { "CommoditiesBuyFrame", "ItemList" }, { "ItemBuyFrame", "ItemList" },
    { "ItemSellList" }, { "CommoditiesSellList" }, { "AuctionsFrame", "AllAuctionsList" }, { "AuctionsFrame", "BidsList" },
    { "AuctionsFrame", "ItemList" }, { "AuctionsFrame", "CommoditiesList" }, { "AuctionsFrame", "SummaryList" },
}

local function skinBuyoutCheck(page)
    local check = page and page.BuyoutModeCheckButton
    if check and check:IsVisible() and not forbidden(check) then UI.Skin.Check(check) end
end

UI.Module("skintrade", function()
    UI.Skin.Frame("AuctionHouseFrame", function(frame)
        if forbidden(frame) then return end
        -- the game's window waits unseen behind ours: nothing there to dress
        local ours = UI.Auction and UI.Auction.window
        if ours and ours:IsShown() then return end
        money(frame)
        topTabs(frame)
        local catList = frame.CategoriesList
        if not forbidden(catList) then
            sidebarGround(frame, catList)
            sidebar(catList)
        end
        for _, path in ipairs(LISTS) do
            local list = frame[path[1]]
            if list and path[2] then list = list[path[2]] end
            if list and list:IsVisible() then results(list) end
        end
        filter(frame.SearchBar and frame.SearchBar.FilterButton)
        search(frame.SearchBar and frame.SearchBar.SearchButton)
        square(frame.SearchBar and frame.SearchBar.FavoritesSearchButton)
        -- the sell page's check box is larger than the ones the common dressing takes
        skinBuyoutCheck(frame.ItemSellFrame)
        skinBuyoutCheck(frame.CommoditiesSellFrame)
    end)
end)
