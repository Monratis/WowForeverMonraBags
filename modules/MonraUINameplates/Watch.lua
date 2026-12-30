-- A second nameplate over ours is said in chat: another addon's, or a piece of the game's own that stayed in sight.
-- Looked at a moment after our plate is put up (others add theirs on the same event), in and out of combat.
local UI = _G.MonraUI.UI
local Plates = UI.Plates

local DELAY, DEPTH = 1, 4
-- named in the warning when what they drew has no name of its own
local KNOWN = { "Plater", "Platynator", "Kui_Nameplates", "TidyPlates_ThreatPlates", "ThreatPlates", "NeatPlates",
    "TidyPlates", "EllesmereUINameplates", "ElvUI", "GW2_UI", "Tukui" }

local said = {}
local faded = setmetatable({}, { __mode = "k" }) -- the game's plate -> its pieces we made unseen

local function forbidden(frame)
    return frame.IsForbidden and frame:IsForbidden()
end

-- what a plate answers may be secret, and asking "if" of a secret is an error: taken as no
local function yes(value)
    return not UI.Secret(value) and value and true or false
end

-- How much of a region is seen below a parent seen that much. Worked out here: a hidden plate's own alpha is 0 and
-- still a piece of it that ignores its parent's alpha is in sight (font strings have no effective alpha to ask for).
local function alphaOf(region, above)
    local own = region.GetAlpha and region:GetAlpha() or 1
    if UI.Secret(own) then return 0 end
    if region.IsIgnoringParentAlpha and yes(region:IsIgnoringParentAlpha()) then return own end
    return above * own
end

local function seen(region, above)
    return region.IsVisible and yes(region:IsVisible()) and alphaOf(region, above) > 0.05
end

-- the text is the unit's name: a name of its own, not a number on an icon
local function names(region, name)
    if not (name and region.GetObjectType and region:GetObjectType() == "FontString") then return false end
    local text = region:GetText()
    return not UI.Secret(text) and type(text) == "string" and text:find(name, 1, true) ~= nil
end

-- The health bars and names in sight below a frame. skip: a child left out, with all it holds.
local function pieces(frame, name, skip, found, depth, above)
    if frame == skip or forbidden(frame) or not (frame.IsVisible and yes(frame:IsVisible())) then return found end
    local alpha = alphaOf(frame, above)
    if alpha > 0.05 and frame.GetObjectType and frame:GetObjectType() == "StatusBar" then found[#found + 1] = frame end
    if frame.GetRegions then
        for _, region in ipairs({ frame:GetRegions() }) do
            if names(region, name) and seen(region, alpha) then found[#found + 1] = region end
        end
    end
    if depth > 0 and frame.GetChildren then
        for _, child in ipairs({ frame:GetChildren() }) do pieces(child, name, skip, found, depth - 1, alpha) end
    end
    return found
end

local function say(key, msg)
    if said[key] then return end
    said[key] = true
    UI.Say(msg)
end

local function culprit(child)
    local own = child.GetName and child:GetName()
    if UI.Secret(own) then own = nil end -- it becomes a table key
    local loaded = {}
    local isLoaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    for _, addon in ipairs(KNOWN) do
        if isLoaded and isLoaded(addon) then loaded[#loaded + 1] = addon end
    end
    if #loaded > 0 then return table.concat(loaded, ", ") end
    return own or "an addon I cannot name"
end

local function look(unit)
    local f = Plates.Of(unit)
    local base = f and f.base
    if not base or forbidden(base) then return end
    local name = UnitName(unit)
    if UI.Secret(name) or type(name) ~= "string" then name = nil end
    local game = base.UnitFrame
    -- the game's own: what ignores its plate's alpha stays in sight; widgets (quests, events) are meant to
    if game then
        local left = pieces(game, name, game.WidgetContainer, {}, DEPTH, 1)
        if #left > 0 then
            faded[game] = faded[game] or {}
            for _, piece in ipairs(left) do
                faded[game][piece] = faded[game][piece] or piece:GetAlpha()
                piece:SetAlpha(0)
            end
            say("game", "|cffff4040The game's own nameplate was showing over ours.|r It is hidden now; "
                .. "if you still see two, please report it.")
        end
    end
    if not base.GetChildren then return end
    for _, child in ipairs({ base:GetChildren() }) do
        if child ~= game and child ~= f and #pieces(child, name, nil, {}, DEPTH, 1) > 0 then
            local who = culprit(child)
            say(who, "|cffff4040Two nameplates: " .. who .. " draws its own over Monra UI's.|r Turn one of them off "
                .. "(Monra Addons, \"Who does what\", or the addon list).")
        end
    end
end

function Plates.Watch(unit)
    C_Timer.After(DELAY, function() look(unit) end)
end

function Plates.GiveBack(game)
    local list = game and faded[game]
    if not list then return end
    faded[game] = nil
    for piece, alpha in pairs(list) do piece:SetAlpha(alpha) end
end

-- the plates already up when this file loads
for _, base in ipairs(Plates and Plates.built and C_NamePlate.GetNamePlates() or {}) do
    local unit = base.namePlateUnitToken
    if unit then Plates.Watch(unit) end
end
