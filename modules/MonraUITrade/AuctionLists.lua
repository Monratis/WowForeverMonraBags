-- The shopping lists on the Buy page of our auction window: the lists on the left, the materials of the picked one in
-- the middle. A material is searched and put on the right with the amount still missing; buying stays the page's own,
-- with its question.
local UI = MonraUI.UI
local A = UI.Auction

local LISTS, ROWS, STEP = 11, 13, 35

local page = A.pages.buy
local shown, listFrom, rowFrom = false, 0, 0
local pickedList, pickedItem = 1, nil
local ui

local function current() return UI.Shopping.All()[pickedList] end

local function draw()
    if not ui or not shown then return end
    local all = UI.Shopping.All()
    pickedList = math.max(1, math.min(pickedList, #all))
    listFrom = math.max(0, math.min(listFrom, #all - LISTS))
    for i = 1, LISTS do
        local row, list = ui.lists[i], all[i + listFrom]
        row.index = i + listFrom
        row:SetShown(list ~= nil)
        if list then
            row.name:SetText(list.name)
            row:SetPicked(row.index == pickedList)
        end
    end
    local list = current()
    local rows, total, unpriced = UI.Shopping.Rows(list)
    ui.rows = rows
    rowFrom = math.max(0, math.min(rowFrom, #rows - ROWS))
    for i = 1, ROWS do
        local row, item = ui.items[i], rows[i + rowFrom]
        row.item = item
        row:SetShown(item ~= nil)
        if item then
            row.icon:Set(C_Item.GetItemIconByID(item.id) or 134400)
            row.name:SetText(UI.Shopping.Name(item.id))
            row.count:SetText(item.have .. " / " .. item.need)
            row.from:SetText(item.from)
            A.color(row.from, item.short == 0 and A.MUTED or A.GOLD)
            row.price:Set(item.short > 0 and item.price or nil)
            row:SetPicked(item.id == pickedItem)
        end
    end
    ui.total:Set(list and total or nil)
    ui.totalWords:SetShown(list ~= nil)
    ui.none:SetText(list and "" or "No list yet. Make one in the profession window.")
    ui.unpriced:SetText(unpriced > 0 and unpriced .. " without a price" or "")
    ui.next:SetShown(list ~= nil)
    ui.delete:SetShown(list ~= nil)
end

local function buy(item)
    pickedItem = item.id
    A.ClearPick()
    if item.short > 0 then A.BuyFor(current(), item.id, UI.Shopping.Name(item.id), item.short) end
    draw()
end

local function nextItem()
    local rows, start = ui.rows or {}, 0
    for i, row in ipairs(rows) do
        if row.id == pickedItem then start = i end
    end
    for n = 1, #rows do
        local item = rows[(start + n - 1) % #rows + 1]
        if item.from == "Auction" then return buy(item) end
    end
end

local function build(frame)
    ui = { lists = {}, items = {} }
    ui.left, ui.middle = CreateFrame("Frame", nil, frame), CreateFrame("Frame", nil, frame)
    ui.left:SetAllPoints()
    ui.middle:SetAllPoints()

    A.panel(ui.left, 12, 64, 212, A.H - 74, "RIGHT", 0.5)
    A.caption(ui.left, 26, 112, 170, "Shopping lists")
    for i = 1, LISTS do
        local y = 134 + (i - 1) * 30
        local row = A.row(ui.left, 22, y, 182, 30, function(self)
            pickedList, pickedItem, rowFrom = self.index, nil, 0
            draw()
        end, 0.5)
        row.name = A.label(row, 8, 15, "", 12, A.TEXT, false, "LEFT", 168)
        row.name:SetWordWrap(false)
        ui.lists[i] = row
    end
    A.wheel(ui.left, 14, 134, 202, LISTS * 30, function(by)
        listFrom = listFrom + by
        draw()
    end):SetFrameLevel(frame:GetFrameLevel())
    ui.delete = A.button(ui.left, 40, 590, 150, 28, "Delete list", { size = 12, click = function()
        UI.Shopping.AskDelete(current(), function()
            pickedList, pickedItem, rowFrom = 1, nil, 0
            draw()
        end)
    end })

    A.label(ui.middle, 244, 84, "Material", 11, A.MUTED)
    A.label(ui.middle, 560, 84, "Have / need", 11, A.MUTED, false, "RIGHT")
    A.label(ui.middle, 590, 84, "From", 11, A.MUTED)
    A.label(ui.middle, 822, 84, "Each", 11, A.MUTED, false, "RIGHT")
    A.rule(ui.middle, 236, 96, 592)
    local function scroll(by)
        rowFrom = rowFrom + by
        draw()
    end
    A.wheel(ui.middle, 228, 97, 610, ROWS * STEP, scroll):SetFrameLevel(frame:GetFrameLevel())
    for i = 1, ROWS do
        local row = A.row(ui.middle, 236, 98 + (i - 1) * STEP, 592, STEP, function(self)
            if self.item then buy(self.item) end
        end)
        row.icon = A.icon(row, 28):At(8, 3)
        row.name = A.label(row, 48, 17, "", 14, A.TEXT, false, "LEFT", 196)
        row.name:SetWordWrap(false)
        row.count = A.label(row, 324, 17, "", 12, A.TEXT, false, "RIGHT")
        row.from = A.label(row, 354, 17, "", 12, A.GOLD)
        row.price = A.coins(row, 11):At(588, 17)
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", function(_, delta) scroll(-delta * 3) end)
        ui.items[i] = row
    end
    ui.none = A.label(ui.middle, 532, 300, "", 13, A.MUTED, false, "CENTER")
    ui.next = A.button(ui.middle, 244, 566, 170, 30, "Next item", { main = true, click = nextItem })
    ui.unpriced = A.label(ui.middle, 236, 615, "", 11, A.MUTED)
    ui.totalWords = A.label(ui.middle, 690, 580, "Still to buy", 12, A.MUTED, false, "RIGHT")
    ui.total = A.coins(ui.middle, 12):At(824, 580)

    ui.left:RegisterEvent("BAG_UPDATE_DELAYED")
    ui.left:RegisterEvent("ITEM_DATA_LOAD_RESULT")
    -- many of these come at once (any addon's item loads): one redraw for them all
    local due
    ui.left:SetScript("OnEvent", function(_, event, _, loaded)
        if due or (event == "ITEM_DATA_LOAD_RESULT" and not loaded) then return end
        due = true
        C_Timer.After(0, function()
            due = false
            if frame:IsVisible() then draw() end
        end)
    end)
end

function A.ShowLists(on)
    shown = on and true or false
    if not ui then return end
    ui.left:SetShown(shown)
    ui.middle:SetShown(shown)
    A.BrowseShown(not shown)
    ui.browse:SetOff(not shown)
    ui.open:SetOff(shown)
    draw()
end

function A.ListsBought() draw() end

local plain = page.build
function page.build(frame)
    plain(frame)
    build(frame)
    ui.browse = A.button(frame, 24, 68, 90, 22, "Browse", { size = 11, click = function() A.ShowLists(false) end })
    ui.open = A.button(frame, 122, 68, 90, 22, "Lists", { size = 11, click = function() A.ShowLists(true) end })
    A.ShowLists(shown)
end

local open = page.open
function page.open()
    open()
    draw()
end
