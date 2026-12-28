-- What the game's raid tab and unit menus do with a group, for the Group page of our social window: who is in which
-- group, assistants, moving, roles, main tank and main assist, the loot rules and the saved instances.
local Popup = MonraPopup or { Dialogs = {}, Show = function()
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Monra: please update Monra - Libraries.") end
end }
local UI = MonraUI.UI
local Kit, Look = UI.Kit, UI.SocialLook

local Raid = {}
UI.SocialRaid = Raid

local ROLES = { TANK = "tank", HEALER = "healer", DAMAGER = "damage" }

local function plain(value)
    if UI.Secret(value) or value == "" then return nil end
    return value
end

local function raid() return IsInRaid() and true or false end
local function leader() return plain(UnitIsGroupLeader("player")) == true end
local function assistant()
    return UnitIsGroupAssistant ~= nil and plain(UnitIsGroupAssistant("player")) == true
end
function Raid.Leads() return leader() or assistant() end

local function inFight()
    if not InCombatLockdown() then return false end
    Kit.Say(ERR_NOT_IN_COMBAT or "Not in combat.")
    return true
end

---------------------------------------------------------------------------
-- Who is in the raid
---------------------------------------------------------------------------
-- the list with "Group 1", "Group 2" over their members, and how many there are
function Raid.Members(classColor)
    local groups, out, count, used = {}, {}, 0, 0
    for i = 1, GetNumGroupMembers() do
        local name, rank, sub, level, class, token, zone, online, dead, assign, master, combat = GetRaidRosterInfo(i)
        name = plain(name)
        if name then
            local group, unit = plain(sub) or 1, "raid" .. i
            rank, assign, master, combat = plain(rank) or 0, plain(assign), plain(master), plain(combat)
            online = plain(online) == true
            local about = ("%d %s"):format(plain(level) or 0, plain(class) or "")
            local tags = {}
            if rank == 2 then tags[#tags + 1] = "leader" elseif rank == 1 then tags[#tags + 1] = "assistant" end
            if assign == "MAINTANK" then tags[#tags + 1] = "main tank" end
            if assign == "MAINASSIST" then tags[#tags + 1] = "main assist" end
            if master then tags[#tags + 1] = "loot master" end
            if ROLES[combat] then tags[#tags + 1] = ROLES[combat] end
            local where = not online and "Offline" or plain(dead) == true and "Dead" or plain(zone) or ""
            local tagged = table.concat(tags, ", ")
            groups[group] = groups[group] or {}
            table.insert(groups[group], { key = name, name = name, online = online,
                color = classColor(plain(token) or plain(class)),
                sub = tagged ~= "" and (about .. " · " .. tagged) or about, where = where,
                me = plain(UnitIsUnit(unit, "player")) == true, unit = unit, group = group, rank = rank,
                assign = assign, facts = { { "Level", about }, { "Role", tagged }, { "Group", tostring(group) },
                    { "Where", where } } })
            count = count + 1
        end
    end
    for group = 1, 8 do
        if groups[group] then
            used = used + 1
            out[#out + 1] = { header = "Group " .. group }
            for _, who in ipairs(groups[group]) do out[#out + 1] = who end
        end
    end
    return out, ("Raid · %d players · %d groups"):format(count, used)
end

-- the roster moves while a menu is open: the number is looked up at the click
local function indexOf(name)
    for i = 1, GetNumGroupMembers() do
        local other, _, group = GetRaidRosterInfo(i)
        if plain(other) == name then return i, plain(group) end
    end
end

local function moveMenu(page, anchor, who)
    local members = {}
    for i = 1, GetNumGroupMembers() do
        local name, _, group = GetRaidRosterInfo(i)
        name, group = plain(name), plain(group)
        if name and group then
            members[group] = members[group] or {}
            table.insert(members[group], name)
        end
    end
    local entries = {}
    for group = 1, 8 do
        local there = members[group] or {}
        if group ~= who.group then
            entries[#entries + 1] = { ("Group %d  (%d/5)"):format(group, #there), function()
                if inFight() then return end
                local i = indexOf(who.name)
                if not i then return end
                if #there < 5 then return SetRaidSubgroup(i, group) end
                -- a full one: pick the one to change places with
                local swaps = {}
                for _, other in ipairs(there) do
                    swaps[#swaps + 1] = { "Swap with " .. other, function()
                        if inFight() then return end
                        local a, b = indexOf(who.name), indexOf(other)
                        if a and b then SwapRaidSubgroup(a, b) end
                    end }
                end
                Look.menu(page, anchor, swaps, 190)
            end }
        end
    end
    Look.menu(page, anchor, entries, 190)
end

local function roleMenu(page, anchor, who)
    local now = UnitGroupRolesAssigned and plain(UnitGroupRolesAssigned(who.unit))
    local entries = {}
    for _, role in ipairs({ { "TANK", "Tank" }, { "HEALER", "Healer" }, { "DAMAGER", "Damage" }, { "NONE", "No role" } }) do
        entries[#entries + 1] = { role[2], function()
            -- the raid's numbers move while the menu is open: the unit is found again at the click
            local unit = who.unit
            if raid() then
                local i = indexOf(who.name)
                unit = i and "raid" .. i
            elseif plain(GetUnitName(unit, true)) ~= who.name then
                unit = nil
            end
            if unit then UnitSetRole(unit, role[1]) end
        end, now == role[1] }
    end
    Look.menu(page, anchor, entries, 186)
end

local function lootMethod()
    if not (C_PartyInfo and C_PartyInfo.GetLootMethod) then return end
    return (C_PartyInfo.GetLootMethod())
end

Popup.Dialogs.MONRAUI_GROUP_REMOVE = {
    text = "Remove %s from the group?", button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function(_, name) if name then C_PartyInfo.UninviteUnit(name, nil, true) end end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

-- Main tank and main assist are the game's own to set: a secure button runs its chat command.
local function commandFor(who, entry)
    local command = _G[entry.slash] or entry.fallback
    return command .. " " .. who.name
end

local MAIN = {
    { "Make main tank", slash = "SLASH_MAINTANKON1", fallback = "/maintank", assign = "MAINTANK", on = true },
    { "Clear main tank", slash = "SLASH_MAINTANKOFF1", fallback = "/maintankoff", assign = "MAINTANK" },
    { "Make main assist", slash = "SLASH_MAINASSISTON1", fallback = "/mainassist", assign = "MAINASSIST", on = true },
    { "Clear main assist", slash = "SLASH_MAINASSISTOFF1", fallback = "/mainassistoff", assign = "MAINASSIST" },
}

-- the drawer's buttons for one member; `first` come before them
function Raid.Actions(page, first)
    local function other(who) return who.me ~= true end
    local actions = first
    local function add(label, click, shown) actions[#actions + 1] = { label, click, shown } end
    add("Inspect", function(who) InspectUnit(who.unit) end,
        function(who) return other(who) and who.online and CanInspect ~= nil and plain(CanInspect(who.unit)) == true end)
    add("Set role...", function(who, button) roleMenu(page, button, who) end,
        function(who) return UnitSetRole ~= nil and (who.me or Raid.Leads()) end)
    add("Move to group...", function(who, button) moveMenu(page, button, who) end,
        function(who) return who.group ~= nil and SetRaidSubgroup ~= nil and Raid.Leads() end)
    add("Make assistant", function(who) C_PartyInfo.PromoteToAssistant(who.name, true) end,
        function(who) return who.rank == 0 and leader() end)
    add("Remove assistant", function(who) C_PartyInfo.DemoteAssistant(who.name, true) end,
        function(who)
            return who.rank == 1 and leader() and not (IsEveryoneAssistant and IsEveryoneAssistant())
        end)
    add("Make leader", function(who) C_PartyInfo.PromoteToLeader(who.name, true) end,
        function(who) return other(who) and leader() end)
    for _, entry in ipairs(MAIN) do
        -- out of a fight the secure button lies over this one and takes the click
        add(entry[1], function() inFight() end, function(who)
            return who.group ~= nil and Raid.Leads() and not Kit.PadOwnsPanels()
                and (who.assign == entry.assign) == not entry.on
        end)
        actions[#actions].macro = entry
    end
    add("Make loot master", function(who) C_PartyInfo.SetLootMethod(Enum.LootMethod.Masterlooter, who.name) end,
        function() return leader() and Enum.LootMethod ~= nil and lootMethod() == Enum.LootMethod.Masterlooter end)
    add("Remove from group", function(who) Popup.Show("MONRAUI_GROUP_REMOVE", who.name, nil, who.name) end,
        function(who)
            -- an assistant removes only plain members
            return other(who) and (leader() or assistant() and (who.rank or 0) == 0)
                and plain(UnitIsGroupLeader(who.name)) ~= true
        end)
    return actions
end

-- lays the secure button over the drawer's main tank and main assist buttons
function Raid.Secure(page)
    local secure = Kit.Secure("MonraRaidAssign")
    for _, button in ipairs(page.drawer.buttons) do
        local entry = button.macro
        if entry then
            button:HookScript("OnEnter", function(self)
                if page.who then secure.Cover(self, commandFor(page.who, entry), true) end
            end)
        end
    end
    page.drawer:HookScript("OnHide", secure.Uncover)
    return secure
end

---------------------------------------------------------------------------
-- What is done to the whole group
---------------------------------------------------------------------------
Popup.Dialogs.MONRAUI_RESET_INSTANCES = {
    text = "Reset all instances?", button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function() ResetInstances() end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

local METHODS = { { "Freeforall", "Free for all" }, { "Roundrobin", "Round robin" }, { "Masterlooter", "Master looter" },
    { "Group", "Group loot" }, { "Needbeforegreed", "Need before greed" }, { "Personal", "Personal loot" } }

local function lootEntries(entries)
    if not (C_PartyInfo and C_PartyInfo.SetLootMethod and Enum.LootMethod) then return end
    local now = lootMethod()
    for _, method in ipairs(METHODS) do
        local id = Enum.LootMethod[method[1]]
        if id and (not C_PartyInfo.IsLootMethodAvailable or C_PartyInfo.IsLootMethodAvailable(id)) then
            entries[#entries + 1] = { "Loot: " .. method[2], function()
                local me = id == Enum.LootMethod.Masterlooter and plain(UnitName("player")) or nil
                C_PartyInfo.SetLootMethod(id, me)
            end, now == id }
        end
    end
    if not (SetLootThreshold and GetLootThreshold) then return end
    for quality = 2, 4 do
        local words = _G["ITEM_QUALITY" .. quality .. "_DESC"] or tostring(quality)
        entries[#entries + 1] = { "Threshold: " .. words, function() SetLootThreshold(quality) end,
            GetLootThreshold() == quality }
    end
end

local function lasts(seconds)
    local days = math.floor(seconds / 86400)
    if days > 0 then return days .. "d " .. math.floor(seconds % 86400 / 3600) .. "h" end
    return math.floor(seconds / 3600) .. "h " .. math.floor(seconds % 3600 / 60) .. "m"
end

local function savedMenu(page, anchor)
    local entries = {}
    for i = 1, GetNumSavedInstances and GetNumSavedInstances() or 0 do
        local name, _, reset, _, locked, extended, _, _, _, difficulty, _, _, fixed = GetSavedInstanceInfo(i)
        name = plain(name)
        -- an expired lock is listed too: extending it brings it back
        if name then
            local left = (locked or extended) and lasts(plain(reset) or 0) or "expired"
            local words = ("%s %s  %s%s"):format(name, plain(difficulty) or "", left, extended and "  (extended)" or "")
            local supported = not (C_RaidLocks and C_RaidLocks.IsRaidLockExtendFeatureSupported)
                or C_RaidLocks.IsRaidLockExtendFeatureSupported()
            -- the click extends the lock or lets it run out, as the game's Raid Info does
            entries[#entries + 1] = { words, function()
                if fixed or not supported then return Kit.Say("This lock cannot be extended.") end
                if SetSavedInstanceExtend then SetSavedInstanceExtend(i, not extended) end
                if RequestRaidInfo then RequestRaidInfo() end
            end, extended }
        end
    end
    for i = 1, GetNumSavedWorldBosses and GetNumSavedWorldBosses() or 0 do
        local name, _, reset = GetSavedWorldBossInfo(i)
        name = plain(name)
        if name then entries[#entries + 1] = { name .. "  " .. lasts(plain(reset) or 0), function() end } end
    end
    if #entries == 0 then entries[1] = { "No saved instances", function() end } end
    Look.menu(page, anchor, entries, 290)
end

function Raid.Tools(page, anchor)
    local entries = {}
    local grouped = IsInGroup() and true or false
    if grouped and leader() then
        if not raid() then
            entries[#entries + 1] = { "Turn into a raid", function()
                if C_PartyInfo and C_PartyInfo.ConvertToRaid then C_PartyInfo.ConvertToRaid() end
            end }
        else
            if GetNumGroupMembers() <= 5 and C_PartyInfo and C_PartyInfo.ConvertToParty then
                entries[#entries + 1] = { "Turn into a party", function() C_PartyInfo.ConvertToParty() end }
            end
            if C_PartyInfo and C_PartyInfo.SetEveryoneIsAssistant then
                local all = IsEveryoneAssistant and IsEveryoneAssistant() and true or false
                entries[#entries + 1] = { "Everyone is assistant: " .. (all and "on" or "off"),
                    function() C_PartyInfo.SetEveryoneIsAssistant(not all) end, all }
            end
        end
        lootEntries(entries)
    end
    if ResetInstances and (not grouped or leader()) then
        entries[#entries + 1] = { "Reset instances", function() Popup.Show("MONRAUI_RESET_INSTANCES") end }
    end
    entries[#entries + 1] = { "Saved instances...", function() savedMenu(page, anchor) end }
    Look.menu(page, anchor, entries, 210)
end
