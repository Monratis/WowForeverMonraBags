-- The game's trainer window under a window of ours (class, profession and pet training). Learning is refused to an
-- addon (BuyTrainerService), so the clicks have to reach the game's own buttons: its window lies invisible under ours,
-- where the player clicks its rows, its filter and its Train button, and our look is painted on top without taking the
-- mouse. Nothing of theirs is hidden or written to: alpha, height in the pile and the place of some buttons change,
-- and all of it goes back.
local UI = MonraUI.UI
local unpack = unpack or table.unpack
local P = UI.Painted

local Dock = {}
UI.TrainerDock = Dock

local function theirs()
    local frame = _G.ClassTrainerFrame
    if frame and not (frame.IsForbidden and frame:IsForbidden()) then return frame end
end
Dock.Theirs = theirs

-- an ability's picture in a gold rim; an empty square for one the client gives none
function Dock.Picture(parent, size, x, y)
    local rim = P.slice(parent, "box4line.tga", 6, "OVERLAY", 0)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    local picture = {}
    function picture.Place(_, left, top)
        P.place(rim, parent, left - 1, top - 1, size + 2, size + 2)
        P.place(icon, parent, left, top, size, size)
    end
    function picture.Set(_, file, dim)
        icon:SetTexture(file)
        icon:SetShown(file ~= nil)
        icon:SetDesaturated(dim or false)
        icon:SetAlpha(dim and 0.55 or 1)
        rim:SetShown(true)
    end
    function picture.Hide()
        icon:Hide()
        rim:Hide()
    end
    rim:SetVertexColor(P.GOLD[1], P.GOLD[2], P.GOLD[3], 0.8)
    picture:Place(x, y)
    return picture
end

---------------------------------------------------------------------------
-- Theirs under ours
---------------------------------------------------------------------------
local saved -- what theirs had before, and whose window it lies under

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

