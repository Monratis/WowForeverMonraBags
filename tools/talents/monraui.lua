-- The few pieces of Monra UI the talent plan stands on, and the plan loaded over them.
return function(settings)
    local c = { 1, 1, 1 }
    _G.MonraUI = { InitDB = function() return settings end, UI = {
        TalentPlanText = setmetatable({}, { __index = function(_, k) return k end }),
        STYLE = { accent = c, text = c, dim = c, heading = c, bg = c, bar = c, border = c },
        Say = function(text) DEFAULT_CHAT_FRAME:AddMessage(text) end,
        Paint = function() end,
        HubPage = function() end,
        Kit = { GOLD = c, GOLD_TEXT = c, TEXT = c, MUTED = c, Text = function(parent) return parent:CreateFontString() end, Lines = function() return {} end },
    } }
    _G.GetLocale = _G.GetLocale or function() return "enUS" end
    _G.CreateColor = _G.CreateColor or function() return {} end
    dofile("modules/MonraUI/Painted.lua")
    dofile("modules/MonraUICharacter/TalentPlan.lua")
    return _G.MonraUI.UI.TalentPlan
end
