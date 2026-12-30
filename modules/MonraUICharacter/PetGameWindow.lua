-- What the pet training window paints on the game's trainer window, which lies invisible under it (the shared part
-- is MonraUI/TrainerDock.lua).
local UI = MonraUI.UI
local P, Shell, Dock = UI.Painted, UI.Shell, UI.TrainerDock

local Game = {}
UI.PetGameWindow = Game
Game.Picture = Dock.Picture

-- where their window's corner lies inside ours; their list then fills our left column
local X, Y = 14, 30

local function at(window)
    return { x = X, y = Y, train = { window:GetWidth() - 214, window:GetHeight() - 46, 200, 30 } }
end

-- over: their rows and buttons catch the mouse on our first page; not over: they wait behind another page of ours
function Game.Dock(window, over)
    Dock.Under(window, at(window), over)
end

function Game.Undock(window)
    Dock.Leave(window)
end

local function buildRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row.pick = Shell.picked(row)
    row.light = row:CreateTexture(nil, "BACKGROUND")
    row.light:SetAllPoints()
    P.fade(row.light, "HORIZONTAL", 0.12, 0)
    row.art = Dock.Picture(row, 30, 10, 8)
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

-- page: our first page; draw(row, index) fills a row of ours with the skill at that place of their list
function Game.Look(page, draw)
    return Dock.Look(page, {
        train = "Teach", filter = "Filters",
        build = buildRow,
        draw = function(row, their)
            row.light:SetShown(their:IsMouseOver())
            row.pick:SetShown(their.selectedTex and their.selectedTex:IsShown() and true or false)
            -- their row's id is the place of the skill in the trainer's list
            draw(row, their:GetID())
        end,
    })
end
