-- New look: the buffs in the corner (the minimap is in Minimap.lua, the buffs work continues in Auras.lua).
local UI = MonraUI.UI

UI.Module("skinhud", function()
    UI.Skin.Frame("BuffFrame", "auras")
    UI.Skin.Frame("DebuffFrame", "auras")
end)
