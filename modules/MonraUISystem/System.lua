-- New look: game menu, settings, confirmation boxes, tooltips, addon list, clock and help (the work is in MonraUI/Skin.lua).
local UI = MonraUI.UI

UI.Module("skinsystem", function()
    for i = 1, 4 do UI.Skin.Frame("StaticPopup" .. i, "popup") end
    UI.Skin.Frame("GameMenuFrame", "menu")
    for _, name in ipairs({ "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
        "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2" }) do
        UI.Skin.Frame(name, "tooltip")
    end
    UI.Skin.Frame("SettingsPanel", "menu")
    UI.Skin.Window("AddonList", {})
    UI.Skin.Window("TimeManagerFrame", {})
    UI.Skin.Window("HelpFrame", {})
end)
