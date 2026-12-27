-- The game's trainer window under our pet training window. Learning is refused to an addon (BuyTrainerService), so
-- the clicks have to reach the game's own buttons: its window lies invisible under ours, where the player clicks its
-- rows, its filter and its Train button, and our look is painted on top without taking the mouse. Nothing of theirs is
-- hidden or written to: alpha, height in the pile and the place of two buttons change, and all of it goes back.
local UI = MonraUI.UI
local unpack = unpack or table.unpack
local P, Shell = UI.Painted, UI.Shell

local Game = {}
UI.PetGameWindow = Game

-- where their window's corner lies inside ours; their list then fills our left column
local X, Y = 14, 30

local function theirs()
    local frame = _G.ClassTrainerFrame
    if frame and not (frame.IsForbidden and frame:IsForbidden()) then return frame end
end

-- an ability's picture in a gold rim; an empty square for one the client gives none
function Game.Picture(parent, size, x, y)
    local rim = P.slice(parent, "box4line.tga", 6, "OVERLAY", 0)
    P.place(rim, parent, x - 1, y - 1, size + 2, size + 2)
    rim:SetVertexColor(P.GOLD[1], P.GOLD[2], P.GOLD[3], 0.8)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    P.place(icon, parent, x, y, size, size)
    return { Set = function(_, file, dim)
        icon:SetTexture(file)
        icon:SetShown(file ~= nil)
        icon:SetDesaturated(dim or false)
        icon:SetAlpha(dim and 0.55 or 1)
        rim:SetShown(true)
    end, Hide = function()
        icon:Hide()
        rim:Hide()
    end }
end

---------------------------------------------------------------------------
-- Theirs under ours
---------------------------------------------------------------------------
local saved -- what theirs had before

local function remember(button)
    local points = {}
    for i = 1, button:GetNumPoints() do points[i] = { button:GetPoint(i) } end
    local width, height = button:GetSize()
    return { button = button, points = points, width = width, height = height, strata = button:GetFrameStrata() }
end

local function putBack(was)
    was.button:ClearAllPoints()
    for _, point in ipairs(was.points) do was.button:SetPoint(unpack(point)) end
    was.button:SetSize(was.width, was.height)
    was.button:SetFrameStrata(was.strata)
end

