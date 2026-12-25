-- Monra UI's action bars, missing buffs and affliction marks: an event redraws only what it can have changed, auras
-- are read again only when they may differ, and a burst of aura events ends in one redraw. The bag simulator does
-- not carry these modules, so (as in scenario 46) each file is loaded into a small environment of its own.

local function measured(label, got, want)
    assert(got == want, label .. ": " .. tostring(got) .. ", expected " .. tostring(want))
end

local SECRET = setmetatable({}, { __tostring = function() return "secret" end })
local function secret(value) return value == SECRET end

-- a value that may be indexed and called any way, and keeps what is stored in it
local function blank(fields)
    return setmetatable(fields or {}, {
        __index = function(t, key)
            local v = blank()
            rawset(t, key, v)
            return v
        end,
        __call = function() end,
    })
end

local function wipe(t)
    for k in pairs(t) do t[k] = nil end
    return t
end

local function environment(extra)
    local env = setmetatable({ wipe = wipe }, { __index = _G })
    for k, v in pairs(extra) do env[k] = v end
    env._G = env
    return env
end

local function load(path, env) assert(loadfile(path, "t", env))() end

local function widgets()
    local all = {}
    local function widget(name)
        local w = blank({ scripts = {}, attributes = {}, shown = true, percent = false, affliction = false, bar = false })
        function w:SetScript(script, fn) self.scripts[script] = fn end
        function w:HookScript(script, fn) self.scripts["hook" .. script] = fn end
        function w:SetAttribute(key, value) self.attributes[key] = value end
        function w:GetAttribute(key) return self.attributes[key] end
        function w:Show() self.shown = true end
        function w:Hide() self.shown = false end
        function w:SetShown(shown) self.shown = shown and true or false end
        function w:IsShown() return self.shown end
        function w:IsVisible() return self.shown end
        function w:GetFrameLevel() return 1 end
        function w:GetWidth() return 84 end
        function w:GetHeight() return 36 end
        function w:GetScale() return 1 end
        function w:CreateTexture() return widget() end
        function w:SetTexture(value) self.texture = value or false end
        function w:SetText(value) self.words = value end
        all[#all + 1] = w
        return w
    end
    local function create(_, name) return widget(name) end
    return widget, create, all
end

-- Action bars --------------------------------------------------------------
do
    local widget, create, all = widgets()
    local calls = {}
    local function counted(name, result)
        return function(...)
            calls[name] = (calls[name] or 0) + 1
            return result(...)
        end
    end
    local textures = {}
    local UI = blank({
        DB = function() return { pos = {} } end,
        Secret = secret,
        Try = function(fn, ...) fn(...) return true end,
        Fill = function() return widget() end,
        Font = function() return widget() end,
        Border = function() return { widget(), widget(), widget(), widget() } end,
        STYLE = { bg = {}, accent = {} },
    })
    local env
    env = environment({
        MonraUI = { UI = UI },
        CreateFrame = function(kind, name, ...)
            local f = create(kind, name, ...)
            if name then env[name] = f end
            return f
        end,
        UIParent = widget(),
        C_ActionBar = {},
        C_Container = { GetContainerNumFreeSlots = function() return 4, 0 end },
        InCombatLockdown = function() return false end,
        hooksecurefunc = function() end,
        RegisterStateDriver = function() end,
        ClearOverrideBindings = function() end,
        GetBindingKey = function() end,
        MicroMenu = false, MonraEditMode = false,
        HasAction = function(slot) return textures[slot] ~= nil end,
        GetActionTexture = counted("texture", function(slot) return textures[slot] end),
        GetActionCount = counted("count", function() return 3 end),
        IsUsableAction = counted("usable", function() return true, false end),
        IsActionInRange = function() return true end,
        IsCurrentAction = counted("current", function() return false end),
        IsAutoRepeatAction = function() return false end,
        GetActionCooldown = counted("cooldown", function() return 0, 0 end),
        GetPetActionInfo = counted("pet", function() end),
        GetPetActionCooldown = function() return 0, 0 end,
        GetShapeshiftFormInfo = counted("stance", function() return nil end),
        GetNumShapeshiftForms = function() return 0 end,
    })
    for slot = 1, 180 do textures[slot] = "icon" .. slot end
    load("modules/MonraUIActionBars/Bars.lua", env)
    UI.Bars.Create()

    local events
    for _, w in ipairs(all) do
        if w.scripts.OnEvent and w.scripts.OnUpdate then events = w end
    end
    local function frame(elapsed) events.scripts.OnUpdate(events, elapsed or 0.01) end
    local function fire(event)
        for k in pairs(calls) do calls[k] = 0 end
        events.scripts.OnEvent(events, event)
        frame()
    end
    local function of(name) return calls[name] or 0 end
    frame()

    fire("ACTIONBAR_UPDATE_COOLDOWN")
    local visible = of("cooldown")
    assert(visible >= 96, "every button's cooldown is asked")
    measured("textures read per cooldown event", of("texture"), 0)
    measured("usability asked per cooldown event", of("usable"), 0)
    measured("pet buttons read per cooldown event", of("pet"), 0)

    fire("ACTIONBAR_UPDATE_USABLE")
    measured("textures read per usable event", of("texture"), 0)
    measured("cooldowns asked per usable event", of("cooldown"), 0)
    assert(of("usable") >= 96 and of("stance") == 7, "the tint and the stance buttons follow it")

    fire("ACTIONBAR_UPDATE_STATE")
    assert(of("current") >= 96 and of("texture") == 0 and of("stance") == 7, "only what is on")

    fire("BAG_UPDATE_DELAYED")
    assert(of("count") >= 96 and of("cooldown") >= 96 and of("texture") == 0, "counts and charges")

    fire("PET_BAR_UPDATE_COOLDOWN")
    assert(of("pet") == 10 and of("texture") == 0 and of("cooldown") == 0, "the pet row alone")

    -- a new spell, and a slot emptied, show in the next frame
    local first = env.MonraUI_Bar1Button1
    textures[1] = "other"
    fire("ACTIONBAR_SLOT_CHANGED")
    assert(first.icon.texture == "other" and of("texture") >= 96, "a slot change redraws")
    textures[1] = nil
    fire("ACTIONBAR_SLOT_CHANGED")
    assert(first.icon.texture == false and first.count.words == "", "an emptied slot is cleared")

    -- events in every frame must put off neither the range check nor the once-a-second redraw
    fire("PLAYER_ENTERING_WORLD")
    for k in pairs(calls) do calls[k] = 0 end
    for _ = 1, 9 do
        events.scripts.OnEvent(events, "ACTIONBAR_UPDATE_COOLDOWN")
        frame(0.07)
    end
    assert(of("usable") >= 96 * 2, "range is still asked while cooldowns stream in")
    assert(of("texture") == 0, "no full redraw within the second")
    for _ = 1, 8 do
        events.scripts.OnEvent(events, "ACTIONBAR_UPDATE_COOLDOWN")
        frame(0.07)
    end
    assert(of("texture") >= 95, "the safety net still redraws everything")
    -- MicroMenu: never write childXPadding or call Layout() (both taint Blizzard's grid layout state in combat),
    -- and re-adopt MicroMenu after combat if ResetMicroMenuPosition fired while locked down.
    do
        local w, c, created = widgets()
        local combat = false
        local micro = w()
        micro.childXPadding = -5
        local microContainer = w()
        micro.parent = microContainer
        local layoutCalls = 0
        function micro:Layout() layoutCalls = layoutCalls + 1 end
        function micro:SetParent(p) self.parent = p end
        function micro:GetParent() return self.parent end
        local hooks = {}
        local microEnv
        microEnv = environment({
            MonraUI = { UI = blank({
                DB = function() return { pos = {} } end,
                Secret = secret,
                Try = function(fn, ...) fn(...) return true end,
                Fill = function() return w() end,
                Font = function() return w() end,
                Border = function() return { w(), w(), w(), w() } end,
                STYLE = { bg = {}, accent = {} },
            }) },
            CreateFrame = function(kind, name, ...)
                local f = c(kind, name, ...)
                if name then microEnv[name] = f end
                return f
            end,
            UIParent = w(),
            C_ActionBar = {},
            C_Container = { GetContainerNumFreeSlots = function() return 4, 0 end },
            InCombatLockdown = function() return combat end,
            hooksecurefunc = function(obj, method, fn)
                hooks[obj] = hooks[obj] or {}
                hooks[obj][method] = fn
            end,
            RegisterStateDriver = function() end,
            ClearOverrideBindings = function() end,
            GetBindingKey = function() end,
            MicroMenu = micro, MicroMenuContainer = microContainer, MonraEditMode = false,
            HasAction = function() return false end,
            GetPetActionInfo = function() end,
            GetPetActionCooldown = function() return 0, 0 end,
            GetShapeshiftFormInfo = function() return nil end,
            GetNumShapeshiftForms = function() return 0 end,
        })
        load("modules/MonraUIActionBars/Bars.lua", microEnv)
        microEnv.MonraUI.UI.Bars.Create()
        measured("MicroMenu.childXPadding untouched", micro.childXPadding, -5)
        measured("MicroMenu:Layout never called by addon", layoutCalls, 0)
        measured("MicroMenu adopted into MonraUI_Micro", micro.parent, microEnv.MonraUI_Micro)
        -- simulate combat ResetMicroMenuPosition moving MicroMenu back to MicroMenuContainer
        combat = true
        micro.parent = microContainer
        hooks[micro].ResetMicroMenuPosition()
        measured("MicroMenu stays on container during combat", micro.parent, microContainer)
        local eventsFrame
        for _, f in ipairs(created) do
            if f.scripts.OnEvent and f.scripts.OnUpdate then eventsFrame = f end
        end
        combat = false
        eventsFrame.scripts.OnEvent(eventsFrame, "PLAYER_REGEN_ENABLED")
        measured("MicroMenu re-adopted after combat", micro.parent, microEnv.MonraUI_Micro)
        -- a vehicle or pet battle override (different parent) must not be stolen back
        combat = true
        local overrideParent = w()
        micro.parent = overrideParent
        hooks[micro].ResetMicroMenuPosition()
        combat = false
        eventsFrame.scripts.OnEvent(eventsFrame, "PLAYER_REGEN_ENABLED")
        measured("MicroMenu not stolen from override parent", micro.parent, overrideParent)
    end
end

-- Missing buffs ------------------------------------------------------------
do
    local widget, create, all = widgets()
    local start
    local db, now, combat, visible = {}, 100, false, true
    local guids, auras, reads = {}, {}, 0
    local group = { party = {}, raid = {} }
    for i = 1, 40 do
        local f = widget()
        f.attributes.unit = "raid" .. i
        f.attributes.type1 = "target"
        group.raid[i] = f
        guids["raid" .. i] = "Player-" .. i
    end
    guids.player = "Player-1"
    local class = "PRIEST"
    local UI = blank({
        DB = function() return db end,
        Secret = secret,
        Try = function(fn, ...) fn(...) return true end,
        Module = function(_, fn) start = fn end,
        GroupButtons = group,
        Healer = false,
    })
    local env = environment({
        MonraUI = { UI = UI },
        CreateFrame = create,
        UIParent = widget(),
        RegisterStateDriver = function() end,
        MonraGamepad = false,
        InCombatLockdown = function() return combat end,
        GetTime = function() return now end,
        UnitClass = function() return "Priest", class end,
        UnitGUID = function(unit) return guids[unit] end,
        UnitExists = function(unit) return guids[unit] ~= nil end,
        UnitIsVisible = function() return visible end,
        UnitIsDeadOrGhost = function() return false end,
        UnitIsConnected = function() return true end,
        UnitCanAssist = function() return true end,
        UnitIsUnit = function(a, b) return guids[a] ~= nil and guids[a] == guids[b] end,
        C_Spell = {
            GetSpellName = function(id) return "Spell" .. id end,
            GetSpellTexture = function(spell) return spell end,
            IsSpellUsable = function() return true end,
        },
        C_UnitAuras = {
            GetAuraDataByIndex = function(unit, index)
                reads = reads + 1
                local name = (auras[guids[unit]] or {})[index]
                if name then return { name = name } end
            end,
        },
    })
    load("modules/MonraUIBuffs/Buffs.lua", env)
    local known = { Spell1243 = true }
    UI.Buffs.Known = function() return known end
    start()

    local watch
    for _, w in ipairs(all) do
        if w.scripts.OnEvent and w.scripts.OnUpdate then watch = w end
    end
    local function fire(event, unit) watch.scripts.OnEvent(watch, event, unit) end
    -- the watch's own clock: at most twice a second after an event, every two seconds without one
    local function pass(elapsed)
        reads = 0
        now = now + elapsed
        watch.scripts.OnUpdate(watch, elapsed)
        return reads
    end
    local function offered(i) return group.raid[i].attributes.spell1 end

    assert(offered(3) == "Spell1243", "a missing buff takes the click")
    fire("GROUP_ROSTER_UPDATE")
    measured("auras read for 40 raiders after a roster change", pass(0.6), 40)
    measured("auras read per refresh with nothing changed", pass(2), 0)

    auras["Player-3"] = { "Spell1243" }
    fire("UNIT_AURA", "raid3")
    measured("auras read after one raider's event", pass(0.6), 2)
    assert(offered(3) == nil and group.raid[3].attributes.type1 == "target", "a gained buff is seen at once")
    auras["Player-3"] = nil
    fire("UNIT_AURA", "raid3")
    pass(0.6)
    assert(offered(3) == "Spell1243", "and a lost one")

    -- the change told only about another token of the same person
    guids.target = "Player-4"
    fire("PLAYER_TARGET_CHANGED")
    pass(0.6)
    auras["Player-4"] = { "Spell1243" }
    fire("UNIT_AURA", "target")
    pass(0.6)
    assert(offered(4) == nil, "the raid frame hears what the target token was told")
    guids.nameplate1 = "Player-4"
    auras["Player-4"] = nil
    fire("UNIT_AURA", "nameplate1")
    measured("a nameplate's event alone asks for no early refresh", pass(0.6), 0)
    assert(pass(1.5) > 0 and offered(4) == "Spell1243", "yet what was kept of that person is read again")

    fire("UNIT_AURA", "nameplate9")
    measured("a stranger's event causes no refresh", pass(0.6), 0)

    -- a name the game hides: nothing is offered and nothing is kept, so it is read again when it can be
    auras["Player-5"] = { SECRET }
    fire("UNIT_AURA", "raid5")
    pass(0.6)
    assert(offered(5) == nil, "a secret aura name offers nothing")
    auras["Player-5"] = nil
    pass(2)
    assert(offered(5) == "Spell1243", "an unreadable scan was not kept")

    -- a unit out of sight, a fight and old age all read again
    visible = false
    measured("auras read for units out of sight", pass(2), 40)
    visible = true
    pass(2)
    measured("kept again once in sight", pass(2), 0)
    combat = true
    fire("UNIT_AURA", "raid6")
    auras["Player-6"] = { "Spell1243" }
    combat = false
    fire("PLAYER_REGEN_ENABLED")
    pass(0.6)
    assert(offered(6) == nil, "everything is read afresh after a fight")
    now = now + 20
    measured("auras read once the kept ones are old", pass(2) >= 40, true)

    -- nothing learnt: no aura is read, and the frames get their click back
    known = { Other = true }
    fire("SPELLS_CHANGED")
    fire("GROUP_ROSTER_UPDATE")
    measured("auras read with no buff to offer", pass(0.6), 0)
    assert(offered(3) == nil and group.raid[3].attributes.type1 == "target", "frames are given back")
end

-- Affliction marks ---------------------------------------------------------
do
    local widget, create, all = widgets()
    local start
    local asked = {}
    local group = { party = {}, raid = {} }
    for i = 1, 5 do
        local f = widget()
        f.unit = i == 1 and "player" or "party" .. (i - 1)
        group.party[i] = f
    end
    for i = 1, 40 do
        local f = widget()
        f.unit = "raid" .. i
        group.raid[i] = f
    end
    local UI = blank({
        DB = function() return {} end,
        Secret = secret,
        Try = function(fn, ...) fn(...) return true end,
        Fill = function() return widget() end,
        Module = function(_, fn) start = fn end,
        GroupButtons = group,
    })
    local env = environment({
        MonraUI = { UI = UI },
        CreateFrame = create,
        InCombatLockdown = function() return false end,
        UnitExists = function() return true end,
        C_CurveUtil = false,
        C_UnitAuras = {
            GetAuraDataByIndex = function(unit, _, filter)
                if filter == "HARMFUL|CROWD_CONTROL" then asked[#asked + 1] = unit end
            end,
        },
    })
    load("modules/MonraUIRaidFrames/Afflictions.lua", env)
    start()

    local events
    for _, w in ipairs(all) do
        if w.scripts.OnEvent then events = w end
    end
    local function fire(event, unit) events.scripts.OnEvent(events, event, unit) end
    local function frame()
        for _, w in ipairs(all) do
            if w.scripts.OnUpdate and w.shown then w.scripts.OnUpdate(w, 0.01) end
        end
    end
    frame()

    wipe(asked)
    for _ = 1, 10 do
        fire("UNIT_AURA", "raid3")
        fire("UNIT_AURA", "raid7")
        fire("UNIT_AURA", "nameplate1")
    end
    frame()
    measured("frames redrawn for a burst of 30 aura events", #asked, 2)
    wipe(asked)
    frame()
    measured("frames redrawn in a quiet frame", #asked, 0)
    fire("GROUP_ROSTER_UPDATE")
    measured("frames redrawn on a roster change", #asked, 45)
    wipe(asked)
    fire("UNIT_AURA", SECRET)
    measured("frames redrawn for a unit the game hides", #asked, 45)
end
