-- The large group finder's messages: the two the player sends (asking to join, inviting), their own wording saved in
-- Monra UI's settings, and the small page to change them.
local UI = MonraUI.UI
local F, Art = UI.Finder, UI.FinderArt
if not F then return end
local T = UI.FinderText

local KINDS = {
    ask = { setting = "finderAsk", title = "Asking to join",
        default = "Hey, {class} level {level} here, invite me for {dungeon}? Role: {role}" },
    invite = { setting = "finderInvite", title = "Inviting a player",
        default = "Hey, join our group for {dungeon} as {role}?" },
}
local LONGEST = 255 -- the game's limit for one message, in bytes

-- one line, short enough to be sent, never cut in the middle of a letter
function F.fit(text)
    text = text:gsub("%s*[\r\n]+%s*", " ")
    if #text <= LONGEST then return text end
    local n = LONGEST
    while n > 0 and (text:byte(n + 1) or 0) >= 128 and (text:byte(n + 1) or 0) < 192 do n = n - 1 end
    return text:sub(1, n)
end

local function template(kind)
    local own = UI.DB()[KINDS[kind].setting]
    return type(own) == "string" and own ~= "" and own or KINDS[kind].default
end

local function filled(text, dungeon, name, role)
    -- what goes to other players is English or the player's own words, never the client's language
    local _, token = UnitClass("player")
    local level = UnitLevel("player")
    local class = not UI.Secret(token) and token and token:sub(1, 1) .. token:sub(2):lower() or ""
    local words = {
        class = class,
        level = not UI.Secret(level) and tostring(level or "") or "",
        dungeon = dungeon, name = name, role = role,
    }
    return F.fit((text:gsub("{(%a+)}", words)))
end

function F.fill(kind, dungeon, name, role)
    return filled(template(kind), dungeon, name, role)
end

-- What players write when they ask for a place or turn one down, in all the game's languages at once (anybody may
-- write any of them) and in Polish. words: whole words; parts: anywhere in the line (Chinese and Korean put no spaces
-- between words); bare: the whole line.
F.TALK = {
    bare = { "no", "nope", "nah", "nein", "non", "não", "nao", "нет", "не", "nie", "아니", "아니요", "ㄴㄴ", "不", "不了" },
    refused = {
        words = { "no thanks", "no thank you", "no thx", "no ty", "nvm", "never mind", "nevermind", "not interested",
            "nein danke", "kein interesse", "doch nicht", "non merci", "pas intéressé", "laisse tomber", "no gracias",
            "no me interesa", "olvídalo", "no grazie", "non importa", "não obrigado", "não obrigada",
            "nao obrigado", "deixa pra lá", "нет спасибо", "не надо", "передумал", "передумала", "nie dzięki",
            "nie dzieki", "nie trzeba" },
        parts = { "不用了", "不去", "算了", "괜찮습니다", "괜찮아요", "안 갈", "안갈" },
    },
    apology = { -- a refusal, unless the same line asks for a place
        words = { "sorry", "pass", "full", "cant", "can t", "leider", "voll", "désolé", "desole", "complet",
            "perdón", "lo siento", "lleno", "scusa", "pieno", "desculpa", "cheio", "извини", "извините", "сорри",
            "фулл", "sorki", "przepraszam", "pełne" },
        parts = { "抱歉", "不好意思", "满了", "滿了", "죄송", "미안" },
    },
    tank = {
        words = { "tank", "tanking", "танк", "танком", "tanque" },
        parts = { "坦", "탱" },
    },
    heal = {
        words = { "heal", "heals", "healer", "heiler", "heilen", "soin", "soins", "soigneur", "sanador", "sanar",
            "cura", "curar", "curo", "curatore", "guaritore", "curandeiro", "хил", "хила", "хилом", "лекарь",
            "leczę", "lecze" },
        parts = { "治疗", "治療", "奶", "힐" },
    },
    damage = {
        words = { "dps", "dmg", "dd", "damage", "schaden", "dégâts", "degats", "daño", "danni", "dano", "дд",
            "дамаг", "урон" },
        parts = { "输出", "輸出", "伤害", "傷害", "딜" },
    },
    asking = {
        words = { "inv", "invite", "invit", "invme", "join", "lfg", "room", "spot", "pick me", "lvl", "level", "123",
            "+", "+1", "++", "einladen", "lad", "lade", "nimm", "stufe", "invite moi", "invitez", "une place", "niveau",
            "rejoindre", "invita", "invitame", "invítame", "me apunto", "nivel", "sitio", "invitami", "posto",
            "livello", "convida", "convite", "vaga", "nível", "инв", "инвайт", "пригласи", "возьми", "возьмите",
            "кинь", "лвл", "dawaj", "zapros", "zaproś", "chętnie", "chetnie", "warrior", "warr", "paladin",
            "pally", "hunter", "rogue", "priest", "shaman", "mage", "warlock", "lock", "druid" },
        parts = { "组我", "組我", "邀请", "邀請", "进组", "進組", "求组", "求組", "带我", "帶我", "密我",
            "초대", "저요", "렙", "레벨", "级", "級" },
    },
}

-- a box for words on ink; Escape and Enter leave it
function F.editBox(parent, width, height, color)
    local box = CreateFrame("EditBox", nil, parent)
    box.monraField = true -- the pad keyboard may fill it
    box:SetSize(width, height)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetMaxBytes(LONGEST + 1)
    Art.face(box, 12, Art.BODY, color)
    box:SetJustifyH("LEFT")
    local back = Art.piece(box, "BACKGROUND", 0, nil, 0, 0, 0, 0.45)
    back:SetPoint("TOPLEFT", -4, 3)
    back:SetPoint("BOTTOMRIGHT", 4, -3)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    return box
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

