-- New look: minimap and the buffs in the corner (the work is in MonraUI/Skin.lua).
local UI = MonraUI.UI

UI.Module("skinhud", function()
    UI.Skin.Frame("Minimap", "minimap")
    UI.Skin.Frame("BuffFrame", "auras")
    UI.Skin.Frame("DebuffFrame", "auras")
end)
