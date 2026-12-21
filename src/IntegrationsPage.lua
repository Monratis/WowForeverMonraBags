-- MonraBagSystem: the "Integrations" page under the addon's settings (Esc > Options > AddOns > Monra Bag System).
-- It lists the addons this one works with, what each adds, whether it is active right now, and a link to its
-- download page. The game cannot open a browser, so a link opens a box with the address ready to copy.
local _, ns = ...

local L = ns.L

local CURSE = "https://www.curseforge.com/wow/addons/"
local ROW_H, HEADER_H = 26, 24
local GREEN, YELLOW, GREY = "|cff59d973", "|cffffd24d", "|cff9d9d9d"

local function Loaded(folder)
    return function()
        local isLoaded = C_AddOns and C_AddOns.IsAddOnLoaded
        if not isLoaded then return false end
        local ok, loaded = pcall(isLoaded, folder)
        return ok and loaded == true
    end
end

local function Companion(has)
    return function()
        return ns.Companions ~= nil and has(ns.Companions) == true
    end
end

-- Grouped by what they add. folder = the addon's folder name (to tell "installed but turned off" from "missing"),
-- active = whether the link works right now.
local GROUPS = {
    { header = "int_hdr_companions", icon = "Interface\\GossipFrame\\AvailableQuestIcon", entries = {
        { name = "Monra - Quest Buddy", folder = "QuestTrackerPro", feature = "int_feat_qtp",
            active = Companion(function(c) return c.HasQTP() end), url = CURSE .. "qtp" },
        { name = "Monra - Who Won That", folder = "WhoWonThat", feature = "int_feat_wwt", icon = "Interface\\Icons\\INV_Misc_Dice_02",
            active = Companion(function(c) return c.HasWWT() end), url = CURSE .. "who-won-that" },
    } },
    { header = "int_hdr_items", icon = "Interface\\Icons\\INV_Chest_Plate06", entries = {
        { name = "Pawn", folder = "Pawn", feature = "int_feat_pawn",
            active = function() return type(_G.PawnRegisterThirdPartyBag) == "function" end, url = CURSE .. "pawn" },
        { name = "GearQuest Forever", folder = "GearQuestForever", feature = "int_feat_pawn",
            active = function() return type(_G.GearQuest) == "table" and type(_G.GearQuest.Data) == "table" end,
            url = CURSE .. "gearquest-forever" },
    } },
    { header = "int_hdr_others", feature = "int_feat_swap", icon = "Interface\\Icons\\INV_Misc_Gear_01", entries = {
        { name = "EllesmereUI", folder = "EllesmereUI", active = Loaded("EllesmereUI"), url = CURSE .. "ellesmereui" },
        { name = "ElvUI", folder = "ElvUI", active = Loaded("ElvUI"), url = "https://tukui.org/elvui" },
        { name = "Scrap", folder = "Scrap", active = Loaded("Scrap"), url = CURSE .. "scrap" },
        { name = "Baganator", folder = "Baganator", active = Loaded("Baganator"), url = CURSE .. "baganator" },
        { name = "Bagnon", folder = "Bagnon", active = Loaded("Bagnon"), url = CURSE .. "bagnon" },
    } },
}

-- "active", "off" (installed but not loaded) or "missing".
local function Status(entry)
    local ok, active = pcall(entry.active)
    if ok and active then return "active" end
    local getInfo = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
    if getInfo then
        local found, name, _, _, _, reason = pcall(getInfo, entry.folder)
        if found and type(name) == "string" and reason ~= "MISSING" then return "off" end
    end
    return "missing"
end

local STATUS_TEXT = {
    active = function() return GREEN .. L("int_active") .. "|r" end,
    off = function() return YELLOW .. L("int_off") .. "|r" end,
    missing = function() return GREY .. L("int_missing") .. "|r" end,
}

-- The addon's own icon when it is installed, otherwise the entry's or the group's.
local function IconOf(entry, fallback)
    local getMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if getMeta then
        local ok, icon = pcall(getMeta, entry.folder, "IconTexture")
        if ok and type(icon) == "string" and icon ~= "" then return icon end
    end
    return entry.icon or fallback
