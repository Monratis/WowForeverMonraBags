-- The large group finder's list tools: the column headers that sort it, listings the player hides until they log out,
-- the menu under a row's right button, and in the raid category which bosses are already down.
local UI = MonraUI.UI
local F, Art = UI.Finder, UI.FinderArt
if not F then return end
local T = UI.FinderText

---------------------------------------------------------------------------
-- Sorting
---------------------------------------------------------------------------
local COLUMNS = { { key = "place", x = 236, title = "Place" }, { key = "leader", x = 392, title = "Leader" },
    { key = "group", x = 516, title = "Group" }, { key = "where", x = 648, title = "Where" },
    { key = "note", x = 766, title = "Note" } }
local WORDS = { place = "by place", leader = "by leader level", group = "by group size", where = "closest first",
    note = "newest first" }

local function sorting()
    local db = UI.DB()
    local key = WORDS[db.finderSort] and db.finderSort or "where"
    return key, db.finderSortDown and true or false
end

local VALUES = {
    place = function(l) return l.activity.low * 1000 end,
    leader = function(l) return l.level or 0 end,
    group = function(l) return l.members end,
    note = function(l) return l.age or 0 end,
}

-- own listing first, then the picked column; what the column leaves equal goes by the way there, age and name
function F.sorter(list, far)
    local key, down = sorting()
    local value = VALUES[key] or far
    table.sort(list, function(a, b)
        if (a.own and true or false) ~= (b.own and true or false) then return a.own and true or false end
        local x, y = value(a), value(b)
        if x ~= y then
            if down then return x > y end
            return x < y
        end
        x, y = far(a), far(b)
        if x ~= y then return x < y end
        if (a.age or 0) ~= (b.age or 0) then return (a.age or 0) < (b.age or 0) end
        return a.name < b.name
    end)
end

function F.sortedBy()
    local key, down = sorting()
    if key == "where" and down then return T("furthest first") end
    if key == "note" and down then return T("oldest first") end
    return T(WORDS[key])
end

local function sortBy(key)
    local db, now = UI.DB(), sorting()
    if now == key then
        db.finderSortDown = not db.finderSortDown or nil
    else
        db.finderSort, db.finderSortDown = key, nil
    end
    F.regather()
end

---------------------------------------------------------------------------
-- Hidden listings (until the player logs out or takes them back)
---------------------------------------------------------------------------
local away = {}

function F.isHidden(name) return away[name] == true end

function F.hide(name)
    away[name] = true
    F.regather()
end

local function showAll()
    wipe(away)
    F.regather()
end

---------------------------------------------------------------------------
-- The menu of a row: ours, the game's dropdowns taint
---------------------------------------------------------------------------
local menu

local function report(listing)
    local info = ReportInfo:CreateReportInfoFromType(Enum.ReportType.GroupFinderPosting)
    info:SetGroupFinderSearchResultID(listing.id)
    ReportFrame:InitiateReport(info, listing.name)
end

