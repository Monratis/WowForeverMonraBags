-- Monra UI effects and resources: what is redrawn on aura and power events and while times count down, and that
-- icons still move, hide and change target at once.
local Modules = require("modules")
local blank, environment, load = Modules.blank, Modules.environment, Modules.load

local FRAME = 1 / 60

-- The game's side: effects by filter, and how often they were asked for
local function game()
    local world = { auras = {}, asked = 0, token = "MANA", powerAsked = 0 }
    local nextId = 0
    function world.set(filter, n, seconds)
        local list = {}
        for i = 1, n do
            nextId = nextId + 1
            list[i] = { auraInstanceID = nextId, icon = i, duration = seconds or 30 }
        end
        world.auras[filter] = list
    end
    world.globals = {
        C_UnitAuras = {
            GetAuraDataByIndex = function(_, index, filter)
                world.asked = world.asked + 1
                return (world.auras[filter] or {})[index]
            end,
            GetAuraApplicationDisplayCount = function() return "" end,
            GetAuraDuration = function() return { GetRemainingDuration = function() return 12 end } end,
            IsAuraFilteredOutByInstanceID = function() return true end,
        },
        UnitExists = function(unit) return unit == "target" or unit == "player" end,
        UnitCanAttack = function() return true end,
        wipe = function(t) for k in pairs(t) do t[k] = nil end end,
    }
    return world
end

local function sum(calls, ...)
    local n = 0
    for _, name in ipairs({ ... }) do n = n + (calls[name] or 0) end
    return n
end

local function clear(calls) for k in pairs(calls) do calls[k] = nil end end

local work = {}

-- One list of effects ------------------------------------------------------
do
    local world = game()
    local widget, calls = Modules.widgets()
    local SECRET = {}
    local UI = blank({
        Secret = function(v) return v == SECRET end,
        Try = function(fn, ...) fn(...) return true end,
        Border = function() return { widget(), widget(), widget(), widget() } end,
        Font = widget,
    })
    world.globals.MonraUI = { UI = UI }
    world.globals.CreateFrame = function() return widget() end
    load("modules/MonraUI/Auras.lua", environment(world.globals))

    local parent = widget()
    local list = UI.Auras.List(parent, 20, 132)
    world.set("HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY", 3)
    world.set("HELPFUL|INCLUDE_NAME_PLATE_ONLY", 2)
    list:Refresh("target")

    clear(calls)
    for _ = 1, 600 do
        if list.scripts.OnUpdate then list.scripts.OnUpdate(list, FRAME) end
    end
    work.texts = sum(calls, "SetFormattedText")

    clear(calls)
    for _ = 1, 100 do list:Refresh("target") end
    work.points = sum(calls, "ClearAllPoints", "SetPoint")
    work.colours = sum(calls, "SetColorTexture")

    local mine, buffs = list.icons.mine, list.icons.buffs
    assert(mine[3].point[2] == 44 and buffs[2].point[2] == -17, "the icons stand in a row from both ends")

    -- counts change: every group is placed again, the surplus is hidden
    world.set("HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY", 1)
    world.set("HARMFUL|CROWD_CONTROL|INCLUDE_NAME_PLATE_ONLY", 2)
    list:Refresh("target")
    local control = list.icons.cc
    assert(mine[1].shown and not mine[2].shown and not mine[3].shown, "surplus icons hide")
    assert(control[1].point and control[2].point and control[1].point[4] == -control[2].point[4],
        "new icons are placed, around the middle")
    assert(control[1].point[5] == 24, "over the row below")
    world.set("HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY", 0)
    world.set("HELPFUL|INCLUDE_NAME_PLATE_ONLY", 0)
    list:Refresh("target")
    assert(control[1].point[5] == 0, "with that row empty the crowd control comes down")

    -- the preview's made-up effects, then real ones again
    list:Sample({ mine = { { 1, "3" }, { 2, "4" } } })
    assert(mine[2].shown and mine[2].point and not control[1].shown, "made-up effects are placed")
    list:Refresh("target")
    assert(not mine[1].shown and not mine[2].shown and control[1].shown, "and go again")

    -- new sizes make new icons, which must be placed although the counts are the same
    UI.Auras.Resize(list, 24, 132)
    list:Refresh("target")
    assert(list.icons.cc[1].point and list.icons.cc[1].sized[1] == 33, "placed again after a resize")

    -- all effects end: nothing shown, nothing counted down
    world.auras = {}
    list:Refresh("target")
    assert(not list.icons.cc[1].shown and not list.scripts.OnUpdate, "ended effects hide and stop the clock")

    -- a friend's plate asks for nothing at each aura event
    list:Refresh(nil)
    clear(calls)
    for _ = 1, 100 do list:Refresh(nil) end
    work.empty = sum(calls, "ClearAllPoints", "SetPoint", "SetSize")

    -- a width the game hides goes to the widget unread
    parent.GetWidth = function() return SECRET end
    local wide = UI.Auras.List(parent, 26)
    function wide:GetParent() return parent end
    world.set("HELPFUL|INCLUDE_NAME_PLATE_ONLY", 1)
    wide:Refresh("target")
    wide:Refresh("target")
    assert(wide.sized[1] == SECRET and wide.icons.buffs[1].point, "a hidden width is not compared")

    -- C_UnitAuras.GetUnitAuras (used by Blizzard in WoW Forever 16001) is preferred when present
    world.globals.C_UnitAuras.GetUnitAuras = function(_, filter)
        if filter == "HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY" then
            return { { auraInstanceID = 999, icon = 77, duration = 18 } }
        end
        return {}
    end
    list:Refresh("target")
    assert(list.icons.mine[1].shown, "GetUnitAuras shows player debuffs")
    world.globals.C_UnitAuras.GetUnitAuras = nil
