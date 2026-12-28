-- New look: conversations, quests, map and quest log, flight map and books (the work is in MonraUI/Skin.lua).
local UI = MonraUI.UI

UI.Module("skinworld", function()
    UI.Skin.Window("GossipFrame", { ink = true, pane = true, shared = { "Inset" }, hide = { "questbg" } })
    UI.Skin.Window("QuestFrame", { ink = true, pane = true, shared = { "Inset" }, hide = { "questbg" },
        primary = { "QuestFrameAcceptButton", "QuestFrameCompleteQuestButton" } })
    UI.Skin.Frame("WorldMapFrame", "map")
    UI.Skin.Frame("FlightMapFrame", "map")
    UI.Skin.Window("TaxiFrame", {})
    UI.Skin.Window("ItemTextFrame", { ink = true, hide = { "questbg", "itemtextframe" } })
end)
