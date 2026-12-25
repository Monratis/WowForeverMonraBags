-- Sending: an item from the bags goes into the letter with MonraUIMail.AttachBagItem (the bag addon calls it on an
-- Alt-click while the Send tab is open), and a letter that only sends money gets the amount as its subject.
local UI = MonraUI.UI
local ns = MonraUIMail

local Send = {}
ns.Send = Send

local lastMoney, lastAuto = 0, nil

-- the item in a bag slot into the first free attachment of the letter; false and the reason when it cannot
function ns.AttachBagItem(bag, slot)
    if not (SendMailFrame and SendMailFrame:IsShown()) then return false, "the Send tab is not open" end
    if CursorHasItem and CursorHasItem() then return false, "an item is on the cursor" end
    if C_Container and C_Container.PickupContainerItem then
        C_Container.PickupContainerItem(bag, slot)
    else
        return false, "no bag API"
    end
    if not (CursorHasItem and CursorHasItem()) then return false, "nothing picked up" end
    ClickSendMailItemButton()
    -- no free attachment: the item goes back where it came from
    if CursorHasItem and CursorHasItem() then
        C_Container.PickupContainerItem(bag, slot)
        return false, "no free attachment"
    end
    return true
end

-- subject: the amount, while only money is sent (a letter with a COD amount has none)
local function autoSubject()
    if not (SendMailFrame and SendMailFrame:IsShown()) then return end
    local money = 0
    if SendMailSendMoneyButton:GetChecked() then money = MoneyInputFrame_GetCopper(SendMailMoney) or 0 end
    if money == lastMoney then return end
    local subject = SendMailSubjectEditBox:GetText() or ""
    lastMoney = money
    if subject ~= "" and subject ~= lastAuto then return end
    if money > 0 then
        lastAuto = ns.Money(money, true)
        SendMailSubjectEditBox:SetText(lastAuto)
    else
        lastAuto = nil
        SendMailSubjectEditBox:SetText("")
    end
end

local events = CreateFrame("Frame")

function Send.Build()
    Send.Tick = autoSubject -- the clock's step, for tests
    ns.Every(autoSubject)
    events:RegisterEvent("MAIL_SEND_SUCCESS")
    events:SetScript("OnEvent", function()
        -- the name typed when the letter went out (the game clears the box itself)
        ns.NoteRecent(ns.Recipients.lastName)
        ns.Recipients.lastName = nil
        lastAuto, lastMoney = nil, 0
    end)
end
