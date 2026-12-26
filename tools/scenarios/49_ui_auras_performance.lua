-- Monra UI effects and resources: what the game's aura containers are told to show, and what is redrawn on aura and
-- power events.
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

-- One list of effects: the game's aura containers, as they were told to show ----
local function containers(widget)
    local made = {}
    local function container()
        local c = widget()
        c.groups, c.updates = {}, 0
        function c:AddAuraGroup(key, filter, options)
            self.groups[key] = { filter = filter, enabled = true, options = options }
        end
        function c:SetAuraGroupFilterString(key, filter) self.groups[key].filter = filter end
        function c:SetAuraGroupEnabled(key, on) self.groups[key].enabled = on end
        function c:SetUnit(unit) self.unit = unit end
        function c:SetEnabled(on) self.enabled = on end
        function c:UpdateAllAuras() self.updates = self.updates + 1 end
        made[#made + 1] = c
        return c
    end
    return made, function(kind) if kind == "AuraContainer" then return container() end return widget() end
end

local function listGlobals(world)
    world.globals.AuraContainerSortMethod = { ImportantOnly = 1 }
    world.globals.AnchorUtil = { FlowDirection = { Right = 1, Up = 2 } }
end

do
    local world = game()
    local widget = Modules.widgets()
    local made, create = containers(widget)
    local UI = blank({ Try = function(fn, ...) fn(...) return true end,
        Secret = function() return false end,
        Border = function() return { widget(), widget(), widget(), widget() } end,
        Font = widget,
    })
    world.globals.MonraUI = { UI = UI }
    world.globals.CreateFrame = create
    listGlobals(world)
    load("modules/MonraUI/Auras.lua", environment(world.globals))

    local list = UI.Auras.List(widget(), 20, 132)
    list:Refresh(nil)
    assert(#made == 0, "a list with nothing to show asks for no containers")
    list:Refresh("target")
    local row, top = made[1], made[2]
    assert(row.unit == "target" and row.enabled and top.enabled and row.updates == 1, "both follow the unit")
    assert(row.groups.mine.filter == "HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY|!CROWD_CONTROL"
        and row.groups.mine.enabled, "the player's own effects, shown unless switched off")
    assert(row.groups.purge.enabled and top.groups.cc.enabled, "removable buffs and crowd control too")

    -- the button is dressed as the game makes it, with an icon, a swipe, seconds and stacks
    local button, got = widget(), {}
    for _, part in ipairs({ "SetIcon", "SetDurationCooldown", "SetDurationText", "SetApplicationCount" }) do
        button[part] = function(_, region) got[part] = region end
    end
    row.groups.mine.options.initializeFrame(button)
    assert(got.SetIcon and got.SetDurationCooldown and got.SetDurationText and got.SetApplicationCount,
        "the game is handed every part")
    assert(button.sized[1] == 20, "the player's own at the chosen size")
    assert(not row.groups.mine.options.candidateFilters, "the target frame shows all of the player's own")

    local plate = UI.Auras.List(widget(), 20, 132)
    plate.personal = true
    UI.Auras.Prepare(plate)
    assert(#made == 4 and not made[3].enabled and not made[3].unit, "made ahead, at rest")
    assert(made[3].groups.mine.options.candidateFilters.nameplateShowPersonal,
        "a plate shows what the game counts as the player's own there")

    list:Refresh("target", { debuffs = true, buffs = false, cc = false, dispel = true })
    assert(row.groups.mine.filter == "HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY", "control stays among them")
    assert(not row.groups.buffs.enabled and not row.groups.purge.enabled and not top.groups.cc.enabled,
        "switched-off groups")

    list:Refresh(nil)
    assert(not row.enabled and not top.enabled, "nothing to show: the containers rest")

    -- the preview's made-up effects stand in a row, crowd control above
    list:Sample({ mine = { { 1, "3" }, { 2, "4" } }, cc = { { 3, "5" } } })
    local mine = list.icons.mine
    assert(mine[2].shown and mine[2].point[2] == 22 and list.icons.cc[1].point[5] == 24, "made-up effects are placed")
    list:Refresh("target")
    assert(not mine[1].shown and #made == 4 and row.enabled, "the live ones take over again")

    -- a new size: dressed buttons keep theirs, so the containers are made again
    local waiting = {}
    C_Timer = { After = function(_, fn) waiting[#waiting + 1] = fn end }
    UI.Auras.Resize(list, 24, 132)
    assert(#made == 4, "the live ones wait for the size to rest")
    UI.Auras.Resize(list, 26, 132)
    UI.Auras.Resize(list, 24, 132)
    for _, fn in ipairs(waiting) do fn() end
    list:Refresh("target")
    assert(#made == 6 and not row.enabled, "new containers for a new size")
end

-- The unit frames ----------------------------------------------------------
local function frames(class)
    local world = game()
    local widget, _, made = Modules.widgets()
    local lists, create = containers(widget)
    listGlobals(world)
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
    g.CreateFrame = function(kind, _, parent)
        local w = create(kind)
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
        world.containers = lists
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

    local row2 = world.containers[1]
    assert(row2.unit == "target" and row2.enabled and not list.events.UNIT_AURA,
        "the target's effects are the game's to follow")
    local before = row2.updates
    world.fire(list, "PLAYER_TARGET_CHANGED")
    assert(row2.updates == before + 1, "a new target is shown at once")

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

print(("aura reads for 5 events: row %d; power redraws for 10 changes: %d"):format(work.row, work.power))
assert(work.power == 10, "one redraw for the two events of a change")
