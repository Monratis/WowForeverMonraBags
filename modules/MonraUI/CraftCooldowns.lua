-- Crafts with a cooldown (Mooncloth, transmutes), remembered for every character of the account, so that whoever is
-- played is told when one of them can be made again. In the core: the crafting window's addon loads only on demand.
local UI = MonraUI.UI
local Cooldowns = {}
UI.CraftCooldowns = Cooldowns

local CHECK = 60 -- how often, in seconds, a cooldown running out is looked for

local function number(value)
    if value == nil or (issecretvalue and issecretvalue(value)) then return nil end
    return tonumber(value)
end

-- { ["Name - Realm"] = { [recipe] = when it is ready, as time() } }
local function store()
    MonraUIAccountDB = MonraUIAccountDB or {}
    MonraUIAccountDB.craftCooldowns = MonraUIAccountDB.craftCooldowns or {}
    return MonraUIAccountDB.craftCooldowns
end

local function character() return (UnitName("player") or "?") .. " - " .. (GetRealmName() or "?") end

-- the recipe's usual wait in seconds, nil for one that has none
function Cooldowns.Every(recipe)
    local data = UI.CraftCooldownData[recipe]
    return data and data[2]
end

function Cooldowns.Span(seconds)
    local days, hours = math.floor(seconds / 86400), math.floor(seconds % 86400 / 3600)
    if days > 0 then return hours > 0 and ("%d d %d h"):format(days, hours) or ("%d d"):format(days) end
    local minutes = math.ceil(seconds % 3600 / 60)
    if hours > 0 then return minutes > 0 and ("%d h %d min"):format(hours, minutes) or ("%d h"):format(hours) end
    return ("%d min"):format(minutes)
end

-- only a running cooldown is written down: a craft that can be made now has nothing to tell later
function Cooldowns.Note(recipe, left)
    if left <= 0 then return end
    local all, who = store(), character()
    all[who] = all[who] or {}
    all[who][recipe] = time() + left
end

-- what the game says about this character, while the profession is open
function Cooldowns.Scan()
    local base = C_TradeSkillUI and C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
    local line = base and number(base.professionID)
    if not (line and C_TradeSkillUI.GetRecipeCooldown) then return end
    for recipe, data in pairs(UI.CraftCooldownData) do
        local info = data[1] == line and C_TradeSkillUI.GetRecipeInfo(recipe)
        if info and info.learned then
            Cooldowns.Note(recipe, number(C_TradeSkillUI.GetRecipeCooldown(recipe)) or 0)
        end
    end
end

-- one line for each craft that has become ready, then it is forgotten
function Cooldowns.Tell()
    local now, mine = time(), character()
    for who, recipes in pairs(store()) do
        for recipe, ready in pairs(recipes) do
            if ready <= now then
                local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(recipe)
                -- a name the client has not loaded yet is asked for again at the next look
                if DEFAULT_CHAT_FRAME and name then
                    recipes[recipe] = nil
                    DEFAULT_CHAT_FRAME:AddMessage(("|cffe3bf78Monra:|r %s is ready to craft%s."):format(name,
                        who == mine and "" or " on " .. who))
                end
            end
        end
    end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "TRADE_SKILL_LIST_UPDATE", "UNIT_SPELLCAST_SUCCEEDED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, unit, _, spell)
    if event == "PLAYER_LOGIN" then
        -- a moment later, under the login messages and with the spell names in
        C_Timer.After(10, Cooldowns.Tell)
        C_Timer.NewTicker(CHECK, Cooldowns.Tell)
    elseif event == "TRADE_SKILL_LIST_UPDATE" then
        Cooldowns.Scan()
    elseif unit == "player" then
        local recipe = number(spell)
        local wait = recipe and Cooldowns.Every(recipe)
        if wait then Cooldowns.Note(recipe, wait) end
    end
end)
