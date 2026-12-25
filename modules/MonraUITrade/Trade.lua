-- New look: merchant, auction house, trade with a player, trainer and loot (the work is in MonraUI/Skin.lua).
local UI = MonraUI.UI
local STYLE = UI.STYLE

-- The trade window: what the common dressing does not reach.
---------------------------------------------------------------------------
-- The trade window (TradeFrame). Accepted state: when a side accepts, the game shows a green panel behind that side's
-- items (TradeHighlightPlayer / TradeHighlightRecipient and the enchant rows, TradeFrame_SetAcceptState). That light is
-- the game's own texture and stays as it is: both players read who has accepted from it. The item rows are therefore
-- translucent, so the light shows through them.
---------------------------------------------------------------------------
local made = setmetatable({}, { __mode = "k" }) -- region or frame -> done once

local ROWS = {}
for i = 1, 7 do
    ROWS[#ROWS + 1] = "TradePlayerItem" .. i
    ROWS[#ROWS + 1] = "TradeRecipientItem" .. i
end

-- one item row of either side: a flat panel, the empty slot ring in the theme's grey
local function row(name)
    local frame = _G[name]
    if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
    if not made[frame] then
        made[frame] = true
        UI.Skin.Plate(frame, STYLE.panel, 0.7, nil, STYLE.border, 1)
    end
    local slot = _G[name .. "SlotTexture"]
    if slot and not (slot.IsForbidden and slot:IsForbidden()) and not made[slot] then
        made[slot] = true
        slot:SetDesaturated(true)
        UI.Tint(slot, STYLE.edge, 1)
    end
end

-- the window's own pieces: the recipient's faint backdrop goes (the row panels carry the column now)
local function trade(frame)
    if not frame or (frame.IsForbidden and frame:IsForbidden()) then return end
    for _, name in ipairs(ROWS) do row(name) end
    local backdrop = _G.TradeRecipientBG
    if backdrop and backdrop.SetAlpha then backdrop:SetAlpha(0) end
end

UI.Module("skintrade", function()
    UI.Skin.Window("MerchantFrame", { centred = true, flat = true, tabs = true,
        hide = { "ui-merchant-botframe", "136423" } })
    -- the item box's rounded frame and the "Create Auction" tab of the sell page go with the backgrounds
    UI.Skin.Window("AuctionHouseFrame", { painted = 40, flat = true, tabs = true,
        hide = { "auctionhouse-background", "auctionhouse-itemheaderframe", "auctionhouse-selltab" },
        primary = { "AuctionHouseFrame.ItemSellFrame.PostButton", "AuctionHouseFrame.CommoditiesSellFrame.PostButton",
            "AuctionHouseFrame.CommoditiesBuyFrame.BuyDisplay.BuyButton",
            "AuctionHouseFrame.ItemBuyFrame.BuyoutFrame.BuyoutButton" } })
    -- the metal corners, the left border, the portrait's ring and the parchment behind item names go (common dressing)
    UI.Skin.Window("TradeFrame", { primary = { "TradeFrameTradeButton" },
        hide = { "botcornerleft", "ui-frame-lefttile", "portraitmetal", "questitemnameframe" } })
    UI.Skin.Frame("TradeFrame", trade)
    UI.Skin.Window("ClassTrainerFrame", { primary = { "ClassTrainerTrainButton" }, ink = true, hide = { "404984", "237619" }, tint = { "trainertextures" } })
end)
