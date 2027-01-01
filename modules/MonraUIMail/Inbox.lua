-- Inbox: a box in each letter's corner to pick several letters, Open all (Open selected once some are picked) between
-- the page arrows, Return selected over the list, a chat line with the money collected, and the Y button of the controller for the
-- open button. The game's own shift-click and attachment buttons stay as they are; what they take is counted here too.
-- our own question boxes (Monra - Libraries), never the game's StaticPopup: it taints the game's dialogs
local Popup = MonraPopup or { Dialogs = {}, Show = function()
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Monra: please update Monra - Libraries.") end
end }
local UI = MonraUI.UI
local ns = MonraUIMail
local S = UI.STYLE

local I = { selected = {}, boxes = {} }
ns.Inbox = I

local ROWS = INBOXITEMS_TO_DISPLAY or 7
local ATTACH_MAX = ATTACHMENTS_MAX or 16
local TRIES = 2 -- a take that does not go through is tried this often, then left alone
local BETWEEN = 0.2 -- seconds between two takes: the server answers each one first

local job -- the letters being opened or returned, one after the other
local snap -- the inbox as it was at the last change: { [index] = header }
local inboxDirty = false
local sentAway = false -- a letter the player returns or deletes is on its way out: nothing was collected from it
local quiet, pendingCopper, pendingLetters = 0, 0, 0

local function cleanText(v)
    if UI.Secret(v) or type(v) ~= "string" then return nil end
    return v
end

local function header(index)
    local _, _, sender, subject, money, cod, _, itemCount, _, _, _, _, isGM = GetInboxHeaderInfo(index)
    local m = (not UI.Secret(money) and type(money) == "number") and money or 0
    local c = (not UI.Secret(cod) and type(cod) == "number") and cod or 0
    local items = (not UI.Secret(itemCount) and type(itemCount) == "number") and itemCount or 0
    return { sender = cleanText(sender), subject = cleanText(subject), money = m, cod = c, items = items,
        gm = isGM and true or false }
end

local function readAll()
    local out = {}
    for i = 1, GetInboxNumItems() or 0 do out[i] = header(i) end
    return out
end

local function mailKey(h)
    return (h.sender or "") .. "\1" .. (h.subject or "")
end

-- a letter as the job remembers it; money/items may go down as this job takes them
local function sameLetter(entry, h, taking)
    if h.sender ~= entry.sender or h.subject ~= entry.subject or h.cod ~= entry.cod then return false end
    if not taking then
        return h.money == entry.money and h.items == entry.items
    end
    if h.money > entry.leftMoney or h.items > entry.leftItems then return false end
    if h.money < entry.leftMoney then
        if not (entry.moneyDue and h.money == 0) then return false end
        entry.leftMoney = h.money
        entry.moneyDue = false
    end
    if h.items < entry.leftItems then
        if not (entry.itemsDue and h.items == entry.leftItems - 1) then return false end
        entry.leftItems = h.items
        entry.itemsDue = false
    end
    return true
end

