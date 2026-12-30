-- The raid planner: eight groups of five, filled from the raid (or party) I am in and from names typed by hand. A name
-- is dragged, or clicked and then clicked into its place; its mark says tank, healer or damage. Beside it what the
-- raid brings and lacks. Up to ten plans are saved, and one can be told in chat: plain lines, sent on a click.
local UI = MonraUI.UI
local F, Art = UI.Finder, UI.FinderArt
if not F then return end
local T = UI.FinderText

local GROUPS, SEATS, PLANS = 8, 5, 10
local SIZE = GROUPS * SEATS
local ROLE_MARK = { TANK = { "T", { 0.35, 0.59, 0.9 } }, HEALER = { "H", { 0.35, 0.78, 0.35 } },
    DAMAGER = { "D", { 0.82, 0.31, 0.24 } } }
local NEXT_ROLE = { TANK = "HEALER", HEALER = "DAMAGER", DAMAGER = "TANK" }
-- what a raid wants, and the classes that bring it
local BRINGS = {
    { "Fortitude", "PRIEST" }, { "Mark of the Wild", "DRUID" }, { "Arcane Intellect", "MAGE" },
    { "Blessings", "PALADIN" }, { "Battle Shout", "WARRIOR" }, { "Totems", "SHAMAN" }, { "Curses", "WARLOCK" },
    { "Soulstone", "WARLOCK" }, { "Dispel magic", "PRIEST", "PALADIN" }, { "Remove curse", "MAGE", "DRUID" },
    { "Cure poison", "DRUID", "PALADIN", "SHAMAN" }, { "Tranquilizing Shot", "HUNTER" },
}
local TO = { { "RAID", "Raid" }, { "PARTY", "Party" }, { "GUILD", "Guild" }, { "WHISPER", "Whisper" } }
local LINE = 250 -- bytes of names in one chat line

-- the plan on the table: seats[1..40] and the names not placed yet; a member: name, class, role
local seats, pool = {}, {}
local window, held
local poolFirst = 0

local function plain(value)
    if UI.Secret(value) then return nil end
    return value
end

local function saved()
    local db = UI.DB()
    db.raidPlans = db.raidPlans or {}
    return db.raidPlans
end

local function roleFor(class, given)
    if given and ROLE_MARK[given] then return given end
    if class == "PRIEST" then return "HEALER" end
    return "DAMAGER"
end

local function known(name)
    for i = 1, SIZE do
        if seats[i] and seats[i].name == name then return true end
    end
    for _, member in ipairs(pool) do
        if member.name == name then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Moving names
---------------------------------------------------------------------------
local draw

-- where a name is: a seat's number, or a place in the pool (negative)
local function at(where)
    if where > 0 then return seats[where] end
    return pool[-where]
end

