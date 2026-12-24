-- MonraBagSystem: the /eb gearcheck window. It lists what the gear-sell rules decide for every green and blue
-- piece in the bags, in a box whose text is selected so one Ctrl+C copies the whole report.
local _, ns = ...

local L = ns.L
local Dialog = ns.Dialog
local GearSell = ns.GearSell

local GearReport = {}
ns.GearReport = GearReport

local WIDTH, HEIGHT = 720, 460
local _frame

local function Build()
    local f = Dialog.NewWindow("MonraBagSystemGearReport", WIDTH, HEIGHT, L("gear_report_title"))
    f:SetPoint("CENTER")

    local hint = Dialog.Text(f, 11, "muted")
    hint:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -40)
    hint:SetText(L("gear_report_hint"))

    local scroll = CreateFrame("ScrollFrame", "MonraBagSystemGearReportScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -62)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -36, 16)

    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject(_G.ChatFontNormal or _G.GameFontHighlightSmall)
    box:SetWidth(WIDTH - 60)
    box:SetScript("OnEscapePressed", function() f:Hide() end)
    -- Typing would only damage the report: any edit puts the report back.
    box:SetScript("OnTextChanged", function(self, userInput)
        if userInput and f.reportText then
            self:SetText(f.reportText)
            self:HighlightText()
        end
    end)
    scroll:SetScrollChild(box)
    f.box = box
    Dialog.AttachPad(f)
    return f
end

-- `text`: another report to show in the same copy box instead of the gear one.
function GearReport.Show(text)
    _frame = _frame or Build()
    _frame.reportText = text or GearSell.BuildReport()
    _frame.box:SetText(_frame.reportText)
    _frame:Show()
    _frame.box:SetFocus()
    _frame.box:HighlightText()
end
