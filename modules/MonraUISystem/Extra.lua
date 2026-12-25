-- The smaller windows and dialogs of the game that have no file of their own: the same surface, header and controls.
local UI = MonraUI.UI

local WINDOWS = { "PVPMatchScoreboard", "PVPMatchResults", "CurrencyTransferMenu",
    "ModelPreviewFrame", "ReportFrame" }
local DIALOGS = { "ReadyCheckFrame", "ColorPickerFrame", "StackSplitFrame", "RaidInfoFrame", "RolePollPopup",
    "QuickKeybindFrame", "CinematicFrameCloseDialog", "GroupLootFrame1", "GroupLootFrame2", "GroupLootFrame3",
    "GroupLootFrame4" }

UI.Module("skinsystem", function()
    for _, name in ipairs(WINDOWS) do
        UI.Skin.Window(name, {})
    end
    for _, name in ipairs(DIALOGS) do UI.Skin.Frame(name, "menu") end
    UI.Skin.Frame("ItemRefTooltip", "tooltip")
end)