local function entries(listing)
    local list = { { T("Whisper"), function() ChatFrameUtil.SendTell(listing.name) end } }
    if listing.members == 1 and F.canInvite and F.canInvite() then
        list[#list + 1] = { T("Invite, no message"), function() F.invite(listing.name, F.roleFor(listing)) end }
    end
    list[#list + 1] = { T("Hide listing (Ctrl+click)"), function() F.hide(listing.name) end }
    -- (a group heard over another layer's network is not the game's listing: nothing to report it by)
    if not listing.network and ReportInfo and ReportFrame and Enum and Enum.ReportType then
        list[#list + 1] = { T("Report..."), function() report(listing) end }
    end
    return list
end

local function buildMenu(window)
    menu = CreateFrame("Frame", nil, window)
    menu:SetFrameLevel(window:GetFrameLevel() + 30)
    menu:EnableMouse(true)
    menu:SetClampedToScreen(true)
    local edge = Art.piece(menu, "BACKGROUND", -8, nil, Art.GOLD[1], Art.GOLD[2], Art.GOLD[3], 0.6)
    edge:SetAllPoints()
    local back = Art.piece(menu, "BACKGROUND", -7, nil, 0.07, 0.06, 0.05, 1)
    back:SetPoint("TOPLEFT", 1, -1)
    back:SetPoint("BOTTOMRIGHT", -1, 1)
    menu.title = F.words(menu, 13, Art.HEADLINE, Art.CREAM)
    menu.title:SetPoint("LEFT", menu, "TOPLEFT", 10, -15)
    menu.rows = {}
    menu:Hide()
end

local function openMenu(row)
    local listing = row.listing
    if menu:IsShown() and menu.name == listing.name then return menu:Hide() end
    menu.name = listing.name
    menu.title:SetText(listing.name)
    local list = entries(listing)
    for i, entry in ipairs(list) do
        local line = menu.rows[i]
        if not line then
            line = CreateFrame("Button", nil, menu)
            line:SetSize(222, 24)
            line:SetPoint("TOPLEFT", 4, -28 - (i - 1) * 24)
            local hover = Art.piece(line, "HIGHLIGHT", 0, nil, Art.GOLD[1], Art.GOLD[2], Art.GOLD[3], 0.18)
            hover:SetAllPoints()
            line.label = F.words(line, 12, Art.BODY, Art.CREAM)
            line.label:SetPoint("LEFT", 8, 0)
            line:SetScript("OnClick", function(self)
                menu:Hide()
                self.click()
            end)
            menu.rows[i] = line
        end
        line.label:SetText(entry[1])
        line.click = entry[2]
        line:Show()
    end
    for i = #list + 1, #menu.rows do menu.rows[i]:Hide() end
    menu:SetSize(230, 34 + #list * 24)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", row, "TOPLEFT", 240, -30)
    menu:Show()
end

-- true when the click was for one of the tools and not for picking the row
function F.rowClick(row, button)
    local listing = row.listing
    if not listing then return true end
    if button == "RightButton" then
        if not listing.own then openMenu(row) end
        return true
    end
    if menu then menu:Hide() end
    if IsControlKeyDown and IsControlKeyDown() and not listing.own then
        F.hide(listing.name)
        return true
    end
    return false
end

---------------------------------------------------------------------------
-- Raids
---------------------------------------------------------------------------
local freshOnly = false

local function isRaidKind()
    local category = F.category()
    local ids = category and C_LFGList.GetAvailableActivities(category) or {}
    local total, raids = 0, 0
    for _, id in ipairs(ids) do
        local at = F.activity(id)
        if at then
            total = total + 1
            if at.isRaid ~= nil then
                if at.isRaid then raids = raids + 1 end
            elseif not at.isPvp and at.size > 5 then
                raids = raids + 1
            end
        end
    end
    return total > 0 and raids == total
end

local function match(listing)
    return not (freshOnly and isRaidKind() and listing.bosses)
end

local function canReady()
    if not (IsInGroup and F.plain(IsInGroup())) then return false end
    return (UnitIsGroupLeader and F.plain(UnitIsGroupLeader("player")) == true)
        or (UnitIsGroupAssistant and F.plain(UnitIsGroupAssistant("player")) == true)
        or false
end

local function canPoll()
    return canReady() and InitiateRolePoll ~= nil
end

local function doReadyCheck()
    if not canReady() then return end
    local check = (C_PartyInfo and C_PartyInfo.DoReadyCheck) or DoReadyCheck
    if check then check() end
end

local function doRoleCheck()
    if not canPoll() then return end
    InitiateRolePoll()
end

---------------------------------------------------------------------------
-- The parts of the window
---------------------------------------------------------------------------
local heads, again, fresh, planner, roleCheck, ready = {}, nil, nil, nil, nil, nil

local function build(window)
    for i, column in ipairs(COLUMNS) do
        local head = CreateFrame("Button", nil, window)
        head:SetSize(110, 22)
        head:SetPoint("LEFT", window, "TOPLEFT", column.x - 4, -116)
        head.label = F.words(head, 12, Art.BODY, Art.GOLD)
        head.label:SetPoint("LEFT", 4, 0)
        head.arrow = head:CreateTexture(nil, "OVERLAY")
        head.arrow:SetSize(14, 14)
        head.arrow:SetPoint("LEFT", head.label, "RIGHT", 3, 0)
        head.line = Art.piece(head, "ARTWORK", 0, nil, Art.GOLD[1], Art.GOLD[2], Art.GOLD[3], 0.9)
        head.line:SetPoint("BOTTOMLEFT", head.label, "BOTTOMLEFT", 0, -4)
        head.line:SetPoint("BOTTOMRIGHT", head.arrow, "BOTTOMRIGHT", 0, -2)
        head.line:SetHeight(1)
        local hover = Art.piece(head, "HIGHLIGHT", 0, "stroke.tga", Art.GOLD[1], Art.GOLD[2], Art.GOLD[3], 0.25)
        hover:SetAllPoints()
        head.column = column
        head:SetScript("OnClick", function(self) sortBy(self.column.key) end)
        heads[i] = head
    end

    again = CreateFrame("Button", nil, window)
    again:SetSize(90, 16)
    again.label = F.words(again, 11, Art.BODY, Art.GOLD)
    again.label:SetPoint("LEFT")
    again:SetScript("OnClick", showAll)
    again:Hide()

    fresh = F.push(window, 176, 24, false, function()
        freshOnly = not freshOnly
        F.regather()
    end)
    fresh:SetPoint("LEFT", window, "TOPLEFT", 400, -88)
    planner = F.push(window, 116, 24, false, function()
        if UI.OpenRaidPlanner then UI.OpenRaidPlanner() end
    end)
    planner:SetPoint("LEFT", fresh, "RIGHT", 8, 0)
    ready = F.push(window, 120, 24, false, doReadyCheck)
    ready:SetPoint("RIGHT", window, "TOPRIGHT", -244, -88)
    ready:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(T("Ready check"))
        if not canReady() then
            GameTooltip:AddLine(T("Only the leader or an assistant can start one."), 0.6, 0.6, 0.6, true)
        end
        GameTooltip:Show()
    end)
    ready:HookScript("OnLeave", function() GameTooltip:Hide() end)
    roleCheck = F.push(window, 120, 24, false, doRoleCheck)
    roleCheck:SetPoint("RIGHT", ready, "LEFT", -8, 0)
    roleCheck:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(T("Role check"))
        if not canPoll() then
            GameTooltip:AddLine(T("Only the leader or an assistant can start one."), 0.6, 0.6, 0.6, true)
        end
        GameTooltip:Show()
    end)
    roleCheck:HookScript("OnLeave", function() GameTooltip:Hide() end)
    F.freshButton, F.plannerButton, F.roleCheckButton, F.readyButton = fresh, planner, roleCheck, ready

    buildMenu(window)
end

local function refresh()
    local key, down = sorting()
    for _, head in ipairs(heads) do
        local on = head.column.key == key
        head.label:SetText(T(head.column.title))
        F.paint(head.label, on and Art.CREAM or Art.GOLD)
        head.arrow:SetShown(on)
        head.line:SetShown(on)
        if on then
            head.arrow:SetAtlas("common-dropdown-icon-back")
            head.arrow:SetRotation(down and math.pi / 2 or -math.pi / 2)
        end
    end

    local window = F.window()
    local count = F.hiddenByMe or 0
    again:SetShown(count > 0)
    if count > 0 then
        again.label:SetText(T("show again"))
        again:ClearAllPoints()
        again:SetPoint("LEFT", window.status, "LEFT", (window.status:GetStringWidth() or 0) + 8, 0)
    end

    local raid = isRaidKind()
    fresh:SetShown(raid)
    planner:SetShown(raid)
    F.set(fresh, freshOnly and T("Only fresh raids: on") or T("Only fresh raids: off"), true)
    F.set(planner, T("Raid planner"), true)
    F.set(roleCheck, T("Role check"), canPoll())
    F.set(ready, T("Ready check"), canReady())
end

local function show()
    if menu then menu:Hide() end
end

table.insert(F.parts, { match = match, build = build, refresh = refresh, show = show })