local function keep(frame)
    saved = { alpha = frame:GetAlpha(), strata = {}, train = remember(frame.TrainButton),
        close = remember(frame.CloseButton) }
    -- the list and its scroll bar name their own height in the game's files
    for _, part in ipairs({ frame, frame.ScrollBox, frame.ScrollBar }) do
        saved.strata[#saved.strata + 1] = { part, part:GetFrameStrata() }
    end
end

-- over: their rows and buttons catch the mouse on our first page; not over: they wait behind another page of ours
function Game.Dock(window, over)
    local frame = theirs()
    if not frame or not frame.TrainButton or not frame.CloseButton then return end
    if not saved then keep(frame) end
    frame:SetAlpha(0)
    for _, part in ipairs(saved.strata) do part[1]:SetFrameStrata(over and "HIGH" or "LOW") end
    window:SetScale(frame:GetScale())
    window:ClearAllPoints()
    window:SetPoint("TOPLEFT", frame, "TOPLEFT", -X, Y)
    -- their Train button where our Teach is painted, their cross on ours: it ends the visit, on either page
    local train, close = frame.TrainButton, frame.CloseButton
    train:ClearAllPoints()
    train:SetPoint("TOPLEFT", window, "TOPLEFT", window:GetWidth() - 214, 46 - window:GetHeight())
    train:SetSize(200, 30)
    train:SetFrameStrata(over and "HIGH" or "LOW")
    close:ClearAllPoints()
    close:SetPoint("CENTER", window.close, "CENTER")
    close:SetFrameStrata("HIGH")
end

function Game.Undock()
    if not saved then return end
    local frame = theirs()
    if frame then frame:SetAlpha(saved.alpha) end
    for _, part in ipairs(saved.strata) do part[1]:SetFrameStrata(part[2]) end
    putBack(saved.train)
    putBack(saved.close)
    saved = nil
end

---------------------------------------------------------------------------
-- Our look on top of theirs
---------------------------------------------------------------------------
-- a region of ours above their invisible window; it never takes the mouse
local function above(frame)
    frame:SetFrameStrata("HIGH")
    frame:SetFrameLevel(100)
    frame:EnableMouse(false)
    return frame
end

local function buildRow(parent)
    local row = above(CreateFrame("Frame", nil, parent))
    row.pick = Shell.picked(row)
    row.light = row:CreateTexture(nil, "BACKGROUND")
    row.light:SetAllPoints()
    P.fade(row.light, "HORIZONTAL", 0.12, 0)
    row.art = Game.Picture(row, 30, 10, 8)
    row.name = P.words(row, 13, P.TEXT)
    row.name:SetPoint("TOPLEFT", 50, -7)
    row.rank = P.words(row, 10, Shell.DIM)
    row.rank:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
    row.under = P.words(row, 10, P.MUTED)
    row.under:SetPoint("TOPLEFT", 50, -26)
    row.under:SetWidth(200)
    row.cost = P.words(row, 11, P.GOLD, false, "RIGHT")
    row.cost:SetPoint("RIGHT", -10, 0)
    local rule = Shell.rule(row, 0.25)
    rule:SetPoint("BOTTOMLEFT", 8, 0)
    rule:SetPoint("BOTTOMRIGHT", -8, 0)
    return row
end

-- the game's rows that are drawn just now
local function theirRows(frame)
    local list = {}
    local target = frame.ScrollBox and frame.ScrollBox.ScrollTarget
    if not target then return list end
    for _, child in ipairs({ target:GetChildren() }) do
        if child.buttonContext == "ButtonContext_TrainerUISkill" and child:IsShown() then list[#list + 1] = child end
    end
    return list
end

local function syncRows(look, frame, draw)
    local rows = theirRows(frame)
    for i, their in ipairs(rows) do
        local row = look.rows[i] or buildRow(look.clip)
        look.rows[i] = row
        row:ClearAllPoints()
        row:SetAllPoints(their)
        row.light:SetShown(their:IsMouseOver())
        row.pick:SetShown(their.selectedTex and their.selectedTex:IsShown() and true or false)
        -- their row's id is the place of the skill in the trainer's list
        draw(row, their:GetID())
        row:Show()
    end
    for i = #rows + 1, #look.rows do look.rows[i]:Hide() end
end

-- where one is in their list: a gold mark beside it, read from their scroll bar
local function syncThumb(look, frame)
    local bar = frame.ScrollBar
    local seen, at = bar and bar.visibleExtentPercentage, bar and bar.scrollPercentage
    local shown = type(seen) == "number" and type(at) == "number" and seen > 0 and seen < 1
    look.thumb:SetShown(shown)
    if not shown then return end
    local full = frame.ScrollBox:GetHeight()
    local size = math.max(20, full * seen)
    look.thumb:SetHeight(size)
    look.thumb:ClearAllPoints()
    look.thumb:SetPoint("TOPLEFT", frame.ScrollBox, "TOPRIGHT", 6, -(full - size) * at)
end

local function syncButton(button, off, over)
    over = over and not off or nil
    if button.off == (off or nil) and button.hover == over then return end
    button.hover = over
    button:SetOff(off)
end

-- page: our first page; draw(row, index) fills a row of ours with the skill at that place of their list
function Game.Look(page, draw)
    local look = { rows = {} }
    look.clip = above(CreateFrame("Frame", nil, page))
    look.clip:SetClipsChildren(true)
    look.thumb = page:CreateTexture(nil, "OVERLAY")
    look.thumb:SetColorTexture(P.GOLD[1], P.GOLD[2], P.GOLD[3], 0.55)
    look.thumb:SetWidth(3)
    look.teach = above(P.button(page, page.window:GetWidth() - 214, page.window:GetHeight() - 46, 200, 30, "Teach",
        { main = true }))
    look.filter = above(P.button(page, 0, 0, 96, 22, "Filters", { size = 11 }))

    function look.Sync()
        local frame = theirs()
        if not (frame and saved) then return end
        look.clip:ClearAllPoints()
        look.clip:SetAllPoints(frame.ScrollBox)
        syncRows(look, frame, draw)
        syncThumb(look, frame)
        local train, filter = frame.TrainButton, frame.FilterDropdown
        syncButton(look.teach, not train:IsEnabled(), train:IsMouseOver())
        look.filter:SetShown(filter ~= nil)
        if filter then
            look.filter:ClearAllPoints()
            look.filter:SetAllPoints(filter)
            syncButton(look.filter, false, filter:IsMouseOver())
        end
    end

    return look
end
