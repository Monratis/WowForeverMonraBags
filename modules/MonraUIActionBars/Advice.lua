-- Our action buttons light up for what works on the target now; MonraLibraries decides what and draws the light.
local UI = MonraUI.UI
local Bars = UI.Bars
local Glow = MonraActionGlow
if not Glow then return end -- an older library without it

Glow.Register("MonraUI", { buttons = function() return Bars.dressed end,
    on = function() return UI.DB().advice ~= false end })
