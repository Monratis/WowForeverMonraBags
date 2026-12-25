-- New look: GameMenu, what the common dressing (MonraUI/Skin.lua) does not reach.
-- The Esc menu's frame, title and buttons are dressed by Skin ("menu"). This only takes away the metal rim the game
-- draws in a child frame of its own: just inside the flat gold line it showed as a second, grey border.
local UI = MonraUI.UI

-- the rim's corners and edges are hidden; the header's pieces are left to the common skin
local function quietRim(frame)
    for _, child in ipairs({ frame:GetChildren() }) do
        if child:GetObjectType() == "Frame" and not (child.IsForbidden and child:IsForbidden()) then
            for _, region in ipairs({ child:GetRegions() }) do
                local art = region:GetObjectType() == "Texture" and region.GetAtlas and region:GetAtlas()
                if type(art) == "string" and not UI.Secret(art) and art:find("DiamondMetal", 1, true)
                    and not art:find("Header", 1, true) then
                    region:SetAlpha(0)
                end
            end
        end
    end
end

UI.Module("skinsystem", function()
    UI.Skin.Frame("GameMenuFrame", function(frame)
        quietRim(frame)
        local header = frame.Header
        if header and header.Text then UI.Skin.Heading(header, header.Text) end
    end)
end)
