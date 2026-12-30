-- The large group finder's filters, under the list of places: one table of roles (across) and classes (down).
-- A role's icon on top shows only what has that role (a group still needs it, or a lone player offers it); a
-- class's name shows only that class. Several picked: any of them will do. A mark in the table crosses that class
-- out of that role for good (saved): a lone player of such a class is not offered for it, anywhere in the window.
local UI = MonraUI.UI
local F, Art = UI.Finder, UI.FinderArt
if not F then return end
local T = UI.FinderText

local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local FULL = { TANK = 1, HEALER = 1, DAMAGER = 3 } -- in a group of five

local function bans()
    local db = UI.DB()
    db.finderBan = db.finderBan or {}
    return db.finderBan
end

function F.banned(class, role)
    local of = class and bans()[role]
    return of and of[class] and true or false
end

local function banCount()
    local n = 0
    for _, of in pairs(bans()) do
        for _ in pairs(of) do n = n + 1 end
    end
    return n
end

local roles, classes = {}, {}
local window, block, tally, roleButtons, classButtons, marks, clear, head, fold
local table_ = {} -- the table of classes: folded away until asked for

local function match(listing)
    if next(roles) then
        local any = false
        for key in pairs(roles) do
            if listing.solo then
                any = any or listing.solo[key] and true
            elseif listing.activity.size == 5 then
                any = any or (listing.counts[key] or 0) < FULL[key]
            else
                any = any or listing.activity.size == 0 or listing.members < listing.activity.size
            end
        end
        if not any then return false end
    end
    if next(classes) then
        for class in pairs(classes) do
            if listing.classes and listing.classes[class] then return true end
        end
        return false
    end
    return true
end

local function filtered() return next(roles) ~= nil or next(classes) ~= nil end
F.filtered = filtered

local function toggle(set, key)
    set[key] = not set[key] and true or nil
    F.regather()
end

local function className(class)
    local names = _G.LOCALIZED_CLASS_NAMES_MALE
    return names and names[class] or (class:sub(1, 1) .. class:sub(2):lower())
end

-- what a click would do, said on hover
local function explain(owner, title, text)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(title, Art.CREAM[1], Art.CREAM[2], Art.CREAM[3])
    GameTooltip:AddLine(text, Art.MUTED[1], Art.MUTED[2], Art.MUTED[3], true)
    GameTooltip:Show()
end

