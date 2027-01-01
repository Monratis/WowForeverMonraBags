-- New look: WorldMap, what the common dressing (MonraUI/Skin.lua) does not reach.
-- The map picture itself is not touched. Round it: the red home button, the dropdowns and the square buttons over and
-- beside the map become flat panels, and the quest log beside the map loses its brown page and ornate frame.
local UI = MonraUI.UI
local STYLE, Skin = UI.STYLE, UI.Skin

local made = setmetatable({}, { __mode = "k" }) -- game frame -> what we made for it
local headerPad = setmetatable({}, { __mode = "k" }) -- header frame -> padding we tracked

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

-- a flat panel on a game button: its own art goes (every look, the game may put it back), our panel and the game's
-- hover wash stay. With `icons` the button's pictures stay instead (a dropdown's arrow, a collapse arrow): greyed and
-- in the theme's text colour.
local function flat(button, color, alpha, inset, line, lineAlpha, icons)
    if not button then return end
    local ours = Skin.Plate(button, color, alpha, inset, line, lineAlpha)
    local keep = { [ours.bg] = true }
    for _, edge in ipairs(ours.edges) do keep[edge] = true end
    local hover = button.GetHighlightTexture and button:GetHighlightTexture()
    if hover then
        keep[hover] = true
        if not made[hover] then
            made[hover] = true
            hover:SetColorTexture(1, 1, 1, 0.08)
            hover:ClearAllPoints()
            hover:SetAllPoints(ours.bg)
        end
    end
    for _, region in ipairs({ button:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" and not keep[region] and not MonraUI.UI.Skin.Ours[region] then
            if icons then
                keep[region] = true
                region:SetDesaturated(true)
                UI.Tint(region, STYLE.text, 1)
            else
                clear(region)
            end
        end
    end
end

-- the quest log's page: the game's brown ground is hidden and a flat ground of the theme goes behind the rows, with a
-- line where it meets the map
local function logPage(log)
    local page = made[log]
    if not page then
        page = {}
        made[log] = page
        page.bg = log:CreateTexture(nil, "BACKGROUND", nil, -8)
        page.bg:SetAllPoints()
        UI.Paint(page.bg, STYLE.bg)
        page.line = log:CreateTexture(nil, "BACKGROUND", nil, -7)
        page.line:SetPoint("TOPLEFT")
        page.line:SetPoint("BOTTOMLEFT")
        page.line:SetWidth(1)
        UI.Paint(page.line, STYLE.border)
    end
end

local function clearTextures(frame)
    if not frame then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" then clear(region) end
    end
end

local GW_FONTS = "Interface\\AddOns\\GW2_UI\\Fonts\\"

-- the page's own lettering instead of the game's storybook face: GW2's where it is installed, else the game's plain one
local function lettering(text, size, headline)
    if not (text and text.SetFont) then return end
    local file = headline and "headlines.ttf" or "menomonia.ttf"
    local ok, set = false, false
    if UI.MapArt and UI.MapArt.GW2() then ok, set = pcall(text.SetFont, text, GW_FONTS .. file, size, "") end
    if not (ok and set ~= false) then text:SetFont(STANDARD_TEXT_FONT, size, "") end
end

-- a reward: the game's wooden name plate gives way to a quiet flat one
local function rewardPlate(button)
    local plate = button.NameFrame
    if not plate then return end
    clear(plate)
    if not made[button] then
        local ground = button:CreateTexture(nil, "BACKGROUND", nil, -1)
        ground:SetPoint("TOPLEFT", button.Icon or plate, "TOPRIGHT", 2, 0)
        ground:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
        ground:SetColorTexture(1, 1, 1, 0.06)
        MonraUI.UI.Skin.Ours[ground] = true
        made[button] = ground
    end
    lettering(button.Name, 11)
    if button.Name then button.Name:SetJustifyH("LEFT") end
end

local function rewardsOn(frame, depth)
    if not frame then return end
    for _, child in ipairs({ frame:GetChildren() }) do
        if not (child.IsForbidden and child:IsForbidden()) then
            rewardPlate(child)
            if depth > 0 then rewardsOn(child, depth - 1) end
        end
    end
end

-- a section's head, cut off the way the Quest Buddy page does it: a painted light behind the words, a line under
local function band(owner, text)
    if not (owner and text) or made[text] then return end
    local Art = UI.MapArt
    local glow = Art.Tex(owner, nil, "BACKGROUND", 1)
    glow:SetPoint("TOPLEFT", text, "TOPLEFT", -6, 4)
    glow:SetPoint("BOTTOMLEFT", text, "BOTTOMLEFT", -6, -4)
    glow:SetWidth(278)
    Art.Glow(glow, Art.GOLD, 0.30)
    local line = Art.Tex(owner, "line", "BORDER", 0)
    line:SetPoint("BOTTOMLEFT", glow)
    line:SetPoint("BOTTOMRIGHT", glow)
    line:SetHeight(Art.GW2() and 3 or 1)
    made[text] = glow
end

-- the page's buttons as flat plates with a gold edge on top, over whatever the game and the common dressing drew
local function plate(button)
    if not button or made[button] == "plate" then return end
    made[button] = "plate"
    local Art = UI.MapArt
    local ground = Art.Tex(button, nil, "ARTWORK", 6)
    ground:SetPoint("TOPLEFT", 2, -2)
    ground:SetPoint("BOTTOMRIGHT", -2, 2)
    ground:SetColorTexture(0.11, 0.105, 0.11, 1)
    local edge = Art.Tex(button, nil, "ARTWORK", 7)
    edge:SetPoint("TOPLEFT", ground)
    edge:SetPoint("TOPRIGHT", ground)
    edge:SetHeight(1)
    edge:SetColorTexture(Art.GOLD[1], Art.GOLD[2], Art.GOLD[3], 0.55)
    local text = button.GetFontString and button:GetFontString()
    if text then
        text:SetDrawLayer("OVERLAY", 7)
        lettering(text, 12)
    end
end

local GROUND = { 0.045, 0.043, 0.048 }

-- the rewards lie over the page's text, so they need a ground of their own where the game's art was
local function rewardsGround(frame)
    if not frame or made[frame] then return end
    local ground = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    ground:SetAllPoints()
    ground:SetColorTexture(GROUND[1], GROUND[2], GROUND[3], 1)
    MonraUI.UI.Skin.Ours[ground] = true
    made[frame] = ground
end

-- the game shows only the top of a long rewards list until the page is scrolled down: the cut fades out instead of
-- running through the middle of a reward
local function fadeCut(container, rewards)
    if not (container and rewards) then return end
    local fade = made[container]
    if not fade then
        fade = CreateFrame("Frame", nil, container)
        fade:SetPoint("BOTTOMLEFT")
        fade:SetPoint("BOTTOMRIGHT")
        fade:SetHeight(30)
        local shade = fade:CreateTexture(nil, "OVERLAY")
        shade:SetAllPoints()
        shade:SetColorTexture(1, 1, 1, 1)
        shade:SetGradient("VERTICAL", CreateColor(GROUND[1], GROUND[2], GROUND[3], 1),
            CreateColor(GROUND[1], GROUND[2], GROUND[3], 0))
        MonraUI.UI.Skin.Ours[shade] = true
        made[container] = fade
    end
    fade:SetFrameLevel(container:GetFrameLevel() + 20)
    fade:SetShown(rewards:GetHeight() - container:GetHeight() > 1)
end

-- after the common dressing has had its turn: the type on the page, its heads, the rewards and the buttons
local function typeQuestPage(details)
    local Art = UI.MapArt
    if not Art then return end
    for _, head in ipairs({ { _G.QuestInfoTitleHeader, 17 }, { _G.QuestInfoDescriptionHeader, 15 } }) do
        local text = head[1]
        if text then
            lettering(text, head[2], true)
            text:SetTextColor(Art.LIGHT[1], Art.LIGHT[2], Art.LIGHT[3])
            band(text:GetParent(), text)
        end
    end
    for _, text in ipairs({ _G.QuestInfoObjectivesText, _G.QuestInfoDescriptionText }) do
        lettering(text, 12)
        text:SetSpacing(3)
    end
    local frame = details.RewardsFrameContainer and details.RewardsFrameContainer.RewardsFrame
    local label = frame and frame.Label
    if label then
        lettering(label, 15, true)
        label:SetTextColor(Art.LIGHT[1], Art.LIGHT[2], Art.LIGHT[3])
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -18)
        band(frame, label)
    end
    rewardsGround(frame)
    fadeCut(details.RewardsFrameContainer, frame)
    for _, b in ipairs({ details.BackFrame and details.BackFrame.BackButton, details.AbandonButton,
        details.ShareButton, details.TrackButton }) do
        plate(b)
    end
    local rewards = _G.MapQuestInfoRewardsFrame
    if not rewards then return end
    rewardsOn(rewards, 1)
end

-- one quest's page in the log: the parchment, the wooden bars over and under it and the reward box's art go, its
-- buttons become flat
local function questPage(details)
    if not details or not details:IsShown() then return end
    clear(details.Bg)
    clear(details.SealMaterialBG)
    local back = details.BackFrame
    clearTextures(back)
    clearTextures(details.BorderFrame)
    local rewards = details.RewardsFrameContainer and details.RewardsFrameContainer.RewardsFrame
    if rewards then
        clear(rewards.Top) clear(rewards.Bottom) clear(rewards.Background)
    end
    clearTextures(details.ShareButton) -- the dividers beside it
    for _, b in ipairs({ back and back.BackButton, details.AbandonButton, details.ShareButton, details.TrackButton }) do
        flat(b, STYLE.panel, nil, 2, STYLE.trim, 0.55)
    end
    Skin.Walk(details, { ink = true }, 0)
    typeQuestPage(details)
end

-- the zone headings of the quest list: the game's bar goes, a painted light and a line take its place
local function zoneHeadings()
    local list = _G.QuestScrollFrame
    local pool = list and list.headerFramePool
    local Art = UI.MapArt
    if not (pool and Art) then return end
    for header in pool:EnumerateActive() do
        for _, region in ipairs({ header:GetRegions() }) do
            if region.GetObjectType and region:GetObjectType() == "Texture" then clear(region) end
        end
        -- quiet, like the zone names of the Quest Buddy page: gold words and a thin rule to the fold sign
        local text = header.ButtonText
        if text then
            UI.Color(text, Art.GOLD)
            if Art.GW2() then pcall(text.SetFont, text, "Interface\\AddOns\\GW2_UI\\Fonts\\menomonia.ttf", 13, "") end
            text:SetJustifyH("LEFT")
            local rule = made[header]
            if not rule then
                rule = Art.Tex(header, nil, "ARTWORK", 0)
                rule:SetColorTexture(Art.GOLD[1], Art.GOLD[2], Art.GOLD[3], 0.30)
                rule:SetHeight(1)
                made[header] = rule
            end
            rule:ClearAllPoints()
            local sw = text:GetStringWidth()
            if not UI.Secret(sw) and sw then
                rule:SetPoint("LEFT", text, "LEFT", math.ceil(sw) + 8, 0)
            else
                rule:SetPoint("LEFT", text, "RIGHT", 8, 0)
            end
            rule:SetPoint("RIGHT", header, "RIGHT", -24, 0)
        end
        local fold = header.CollapseButton
        if fold then
            fold:SetAlpha(0)
            local ours = made[fold]
            if not ours then
                ours = Art.Text(header, 16, Art.GOLD)
                ours:SetPoint("RIGHT", -8, 0)
                made[fold] = ours
            end
            local info = header.questLogIndex and C_QuestLog.GetInfo(header.questLogIndex)
            ours:SetText(info and info.isCollapsed and "+" or "\226\128\147")
        end
    end
end

-- the track box: a thin square with the game's tick in our gold
-- tracked or not: a small square, filled with gold when the quest is on the tracker
local function trackBox(box)
    if not box then return end
    for _, region in ipairs({ box:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" then clear(region) end
    end
    local ours = made[box]
    if not ours then
        local square = CreateFrame("Frame", nil, box)
        square:SetPoint("CENTER")
        square:SetSize(10, 10)
        local edges = UI.Kit.Lines(square, 1, 1, 1, 0.3)
        for _, edge in ipairs(edges) do MonraUI.UI.Skin.Ours[edge] = true end
        local fill = UI.MapArt.Tex(square, nil, "ARTWORK", 1)
        fill:SetPoint("TOPLEFT", 2, -2)
        fill:SetPoint("BOTTOMRIGHT", -2, 2)
        fill:SetColorTexture(UI.MapArt.GOLD[1], UI.MapArt.GOLD[2], UI.MapArt.GOLD[3], 1)
        ours = { edges = edges, fill = fill }
        made[box] = ours
    end
    local tick = box.CheckMark
    local on = tick and tick:IsShown() and true or false
    ours.fill:SetShown(on)
    local gold = UI.MapArt.GOLD
    for _, edge in ipairs(ours.edges) do
        if on then
            edge:SetColorTexture(gold[1], gold[2], gold[3], 0.9)
        else
            edge:SetColorTexture(1, 1, 1, 0.3)
        end
    end
end

-- what stands at the right of a name is a side note: the game's "(Elite)" and the counters other addons write there
local function sideNotes(title)
    for _, region in ipairs({ title:GetRegions() }) do
        if region ~= title.Text and region.GetObjectType and region:GetObjectType() == "FontString" then
            local words = region:GetText()
            if region == title.TagText or (not UI.Secret(words) and words and words:find("^%d+/%d+$")) then
                region:SetTextColor(STYLE.dim[1], STYLE.dim[2], STYLE.dim[3])
            end
        end
    end
end

local TITLE_SIZE, LINE_SIZE = 13.5, 12
local AIR = 4 -- what a row gets on top of the game's own height

-- the Quest Buddy page's sizes on the game's rows, and the heights worked out again the way the game does it
-- (the objective lines hang under the title, so they follow it)
local function spaceRows(list, titles, objectives)
    local under, moved = {}, false
    if objectives then
        for line in objectives:EnumerateActive() do
            if line.Dash then line.Dash:SetText("") end -- the words start under the name, as on our page
            lettering(line.Text, LINE_SIZE)
            line.Text:SetTextColor(STYLE.dim[1], STYLE.dim[2], STYLE.dim[3])
            local height = line.Text:GetStringHeight()
            local lh = line:GetHeight()
            if not (UI.Secret(height) or UI.Secret(lh)) and height then
                if lh and math.abs(lh - height) > 0.5 then line:SetHeight(height) end
                local id = line.questID
                if id then under[id] = (under[id] and under[id] + 2 or 3) + height end
            end
        end
    end
    for title in titles:EnumerateActive() do
        lettering(title.Text, TITLE_SIZE)
        local th = title.Text:GetHeight()
        local ch = title:GetHeight()
        if not (UI.Secret(th) or UI.Secret(ch)) and th then
            local height = 14 + th + (under[title.questID] or 4) + AIR
            if not ch or math.abs(ch - height) > 0.5 then
                title:SetHeight(height)
                moved = true
            end
        end
    end
    local heads = list.headerFramePool
    if heads then
        for header in heads:EnumerateActive() do
            local h = header:GetHeight()
            if not UI.Secret(h) and h and not headerPad[header] then
                headerPad[header] = h + AIR
                header:SetHeight(headerPad[header])
                moved = true
            end
        end
    end
    if moved and list.Contents and list.Contents.Layout then list.Contents:Layout() end
end

-- each quest of the list set off by a hairline under its last objective, like the Quest Buddy page; the tracked one
-- is lit. The right side of a title is left free: other addons write their counts there.
local function questRows()
    local list = _G.QuestScrollFrame
    local titles, objectives = list and list.titleFramePool, list and list.objectiveFramePool
    local Art = UI.MapArt
    if not (titles and Art) then return end
    spaceRows(list, titles, objectives)
    local lowest = {}
    if objectives then
        for line in objectives:EnumerateActive() do
            local id, bottom = line.questID, line:GetBottom()
            if id and not UI.Secret(bottom) and bottom and (not lowest[id] or bottom < lowest[id]) then
                lowest[id] = bottom
            end
        end
    end
    local tracked = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.GetSuperTrackedQuestID()
    if UI.Secret(tracked) then tracked = nil end
    local focused = _G.QuestMapFrame_GetFocusedQuestID and _G.QuestMapFrame_GetFocusedQuestID()
    if UI.Secret(focused) then focused = nil end
    local buddyFocus = UI.MapData and UI.MapData.SelectedQuest and UI.MapData.SelectedQuest()
    if UI.Secret(buddyFocus) then buddyFocus = nil end
    local rows = {}
    for title in titles:EnumerateActive() do
        local top = title:GetTop()
        if not UI.Secret(top) and top then rows[#rows + 1] = title end
    end
    table.sort(rows, function(a, b) return a:GetTop() > b:GetTop() end)
    for _, title in ipairs(rows) do
        local ours = made[title]
        if not ours then
            ours = { rule = Art.Tex(title, nil, "BACKGROUND", -3), lit = Art.Tex(title, nil, "BACKGROUND", -2),
                mark = Art.Tex(title, nil, "BACKGROUND", -1) }
            made[title] = ours
            Art.Glow(ours.lit, Art.GOLD, 0.30)
            ours.mark:SetColorTexture(Art.LIGHT[1], Art.LIGHT[2], Art.LIGHT[3], 1)
            ours.mark:SetWidth(2)
            ours.badge = Art.Badge(title, 18)
            ours.badge:SetPoint("TOPLEFT", 6, -6)
            -- a quest still to be done: a small diamond, the gold "?" is kept for the ones to hand in
            ours.dot = Art.Tex(title, nil, "ARTWORK", 0)
            ours.dot:SetColorTexture(Art.GOLD[1], Art.GOLD[2], Art.GOLD[3], 0.75)
            ours.dot:SetSize(6, 6)
            ours.dot:SetRotation(math.pi / 4)
            ours.dot:SetPoint("CENTER", title, "TOPLEFT", 15, -15)
        end
        local done = title.questID and C_QuestLog.IsComplete(title.questID)
        ours.badge:Set("?", STYLE.dim)
        ours.badge:SetShown(title.questID ~= nil and done and true or false)
        ours.dot:SetShown(title.questID ~= nil and not done)
        trackBox(title.Checkbox)
        sideNotes(title)
        local top, bottom, width = title:GetTop(), title:GetBottom(), title:GetWidth()
        if not (UI.Secret(top) or UI.Secret(bottom) or UI.Secret(width)) and top and bottom and width then
            local low = lowest[title.questID]
            local drop = low and low < bottom and (bottom - low) or 0
            ours.lit:ClearAllPoints()
            ours.lit:SetPoint("TOPLEFT", title, "TOPLEFT", 0, 0)
            ours.lit:SetSize(width, math.max(1, top - bottom + drop))
            ours.rule:ClearAllPoints()
            ours.rule:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 31, -drop)
            ours.rule:SetSize(math.max(1, width - 35), 1)
            ours.rule:SetColorTexture(1, 1, 1, 0.07)
            local id = title.questID
            local on = id ~= nil and (id == tracked or id == focused or id == buddyFocus)
            ours.lit:SetShown(on)
            ours.mark:ClearAllPoints()
            ours.mark:SetPoint("TOPLEFT", ours.lit)
            ours.mark:SetPoint("BOTTOMLEFT", ours.lit)
            ours.mark:SetShown(on)
        end
    end
    -- the game's round quest marker stays where it takes the click, unseen under our ring
    local contents = list.Contents
    if contents and contents.buttonPool then
        for poi in contents.buttonPool:EnumerateActive() do poi:SetAlpha(0) end
    end
end

-- the bar over the list: a plain search field, the count as words
local function listBar()
    local list = _G.QuestScrollFrame
    if not list then return end
    local count = list.QuestLogCount or _G.QuestLogCount
    if count then
        for _, region in ipairs({ count:GetRegions() }) do
            if region.GetObjectType and region:GetObjectType() == "Texture" then clear(region) end
        end
        clearTextures(count)
    end
end

-- the bar above the map: the red home button and the square ones beside it
-- one step of the path: the game's box goes, the words stay with an arrow after them; the last one is lit
local function crumb(button, last)
    local Art = UI.MapArt
    local ours = made[button]
    local hover = button.GetHighlightTexture and button:GetHighlightTexture()
    for _, region in ipairs({ button:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" and region ~= hover
            and not MonraUI.UI.Skin.Ours[region] then
            clear(region)
        end
    end
    if not ours then
        ours = { arrow = Art.Tex(button, "arrow", "OVERLAY", 0), line = Art.Tex(button, nil, "OVERLAY", 1) }
        made[button] = ours
        ours.arrow:SetSize(11, 11)
        ours.arrow:SetPoint("RIGHT", 4, 0)
        ours.line:SetColorTexture(Art.GOLD[1], Art.GOLD[2], Art.GOLD[3], 1)
        ours.line:SetPoint("BOTTOMLEFT", 12, 3)
        ours.line:SetPoint("BOTTOMRIGHT", -12, 3)
        ours.line:SetHeight(2)
        if hover then
            hover:SetColorTexture(1, 1, 1, 0.08)
            hover:ClearAllPoints()
            hover:SetAllPoints(button)
        end
    end
    ours.arrow:SetShown(not last)
    ours.line:SetShown(last)
    local text = button.text or (button.GetFontString and button:GetFontString())
    if text then UI.Color(text, last and Art.LIGHT or STYLE.text) end
    -- the little drop-down beside a step: its box goes too, a small mark stays
    local drop = button.MenuArrowButton
    if drop then
        for _, region in ipairs({ drop:GetRegions() }) do
            if region.GetObjectType and region:GetObjectType() == "Texture" and region ~= made[drop] then clear(region) end
        end
        for _, state in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture" }) do
            local texture = drop[state] and drop[state](drop)
            if texture then clear(texture) end
        end
        if not made[drop] then
            made[drop] = Art.Tex(drop, "arrow", "OVERLAY", 2)
            made[drop]:SetSize(9, 9)
            made[drop]:SetPoint("CENTER")
            made[drop]:SetRotation(-math.pi / 2)
        end
    end
end

local function bar(map)
    local nav = map.NavBar
    if not nav or not UI.MapArt then return end
    local list = nav.navList or {}
    for i, button in ipairs(list) do crumb(button, i == #list) end
    for _, child in ipairs({ nav:GetChildren() }) do
        if not (child.GetObjectType and child:GetObjectType() == "Button") then
            clearTextures(child) -- the frame's edge drawn over the bar
        end
    end
    clearTextures(nav)
end

-- The buttons on the map's frame and over the map (not its picture): the red expand button, the quest log's
-- collapse arrow, the dropdowns and the square buttons beside the map. Found by their art, once; each is then made
-- flat, its icon greyed in the theme's text colour.
local SIGNS = { "redbutton-expand", "questcollapse-hide", "common-dropdown", "squarebutton" }

local function artOf(region)
    local name = region.GetAtlas and region:GetAtlas()
    if UI.Secret(name) or type(name) ~= "string" then name = region.GetTexture and region:GetTexture() end
    if UI.Secret(name) then return "" end
    return type(name) == "string" and name:lower() or ""
end

-- the buttons whose art (their normal texture, or a texture the game drew on them) is one of SIGNS
local function findButtons(frame, depth, out, seen)
    if frame == _G.WorldMapFrame.NavBar then return out end -- the path has a look of its own
    for _, child in ipairs({ frame:GetChildren() }) do
        if not (child.IsForbidden and child:IsForbidden()) then
            if child.GetObjectType and child:GetObjectType() == "Button" and not seen[child] then
                local arts = {}
                local norm = child.GetNormalTexture and child:GetNormalTexture()
                if norm then arts[#arts + 1] = norm end
                for _, region in ipairs({ child:GetRegions() }) do
                    if region.GetObjectType and region:GetObjectType() == "Texture" then arts[#arts + 1] = region end
                end
                for _, art in ipairs(arts) do
                    local name = artOf(art)
                    local matched = false
                    for _, sign in ipairs(SIGNS) do
                        if name:find(sign, 1, true) then
                            seen[child] = true
                            out[#out + 1] = { button = child, sign = sign }
                            matched = true
                            break
                        end
                    end
                    if matched then break end
                end
            end
            if depth > 0 then findButtons(child, depth - 1, out, seen) end
        end
    end
    return out
end

local function corners(map)
    local state = made[map]
    if not state then
        state = { found = findButtons(map, 3, {}, {}) }
        made[map] = state
    end
    for _, item in ipairs(state and state.found or {}) do
        local b = item.button
        if item.sign == "redbutton-expand" then
            -- a red square with an arrow: flat, with a plus in the theme's text colour
            flat(b, STYLE.panel, nil, nil, STYLE.trim, 0.55)
            local sign = made[b] or UI.Font(b, 14, "CENTER")
            made[b] = sign
            sign:ClearAllPoints()
            sign:SetPoint("CENTER", b, "CENTER", 0, 0)
            sign:SetText("+")
            UI.Color(sign, STYLE.text)
        else
            flat(b, STYLE.panel, nil, nil, STYLE.trim, 0.55, true)
        end
    end
end

local hooked, pending

-- at once after the game has rebuilt its list, so its own rows are never seen
local function hookList()
    if hooked or not _G.QuestLogQuests_Update then return end
    hooked = true
    hooksecurefunc("QuestLogQuests_Update", function()
        zoneHeadings()
        questRows()
        -- once more after the other addons hooked here have written on the rows
        if not pending then
            pending = true
            C_Timer.After(0, function()
                pending = nil
                questRows()
            end)
        end
    end)
end

local function dress(map)
    -- the common dressing has the map's frame; this adds what sits in it
    if not map or not map:IsShown() then return end
    bar(map)
    corners(map)
    local log = _G.QuestMapFrame
    if log and log:IsShown() then
        logPage(log)
        Skin.Walk(log, {
            ink = true,
            hide = { "questlog-main-background", "questlog-frame", "questbg" },
        }, 1)
        questPage(log.QuestsFrame and log.QuestsFrame.DetailsFrame)
        hookList()
        zoneHeadings()
        questRows()
        listBar()
    end
end

UI.Module("skinworld", function()
    UI.Skin.Frame("WorldMapFrame", dress)
end)