end

local function LinkLabel(url)
    if url:find("curseforge.com", 1, true) then return "CurseForge" end
    return url:match("^%a+://([^/]+)") or url
end

local function MakeRow(page, entry, group, y, stripe)
    local row = CreateFrame("Frame", nil, page)
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", page, "TOPLEFT", 12, -y)
    row:SetPoint("TOPRIGHT", page, "TOPRIGHT", -12, -y)
    if stripe then
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(1, 1, 1, 0.04)
    end
    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("LEFT", 4, 0)
    icon:SetTexture(IconOf(entry, group.icon))
    local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    name:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    name:SetWidth(150)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    name:SetText(entry.name)
    local link = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    link:SetSize(96, 20)
    link:SetPoint("RIGHT", -2, 0)
    link:SetText(LinkLabel(entry.url))
    link:SetScript("OnClick", function() ns.Setup.ShowLink(entry.name, entry.url) end)
    local status = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("RIGHT", link, "LEFT", -10, 0)
    status:SetWidth(120)
    status:SetJustifyH("RIGHT")
    local feature = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    feature:SetPoint("LEFT", name, "RIGHT", 8, 0)
    feature:SetPoint("RIGHT", status, "LEFT", -8, 0)
    feature:SetJustifyH("LEFT")
    feature:SetWordWrap(false)
    local featureId = entry.feature or group.feature
    feature:SetText(featureId and L(featureId) or "")
    row.Refresh = function() status:SetText(STATUS_TEXT[Status(entry)]()) end
    return row
end

local function BuildPage()
    local page = CreateFrame("Frame")
    local title = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightHuge")
    title:SetPoint("TOPLEFT", 12, -14)
    title:SetText(L("int_title"))
    local intro = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    intro:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    intro:SetPoint("RIGHT", page, "RIGHT", -12, 0)
    intro:SetJustifyH("LEFT")
    intro:SetText(L("int_intro"))
    local rows = {}
    local y = 76
    for _, group in ipairs(GROUPS) do
        local header = page:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        header:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -(y + 6))
        header:SetText(L(group.header))
        y = y + HEADER_H
        for i, entry in ipairs(group.entries) do
            rows[#rows + 1] = MakeRow(page, entry, group, y, i % 2 == 1)
            y = y + ROW_H
        end
        y = y + 6
    end
    -- Duplicate features: only the count here; the button opens the shared "who does what" window.
    local conflictsHeader = page:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    conflictsHeader:SetPoint("TOPLEFT", page, "TOPLEFT", 14, -(y + 6))
    conflictsHeader:SetText(L("int_conf_title"))
    local choose = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    choose:SetSize(190, 20)
    choose:SetPoint("TOPRIGHT", page, "TOPRIGHT", -14, -(y + 2))
    choose:SetText(L("int_conf_btn"))
    choose:SetScript("OnClick", function()
        if ns.Conflicts and ns.Conflicts.OpenCenter then ns.Conflicts.OpenCenter() end
    end)
    y = y + HEADER_H
    local conflicts = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    conflicts:SetPoint("TOPLEFT", page, "TOPLEFT", 18, -y)
    conflicts:SetPoint("RIGHT", page, "RIGHT", -14, 0)
    conflicts:SetJustifyH("LEFT")
    -- Statuses are read each time the page opens: an addon may have been turned on or off since.
    page:SetScript("OnShow", function()
        for _, row in ipairs(rows) do row.Refresh() end
        local ok, entries = pcall(ns.Conflicts.Entries)
        local count = ok and type(entries) == "table" and #entries or 0
        conflicts:SetText(count > 0 and L("int_conf_n", count) or (GREY .. L("conf_none") .. "|r"))
    end)
    page:Hide()
    return page
end

-- Adds the page under the addon's settings category (Panel.lua calls this while building the panel).
function ns.RegisterIntegrationsPage(category)
    local Settings = _G.Settings
    if not (Settings and Settings.RegisterCanvasLayoutSubcategory) then return end
    Settings.RegisterCanvasLayoutSubcategory(category, BuildPage(), L("int_title"))
end
