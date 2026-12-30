-- A small stand-in client for scenarios of the Monra UI modules (modules/), which the bag simulator does not carry:
-- every part of the game a module does not rely on does nothing.
local M = {}

-- a value that may be indexed and called any way, and keeps what is stored in it. The game's names start with a
-- capital; what a module keeps of its own does not, and reads as nil until the module has set it.
function M.blank(fields)
    return setmetatable(fields or {}, {
        __index = function(t, key)
            if type(key) == "string" and key:find("^%l") then return nil end
            local v = M.blank()
            rawset(t, key, v)
            return v
        end,
        __call = function() end,
    })
end

function M.environment(extra)
    local env = setmetatable({}, { __index = _G })
    for k, v in pairs(extra) do env[k] = v end
    env._G = env
    return env
end

function M.load(path, env) assert(loadfile(path, "t", env))() end

-- Frames, textures and texts that remember what a test asks about. `calls` counts the drawing work by method name,
-- `made` holds every widget.
function M.widgets()
    local calls, made = {}, {}
    local function count(name) calls[name] = (calls[name] or 0) + 1 end
    local function widget()
        local w = M.blank({ scripts = {}, events = {}, shown = true })
        made[#made + 1] = w
        function w:SetScript(name, fn) self.scripts[name] = fn end
        function w:CreateTexture() return widget() end
        function w:CreateLine() return widget() end
        function w:CreateAnimationGroup()
            local group = widget()
            function group:CreateAnimation() return widget() end
            function group:Play() self.playing = true end
            function group:Stop() self.playing = false end
            function group:IsPlaying() return self.playing == true end
            return group
        end
        function w:CreateFontString() return widget() end
        function w:SetShown(shown) self.shown = shown and true or false end
        function w:Show() self.shown = true end
        function w:Hide() self.shown = false end
        function w:IsShown() return self.shown end
        function w:IsVisible() return self.shown end
        function w:GetFrameLevel() return 1 end
        function w:GetScale() return 1 end
        function w:GetWidth() return 100 end
        function w:GetStatusBarTexture() return widget() end
        function w:SetText(value) self.words = value end
        function w:SetFormattedText(format) count("SetFormattedText") self.words = format end
        function w:ClearAllPoints() count("ClearAllPoints") self.point = nil end
        function w:SetPoint(...) count("SetPoint") self.point = { ... } end
        function w:SetSize(width, height) count("SetSize") self.sized = { width, height } end
        function w:SetColorTexture() count("SetColorTexture") end
        function w:RegisterEvent(event) self.events[event] = true end
        function w:RegisterUnitEvent(event) self.events[event] = true end
        function w:UnregisterEvent(event) self.events[event] = nil end
        return w
    end
    return widget, calls, made
end

return M
