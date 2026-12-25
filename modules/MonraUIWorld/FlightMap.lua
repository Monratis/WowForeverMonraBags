-- New look: FlightMap, what the common dressing (MonraUI/Skin.lua) does not reach.
-- The flight map is a map canvas: its picture (ScrollContainer) is left as it is. Only the frame round it changes: the
-- gold top art goes, and a title row in the theme's bar colour takes its place, as in the other windows.
local UI = MonraUI.UI

local made = setmetatable({}, { __mode = "k" }) -- frame -> the title row we made for it

local function dress(frame)
    local border = frame.BorderFrame
    if not border then return end
    if border.TopBorder and border.TopBorder.SetAlpha then border.TopBorder:SetAlpha(0) end
    if made[frame] then return end
    local STYLE = UI.STYLE
    local row = {}
    row.bar = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    row.bar:SetPoint("TOPLEFT", 1, -1)
    row.bar:SetPoint("TOPRIGHT", -1, -1)
    row.bar:SetHeight(22)
    UI.Paint(row.bar, STYLE.bar)
    row.line = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
    row.line:SetPoint("TOPLEFT", row.bar, "BOTTOMLEFT")
    row.line:SetPoint("TOPRIGHT", row.bar, "BOTTOMRIGHT")
    row.line:SetHeight(1)
    UI.Paint(row.line, STYLE.trim, 0.8)
    made[frame] = row
end

UI.Module("skinworld", function()
    UI.Skin.Frame("FlightMapFrame", dress)
end)