-- a button of the table: a soft gold light under the pointer, and its explanation
local function cell(width, height, tip)
    local b = CreateFrame("Button", nil, window)
    b:SetSize(width, height)
    local glow = Art.piece(b, "HIGHLIGHT", 0, "stroke.tga", Art.GOLD[1], Art.GOLD[2], Art.GOLD[3], 0.35)
    glow:SetAllPoints()
    b:SetScript("OnEnter", function(self) explain(self, tip(self)) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function roleTip(self)
    return T(self.word), F.leading and F.leading() and T("Click: only players offering this role.")
        or T("Click: only groups that need this role.")
end

local function classTip(self)
    return className(self.class), T("Click: show only this class. Click again for all.")
end

local function markTip(self)
    local title = T("%s as %s"):format(className(self.class), T(self.word):lower())
    if F.banned(self.class, self.role) then return title, T("Left out. Click to allow again.") end
    return title, T("Allowed. Click to leave out: such players are not listed or suggested for this role.")
end

local function leaveOut(self)
    local all = bans()
    all[self.role] = all[self.role] or {}
    all[self.role][self.class] = not all[self.role][self.class] and true or nil
    explain(self, markTip(self))
    F.regather()
end

-- the columns' middles and the first row's, from the window's top left corner
local COLUMNS = { 116, 152, 188 }
local FIRST, STEP = 510, 19

-- the whole block stands on a sheet of its own, so that it can move up under a short list of places
local function build(parent)
    block = CreateFrame("Frame", nil, parent)
    block:SetAllPoints()
    window = block
    head = F.stroke(window, 24, 426, 176, "")
    tally = F.words(window, 10, Art.BODY, Art.GOLD)
    tally:SetPoint("LEFT", window, "TOPLEFT", 26, -454)
    roleButtons, classButtons, marks = {}, {}, {}
    for i, info in ipairs(F.ROLES) do
        local b = cell(34, 30, roleTip)
        b:SetPoint("CENTER", window, "TOPLEFT", COLUMNS[i], -454)
        b.icon = F.role(b, 24)
        Art.roleArt(b.icon, info[2])
        b.icon:SetPoint("CENTER")
        b.key, b.word = info[1], info[4]
        b:SetScript("OnClick", function(self) toggle(roles, self.key) end)
        roleButtons[i] = b
    end
    for row, class in ipairs(CLASSES) do
        local y = -(FIRST + (row - 1) * STEP)
        -- every other row lies on a faint sweep of the brush, to lead the eye across
        if row % 2 == 1 then
            local band = Art.piece(window, "BACKGROUND", -6, "stroke.tga", 0.8, 0.7, 0.5, 0.09)
            band:SetPoint("LEFT", window, "TOPLEFT", 6, y)
            band:SetSize(204, STEP)
            table_[#table_ + 1] = band
        end
        local name = cell(76, STEP, classTip)
        name:SetPoint("LEFT", window, "TOPLEFT", 20, y)
        -- a class picked is painted over in its own colour
        local color = F.classColor(class)
        name.paint = Art.piece(name, "BACKGROUND", 0, "stroke.tga", color[1], color[2], color[3], 0.45)
        name.paint:SetAllPoints()
        name.label = F.words(name, 12, Art.BODY, color)
        name.label:SetPoint("LEFT", 6, 0)
        name.label:SetText(className(class))
        name.class = class
        name:SetScript("OnClick", function(self) toggle(classes, self.class) end)
        classButtons[row] = name
        table_[#table_ + 1] = name
        for i, info in ipairs(F.ROLES) do
            if F.CAN[class][info[1]] then
                local b = cell(32, STEP, markTip)
                b:SetPoint("CENTER", window, "TOPLEFT", COLUMNS[i], y)
                b.icon = F.role(b, 17)
                Art.roleArt(b.icon, info[2])
                b.icon:SetPoint("CENTER")
                b.cross = b:CreateTexture(nil, "OVERLAY")
                b.cross:SetTexture(Art.MEDIA .. "ban.tga")
                b.cross:SetSize(21, 21)
                b.cross:SetPoint("CENTER")
                b.class, b.role, b.word = class, info[1], info[4]
                b:SetScript("OnClick", leaveOut)
                marks[#marks + 1] = b
                table_[#table_ + 1] = b
            end
        end
    end
    fold = F.push(window, 176, 22, false, function()
        local db = UI.DB()
        db.finderClasses = not db.finderClasses or nil
        F.refresh()
    end)
    fold:SetPoint("TOPLEFT", window, "TOPLEFT", 22, -473)
    clear = F.push(parent, 52, 22, false, function()
        wipe(roles)
        wipe(classes)
        F.regather()
    end)
    clear:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 18, 14)
end

local function refresh()
    block:ClearAllPoints()
    block:SetPoint("TOPLEFT", F.window(), "TOPLEFT", 0, math.max(0, 388 - (F.placesBottom or 388)))
    block:SetSize(F.width, F.height)
    for _, b in ipairs(roleButtons) do
        -- none picked: all three stand bright; some picked: the others step back
        local on = not next(roles) or roles[b.key]
        b.icon:SetDesaturated(not on)
        b.icon:SetAlpha(on and 1 or 0.4)
    end
    for _, b in ipairs(classButtons) do
        b.paint:SetShown(classes[b.class] and true or false)
        b.label:SetAlpha((not next(classes) or classes[b.class]) and 1 or 0.45)
    end
    for _, b in ipairs(marks) do
        local out = F.banned(b.class, b.role)
        b.icon:SetDesaturated(out)
        b.icon:SetAlpha(out and 0.35 or 0.85)
        b.cross:SetShown(out)
    end
    -- folded, the places get the room
    local open = UI.DB().finderClasses and true or false
    for _, part in ipairs(table_) do part:SetShown(open) end

    F.set(fold, open and T("Hide classes") or T("Show classes"), true)
    local n = banCount()
    tally:SetText(n > 0 and T("%d left out"):format(n) or "")
    head:SetText(T("Roles and classes"))
    F.set(clear, T("Clear"), filtered())
end

table.insert(F.parts, { match = match, build = build, refresh = refresh })
