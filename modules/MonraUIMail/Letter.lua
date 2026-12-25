-- An open letter: Copy (the letter in a box to select and copy with Ctrl+C) and Forward (a new letter on the Send tab
-- with the text in it). Both sit in the title bar, on the left: the footer has no room for them.
local UI = MonraUI.UI
local ns = MonraUIMail
local S = UI.STYLE

local L = {}
ns.Letter = L

local function openIndex()
    local index = InboxFrame and InboxFrame.openMailID or 0
    if index and index > 0 and index <= (GetInboxNumItems() or 0) then return index end
    return nil
end

-- the letter's text in a box of ours, selected, so Ctrl+C takes it
local copy
local function showCopy(text)
    if not copy then
        copy = CreateFrame("Frame", "MonraUIMailCopy", UIParent)
        copy:SetSize(360, 260)
        copy:SetPoint("CENTER")
        copy:SetFrameStrata("DIALOG")
        copy:SetToplevel(true)
        copy:EnableMouse(true)
        UI.Skin.Plate(copy, S.bg, 1, nil, S.trim, 0.8)
        copy.title = UI.Font(copy, 13, "LEFT")
        copy.title:SetPoint("TOPLEFT", 10, -9)
        copy.title:SetText("Copy the letter: Ctrl+C, then Esc")
        UI.Color(copy.title, S.heading)

        local scroll = CreateFrame("ScrollFrame", nil, copy, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 10, -32)
        scroll:SetPoint("BOTTOMRIGHT", -30, 40)
        local box = CreateFrame("EditBox", nil, scroll)
        box:SetMultiLine(true)
        box:SetAutoFocus(false)
        box:SetFontObject(GameFontHighlightSmall)
        box:SetWidth(310)
        box:SetMaxLetters(0)
        scroll:SetScrollChild(box)
        box:SetScript("OnEscapePressed", function() copy:Hide() end)
        copy.box = box

        local close = ns.Button(copy, "Close", 90, 22)
        close:SetPoint("BOTTOM", 0, 10)
        close:SetScript("OnClick", function() copy:Hide() end)
        tinsert(UISpecialFrames, "MonraUIMailCopy")
        copy:Hide()
    end
    copy.box:SetText(text or "")
    copy.box:SetWidth(310)
    copy:Show()
    copy.box:SetFocus()
    copy.box:HighlightText()
end

-- a new letter: Fwd and the text of this one, for the Send tab
local function forward()
    local index = openIndex()
    if not index then return end
    local _, _, sender, subject = GetInboxHeaderInfo(index)
    local body = GetInboxText(index) or ""
    MailFrameTab_OnClick(nil, 2)
    local line = ("Fwd: %s"):format(subject or "")
    SendMailSubjectEditBox:SetText(line:sub(1, 64))
    SendMailBodyEditBox:SetText(("---- Forwarded from %s ----\n%s"):format(sender or "?", body):sub(1, 500))
    SendMailNameEditBox:SetFocus()
end

function L.Build()
    local copyButton = ns.Button(OpenMailFrame, "Copy", 64, 20)
    copyButton:SetPoint("TOPLEFT", OpenMailFrame, "TOPLEFT", 8, -6)
    ns.Tip(copyButton, "Copy the text", "The letter's text in a box, selected, to copy with Ctrl+C.")
    L.copyButton = copyButton
    copyButton:SetScript("OnClick", function()
        local index = openIndex()
        if index then showCopy((GetInboxText(index))) end
    end)

    local forwardButton = ns.Button(OpenMailFrame, "Forward", 72, 20)
    forwardButton:SetPoint("LEFT", copyButton, "RIGHT", 4, 0)
    ns.Tip(forwardButton, "Forward", "A new letter on the Send tab with this text in it. Pick the recipient there.")
    L.forwardButton = forwardButton
    forwardButton:SetScript("OnClick", forward)
end
