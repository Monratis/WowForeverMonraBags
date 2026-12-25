-- Sending: an item from the bags goes into the letter with MonraUIMail.AttachBagItem (the bag addon calls it on an
-- Alt-click while the Send tab is open), and a letter that only sends money gets the amount as its subject.
local UI = MonraUI.UI
local ns = MonraUIMail

local Send = {}
ns.Send = Send

local lastMoney, lastAuto, pendingRecipient = 0, nil, nil

-- the item in a bag slot into the first free attachment of the letter; false and the reason when it cannot
function ns.AttachBagItem(bag, slot)
    if InCombatLockdown and InCombatLockdown() then return false, "not in combat" end
    if not (SendMailFrame and SendMailFrame:IsShown()) then return false, "the Send tab is not open" end
    if (CursorHasItem and CursorHasItem()) or (GetCursorInfo and GetCursorInfo() ~= nil) then
        return false, "an item is on the cursor"
    end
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
    if not (SendMailFrame and SendMailFrame:IsShown()) then
        lastMoney, lastAuto = 0, nil
        return
    end
    local money = 0
    if SendMailSendMoneyButton:GetChecked() then money = MoneyInputFrame_GetCopper(SendMailMoney) or 0 end
    if money == lastMoney then return end
    local raw = SendMailSubjectEditBox:GetText()
    local subject = (not UI.Secret(raw) and type(raw) == "string") and raw or ""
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
    if SendMailFrame then
        SendMailFrame:HookScript("OnHide", function()
            lastMoney, lastAuto = 0, nil
        end)
    end
    if type(_G.SendMail) == "function" then
        hooksecurefunc("SendMail", function(recipient)
            if not UI.Secret(recipient) and type(recipient) == "string" and recipient ~= "" then
                pendingRecipient = recipient
            end
        end)
    end
    events:RegisterEvent("MAIL_SEND_SUCCESS")
    events:SetScript("OnEvent", function()
        -- exact recipient passed to SendMail, falling back to what was last typed
        ns.NoteRecent(pendingRecipient or (ns.Recipients and ns.Recipients.lastName))
        pendingRecipient = nil
        if ns.Recipients then
            ns.Recipients.lastName = nil
            if ns.Recipients.Invalidate then ns.Recipients.Invalidate() end
        end
        lastAuto, lastMoney = nil, 0
    end)
end
