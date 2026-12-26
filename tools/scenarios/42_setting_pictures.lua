local Wow = require("wow")

-- The hub's picture cards for the default view: every card draws and can be picked.
local c = Wow.new({ items = {} })
c.load(".")
assert(loadfile("../MonraLibraries/Libs/HubSettings.lua", "t", c.env))()
local api = c.env.MonraHubNewAPI()
if not api.CreatePictureChoiceInitializer then return end -- Monra - Libraries before 1.3 has no pictures
c.ns.Panel.Init(api)

local found = {}
for _, page in ipairs(api.pages) do
    for _, row in ipairs(page.rows) do
        if row.kind == "picture" then found[row.setting.id] = row end
    end
end

assert(not found.MONRABAG_theme, "themes are a list: a drawn window for each would stall the page")
for id, count in pairs({ MONRABAG_defaultBagView = 4 }) do
    local row = assert(found[id], id .. " is picked from pictures")
    assert(#row.choices == count, id .. " offers every choice")
    for _, choice in ipairs(row.choices) do
        local frame = c.env.CreateFrame("Frame")
        local height, repaint = choice.build(frame, 140)
        assert(height > 20, id .. ": the picture has a height")
        row.setting:SetValue(choice.value)
        assert(row.setting:GetValue() == choice.value, id .. ": " .. tostring(choice.value) .. " can be picked")
        if repaint then repaint() end
    end
end