-- what went out of the letters between two looks: letters emptied, and the copper taken from them
local function tally(old, new)
    local totalOldMoney, totalNewMoney = 0, 0
    local totalOldItems, totalNewItems = 0, 0
    local byKey = {}
    for i = 1, #old do
        local o = old[i]
        totalOldMoney = totalOldMoney + o.money
        totalOldItems = totalOldItems + o.items
        local k = mailKey(o)
        local bucket = byKey[k]
        if not bucket then
            bucket = {}
            byKey[k] = bucket
        end
        bucket[#bucket + 1] = o
    end
    local letters, copper = 0, 0
    for i = 1, #new do
        local n = new[i]
        totalNewMoney = totalNewMoney + n.money
        totalNewItems = totalNewItems + n.items
        local bucket = byKey[mailKey(n)]
        if bucket and #bucket > 0 then
            -- Match an unchanged copy first so identical remaining mail does not skew diffs
            local bestIdx = 1
            for bi = 1, #bucket do
                local o = bucket[bi]
                if o.money == n.money and o.items == n.items then
                    bestIdx = bi
                    break
                end
            end
            local o = table.remove(bucket, bestIdx)
            local took = false
            if o.money > n.money then
                copper = copper + (o.money - n.money)
                took = true
            end
            if n.items < o.items then took = true end
            if took then letters = letters + 1 end
        end
    end
    -- Remaining old entries were auto-deleted (emptied) after taking money/items
    for _, bucket in pairs(byKey) do
        for i = 1, #bucket do
            local o = bucket[i]
            if o.money > 0 or o.items > 0 then
                copper = copper + o.money
                letters = letters + 1
            end
        end
    end
    if letters == 0 and (totalNewMoney < totalOldMoney or totalNewItems < totalOldItems) then
        copper = math.max(0, totalOldMoney - totalNewMoney)
        letters = 1
    end
    return letters, copper
end

-- the letters picked, still in the inbox, in order
function I.Selected()
    local out = {}
    for index in pairs(I.selected) do
        if index <= (GetInboxNumItems() or 0) then out[#out + 1] = index end
    end
    table.sort(out)
    return out
end

local function freeSlots()
    if C_Container and C_Container.GetContainerNumFreeSlots then
        local total = 0
        for bag = 0, (NUM_BAG_SLOTS or 4) do
            local free, family = C_Container.GetContainerNumFreeSlots(bag)
            if free and (family == nil or family == 0) then
                total = total + free
            end
        end
        return total
    end
    return C_Container and C_Container.CalculateTotalNumberOfFreeBagSlots and C_Container.CalculateTotalNumberOfFreeBagSlots() or 1
end

-- a letter counted once for the summary
local function countLetter(j, index)
    if j.mails[index] then return end
    j.mails[index] = true
    j.letters = j.letters + 1
end

local function attempt(j, key)
    j.tries[key] = (j.tries[key] or 0) + 1
    return j.tries[key] <= TRIES
end

local function finish(why)
    local j = job
    job = nil
    I.selected = {} -- the numbers of the letters have moved: a new pick starts clean
    local what = j.op == "open" and ("took from %d letter(s)"):format(j.letters)
        or ("returned %d letter(s)"):format(j.done)
    local extra = j.skipped > 0 and ("; %d left alone (COD, GM or not returnable)"):format(j.skipped) or ""
    UI.Say("Mail: " .. what .. extra .. (why and (" - " .. why) or "") .. ".")
end

-- one step of the job: the server is asked once at a time
local function step()
    local j = job
    if not j then return end
    if C_Mail and C_Mail.IsCommandPending and C_Mail.IsCommandPending() then
        j.wait = BETWEEN
        return
    end
    -- new mail pushes every number down: stop rather than touch the wrong letter
    local count = GetInboxNumItems() or 0
    if count > j.count then return finish("the inbox changed, pick the letters again") end
    if j.op == "open" then
        -- an emptied letter is deleted by the game and another takes its number: that one was not ours
        if count < j.count then
            if j.working == j.pos then j.pos = j.pos + 1 end
            j.count = count
        end
        while true do
            local entry = j.list[j.pos]
            if not entry then return finish() end
            local index = entry.index
            j.working = j.pos
            if index > (GetInboxNumItems() or 0) then
                j.pos = j.pos + 1
            else
                local h = header(index)
                if not sameLetter(entry, h, true) then
                    return finish("the inbox changed, pick the letters again")
                end
                if h.gm or h.cod > 0 then
                    j.skipped = j.skipped + 1
                    j.pos = j.pos + 1
                elseif h.money > 0 and attempt(j, index .. "/m") then
                    countLetter(j, index)
                    entry.moneyDue = true
                    TakeInboxMoney(index)
                    j.wait = BETWEEN
                    return
                else
                    local took = false
                    for a = ATTACH_MAX, 1, -1 do
                        if HasInboxItem(index, a) and attempt(j, index .. "/" .. a) then
                            if freeSlots() == 0 then return finish("the bags are full") end
                            countLetter(j, index)
                            entry.itemsDue = true
                            TakeInboxItem(index, a)
                            j.wait = BETWEEN
                            took = true
                            break
                        end
                    end
                    if took then return end
                    j.pos = j.pos + 1
                end
            end
        end
    else
        if count < j.count then j.count = count end
        -- returned from the last one up: a letter sent back does not move the ones below it
        local entry = j.list[j.pos]
        if not entry then return finish() end
        local index = entry.index
        j.pos = j.pos + 1
        if index > (GetInboxNumItems() or 0) then return end
        local h = header(index)
        if not sameLetter(entry, h, false) then
            return finish("the inbox changed, pick the letters again")
        end
        if h.gm or InboxItemCanDelete(index) then
            j.skipped = j.skipped + 1
        else
            ReturnInboxItem(index)
            j.done = j.done + 1
            j.wait = BETWEEN
        end
    end
end

-- Open all / Open selected / Return selected: the list is worked through one letter at a time
function I.Run(list, op)
    if job then return UI.Say("Mail: still busy with the last letters.") end
    if #list == 0 then return end
    local copy = {}
    for i, item in ipairs(list) do
        local entry
        if type(item) == "table" then
            entry = { index = item.index, sender = item.sender, subject = item.subject,
                money = item.money or 0, cod = item.cod or 0, items = item.items or 0 }
        else
            local h = header(item)
            entry = { index = item, sender = h.sender, subject = h.subject,
                money = h.money, cod = h.cod, items = h.items }
        end
        entry.leftMoney, entry.leftItems = entry.money, entry.items
        copy[i] = entry
    end
    -- from the last one up, both ways: a letter that goes away does not move the ones above it in the list
    table.sort(copy, function(a, b) return a.index > b.index end)
    job = { list = copy, pos = 1, op = op, wait = 0, tries = {}, mails = {}, letters = 0, skipped = 0, done = 0,
        count = GetInboxNumItems() or 0 }
    step()
end

local shownState -- what the buttons say and allow now: changed only then
local function refreshRows()
    for _, box in ipairs(I.boxes) do
        local index = box.button:IsShown() and box.button.index
        if index then
            box.index = index
            box:Show()
            box.mark:SetShown(I.selected[index] and true or false)
        else
            box:Hide()
        end
    end
    local n = #I.Selected()
    local canOpen = (n > 0 or (GetInboxNumItems() or 0) > 0) and not job
    local canReturn = (n > 0 or (InboxFrame.openMailID or 0) > 0) and not job
    local state = n .. (canOpen and "o" or "-") .. (canReturn and "r" or "-")
    if state == shownState then return end
    shownState = state
    I.openFace.label:SetText(n > 0 and ("Open selected (%d)"):format(n) or "Open all")
    I.returnBtn.label:SetText(("Return selected (%d)"):format(n))
    I.openBtn:SetEnabled(canOpen)
    I.openFace.box.Set({ 0.16, 0.14, 0.12 }, { 0.42, 0.37, 0.28 }, canOpen and 1 or 0.5)
    UI.Color(I.openFace.label, canOpen and S.text or S.dim)
    ns.Enable(I.returnBtn, canReturn)
end
I.RefreshRows = refreshRows

local function askReturn()
    local list = I.Selected()
    if #list == 0 and (InboxFrame.openMailID or 0) > 0 then list = { InboxFrame.openMailID } end
    if #list == 0 then return UI.Say("Mail: pick letters first (the box in a letter's corner).") end
    local snapList = {}
    for i, index in ipairs(list) do
        local h = header(index)
        snapList[i] = { index = index, sender = h.sender, subject = h.subject,
            money = h.money, cod = h.cod, items = h.items }
    end
    Popup.Show("MONRAUI_MAIL_RETURN", #snapList, nil, { list = snapList, count = GetInboxNumItems() or 0 })
end

-- the picked letters; with no pick, every letter in the inbox
local function openLetters()
    local list = I.Selected()
    if #list == 0 then
        for i = 1, GetInboxNumItems() or 0 do list[i] = i end
    end
    I.Run(list, "open")
end

-- the controller: Y opens the letters, as a secure press of ours (the game's cursor does the rest)
local function hasCursor(frame)
    local manager = GamepadMode and GamepadMode.FrameControlsManager
    return manager and manager.isUIFocused and manager:GetActiveFrame() == frame or false
end

local holder, padKey
local padOn = false
local padClearPending = false
local function ensurePad()
    if holder or InCombatLockdown() then return end
    holder = CreateFrame("Frame")
    padKey = CreateFrame("Button", "MonraUIMailPadOpen", UIParent, "SecureActionButtonTemplate")
    padKey:RegisterForClicks("AnyUp")
    padKey:SetAttribute("type", "click")
    padKey:SetAttribute("useOnKeyDown", false)
    padKey:SetAttribute("clickbutton", I.openBtn)
end

local function setPad(on)
    if on == padOn or not holder then return end
    if InCombatLockdown() then
        if not on and padOn then padClearPending = true end
        return
    end
    padClearPending = false
    if on then
        SetOverrideBindingClick(holder, true, "PAD4", "MonraUIMailPadOpen")
    else
        ClearOverrideBindings(holder)
    end
    padOn = on
    if MonraGamepad then MonraGamepad.MarkButton(I.openFace, on and "PAD4" or nil) end
end

local function padWanted()
    return not ns.HasPosty() and MonraGamepad and MonraGamepad.IsGamepadStyle() and MailFrame:IsShown()
        and InboxFrame:IsShown() and not OpenMailFrame:IsShown() and hasCursor(MailFrame) and not InCombatLockdown()
end

local function say()
    if quiet > 0 or pendingLetters == 0 then return end
    if pendingCopper > 0 then
        UI.Say(("collected %s from %d letter(s)."):format(ns.Money(pendingCopper), pendingLetters))
    else
        UI.Say(("took the items from %d letter(s)."):format(pendingLetters))
    end
    pendingLetters, pendingCopper = 0, 0
end

local function processInboxUpdate()
    inboxDirty = false
    local new = readAll()
    -- letters came or went outside our own job: the picks would point at others now
    if snap and not job and #new ~= #snap then I.selected = {} end
    local gone = sentAway and snap and #new < #snap
    if gone then sentAway = false end
    if snap and not gone and not (job and job.op == "return") then
        local letters, copper = tally(snap, new)
        if letters > 0 then
            pendingLetters = pendingLetters + letters
            pendingCopper = pendingCopper + copper
            quiet = 1.5
        end
    end
    snap = new
end

local padClock = 0
local function tick(elapsed)
    if ns.HasPosty() then
        setPad(false)
        return
    end
    if not MailFrame:IsShown() then
        job = nil
        if quiet > 0 or pendingLetters > 0 then
            quiet = 0
            say()
        end
        snap = nil
        inboxDirty = false
        sentAway = false
        shownState = nil
        I.selected = {}
        setPad(false)
        return
    end
    if inboxDirty then processInboxUpdate() end
    if quiet > 0 then
        quiet = quiet - elapsed
        if quiet <= 0 then say() end
    end
    if job then
        if job.wait > 0 then job.wait = job.wait - elapsed end
        if job.wait <= 0 then
            job.wait = 0
            step()
        end
    end
    if InboxFrame:IsShown() then refreshRows() end
    padClock = padClock + elapsed
    if padClock >= 0.2 then
        padClock = 0
        setPad(padWanted() or false)
    end
end

-- an emptied letter the game deletes by itself holds nothing, so it does not count here
local function leaving(index)
    local h = header(index)
    if h.money > 0 or h.items > 0 then sentAway = true end
end

-- The open button, at the foot between the page arrows. What is seen (the face, centred) and what the game's pad
-- cursor aims at (the button, left of centre) are two frames: the cursor only goes down to a button within 45 degrees,
-- and from the icon of the seventh letter a centred one is at 64. The clicks are taken over the whole face.
local function openButton()
    local face = CreateFrame("Frame", nil, InboxFrame)
    face:SetSize(121, 22)
    face:SetPoint("BOTTOM", InboxFrame, "BOTTOM", 0, 15)
    face.box = UI.Skin.Round(face, 1)
    face.label = UI.Font(face, 12, "CENTER")
    face.label:SetPoint("CENTER")
    face.label:SetText("Open all")

    -- centre at 84, 19 from the inbox's bottom left corner; the face spans 70.5..191.5 by 15..37
    local b = CreateFrame("Button", nil, InboxFrame)
    b:SetSize(74, 22)
    b:SetPoint("BOTTOMLEFT", InboxFrame, "BOTTOMLEFT", 47, 8)
    b:SetHitRectInsets(23.5, -70.5, -7, 7)
    b:SetFrameLevel(face:GetFrameLevel() + 1)
    local wash = b:CreateTexture(nil, "HIGHLIGHT")
    wash:SetPoint("TOPLEFT", face, "TOPLEFT", 3, -3)
    wash:SetPoint("BOTTOMRIGHT", face, "BOTTOMRIGHT", -3, 3)
    wash:SetColorTexture(1, 0.82, 0.4, 0.14)
    I.openBtn, I.openFace = b, face
end

function I.Build()
    for _, name in ipairs({ "ReturnInboxItem", "DeleteInboxItem" }) do
        if type(_G[name]) == "function" then hooksecurefunc(name, leaving) end
    end
    for i = 1, ROWS do
        local row = _G["MailItem" .. i]
        local button = _G["MailItem" .. i .. "Button"]
        if row and button then
            local box = CreateFrame("Button", nil, row)
            box:SetSize(16, 16)
            box:SetFrameLevel(button:GetFrameLevel() + 2) -- the row is clickable: the box stays on top of it
            box:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -8, 8)
            UI.Skin.Plate(box, S.field, 1, nil, S.edge, 0.8)
            box.mark = box:CreateTexture(nil, "OVERLAY")
            box.mark:SetSize(8, 8)
            box.mark:SetPoint("CENTER")
            UI.Paint(box.mark, S.edge)
            box.button = button
            box:SetScript("OnClick", function(self)
                local index = self.button.index
                if not index then return end
                I.selected[index] = (not I.selected[index]) or nil
                refreshRows()
            end)
            ns.Tip(box, "Pick this letter", "Pick several letters, then Open selected below or Return selected above.")
            I.boxes[#I.boxes + 1] = box
        end
    end

    openButton()
    ns.Tip(I.openBtn, "Open the letters",
        "Takes the money and the items from the picked letters, or from all with none picked. " ..
        "COD and GM letters are left alone. (Y on the controller)")
    I.openBtn:SetScript("OnClick", openLetters)

    -- across the list, under the tabs
    I.returnBtn = ns.Button(InboxFrame, "Return selected", 242, 22)
    I.returnBtn:SetPoint("TOPLEFT", InboxFrame, "TOPLEFT", 10, -31)
    ns.Tip(I.returnBtn, "Return the picked letters", "Sends them back to their senders. Asks first. Without a pick: the open letter.")
    I.returnBtn:SetScript("OnClick", askReturn)

    Popup.Dialogs.MONRAUI_MAIL_RETURN = {
        text = "Return %d letter(s) to their senders?",
        button1 = "Return",
        button2 = "Cancel",
        OnAccept = function(_, asked)
            if (GetInboxNumItems() or 0) ~= asked.count then
                return UI.Say("Mail: the inbox changed, pick the letters again.")
            end
            I.Run(asked.list, "return")
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
    }

    ensurePad()

    local events = CreateFrame("Frame")
    events:RegisterEvent("MAIL_INBOX_UPDATE")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            setPad(false)
            return
        elseif event == "PLAYER_REGEN_ENABLED" then
            ensurePad()
            if padClearPending then setPad(false) end
            return
        end
        inboxDirty = true
    end)

    -- the inbox as it is now: the next change is counted from here
    if GetInboxNumItems() and GetInboxNumItems() > 0 then snap = readAll() end
    I.Tick = tick -- the clock's step, for tests that drive it by hand
    ns.Every(tick)
end
