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
    while #list > most do table.remove(list, 1) end
end

local replaying

-- the combat log is the game's own and too busy to keep
local function skipped(frame)
    return frame == _G.ChatFrame2 or frame.isTemporary
end

function Chat.Watch(frame)
    if skipped(frame) then return end
    local name = frame:GetName()
    local db = store()
    if Chat.Settings().history and db.lines[name] then
        replaying = true
        local old = db.lines[name]
        -- above what the game has already written this session
        for i = #old, 1, -1 do
            local line = old[i]
            if frame.BackFillMessage then frame:BackFillMessage(line[1], line[2], line[3], line[4]) end
        end
        replaying = false
    end
    hooksecurefunc(frame, "AddMessage", function(_, text, r, g, b)
        if replaying or not Chat.Settings().history or text == nil or UI.Secret(text) then return end
        local lines = store().lines
        lines[name] = lines[name] or {}
        keep(lines[name], { Chat.Rewrite and Chat.Rewrite(text) or text, r, g, b }, Chat.Settings().keep)
    end)

    local box = _G[name .. "EditBox"]
    if not box then return end
    for _, line in ipairs(db.typed) do box:AddHistoryLine(line) end
    hooksecurefunc(box, "AddHistoryLine", function(_, line)
        if replaying or type(line) ~= "string" or UI.Secret(line) then return end
        local command = line:match("^(/%S+)")
        if command and IsSecureCmd and IsSecureCmd(command) then return end
        local typed = store().typed
        if typed[#typed] ~= line then keep(typed, line, TYPED) end
    end)
end

function Chat.ForgetHistory()
    MonraUIChatDB = nil
end