end

-- The unit frames ----------------------------------------------------------
local function frames(class)
    local world = game()
    local widget, _, made = Modules.widgets()
    local db = {}
    local start
    local Frames = blank({
        bar = widget, border = function() return {} end, font = widget, plate = function() end,
        paintHealth = function() end, unitColor = function() return 1, 1, 1 end,
        createMarks = function() end, watchMarks = function() end, setElite = function() end,
        portrait = function() end, sizePortrait = function() end, drawPortrait = function() end,
        unitButton = function() return widget() end, nameRoom = function() return 0 end,
        Dress = function(f) f.health, f.name, f.percent = widget(), widget(), widget() end,
    })
    local UI = blank({
        Frames = Frames,
        DB = function() return db end,
        Secret = function() return false end,
        Try = function(fn, ...) fn(...) return true end,
        Border = function() return { widget(), widget(), widget(), widget() } end,
        Font = widget,
        Module = function(_, fn) start = fn end,
    })
    local g = world.globals
    g.MonraUI = { UI = UI }
    g.CreateFrame = function(_, _, parent)
        local w = widget()
        function w:GetParent() return parent end
        return w
    end
    g.InCombatLockdown = function() return false end
    g.RegisterUnitWatch = function() end
    g.UnitClass = function() return class, class end
    g.UnitPowerType = function() world.powerAsked = world.powerAsked + 1 return 0, world.token end
    g.UnitPower, g.UnitPowerMax = function() return 1 end, function() return 5 end
    g.UnitCastingInfo, g.UnitChannelInfo = function() end, function() end
    g.MonraEditMode, g.GetComboPoints = false, false
    local env = environment(g)
    load("modules/MonraUI/Auras.lua", env)
    load("modules/MonraUIUnitFrames/UnitFrames.lua", env)
    start()

    function world.fire(f, event)
        if f.events[event] then f.scripts.OnEvent(f, event, "player") end
    end
    -- the end of a frame: every shown widget with something to do each frame
    function world.frame()
        for _, w in ipairs(made) do
            if w.shown and w.scripts.OnUpdate then w.scripts.OnUpdate(w, FRAME) end
        end
    end
    for _, w in ipairs(made) do
        if rawget(w, "Sample") then world.list = w end
        if w.filter then world.row = w end
        if w.mana then world.block = w end
    end
    world.frame()
    return world
end

do
    local world = frames("MAGE")
    local list, row = world.list, world.row
    assert(list and row, "the target's list and the player's row are built")

    world.set("HARMFUL", 2)
    world.asked = 0
    for _ = 1, 5 do world.fire(row, "UNIT_AURA") end
    world.frame()
    work.row = world.asked
    assert(row.icons[2].shown, "the row is drawn at the frame's end")

    world.set("HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY", 2)
    world.set("HARMFUL", 0)
    world.asked = 0
    for _ = 1, 5 do world.fire(list, "UNIT_AURA") end
    world.frame()
    work.list = world.asked
    assert(list.icons.mine[2].shown, "the target's effects are drawn at the frame's end")

    -- a new target: at once, and nothing left over for the frame's end
    world.set("HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY", 0)
    world.fire(list, "UNIT_AURA")
    world.fire(list, "PLAYER_TARGET_CHANGED")
    assert(not list.icons.mine[1].shown and not list.icons.mine[2].shown, "the old target's effects are gone at once")
    world.asked = 0
    world.frame()
    assert(world.asked == 0, "no second redraw")

    assert(not world.block.events.UNIT_POWER_FREQUENT and not world.block.events.UNIT_POWER_UPDATE,
        "a mage is never told about power here")
end

do
    local world = frames("DRUID")
    local block = world.block
    assert(not block.events.UNIT_POWER_FREQUENT, "a druid in caster form shows nothing here")
    world.token = "ENERGY"
    world.fire(block, "UNIT_DISPLAYPOWER")
    assert(block.events.UNIT_POWER_FREQUENT and block.events.UNIT_POWER_UPDATE and block.events.UNIT_MAXPOWER
        and block.mana.shown, "as a cat: combo points and mana, told about power")

    world.powerAsked = 0
    for _ = 1, 10 do
        world.fire(block, "UNIT_POWER_UPDATE")
        world.fire(block, "UNIT_POWER_FREQUENT")
        world.frame()
    end
    work.power = world.powerAsked

    world.token = "MANA"
    world.fire(block, "UNIT_DISPLAYPOWER")
    assert(not block.events.UNIT_POWER_FREQUENT and not block.mana.shown, "and no longer after the form")
end

print(("texts in 10 s: %d, points in 100 refreshes: %d, colours: %d, empty list: %d"):format(
    work.texts, work.points, work.colours, work.empty))
print(("aura reads for 5 events: row %d, target %d; power redraws for 10 changes: %d"):format(
    work.row, work.list, work.power))
assert(work.texts <= 260 and work.points == 0 and work.colours == 0 and work.empty == 0, "redraw work")
assert(work.power == 10, "one redraw for the two events of a change")
