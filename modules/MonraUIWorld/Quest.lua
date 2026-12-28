-- New look: Quest, what the common dressing (MonraUI/Skin.lua) does not reach.
-- The quest panels of the game's QuestFrame: greeting, detail, progress and reward. Only the art changes; the buttons,
-- the item rows and their clicks stay the game's. Our pieces are kept in `made`, never written on the game's frames.
local UI = MonraUI.UI
local STYLE = UI.STYLE
local Talk = UI.Talk

local made = setmetatable({}, { __mode = "k" }) -- game region/frame -> what we made for it

local PANELS = { "QuestFrameGreetingPanel", "QuestFrameDetailPanel", "QuestFrameProgressPanel", "QuestFrameRewardPanel" }
-- the parchment and stone pieces each panel carries (the game sets them again on every show: cleared each look)
local MATERIAL = { "Bg", "MaterialTopLeft", "MaterialTopRight", "MaterialBotLeft", "MaterialBotRight", "SealMaterialBG" }
-- the NPC's picture frame: stone round the model and the text under it
local MODEL_ART = { "Border", "ModelBackground", "ModelNameDivider", "ModelNameBackground", "TopBarBg", "ShadowOverlay" }

-- what each piece of text is: section headings gold, body text light, labels and small print dim
local HEADINGS = { "QuestProgressTitleText", "QuestProgressRequiredItemsText", "CurrentQuestsText", "AvailableQuestsText",
    "QuestInfoTitleHeader", "QuestInfoDescriptionHeader", "QuestInfoObjectivesHeader", "QuestInfoRewardsFrame.Header",
    "QuestNPCModelNameText" }
local BODY = { "GreetingText", "QuestProgressText", "QuestInfoDescriptionText", "QuestInfoObjectivesText",
    "QuestInfoRewardText", "QuestNPCModelText", "QuestInfoRewardsFrame.ItemChooseText",
    "QuestInfoRewardsFrame.ItemReceiveText", "QuestInfoRewardsFrame.PlayerTitleText",
    "QuestInfoRewardsFrame.QuestSessionBonusReward" }
local DIM = { "QuestProgressRequiredMoneyText", "QuestInfoRequiredMoneyText", "QuestInfoTimerText",
    "QuestInfoSpellObjectiveLearnLabel", "QuestInfoQuestType", "QuestInfoGroupSize", "QuestInfoAnchor",
    "QuestInfoRewardsFrame.XPFrame.ReceiveText" }

-- a global by its name, or a piece of one: "QuestInfoRewardsFrame.Header"
local namedCache = {}
local function named(path)
    local cached = namedCache[path]
    if cached ~= nil then return cached or nil end
    local object = _G
    for key in path:gmatch("[^.]+") do
        if type(object) ~= "table" and type(object) ~= "userdata" then return nil end
        object = object[key]
    end
    if object ~= nil then namedCache[path] = object end
    return object
end

local function clear(region)
    if region and region.SetAlpha and not MonraUI.UI.Skin.Ours[region] then region:SetAlpha(0) end
end

local function ink(path, color)
    local text = named(path)
    if text and text.GetObjectType and text:GetObjectType() == "FontString" then UI.Color(text, color) end
end

-- the game's item rows (reward, turn-in, spell and reputation rows): their stone name frame goes, a stroke of ink
-- stays under the icon and the name; the quality ring and the selection glow are the game's
local function row(button)
    clear(button.NameFrame)
    if made[button] then return end
    made[button] = true
    Talk.ink(button, 4, 3)
end

-- the quests an NPC with several of them lists: each on ink, a gold stroke under the one pointed at
local function choices(frame, depth)
    for _, child in ipairs({ frame:GetChildren() }) do
        if not (child.IsForbidden and child:IsForbidden()) and child.IsShown and child:IsShown() then
            if child.Icon and child.GetObjectType and child:GetObjectType() == "Button" then
                UI.Skin.NoBand(child)
                if not made[child] then
                    made[child] = true
                    Talk.ink(child, 6, 4)
                    Talk.light(child)
                end
            elseif depth > 0 then
                choices(child, depth - 1)
            end
        end
    end
end

-- every item row shown under a panel
local function rows(frame, depth)
    for _, child in ipairs({ frame:GetChildren() }) do
        if not (child.IsForbidden and child:IsForbidden()) and child.IsShown and child:IsShown() then
            if child.NameFrame and child.Icon and child.Name then row(child) end
            if depth > 0 then rows(child, depth - 1) end
        end
    end
end


-- the model of the NPC on the side: a flat square with a thin line, and its text in a flat box
local function model()
    local scene = _G.QuestModelScene
    if not (scene and scene.IsShown and scene:IsShown()) then return end
    for _, key in ipairs(MODEL_ART) do clear(scene[key]) end
    UI.Skin.Plate(scene, STYLE.field, 1, nil, STYLE.border, 1)
    local text = scene.ModelTextFrame
    if text then
        clear(text.TextBackground)
        UI.Skin.Plate(text, STYLE.field, 0.6, nil, STYLE.border, 1)
    end
end

-- the game's ornament between the greeting and the quests: a thin line instead
local function rule()
    local brk = _G.QuestGreetingFrameHorizontalBreak
    if not brk then return end
    clear(brk)
    local line = made[brk]
    if not line and brk.GetParent and brk:GetParent() then
        line = brk:GetParent():CreateTexture(nil, "ARTWORK")
        line:SetPoint("LEFT", brk, "LEFT")
        line:SetPoint("RIGHT", brk, "RIGHT")
        line:SetHeight(1)
        UI.Paint(line, STYLE.trim, 0.5)
        made[brk] = line
    end
    if line then line:SetShown(brk:IsShown() and true or false) end
end

-- the seal of a letter: the wax and its ring are art, the words stay
local function seal()
    local frame = _G.QuestInfoSealFrame
    if not (frame and frame.GetRegions) then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" then clear(region) end
    end
end

local function dress()
    for _, name in ipairs(PANELS) do
        local panel = _G[name]
        if panel then
            for _, key in ipairs(MATERIAL) do clear(panel[key]) end
            if panel:IsShown() then rows(panel, 6) end
        end
    end
    for _, path in ipairs(HEADINGS) do
        ink(path, STYLE.heading)
        local text = named(path)
        if text and text.GetStringWidth then UI.Skin.Heading(text:GetParent(), text) end
    end
    for _, path in ipairs(BODY) do ink(path, STYLE.text) end
    for _, path in ipairs(DIM) do ink(path, STYLE.dim) end
    local greeting = _G.QuestFrameGreetingPanel
    if greeting and greeting:IsShown() then choices(greeting, 4) end
    Talk.head(QuestFrame, UnitExists("questnpc") and "questnpc" or "npc")
    model()
    rule()
    seal()
end

UI.Module("skinworld", function()
    UI.Skin.Frame("QuestFrame", dress)
end)