local function keep(window, frame, at)
    saved = { window = window, alpha = frame:GetAlpha(), scale = frame:GetScale(), strata = {},
        buttons = { remember(frame.TrainButton), remember(frame.CloseButton) } }
    if at.filter and frame.FilterDropdown then saved.buttons[3] = remember(frame.FilterDropdown) end
    -- the list and its scroll bar name their own height in the game's files
    for _, part in ipairs({ frame, frame.ScrollBox, frame.ScrollBar }) do
        saved.strata[#saved.strata + 1] = { part, part:GetFrameStrata() }
    end
end

local function lay(button, window, box, strata)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", window, "TOPLEFT", box[1], -box[2])
    button:SetSize(box[3], box[4])
    button:SetFrameStrata(strata)
end

-- at: x, y = where their window's corner lies inside ours; train, filter = { x, y, width, height } where their buttons
-- go (no filter: it stays), scale = how much smaller the two are drawn. over: their rows and buttons catch the mouse; not over: they wait behind another page
function Dock.Under(window, at, over)
    local frame = theirs()
    if not frame or not frame.TrainButton or not frame.CloseButton then return end
    if not saved then keep(window, frame, at) end
    local strata = over and "HIGH" or "LOW"
    frame:SetAlpha(0)
    for _, part in ipairs(saved.strata) do part[1]:SetFrameStrata(strata) end
    -- their rows have a height of their own: both windows shrink together, so the rows are smaller on screen
    frame:SetScale(saved.scale * (at.scale or 1))
    window:SetScale(frame:GetScale())
    window:ClearAllPoints()
    window:SetPoint("TOPLEFT", frame, "TOPLEFT", -at.x, at.y)
    lay(frame.TrainButton, window, at.train, strata)
    if at.filter and frame.FilterDropdown then lay(frame.FilterDropdown, window, at.filter, strata) end
    -- their cross on ours: it ends the visit, whatever page is open
    local close = frame.CloseButton
    close:ClearAllPoints()
    close:SetPoint("CENTER", window.close, "CENTER")
    close:SetFrameStrata("HIGH")
end

function Dock.Leave(window)
    if not saved or saved.window ~= window then return end
    local frame = theirs()
    if frame then
        frame:SetAlpha(saved.alpha)
        frame:SetScale(saved.scale)
    end
    for _, part in ipairs(saved.strata) do part[1]:SetFrameStrata(part[2]) end
    for _, was in ipairs(saved.buttons) do putBack(was) end
    saved = nil
end

function Dock.Docked(window)
    return saved ~= nil and saved.window == window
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
Dock.Above = above

-- the game's rows that are drawn just now: skills and category headings
local function theirRows(frame)
    local skills, heads = {}, {}
    local target = frame.ScrollBox and frame.ScrollBox.ScrollTarget
    if not target then return skills, heads end
    for _, child in ipairs({ target:GetChildren() }) do
        if child:IsShown() then
            if child.buttonContext == "ButtonContext_TrainerUISkill" then
                skills[#skills + 1] = child
            elseif child.buttonContext == "ButtonContext_TrainerUICategory" then
                heads[#heads + 1] = child
            end
        end
    end
    return skills, heads
end

-- a row of ours as wide as their list, at the height of their row
local function cover(row, their, frame)
    row:ClearAllPoints()
    row:SetPoint("TOP", their, "TOP")
    row:SetPoint("BOTTOM", their, "BOTTOM")
    row:SetPoint("LEFT", frame.ScrollBox, "LEFT")
    row:SetPoint("RIGHT", frame.ScrollBox, "RIGHT")
    row:Show()
end

local function syncKind(pool, list, parent, frame, build, draw)
    for i, their in ipairs(list) do
        local row = pool[i] or above(build(parent))
        pool[i] = row
        cover(row, their, frame)
        draw(row, their)
    end
    for i = #list + 1, #pool do pool[i]:Hide() end
end

-- where one is in their list: a gold mark beside it, read from their scroll bar
local function syncThumb(thumb, frame)
    local bar = frame.ScrollBar
    local seen, at = bar and bar.visibleExtentPercentage, bar and bar.scrollPercentage
    local shown = type(seen) == "number" and type(at) == "number" and seen > 0 and seen < 1
    thumb:SetShown(shown)
    if not shown then return end
    local full = frame.ScrollBox:GetHeight()
    local size = math.max(20, full * seen)
    thumb:SetHeight(size)
    thumb:ClearAllPoints()
    thumb:SetPoint("TOPLEFT", frame.ScrollBox, "TOPRIGHT", 6, -(full - size) * at)
end

local function syncButton(button, off, over)
    over = over and not off or nil
    if button.off == (off or nil) and button.hover == over then return end
    button.hover = over
    button:SetOff(off)
end

-- page: ours; opts: build(parent) and draw(row, their) for a skill, head(parent) and drawHead(row, their) for a
-- category, step = true to paint the next profession rank like a skill, train and filter = words of
-- those buttons, filterMark = the mark beside the latter
function Dock.Look(page, opts)
    local window = page.window
    local look = { rows = {}, heads = {} }
    look.clip = above(CreateFrame("Frame", nil, page))
    look.clip:SetClipsChildren(true)
    look.thumb = page:CreateTexture(nil, "OVERLAY")
    look.thumb:SetColorTexture(P.GOLD[1], P.GOLD[2], P.GOLD[3], 0.55)
    look.thumb:SetWidth(3)
    look.train = above(P.button(page, 0, 0, 200, 30, opts.train, { main = true }))
    look.filter = above(P.button(page, 0, 0, 96, 22, opts.filter, { size = 11, mark = opts.filterMark }))

    local function syncStep(frame)
        local their = frame.skillStepButton
        if not (opts.step and their and their:IsShown()) then
            if look.step then look.step:Hide() end
            return
        end
        look.step = look.step or above(opts.build(page))
        look.step:ClearAllPoints()
        look.step:SetAllPoints(their)
        opts.draw(look.step, their, true)
        look.step:Show()
    end

    function look.Sync()
        local frame = theirs()
        if not (frame and Dock.Docked(window)) then return end
        look.clip:ClearAllPoints()
        look.clip:SetAllPoints(frame.ScrollBox)
        local skills, heads = theirRows(frame)
        syncKind(look.rows, skills, look.clip, frame, opts.build, opts.draw)
        if opts.head then syncKind(look.heads, heads, look.clip, frame, opts.head, opts.drawHead) end
        syncStep(frame)
        syncThumb(look.thumb, frame)
        local train, filter = frame.TrainButton, frame.FilterDropdown
        look.train:ClearAllPoints()
        look.train:SetAllPoints(train)
        syncButton(look.train, not train:IsEnabled(), train:IsMouseOver())
        look.filter:SetShown(filter ~= nil)
        if filter then
            look.filter:ClearAllPoints()
            look.filter:SetAllPoints(filter)
            syncButton(look.filter, false, filter:IsMouseOver())
        end
    end

    return look
end
