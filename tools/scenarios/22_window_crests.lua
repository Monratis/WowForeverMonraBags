local Wow = require("wow")

-- Scenario 22: faction and guild crests on the window header (visibility, captions, setting).
local c = Wow.new({
    faction = "Horde",
    inGuild = false,
    guildName = "Knights of the Ebon Blade",
})
c.load(".")
local ns = c.ns

ns.BagWindow.Show()
local bf = ns.BagWindow.GetFrame()
assert(bf:IsShown(), "BagWindow must open")

local hdr
for _, f in ipairs(c.frames) do
    if f.UpdateEmblems and f:GetParent() == bf then hdr = f end
end
assert(hdr, "The bag window header must carry crests")
local faction, guild = hdr._factionCrest, hdr._guildCrest

-- 1. Horde character outside a guild: faction crest with its battle cry, no guild crest.
assert(faction:IsShown(), "Faction crest must show for a Horde character")
assert(faction._icon:GetTexture():find("Horde", 1, true), "Horde crest texture expected")
assert(faction._caption:GetText() == ns.L("for_the_horde"), "Horde battle cry expected under the crest")
assert(not guild:IsShown(), "No guild crest outside a guild")

-- 2. Joining a guild before the game sent the tabard: still no guild crest.
c.inGuild = true
c.fire("PLAYER_GUILD_UPDATE", "player")
assert(not guild:IsShown(), "No guild crest without tabard data")

-- 3. Tabard arrives: emblem, tabard colors and the guild name on the ribbon.
c.tabard = {
    backgroundColor = { r = 0.1, g = 0.2, b = 0.5 },
    borderColor = { r = 0.9, g = 0.7, b = 0.2 },
    emblemColor = { r = 1, g = 0.9, b = 0.4 },
    emblemFileID = 123456,
}
c.fire("GUILDTABARD_UPDATE")
assert(guild:IsShown(), "Guild crest must show once the tabard is known")
assert(guild._icon:GetTexture() == 123456, "Without emblemStyle the tabard emblem file is the fallback")
assert(guild._plate._vcolor[1] < 0.1 and guild._plate._vcolor[3] < 0.1, "Crest plate stays black")
-- With emblemStyle the emblem is cut, centred, out of the UI emblem sheet.
c.tabard.emblemStyle = 17
c.fire("GUILDTABARD_UPDATE")
assert(guild._icon:GetTexture() == 459023, "Guild emblem comes from the UI emblem sheet")
assert(guild._caption:GetText() == "Knights of the Ebon Blade", "Guild name expected on the ribbon")

-- Another unit's guild change is ignored; a broken tabard hides the crest on the next update.
c.tabard = { emblemFileID = 0 }
c.fire("PLAYER_GUILD_UPDATE", "target")
assert(guild:IsShown(), "Other units' guild updates must not touch the crest")
c.fire("PLAYER_GUILD_UPDATE", "player")
assert(not guild:IsShown(), "Invalid tabard data hides the guild crest")

-- 4. Both crests show by default, and each can be turned off on its own from the settings.
c.tabard.emblemFileID = 123456
hdr:UpdateEmblems()
assert(faction:IsShown() and guild:IsShown(), "Both crests show")
c.settingsList.MONRABAG_showFactionCrest.set(false)
assert(not faction:IsShown() and guild:IsShown(), "Only the faction crest is turned off")
c.settingsList.MONRABAG_showGuildCrest.set(false)
assert(not faction:IsShown() and not guild:IsShown(), "Both crests are turned off")
c.settingsList.MONRABAG_showFactionCrest.set(true)
assert(faction:IsShown() and not guild:IsShown(), "Only the guild crest stays off")
c.settingsList.MONRABAG_showGuildCrest.set(true)
assert(faction:IsShown() and guild:IsShown(), "Both crests come back")

-- 5. Unknown faction: the faction crest stays hidden quietly.
c.faction = nil
hdr:UpdateEmblems()
assert(not faction:IsShown(), "No faction crest without a faction")

-- 6. Alliance gets its own crest and cry.
c.faction = "Alliance"
hdr:UpdateEmblems()
assert(faction:IsShown() and faction._caption:GetText() == ns.L("for_the_alliance"), "Alliance crest and cry expected")

-- 7. The title is centred in the title row and the crest art is cropped to its artwork.
local point, rel, relPoint = hdr._title:GetPoint(1)
assert(point == "CENTER" and rel == hdr and relPoint == "TOP", "Title must be centred in the title row")
assert(faction._icon._texcoord[1] > 0, "Faction art must be cropped to its artwork")
local w, h = faction._icon:GetSize()
assert(w < h, "Faction art keeps its tall proportions")

print("22 ok")
