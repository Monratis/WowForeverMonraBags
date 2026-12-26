-- New look: character, spellbook, talents, professions, inspect, dressing room, macros and pet stable (the work is in MonraUI/Skin.lua).
local UI = MonraUI.UI

UI.Module("skinchar", function()
    -- the game shows the pages of one window (spellbook, talents) in one frame: each has its own art
    UI.Skin.Window("CharacterFrame", {
        hide = { "ui-character-info-general-bg", "ui-character-info-stat-bg", "ui-character-info-stat-stonebg",
            "common-insideframe", "ui-character-info-title", "ui-character-info-line-bounce",
            "ui-character-info-scrollline" },
        fade = { "-bg" },
    })
    UI.Skin.Window("PlayerSpellsFrame", { part = "SpellBookFrame", shared = { "SpellBookFrame", "TalentsFrame" },
        ink = true, hide = { "spellbook-page", "spellbook-book", "spellbook-list-backplate" },
        tint = { "spellbook-item-backplate" } })
    UI.Skin.Window("PlayerSpellsFrame", { part = "TalentsFrame", shared = { "SpellBookFrame", "TalentsFrame" },
        ink = true, hide = { "talents-inner-frame" }, painted = 8, wide = true })
    UI.Skin.Window("ProfessionsFrame", { ink = true, fade = { "profession-overview-card", "profession-background" } })
    UI.Skin.Window("InspectFrame", { tabs = true, ink = true, fade = { "-bg" } })
    UI.Skin.Window("DressUpFrame", {})
    UI.Skin.Window("MacroFrame", {})
    UI.Skin.Window("StableFrame", {})
    UI.Skin.Window("PetStableFrame", {})
end)
