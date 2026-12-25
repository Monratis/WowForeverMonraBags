-- Kept over a reload, per character: the last lines of each window and what was typed.
local F = MonraUI
local UI = F.UI
local Chat = UI.Chat

local TYPED = 30

local function store()
    MonraUIChatDB = MonraUIChatDB or {}
    MonraUIChatDB.lines = MonraUIChatDB.lines or {}
    MonraUIChatDB.typed = MonraUIChatDB.typed or {}
    return MonraUIChatDB
end

local function keep(list, value, most)
    list[#list + 1] = value
    if #list > most + 50 then
        local drop = #list - most
        local n = 0
        for i = drop + 1, #list do
            n = n + 1
            list[n] = list[i]
        end
        for i = #list, n + 1, -1 do list[i] = nil end
    end
end

local replaying

-- the combat log is the game's own and too busy to keep
local function skipped(frame)
    return frame == _G.ChatFrame2 or frame.isTemporary
end

function Chat.Watch(frame)
    if skipped(frame) then return end
    local name = frame:GetName()
    if not name then return end
    local db = store()
    if Chat.Settings().history and db.lines[name] then
        replaying = true
        local old = db.lines[name]
        local ok, err = pcall(function()
            -- above what the game has already written this session
            for i = #old, 1, -1 do
                local line = old[i]
                if type(line) == "table" and type(line[1]) == "string" and frame.BackFillMessage then
                    frame:BackFillMessage(line[1], line[2], line[3], line[4])
                end
            end
        end)
        replaying = false
        if not ok then geterrorhandler()(err) end
    end
    hooksecurefunc(frame, "AddMessage", function(_, text, r, g, b)
        if replaying or not Chat.Settings().history or UI.Secret(text) or type(text) ~= "string" then return end
        if UI.Secret(r) or UI.Secret(g) or UI.Secret(b) then return end
        local lines = store().lines
        lines[name] = lines[name] or {}
        local rewritten = Chat.GetRewritten and Chat.GetRewritten(text)
        if rewritten == nil then rewritten = Chat.Rewrite and Chat.Rewrite(text) or text end
        keep(lines[name], { rewritten, r, g, b }, Chat.Settings().keep)
    end)

    local box = _G[name .. "EditBox"]
    if not box then return end
    for _, line in ipairs(db.typed) do box:AddHistoryLine(line) end
    hooksecurefunc(box, "AddHistoryLine", function(_, line)
        if replaying or UI.Secret(line) or type(line) ~= "string" then return end
        local command = line:match("^(/%S+)")
        if command and IsSecureCmd and IsSecureCmd(command) then return end
        local typed = store().typed
        if typed[#typed] ~= line then keep(typed, line, TYPED) end
    end)
end

function Chat.ForgetHistory()
    MonraUIChatDB = nil
end
