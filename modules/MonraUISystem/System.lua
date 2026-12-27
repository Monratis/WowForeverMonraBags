-- New look: game menu, tooltips, addon list, clock and help (the work is in MonraUI/Skin.lua).
local UI = MonraUI.UI

UI.Module("skinsystem", function()
    for _, name in ipairs({ "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2",
        "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2" }) do
        UI.Skin.Frame(name, "tooltip")
    end
    UI.Skin.Window("AddonList", {})
    UI.Skin.Window("TimeManagerFrame", {})
    UI.Skin.Window("HelpFrame", {})
end)