local page, words

-- the languages that can be picked over the game's own (Chinese and Korean need their own client's letters: those
-- come with the game's language alone)
local LANGUAGES = { "enUS", "plPL", "deDE", "frFR", "esES", "itIT", "ptBR", "ruRU", "trTR" }
local NAMES = { enUS = "English", plPL = "Polski", deDE = "Deutsch", frFR = "Fran\195\167ais", esES = "Espa\195\177ol",
    itIT = "Italiano", ptBR = "Portugu\195\170s", ruRU = "\208\160\209\131\209\129\209\129\208\186\208\184\208\185",
    trTR = "T\195\188rk\195\167e" }

local function nextLanguage()
    local db = UI.DB()
    local at = 0
    for i, code in ipairs(LANGUAGES) do
        if code == db.finderLanguage then at = i end
    end
    db.finderLanguage = LANGUAGES[at + 1] -- past the last: the game's own again
end

local function preview(part)
    part.preview:SetText(filled(part.box:GetText(), "Deadmines", "Thornwick", "Healer"))
end

local function build(window)
    page = CreateFrame("Frame", nil, window)
    page:SetSize(520, 396)
    page:SetPoint("CENTER")
    page:SetFrameLevel(window:GetFrameLevel() + 20)
    page:EnableMouse(true)
    page:Hide()
    -- solid under the paint: the list behind must not show through
    local solid = Art.piece(page, "BACKGROUND", -8, nil, 0.07, 0.06, 0.05, 1)
    solid:SetPoint("TOPLEFT", 8, -8)
    solid:SetPoint("BOTTOMRIGHT", -8, 8)
    local canvas = Art.piece(page, "BACKGROUND", -7, "canvas.tga")
    canvas:SetAllPoints()
    local title = F.stroke(page, 28, 30, 240, "")
    local hint = F.words(page, 11, Art.BODY, Art.MUTED)
    hint:SetPoint("TOPLEFT", 30, -54)
    hint:SetWidth(460)

    page.parts = {}
    for i, kind in ipairs({ "ask", "invite" }) do
        local top = 78 + (i - 1) * 136
        local head = F.words(page, 14, Art.HEADLINE, Art.GOLD)
        head:SetPoint("TOPLEFT", 30, -top)
        local part = { kind = kind, head = head }
        part.box = F.editBox(page, 460, 48, Art.CREAM)
        part.box:SetPoint("TOPLEFT", 30, -top - 24)
        part.preview = F.words(page, 11, Art.BODY, F.PINK)
        part.preview:SetPoint("TOPLEFT", 30, -top - 82)
        part.preview:SetWidth(460)
        part.preview:SetWordWrap(true)
        part.box:SetScript("OnTextChanged", function() preview(part) end)
        page.parts[i] = part
    end

    local language = F.push(page, 160, 24, false, function()
        nextLanguage()
        words()
        F.refresh()
    end)
    language:SetPoint("TOPRIGHT", -44, -14)

    local function load(defaults)
        for _, part in ipairs(page.parts) do
            part.box:SetText(defaults and KINDS[part.kind].default or template(part.kind))
            part.box:ClearFocus()
            preview(part)
        end
    end
    local save = F.push(page, 120, 30, true, function()
        local db = UI.DB()
        for _, part in ipairs(page.parts) do
            local kind, text = KINDS[part.kind], F.fit(part.box:GetText())
            db[kind.setting] = text ~= "" and text ~= kind.default and text or nil
        end
        page:Hide()
        F.refresh()
    end)
    save:SetPoint("BOTTOMRIGHT", -28, 22)

    local cancel = F.push(page, 100, 30, false, function() page:Hide() end)
    cancel:SetPoint("RIGHT", save, "LEFT", -10, 0)

    -- its own way out: Escape, B and the cross close this page, the finder stays
    local cross = F.push(page, 24, 24, false, function() page:Hide() end)
    cross:SetPoint("TOPRIGHT", -12, -14)
    F.set(cross, "\195\151", true)
    cross.padSkip = true
    UI.EscapeCloses(page, function() page:Hide() end)
    F.closeMessages = function()
        if not page:IsShown() then return false end
        page:Hide()
        return true
    end

    local reset = F.push(page, 100, 30, false, function() load(true) end)
    reset:SetPoint("BOTTOMLEFT", 28, 22)
    local open = F.push(window, 76, 22, false, function() page:SetShown(not page:IsShown()) end)
    open:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 74, 14)

    function words()
        title:SetText(T("Your messages"))
        hint:SetText(T("{class}  {level}  {dungeon}  {role}  {name}  are filled in when the message is sent."))
        for _, part in ipairs(page.parts) do part.head:SetText(T(KINDS[part.kind].title)) end
        local code = UI.DB().finderLanguage
        F.set(language, T("Language") .. ": " .. (code and NAMES[code] or "Auto"), true)
        F.set(save, T("Save"), true)
        F.set(cancel, T("Cancel"), true)
        F.set(reset, T("Default"), true)
        F.set(open, T("Messages"), true)
    end
    page:SetScript("OnShow", function()
        words()
        load(false)
    end)
    words()
end

local function show()
    if page then page:Hide() end
end

table.insert(F.parts, { build = build, show = show, refresh = function() words() end })