-- the held name goes to `to`: a seat (swapping with who sits there) or 0, the pool
local function move(from, to)
    local member = at(from)
    if not member or from == to then return end
    if to > 0 then
        local other = seats[to]
        if from > 0 then
            seats[from] = other
        else
            table.remove(pool, -from)
            if other then pool[#pool + 1] = other end
        end
        seats[to] = member
    elseif from > 0 then
        seats[from] = nil
        pool[#pool + 1] = member
    end
end

local function pick(where)
    if held and held ~= where then
        move(held, where > 0 and where or 0)
        held = nil
    elseif held == where then
        held = nil
    elseif at(where) then
        held = where
    end
    draw()
end

-- let go after a drag: onto the seat or the pool under the pointer
local function drop()
    if not held then return end
    for i, seat in ipairs(window.seats) do
        if seat:IsMouseOver() then
            move(held, i)
            held = nil
            return draw()
        end
    end
    if window.poolArea:IsMouseOver() then move(held, 0) end
    held = nil
    draw()
end

local function draggable(button, where)
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function()
        if at(where()) then
            held = where()
            draw()
        end
    end)
    button:SetScript("OnDragStop", drop)
end

---------------------------------------------------------------------------
-- The raid I am in
---------------------------------------------------------------------------
local function takeRaid()
    local found, taken = {}, {}
    if IsInRaid and IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local name, _, group, _, _, class = GetRaidRosterInfo(i)
            name = plain(name)
            if name then
                found[#found + 1] = { name = name, class = plain(class), group = plain(group),
                    role = plain(UnitGroupRolesAssigned and UnitGroupRolesAssigned("raid" .. i)) }
            end
        end
    else
        for _, unit in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
            local name = (unit == "player" or UnitExists(unit)) and plain((UnitName(unit)))
            if name then
                local _, class = UnitClass(unit)
                found[#found + 1] = { name = name, class = plain(class), group = 1,
                    role = plain(UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit)) }
            end
        end
    end
    wipe(seats)
    wipe(pool)
    held = nil
    for _, member in ipairs(found) do
        local group = member.group or 1
        local seat
        for i = (group - 1) * SEATS + 1, group * SEATS do
            if not taken[i] then seat = i break end
        end
        local entry = { name = member.name, class = member.class, role = roleFor(member.class, member.role) }
        if seat then
            seats[seat], taken[seat] = entry, true
        else
            pool[#pool + 1] = entry
        end
    end
    draw()
end

local function addName(box)
    local name = (box:GetText() or ""):gsub("[%s|]", "")
    if name == "" or known(name) then return end
    pool[#pool + 1] = { name = name, role = "DAMAGER" }
    box:SetText("")
    draw()
end

---------------------------------------------------------------------------
-- Saving and telling
---------------------------------------------------------------------------
local function copy(member)
    return member and { name = member.name, class = member.class, role = member.role } or nil
end

local function save()
    local plan = { at = time(), seats = {}, pool = {} }
    for i = 1, SIZE do plan.seats[i] = copy(seats[i]) end
    for i, member in ipairs(pool) do plan.pool[i] = copy(member) end
    local list = saved()
    table.insert(list, 1, plan)
    while #list > PLANS do table.remove(list) end
    draw()
end

local function load(plan)
    wipe(seats)
    wipe(pool)
    held = nil
    for i = 1, SIZE do seats[i] = copy(plan.seats[i]) end
    for i, member in ipairs(plan.pool or {}) do pool[i] = copy(member) end
    draw()
end

-- one line a group, tanks and healers said so; a long group goes on in a second line
local function lines()
    local out = {}
    for group = 1, GROUPS do
        local text
        for i = (group - 1) * SEATS + 1, group * SEATS do
            local member = seats[i]
            if member then
                local word = member.name
                if member.role == "TANK" then word = word .. " (" .. T("Tank") .. ")" end
                if member.role == "HEALER" then word = word .. " (" .. T("Healer") .. ")" end
                if text and #text + #word + 2 > LINE then
                    out[#out + 1] = text
                    text = nil
                end
                text = text and (text .. ", " .. word) or (T("Group %d"):format(group) .. ": " .. word)
            end
        end
        if text then out[#out + 1] = text end
    end
    return out
end

local function tell(channel)
    if C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return end
    local target
    if channel == "WHISPER" then
        target = (window.box:GetText() or ""):gsub("[%s|]", "")
        if target == "" then return UI.Kit.Say(T("Type the name to whisper in the box first.")) end
    elseif channel == "RAID" and not IsInRaid() or channel == "PARTY" and not IsInGroup()
        or channel == "GUILD" and not (IsInGuild and IsInGuild()) then
        return UI.Kit.Say(T("There is nobody to tell there."))
    end
    for _, line in ipairs(lines()) do C_ChatInfo.SendChatMessage(line, channel, nil, target) end
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function count()
    local roles, classes, total = { TANK = 0, HEALER = 0, DAMAGER = 0 }, {}, 0
    for i = 1, SIZE do
        local member = seats[i]
        if member then
            total = total + 1
            roles[member.role] = roles[member.role] + 1
            if member.class then classes[member.class] = true end
        end
    end
    return roles, classes, total
end

function draw()
    if not window or not window:IsShown() then return end
    window.title:SetText(T("Raid Planner"))
    window.poolHead:SetText(T("Not placed"))
    window.raidHead:SetText(T("In the raid"))
    window.buffHead:SetText(T("Buffs and tools"))
    window.shareHead:SetText(T("Share the plan"))
    window.addHead:SetText(T("Add a name by hand"))
    window.hint:SetText(T("Drag a name, or click it and then its place. Click the mark to change the role."))
    window.note:SetText(T("Sharing sends plain chat lines, only when you click."))

    for i, seat in ipairs(window.seats) do
        local member = seats[i]
        seat.mark:SetShown(member ~= nil)
        seat.text:SetText(member and member.name or "")
        seat.lit:SetShown(held == i)
        if member then
            F.paint(seat.text, F.classColor(member.class))
            seat.mark.label:SetText(ROLE_MARK[member.role][1])
            local c = ROLE_MARK[member.role][2]
            seat.mark.back:SetVertexColor(c[1], c[2], c[3], 1)
        end
    end
    for g, head in ipairs(window.groups) do head:SetText(T("Group %d"):format(g)) end

    poolFirst = math.max(0, math.min(poolFirst, #pool - #window.pool))
    for i, row in ipairs(window.pool) do
        local member = pool[i + poolFirst]
        row.index = i + poolFirst
        row:SetShown(member ~= nil)
        if member then
            row.name:SetText(member.name)
            F.paint(row.name, F.classColor(member.class))
            row.lit:SetShown(held == -row.index)
        end
    end

    local roles, classes, total = count()
    local values = { { "Tanks", roles.TANK }, { "Healers", roles.HEALER }, { "Damage", roles.DAMAGER },
        { "Total", total .. " / " .. SIZE } }
    for i, line in ipairs(window.totals) do
        line.name:SetText(T(values[i][1]))
        line.value:SetText(values[i][2])
    end
    for i, line in ipairs(window.brings) do
        local want, has = BRINGS[i], false
        for k = 2, #want do has = has or classes[want[k]] or false end
        line.name:SetText(T(want[1]))
        F.paint(line.name, has and Art.CREAM or Art.MUTED)
        line.value:SetText(has and T("yes") or T("missing"))
        F.paint(line.value, has and F.GREEN or { 0.92, 0.35, 0.3 })
    end

    local list = saved()
    for i, button in ipairs(window.plans) do
        local plan = list[i]
        button.plan = plan
        button:SetShown(plan ~= nil)
        if plan then F.set(button, date("%d.%m %H:%M", plan.at), true) end
    end
    F.set(window.take, T("Take my raid"), true)
    F.set(window.clear, T("Clear"), true)
    F.set(window.save, T("Save the plan"), true)
    F.set(window.add, T("Add"), true)
    for i, button in ipairs(window.to) do F.set(button, T(TO[i][2]), true) end
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function seatAt(parent, index, x, y)
    local seat = CreateFrame("Button", nil, parent)
    seat:SetSize(154, 27)
    seat:SetPoint("TOPLEFT", x, -y)
    local ink = Art.piece(seat, "BACKGROUND", -6, "ink.tga", 1, 1, 1, 0.95)
    ink:SetAllPoints()
    seat.lit = Art.piece(seat, "BACKGROUND", -5, "stroke.tga", 0.9, 0.65, 0.24, 0.6)
    seat.lit:SetAllPoints()
    local hover = Art.piece(seat, "HIGHLIGHT", 0, "stroke.tga", 0.9, 0.65, 0.24, 0.25)
    hover:SetAllPoints()
    seat.text = F.words(seat, 12, Art.BODY, Art.CREAM)
    seat.text:SetPoint("LEFT", 28, 0)
    seat.text:SetWidth(122)
    local mark = CreateFrame("Button", nil, seat)
    mark:SetSize(17, 17)
    mark:SetPoint("LEFT", 5, 0)
    mark.back = mark:CreateTexture(nil, "ARTWORK")
    mark.back:SetAllPoints()
    mark.back:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    mark.label = F.words(mark, 9, Art.BODY, Art.CREAM, "CENTER")
    mark.label:SetPoint("CENTER")
    mark:SetScript("OnClick", function()
        local member = seats[index]
        repeat member.role = NEXT_ROLE[member.role] until F.can(member.class, member.role)
        draw()
    end)
    seat.mark = mark
    seat:SetScript("OnClick", function() pick(index) end)
    draggable(seat, function() return index end)
    return seat
end

local function pair(parent, x, y)
    local name = F.words(parent, 12, Art.BODY, Art.CREAM)
    name:SetPoint("LEFT", parent, "TOPLEFT", x, -y)
    local value = F.words(parent, 12, Art.BODY, Art.CREAM, "RIGHT")
    value:SetPoint("RIGHT", parent, "TOPLEFT", x + 164, -y)
    return { name = name, value = value }
end

local function build()
    window = CreateFrame("Frame", "MonraRaidPlanner", UIParent)
    window:SetSize(1100, 690)
    window:SetPoint("CENTER")
    window:SetFrameStrata("HIGH")
    window:SetToplevel(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window:Hide()
    table.insert(UISpecialFrames, "MonraRaidPlanner")

    local canvas = Art.piece(window, "BACKGROUND", -8, "canvas_wide.tga")
    canvas:SetPoint("TOPLEFT", -20, 14)
    canvas:SetPoint("BOTTOMRIGHT", 20, -14)
    window.title = F.stroke(window, 48, 40, 340, "")
    Art.face(window.title, 28, Art.HEADLINE, Art.CREAM)
    local close = CreateFrame("Button", nil, window)
    close:SetSize(30, 30)
    close:SetPoint("TOPRIGHT", -20, -18)
    local cross = F.words(close, 28, Art.BODY, Art.GOLD, "CENTER")
    cross:SetPoint("CENTER")
    cross:SetText("\195\151")
    close:SetScript("OnClick", function() window:Hide() end)
    window.close = close

    -- names not placed yet
    window.poolHead = F.stroke(window, 40, 96, 160, "")
    local area = CreateFrame("Button", nil, window)
    area:SetPoint("TOPLEFT", 24, -116)
    area:SetSize(186, 450)
    local back = Art.piece(area, "BACKGROUND", -6, "ink.tga", 1, 1, 1, 0.8)
    back:SetAllPoints()
    area:SetScript("OnClick", function()
        if held and held > 0 then pick(0) end
    end)
    area:EnableMouseWheel(true)
    area:SetScript("OnMouseWheel", function(_, delta)
        poolFirst = poolFirst - delta * 3
        draw()
    end)
    window.poolArea = area
    window.pool = {}
    for i = 1, 18 do
        local row = CreateFrame("Button", nil, area)
        row:SetSize(176, 24)
        row:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 24)
        row.lit = Art.piece(row, "BACKGROUND", -5, "stroke.tga", 0.9, 0.65, 0.24, 0.6)
        row.lit:SetAllPoints()
        row.name = F.words(row, 13, Art.BODY, Art.CREAM)
        row.name:SetPoint("LEFT", 8, 0)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(self, button)
            if button == "RightButton" then
                table.remove(pool, self.index)
                held = nil
                return draw()
            end
            pick(-self.index)
        end)
        draggable(row, function() return -row.index end)
        window.pool[i] = row
    end
    window.addHead = F.words(window, 11, Art.BODY, Art.MUTED)
    window.addHead:SetPoint("BOTTOMLEFT", window, "TOPLEFT", 30, -574)
    window.box = F.editBox(window, 122, 22, Art.CREAM)
    window.box:SetMultiLine(false)
    window.box:SetPoint("TOPLEFT", 30, -578)
    window.box:SetScript("OnEnterPressed", addName)
    window.add = F.push(window, 52, 22, false, function() addName(window.box) end)
    window.add:SetPoint("TOPLEFT", 158, -578)

    window.seats, window.groups = {}, {}
    for g = 1, GROUPS do
        local x, y = 224 + ((g - 1) % 4) * 162, 84 + math.floor((g - 1) / 4) * 190
        local head = F.words(window, 13, Art.HEADLINE, Art.GOLD)
        head:SetPoint("LEFT", window, "TOPLEFT", x + 6, -y - 8)
        window.groups[g] = head
        for i = 1, SEATS do
            local index = (g - 1) * SEATS + i
            window.seats[index] = seatAt(window, index, x, y + 22 + (i - 1) * 31)
        end
    end

    local function action(width, x, y, main, click)
        local b = F.push(window, width, 30, main, click)
        b:SetPoint("TOPLEFT", x, -y)
        return b
    end
    window.take = action(150, 224, 466, false, takeRaid)
    window.clear = action(100, 384, 466, false, function()
        wipe(seats)
        wipe(pool)
        held = nil
        draw()
    end)
    window.save = action(150, 494, 466, false, save)
    window.hint = F.words(window, 11, Art.BODY, Art.MUTED)
    window.hint:SetPoint("LEFT", window, "TOPLEFT", 228, -510)
    window.shareHead = F.words(window, 16, Art.HEADLINE, Art.CREAM)
    window.shareHead:SetPoint("LEFT", window, "TOPLEFT", 228, -536)
    window.to = {}
    for i, to in ipairs(TO) do
        window.to[i] = action(104, 224 + (i - 1) * 110, 552, i == 1, function() tell(to[1]) end)
    end
    window.plans = {}
    for i = 1, PLANS do
        local b = F.push(window, 124, 22, false, function() end)
        b:SetPoint("TOPLEFT", 224 + ((i - 1) % 5) * 129, -594 - math.floor((i - 1) / 5) * 26)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", function(self, button)
            if button ~= "RightButton" then return load(self.plan) end
            table.remove(saved(), i)
            draw()
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(T("Click: open this plan. Right-click: delete it."))
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        window.plans[i] = b
    end
    window.note = F.words(window, 11, Art.BODY, Art.MUTED)
    window.note:SetPoint("LEFT", window, "BOTTOMLEFT", 40, 26)

    local ink = Art.piece(window, "BACKGROUND", -6, "ink.tga", 1, 1, 1, 0.85)
    ink:SetPoint("TOPLEFT", 880, -76)
    ink:SetSize(196, 560)
    window.raidHead = F.stroke(window, 896, 96, 168, "")
    window.buffHead = F.stroke(window, 896, 244, 168, "")
    window.totals, window.brings = {}, {}
    for i = 1, 4 do window.totals[i] = pair(window, 896, 130 + (i - 1) * 24) end
    for i = 1, #BRINGS do window.brings[i] = pair(window, 896, 278 + (i - 1) * 26) end

    window:SetScript("OnShow", function(self)
        local w, h = UIParent:GetWidth(), UIParent:GetHeight()
        if w and h and w > 0 and h > 0 then self:SetScale(math.min(1, w * 0.96 / 1100, h * 0.8 / 690)) end
        -- an empty table starts with who is here
        if not next(seats) and #pool == 0 and IsInGroup and IsInGroup() then takeRaid() else draw() end
    end)
    window:SetScript("OnHide", function() held = nil end)

    local G = MonraGamepad
    if G and G.AttachNav then
        close.padSkip = true
        G.AttachNav(window, { auto = true, onCancel = function() window:Hide() end })
    end
end

function UI.OpenRaidPlanner()
    if not window then build() end
    window:SetShown(not window:IsShown())
    if window:IsShown() then window:Raise() end
end
