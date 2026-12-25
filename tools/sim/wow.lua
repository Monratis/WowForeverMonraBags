-- Fake WoW Forever (16001 / Midnight engine) client for MonraUIBags tests.
local Wow = {}

local function CloneTable(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = CloneTable(v) end
    return out
end

function Wow.new(opts)
    opts = opts or {}
    local client = {
        name          = opts.name or "Monra",
        realm         = opts.realm or "Forever",
        class         = opts.class or "PALADIN",
        level         = opts.level or 80,
        locale        = opts.locale or "enUS",
        money         = opts.money or 1000000, -- 100g
        guildMoney    = opts.guildMoney or 0,
        canGuildRep   = opts.canGuildRepair or false,
        repairCost    = opts.repairCost or 0,
        inGuild       = opts.inGuild or false,
        guildName     = opts.guildName,
        faction       = opts.faction,
        tabard        = opts.tabard,
        atMerchant    = false,
        canMerchantRepair = opts.canMerchantRepair or false,
        atBank        = false,
        bankTabCount  = opts.bankTabCount or 2,
        bagCap        = opts.bagCap or { [0] = 20, [1] = 16, [2] = 16, [3] = 0, [4] = 0, [5] = 12 },
        bagFamily     = opts.bagFamily or { [0] = 0, [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 2048 },
        bagNames      = opts.bagNames or { [0] = "Backpack", [1] = "Bag 1", [2] = "Herb Pouch", [5] = "Reagent Bag" },
        containers    = {},  -- [bagID][slot] = { itemID, itemLink, stackCount, quality, iconFileID, isLocked, hasNoValue, isBound, isRefundable, isQuestItem }
        itemCatalog   = opts.items or {}, -- [itemID] = { name, quality, ilvl, equipLoc, classID, subClassID, sellPrice, icon, expacID, unusable, redNote, bindText }
        equipSets     = opts.equipSets or {}, -- [setID] = { name = "...", icon = ..., items = { itemID1, ... } }
        currencies    = opts.currencies or {},
        cursor        = nil, -- { infoType, itemID, itemLink }
        frames        = {},
        namedFrames   = {},
        chatLog       = {},
        soldLog       = {},
        timers        = {},
        now           = opts.now or 1000,
        inCombat      = false,
        inInstance    = opts.inInstance or false,
        instanceType  = opts.instanceType or "none",
        instanceInfoType = opts.instanceInfoType,
        knownEvents   = {
            ADDON_LOADED = true, PLAYER_LOGIN = true, PLAYER_LOGOUT = true,
            BAG_UPDATE_DELAYED = true, BAG_UPDATE = true, PLAYER_MONEY = true,
            CURRENCY_DISPLAY_UPDATE = true, EQUIPMENT_SETS_CHANGED = true,
            PLAYER_REGEN_ENABLED = true, PLAYER_REGEN_DISABLED = true,
            MERCHANT_SHOW = true, MERCHANT_CLOSED = true,
            BANKFRAME_OPENED = true, BANKFRAME_CLOSED = true, PLAYERBANKSLOTS_CHANGED = true,
            MAIL_SHOW = true, MAIL_CLOSED = true,
            TRADE_SHOW = true, TRADE_CLOSED = true,
            PLAYER_INTERACTION_MANAGER_FRAME_SHOW = true,
            PLAYER_INTERACTION_MANAGER_FRAME_HIDE = true,
            AUCTION_HOUSE_SHOW = true, AUCTION_HOUSE_CLOSED = true,
        },
        settingsCats  = {},
        settingsList  = {},
        settingsSubCats = {},
        hooks         = {},
    }

    -- Seed default item catalog entries if needed
    local function CatalogOf(itemID, link)
        if itemID and client.itemCatalog[itemID] then return client.itemCatalog[itemID] end
        local id = itemID or (link and tonumber(link:match("item:(%d+)")))
        return id and client.itemCatalog[id] or nil
    end

    local function MakeItemLink(itemID, spec)
        spec = spec or {}
        if spec.itemLink then return spec.itemLink end
        local bonusPart = ""
        if spec.bonuses and #spec.bonuses > 0 then
            bonusPart = ":" .. tostring(#spec.bonuses) .. ":" .. table.concat(spec.bonuses, ":")
        else
            bonusPart = ":0"
        end
        local name = spec.name or ("Item #" .. tostring(itemID))
        return string.format("|cffffffff|Hitem:%d:0:0:0:0:0:0:0:%d:0:0:0%s|h[%s]|h|r",
            itemID, client.level, bonusPart, name)
    end

    -- Frame factory
    local function CreateWidget(kind, name, parent, template)
        local f = {
            _kind      = kind,
            _name      = name,
            _parent    = parent,
            _template  = template,
            _id        = 0,
            _shown     = (parent == nil) and true or false,
            _w         = 100,
            _h         = 100,
            _scale     = 1,
            _alpha     = 1,
            _points    = {},
            _scripts   = {},
            _events    = {},
            _children  = {},
            _text      = "",
        }

        if parent and parent._children then parent._children[#parent._children + 1] = f end

        function f:GetObjectType() return self._kind end
        function f:GetName() return self._name end
        function f:SetID(id) self._id = id end
        function f:GetID() return self._id end
        -- as in the game, the new parent lists it among its children
        function f:SetParent(p)
            local old = self._parent
            if old == p then return end
            if old and old._children then
                for i = #old._children, 1, -1 do
                    if old._children[i] == self then table.remove(old._children, i) end
                end
            end
            self._parent = p
            if p and p._children then p._children[#p._children + 1] = self end
        end
        function f:GetParent() return self._parent end
        function f:Show()
            local was = self._shown
            self._shown = true
            if not was and self._scripts.OnShow then self._scripts.OnShow(self) end
        end
        function f:Hide()
            local was = self._shown
            self._shown = false
            if was and self._scripts.OnHide then self._scripts.OnHide(self) end
        end
        function f:SetShown(v) if v then self:Show() else self:Hide() end end
        function f:IsShown() return self._shown == true end
        function f:IsVisible()
            if not self._shown then return false end
            if self._parent and self._parent.IsVisible then return self._parent:IsVisible() end
            return true
        end
        function f:SetSize(w, h) self._w, self._h = w, h end
        function f:SetWidth(w) self._w = w end
        function f:SetHeight(h) self._h = h end
        function f:GetWidth() return self._w end
        function f:GetHeight() return self._h end
        function f:GetSize() return self._w, self._h end
        function f:SetScale(s) self._scale = s end
        function f:GetScale() return self._scale end
        function f:GetEffectiveScale() return self._scale or 1 end
        function f:SetAlpha(a) self._alpha = a end
        function f:GetAlpha() return self._alpha end
        function f:SetPoint(...) self._points[#self._points + 1] = { ... } end
        function f:ClearAllPoints() self._points = {} end
        function f:SetAllPoints(rel) self._allpoints = rel or true end
        function f:SetClipsChildren(on) self._clips = on == true end
        function f:GetPoint(i) local p = self._points[i or 1]; if p then return table.unpack(p) end end
        function f:GetNumPoints() return #self._points end
        function f:GetLeft() return self._left or 100 end
        function f:GetRight() return (self._left or 100) + self._w end
        function f:GetTop() return self._top or 600 end
        function f:GetBottom() return (self._top or 600) - self._h end
        function f:SetFrameStrata(s) self._strata = s end
        function f:SetFrameLevel(l)
            if type(l) ~= "number" or l < 0 or l > 65535 then
                error("bad argument #1 to 'SetFrameLevel' (outside of expected range 0 to 65535 - Usage: self:SetFrameLevel(frameLevel))", 2)
            end
            self._level = l
        end
        function f:GetFrameLevel() return self._level or 1 end
        function f:EnableMouse(v) self._mouse = v end
        function f:IsEnabled() return self._enabled ~= false end
        function f:Raise() self._raised = true end
        function f:SetEnabled(v)
            local was = self._enabled ~= false
            self._enabled = v == true
            local s = self._scripts[self._enabled and "OnEnable" or "OnDisable"]
            if was ~= self._enabled and s then s(self) end
        end
        function f:Enable() self:SetEnabled(true) end
        function f:Disable() self:SetEnabled(false) end
        function f:EnableMouseWheel(v) self._wheel = v end
        function f:EnableKeyboard(v) self._kbd = v end
        function f:SetClampedToScreen(v) self._clamped = v end
        function f:SetMovable(v) self._movable = v end
        function f:SetResizable(v) self._resizable = v end
        function f:SetResizeBounds(minW, minH) self._minW, self._minH = minW, minH end
        function f:RegisterForDrag(...) self._drag = { ... } end
        function f:RegisterForClicks(...) self._clicks = { ... } end
        function f:StartMoving() end
        function f:StartSizing() end
        function f:StopMovingOrSizing() end
        function f:SetScript(ev, fn) self._scripts[ev] = fn end
        function f:GetScript(ev) return self._scripts[ev] end
        function f:HookScript(ev, fn)
            local prev = self._scripts[ev]
            self._scripts[ev] = prev and function(...) prev(...); fn(...) end or fn
        end
        function f:RegisterEvent(ev) self._events[ev] = true end
        function f:SetFrameRef(label, frame) self["_ref_" .. label] = frame end
        function f:SetAttribute(name, value) self._attr = self._attr or {}; self._attr[name] = value end
        function f:GetAttribute(name) return self._attr and self._attr[name] end
        function f:GetChildren() return table.unpack(self._children) end
        function f:GetCenter() if self._x then return self._x, self._y end end
        function f:UnregisterEvent(ev) self._events[ev] = nil end
        function f:CreateTexture(tname, layer)
            local t = CreateWidget("Texture", tname, self)
            t._layer = layer
            return t
        end
        function f:CreateFontString(fname, layer, inherits)
            local t = CreateWidget("FontString", fname, self)
            t._layer = layer
            t._isFontString = true
            t._fontObject = inherits -- a font template (GameFontNormal...) sets the font, as in the game
            return t
        end
        function f:SetBlendMode(mode) self._blend = mode end
        function f:CreateAnimationGroup()
            local g = { _playing = false }
            function g:SetLooping(l) self._looping = l end
            function g:CreateAnimation()
                local a = {}
                function a:SetFromAlpha() end
                function a:SetToAlpha() end
                function a:SetDuration() end
                function a:SetSmoothing() end
                function a:SetOrder() end
                return a
            end
            function g:Play() self._playing = true end
            function g:Stop() self._playing = false end
            function g:IsPlaying() return self._playing end
            return g
        end
        function f:SetTexture(tex) self._texture = tex end
        function f:GetTexture() return self._texture end
        function f:SetColorTexture(r, g, b, a) self._color = { r, g, b, a } end
        function f:SetVertexColor(r, g, b, a) self._vcolor = { r, g, b, a } end
        function f:SetTextColor(r, g, b, a) self._tcolor = { r, g, b, a } end
        function f:SetShadowColor(r, g, b, a) self._shadowColor = { r, g, b, a } end
        function f:SetShadowOffset(x, y) self._shadowOffset = { x, y } end
        function f:SetTexCoord(...) self._texcoord = { ... } end
        function f:SetAtlas(name) self._atlas = name end
        function f:SetClampRectInsets(l, r, t, b) self._clampInsets = { l, r, t, b } end
        function f:SetHorizTile(v) self._htile = v == true end
        function f:SetVertTile(v) self._vtile = v == true end
        function f:SetGradient(orient, minColor, maxColor) self._gradient = { orient, minColor, maxColor } end
        function f:SetDesaturated(d) self._desat = d == true end
        function f:SetText(txt)
            if self._isFontString and not self._font and not self._fontObject then
                error("FontString:SetText(): Font not set", 2)
            end
            self._text = tostring(txt or "")
        end
        function f:GetText() return self._text end
        function f:SetFontObject(fo) self._fontObject = fo end
        function f:SetFont(path, sz, flags)
            if type(path) ~= "string" then
                error("bad argument #1 to 'SetFont' (Usage: local success = self:SetFont(fontFile, fontHeight [, flags]))", 2)
            end
            self._font = { path, sz, flags }
        end
        function f:SetJustifyH(j) self._justifyH = j end
        function f:SetJustifyV(j) self._justifyV = j end
        function f:SetWordWrap(w) self._wrap = w end
        function f:GetStringWidth() return #self._text * 7 end
        function f:GetStringHeight() return select(2, self._text:gsub("\n", "")) * 14 + 14 end
        function f:SetToplevel(v) self._toplevel = v end
        function f:SetAutoFocus(a) self._autofocus = a end
        function f:SetMultiLine(v) self._multiLine = v end
        function f:SetFocus() self._focus = true end
        function f:HighlightText() self._highlighted = true end
        function f:HasFocus() return self._focus == true end
        function f:ClearFocus() self._focus = false end
        function f:SetScrollChild(c) self._scrollChild = c end
        function f:SetVerticalScroll(v) self._vscroll = v end
        function f:GetVerticalScroll() return self._vscroll or 0 end
        function f:GetNormalTexture() return self._normalTex end
        function f:GetPushedTexture() return self._pushedTex end
        function f:GetHighlightTexture() return self._hlTex end

        if template == "ContainerFrameItemButtonTemplate" then
            f.icon = f:CreateTexture(nil, "ARTWORK")
            f.NormalTexture = f:CreateTexture(nil, "BORDER")
            f.Cooldown = CreateWidget("Cooldown", nil, f)
            f.UpgradeIcon = f:CreateTexture(nil, "OVERLAY")
            function f:IsProtected() return true end
        elseif kind == "GameTooltip" then
            f._lines = {}
            function f:ClearLines() self._lines = {} end
            function f:SetOwner(o, a) self._owner = o; self._anchor = a end
            function f:GetOwner() return self._owner end
            function f:AddLine(txt, r, g, b) self._lines[#self._lines + 1] = { leftText = txt, r = r, g = g, b = b } end
            function f:NumLines() return #self._lines end
            function f:SetBagItem(bag, slot)
                self:ClearLines()
                local item = client.containers[bag] and client.containers[bag][slot]
                if item then
                    local cat = CatalogOf(item.itemID, item.itemLink)
                    self:AddLine(cat and cat.name or "Item", 1, 1, 1)
                    if cat and cat.bindText and not item.isBound then
                        self:AddLine(cat.bindText, 1, 1, 1)
                    end
                    if cat and cat.unusable then
                        self:AddLine("Requires Level 90", 1, 0.1, 0.1)
                    end
                    if cat and cat.redNote then
                        self:AddLine(cat.redNote, 1, 0.1, 0.1)
                    end
                end
            end
            function f:SetHyperlink(link)
                self:ClearLines()
                local cat = CatalogOf(nil, link)
                self:AddLine(cat and cat.name or "Item", 1, 1, 1)
                if cat and cat.unusable then
                    self:AddLine("Requires Level 90", 1, 0.1, 0.1)
                end
            end
            function f:GetItem()
                local line = self._lines[1]
                return line and line.leftText, self._link
            end
        end

        client.frames[#client.frames + 1] = f
        if name then client.namedFrames[name] = f end
        return f
    end

    local UIParent = CreateWidget("Frame", "UIParent", nil)
    UIParent:SetSize(1920, 1080)
    UIParent:Show()
    local WorldFrame = CreateWidget("Frame", "WorldFrame", nil)
    local BankFrame = CreateWidget("Frame", "BankFrame", UIParent)
    local GameTooltip = CreateWidget("GameTooltip", "GameTooltip", UIParent)
    local ContainerFrameCombinedBags = CreateWidget("Frame", "ContainerFrameCombinedBags", UIParent)

    -- Shared sandbox globals
    local env = {}
    setmetatable(env, { __index = _G })

    env._G = env
    env.UIParent = UIParent
    env.WorldFrame = WorldFrame
    env.BankFrame = BankFrame
    env.GameTooltip = GameTooltip
    env.ContainerFrameCombinedBags = ContainerFrameCombinedBags
    env.UISpecialFrames = {}
    env.SlashCmdList = {}
    env.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
    env.LE_EXPANSION_WAR_WITHIN = 10
    env.ITEM_BIND_ON_EQUIP = "Binds when equipped"
    env.ITEM_MIN_LEVEL = "Requires Level %d"
    env.ITEM_BIND_ON_PICKUP = "Binds when picked up"
    env.ITEM_CONJURED = "Conjured Item"
    env.ITEM_BIND_ON_USE = "Binds when used"
    env.ITEM_ACCOUNTBOUND = "Warbound"
    env.ITEM_ACCOUNTBOUND_UNTIL_EQUIP = "Warbound until equipped"
    env.CLOSE = "Close"

    if opts.toc then
        env.C_AddOns = {
            GetAddOnMetadata = function(_, k) return opts.toc[k] end,
            IsAddOnLoaded = function(n) return n == "MonraUIBags" or (opts.loadedAddOns and opts.loadedAddOns[n]) or false end,
        }
    else
        env.C_AddOns = {
            GetAddOnMetadata = function(_, k)
                if k == "Interface" then return "16001" end
                if k == "Version" then return "0.1.0" end
            end,
            IsAddOnLoaded = function(n) return n == "MonraUIBags" or (opts.loadedAddOns and opts.loadedAddOns[n]) or false end,
        }
    end

    env.Enum = {
        ItemClass = {
            Consumable = 0, Container = 1, Weapon = 2, Gem = 3, Armor = 4,
            Reagent = 5, Tradegoods = 7, ItemEnhancement = 8, Recipe = 9,
            Questitem = 12, Miscellaneous = 15, Profession = 19,
        },
        BagIndex = {
            Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5, Keyring = -2,
            Characterbanktab = 100,
            CharacterBankTab_1 = 101, CharacterBankTab_2 = 102, CharacterBankTab_3 = 103,
            CharacterBankTab_4 = 104, CharacterBankTab_5 = 105, CharacterBankTab_6 = 106,
            CharacterBankTab_7 = 107, CharacterBankTab_8 = 108, CharacterBankTab_9 = 109,
        },
        BankType = { Character = 1, Account = 2 },
        TooltipDataType = { Item = 1 },
        ItemArmorSubclass = { Totem = 9 },
        PlayerInteractionType = { TradePartner = 1 },
    }

    env.CreateFrame = function(kind, name, parent, template)
        local f = CreateWidget(kind, name, parent, template)
        if name then env[name] = f end
        return f
    end

    env.tinsert = table.insert
    env.ReloadUI = function() client.reloaded = (client.reloaded or 0) + 1 end
    env.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
    env.wipe = function(t)
        if type(t) ~= "table" then return t end
        for k in pairs(t) do t[k] = nil end
        return t
    end

    env.GetLocale = function() return client.locale end
    env.GetBuildInfo = function() return "12.0.1", "16001", "Jan 1 2026", 16001 end
    env.GetTime = function() return client.now end
    env.time = function() return client.now end
    env.TimeUtil = { GetRecentTimeDate = function(_, _, _, hour) return (hour or 0) .. " hours" end }
    env.UnitLevel = function() return client.level end
    env.UnitClass = function() return client.class, client.class, 2 end
    env.UnitName = function() return client.name, client.realm end
    env.GetRealmName = function() return client.realm end
    env.InCombatLockdown = function() return client.inCombat end
    -- override bindings, by the frame that holds them
    client.bindings = {}
    local function bind(owner, key, action)
        client.bindings[owner] = client.bindings[owner] or {}
        client.bindings[owner][key] = action
    end
    env.SetOverrideBinding = function(owner, _, key, action) bind(owner, key, action) end
    env.SetOverrideBindingClick = function(owner, _, key, name, button) bind(owner, key, "CLICK " .. name .. ":" .. (button or "LeftButton")) end
    env.ClearOverrideBindings = function(owner) client.bindings[owner] = nil end
    env.SecureHandlerWrapScript = function() end
    env.IsInInstance = function() return client.inInstance == true, client.instanceType or "none" end
    env.GetInstanceInfo = function()
        local iType = client.instanceInfoType
        if iType == nil then iType = client.instanceType or "none" end
        return client.instanceName or "Instance", iType, 1
    end
    env.C_PlayerInteractionManager = {
        IsInteractingWithNpcOfType = function(t)
            return client.interactionType ~= nil and client.interactionType == t
        end,
    }
    env.IsInGuild = function() return client.inGuild end
    env.GetGuildInfo = function()
        if client.inGuild then return client.guildName or "Guild", "Member", 1 end
    end
    env.UnitFactionGroup = function()
        if client.faction then return client.faction, client.faction end
    end
    -- client.tabard: { backgroundColor = {r, g, b}, borderColor, emblemColor, emblemFileID }
    env.C_GuildInfo = {
        GetGuildTabardInfo = function()
            if client.inGuild then return client.tabard end
        end,
    }
    env.GetMoney = function() return client.money end
    env.GetCursorPosition = function() return client.cursorX or 500, client.cursorY or 500 end
    env.IsMouseButtonDown = function() return client.mouseDown == true end
    env.MouseIsOver = function() return false end
    env.CursorHasItem = function() return client.cursor ~= nil end
    env.GetCursorInfo = function()
        if not client.cursor then return nil end
        return client.cursor.infoType, client.cursor.itemID, client.cursor.itemLink
    end
    env.ClearCursor = function() client.cursor = nil end
    env.hooksecurefunc = function(tblOrName, fnName, hookFn)
        if type(tblOrName) == "string" then
            local orig = env[tblOrName]
            hookFn = fnName
            env[tblOrName] = function(...)
                if orig then orig(...) end
                hookFn(...)
            end
        elseif type(tblOrName) == "table" and tblOrName[fnName] then
            local orig = tblOrName[fnName]
            tblOrName[fnName] = function(...)
                orig(...)
                hookFn(...)
            end
        end
    end
    env.ToggleAllBags = function() end
    env.OpenAllBags = function() end
    env.CloseAllBags = function() end
    env.ToggleBackpack = function() end
    env.ToggleBag = function() end

    env.SetItemButtonTexture = function(btn, tex)
        if btn.icon then btn.icon:SetTexture(tex) end
    end
    env.SetItemButtonCount = function() end
    env.SetItemButtonQuality = function() end
    env.CooldownFrame_Set = function() end

    env.DEFAULT_CHAT_FRAME = {
        AddMessage = function(_, msg)
            client.chatLog[#client.chatLog + 1] = msg
        end,
    }

    env.C_Timer = {
        After = function(delay, fn)
            client.timers[#client.timers + 1] = { at = client.now + delay, fn = fn }
        end,
    }

    env.C_Container = {
        GetContainerNumSlots = function(bag)
            if bag >= 101 and bag <= 109 then
                return (bag - 100 <= client.bankTabCount) and 28 or 0
            end
            return client.bagCap[bag] or 0
        end,
        GetContainerNumFreeSlots = function(bag)
            local cap = env.C_Container.GetContainerNumSlots(bag)
            local used = 0
            if client.containers[bag] then
                for _ in pairs(client.containers[bag]) do used = used + 1 end
            end
            return math.max(0, cap - used), client.bagFamily[bag] or 0
        end,
        GetContainerItemInfo = function(bag, slot)
            return client.containers[bag] and client.containers[bag][slot] or nil
        end,
        GetContainerItemID = function(bag, slot)
            local it = client.containers[bag] and client.containers[bag][slot]
            return it and it.itemID or nil
        end,
        GetContainerItemLink = function(bag, slot)
            local it = client.containers[bag] and client.containers[bag][slot]
            return it and it.itemLink or nil
        end,
        GetContainerItemQuestInfo = function(bag, slot)
            local it = client.containers[bag] and client.containers[bag][slot]
            if it and it.isQuestItem then return { isQuestItem = true } end
            return { isQuestItem = false }
        end,
        -- Real API: needs the isEquipped argument and returns a table (nil when not a purchase).
        GetContainerItemPurchaseInfo = function(bag, slot, isEquipped)
            assert(type(isEquipped) == "boolean", "isEquipped argument is required")
            local it = client.containers[bag] and client.containers[bag][slot]
            if it and it.isRefundable then return { refundSeconds = 3600 } end
            return nil
        end,
        GetContainerItemCooldown = function() return 0, 0, 0 end,
        GetBagName = function(bag) return client.bagNames[bag] end,
        ContainerIDToInventoryID = function(bag) return 30 + bag end,
        UseContainerItem = function(bag, slot)
            local it = client.containers[bag] and client.containers[bag][slot]
            if not it then return end
            if client.atMerchant then
                local cat = CatalogOf(it.itemID, it.itemLink)
                local price = (cat and cat.sellPrice or 10) * (it.stackCount or 1)
                client.money = client.money + price
                client.soldLog[#client.soldLog + 1] = { bag = bag, slot = slot, itemID = it.itemID, price = price }
                client.containers[bag][slot] = nil
            end
        end,
        -- Moves stacks like the game: a bag with a family takes only matching items
        -- (the reagent bag also takes crafting reagents); a refused drop keeps the cursor.
        PickupContainerItem = function(bag, slot)
            local it = client.containers[bag] and client.containers[bag][slot]
            local cur = client.cursor
            if it and not cur then
                client.cursor = { infoType = "item", itemID = it.itemID, itemLink = it.itemLink, fromBag = bag, fromSlot = slot }
                return
            end
            if not cur then return end
            local src = cur.fromBag and client.containers[cur.fromBag] and client.containers[cur.fromBag][cur.fromSlot]
            if not src then
                client.cursor = nil
                return
            end
            local fam = client.bagFamily[bag] or 0
            if fam ~= 0 and not (cur.fromBag == bag) then
                local cat = CatalogOf(src.itemID, nil) or {}
                local itemFam = cat.family or 0
                local ok = (itemFam % (fam * 2)) >= fam or (bag == 5 and (cat.isReagent == true or cat.reagentBagOK == true))
                if not ok then return end
            end
            if not it then
                client.containers[bag] = client.containers[bag] or {}
                client.containers[bag][slot] = src
                client.containers[cur.fromBag][cur.fromSlot] = nil
                client.cursor = nil
            elseif it.itemID == src.itemID then
                local room = 20 - (it.stackCount or 1)
                local moved = math.min(room, src.stackCount or 1)
                it.stackCount = (it.stackCount or 1) + moved
                src.stackCount = (src.stackCount or 1) - moved
                if src.stackCount <= 0 then client.containers[cur.fromBag][cur.fromSlot] = nil end
                client.cursor = src.stackCount > 0 and cur or nil
            end
        end,
        SortBags = function() end,
        SortBank = function() end,
        SetSortBagsRightToLeft = function() end,
        SetInsertItemsLeftToRight = function() end,
    }

    env.C_Item = {
        GetItemSpell = function(itemOrLink)
            local cat = CatalogOf(type(itemOrLink) == "number" and itemOrLink or nil,
                                  type(itemOrLink) == "string" and itemOrLink or nil)
            return cat and cat.useSpell or nil
        end,
        GetItemInfo = function(itemOrLink)
            local cat = CatalogOf(type(itemOrLink) == "number" and itemOrLink or nil,
                                  type(itemOrLink) == "string" and itemOrLink or nil)
            if not cat then return nil end
            local link = MakeItemLink(cat.itemID or 1000, cat)
            return cat.name or "Item", link, cat.quality or 1, cat.ilvl or 1, 1,
                cat.typeName or "", cat.subTypeName or "", 20, cat.equipLoc or "",
                cat.icon or 134400, cat.sellPrice or 10, cat.classID or 15, cat.subClassID or 0,
                cat.bindType or 0, cat.expacID or 10, nil, cat.isReagent == true
        end,
        GetItemFamily = function(itemOrLink)
            local cat = CatalogOf(type(itemOrLink) == "number" and itemOrLink or nil,
                                  type(itemOrLink) == "string" and itemOrLink or nil)
            return cat and cat.family or 0
        end,
        GetItemInfoInstant = function(itemOrLink)
            local cat = CatalogOf(type(itemOrLink) == "number" and itemOrLink or nil,
                                  type(itemOrLink) == "string" and itemOrLink or nil)
            if not cat then return nil end
            return cat.itemID or 1000, cat.typeName or "", cat.subTypeName or "",
                cat.equipLoc or "", cat.icon or 134400, cat.classID or 15, cat.subClassID or 0
        end,
        GetDetailedItemLevelInfo = function(link)
            local cat = CatalogOf(nil, link)
            return cat and cat.ilvl or 1
        end,
        GetItemIconByID = function(id)
            local cat = CatalogOf(id, nil)
            return cat and cat.icon or 134400
        end,
        GetItemQualityColor = function() return 1, 1, 1 end,
        IsDressableItemByID = function() return false end,
    }


    env.C_EquipmentSet = {
        GetEquipmentSetIDs = function()
            local ids = {}
            for id in pairs(client.equipSets) do ids[#ids + 1] = id end
            table.sort(ids)
            return ids
        end,
        GetEquipmentSetInfo = function(id)
            local s = client.equipSets[id]
            if not s then return nil end
            return s.name, s.icon or 132633
        end,
        GetItemIDs = function(id)
            local s = client.equipSets[id]
            return s and s.items or {}
        end,
    }

    env.C_CurrencyInfo = {
        GetBackpackCurrencyInfo = function(idx) return client.currencies[idx] end,
        GetCoinTextureString = function(copper) return tostring(copper) .. "c" end,
    }

    env.C_TooltipInfo = {
        GetBagItem = function(bag, slot)
            local it = client.containers[bag] and client.containers[bag][slot]
            if not it then return nil end
            local cat = CatalogOf(it.itemID, it.itemLink)
            local lines = { { leftText = cat and cat.name or "Item", leftColor = { r = 1, g = 1, b = 1 } } }
            if cat and cat.bindText and not it.isBound then
                lines[#lines + 1] = { leftText = cat.bindText, leftColor = { r = 0.2, g = 1, b = 0.2 } }
            end
            if cat and cat.conjured then
                lines[#lines + 1] = { leftText = env.ITEM_CONJURED, leftColor = { r = 1, g = 1, b = 1 } }
            end
            if cat and cat.unusable then
                lines[#lines + 1] = { leftText = "Requires Level 90", leftColor = { r = 1, g = 0.1, b = 0.1 } }
            end
            if cat and cat.redNote then
                lines[#lines + 1] = { leftText = cat.redNote, leftColor = { r = 1, g = 0.1, b = 0.1 } }
            end
            return { lines = lines }
        end,
        GetHyperlink = function(link)
            local cat = CatalogOf(nil, link)
            local lines = { { leftText = cat and cat.name or "Item", leftColor = { r = 1, g = 1, b = 1 } } }
            if cat and cat.unusable then
                lines[#lines + 1] = { leftText = "Requires Level 90", leftColor = { r = 1, g = 0.1, b = 0.1 } }
            end
            return { lines = lines }
        end,
    }

    env.TooltipDataProcessor = {
        AddTooltipPostCall = function(_, fn)
            client._tooltipPostCall = fn
        end,
    }

    env.CanMerchantRepair = function() return client.canMerchantRepair end
    env.GetRepairAllCost = function() return client.repairCost, client.repairCost > 0 end
    env.CanGuildBankRepair = function() return client.canGuildRep end
    env.GetGuildBankWithdrawMoney = function() return client.guildMoney end
    env.RepairAllItems = function(useGuild)
        if client.repairCost <= 0 then return end
        if useGuild and client.canGuildRep and client.guildMoney > 0 then
            local paid = math.min(client.repairCost, client.guildMoney)
            client.guildMoney = client.guildMoney - paid
            client.repairCost = client.repairCost - paid
        elseif client.money >= client.repairCost then
            client.money = client.money - client.repairCost
            client.repairCost = 0
        end
    end

    env.Settings = {
        VarType = { Boolean = 1, Number = 2, String = 3 },
        RegisterVerticalLayoutCategory = function(name)
            local cat = { _name = name, ID = #client.settingsCats + 1, GetID = function(self) return self.ID end }
            local layout = { AddInitializer = function(_, init) cat._inits = cat._inits or {}; cat._inits[#cat._inits + 1] = init end }
            client.settingsCats[#client.settingsCats + 1] = cat
            return cat, layout
        end,
        RegisterVerticalLayoutSubcategory = function(parent, name)
            local sub = { _name = name, _parent = parent }
            local layout = { AddInitializer = function(_, init) sub._inits = sub._inits or {}; sub._inits[#sub._inits + 1] = init end }
            client.settingsSubCats[#client.settingsSubCats + 1] = sub
            return sub, layout
        end,
        RegisterAddOnCategory = function(cat) cat._registered = true end,
        RegisterProxySetting = function(page, var, vtype, name, def, getFn, setFn)
            local s = { var = var, vtype = vtype, name = name, def = def, get = getFn, set = setFn, page = page }
            client.settingsList[var] = s
            return s
        end,
        CreateCheckbox = function(_, s, tip) s._ui = "checkbox"; s._tip = tip end,
        CreateSlider = function(_, s, _, tip) s._ui = "slider"; s._tip = tip end,
        CreateDropdown = function(_, s, optsFn, tip) s._ui = "dropdown"; s._opts = optsFn; s._tip = tip end,
        CreateSliderOptions = function(mn, mx, st) return { min = mn, max = mx, step = st, SetLabelFormatter = function() end } end,
        CreateControlTextContainer = function()
            local d = {}
            return { Add = function(_, v, l) d[#d + 1] = { value = v, label = l } end, GetData = function() return d end }
        end,
        OpenToCategory = function(id) client.lastOpenedSettingsID = id end,
    }
    env.CreateSettingsListSectionHeaderInitializer = function(t) return { kind = "header", text = t } end
    env.CreateSettingsButtonInitializer = function(name, text, fn, tip) return { kind = "button", name = name, text = text, fn = fn, tip = tip } end

    env.CloseBankFrame = function()
        if client.atBank then
            client.atBank = false
            client.fire("BANKFRAME_CLOSED")
        end
    end

    -- SavedVariables pre-seeding
    if opts.accountDB then env.MonraBagSystemDB = CloneTable(opts.accountDB) end
    if opts.charDB then env.MonraBagSystemCharDB = CloneTable(opts.charDB) end

    client.env = env
    client.ns = {}

    function client.fire(ev, ...)
        for _, f in ipairs(client.frames) do
            if f._events and f._events[ev] and f._scripts and f._scripts.OnEvent then
                f._scripts.OnEvent(f, ev, ...)
            end
        end
    end

    function client.advance(dt)
        client.now = client.now + (dt or 0)
        local i = 1
        while i <= #client.timers do
            local t = client.timers[i]
            if t.at <= client.now then
                table.remove(client.timers, i)
                t.fn()
            else
                i = i + 1
            end
        end
    end

    function client.setItem(bag, slot, itemID, extra)
        if not client.containers[bag] then client.containers[bag] = {} end
        if not itemID then
            client.containers[bag][slot] = nil
            return
        end
        extra = extra or {}
        local cat = CatalogOf(itemID, extra.itemLink) or { name = "Item #" .. itemID, quality = 1 }
        if not client.itemCatalog[itemID] and extra.name then
            client.itemCatalog[itemID] = {
                itemID = itemID,
                name = extra.name,
                quality = extra.quality or 1,
                classID = extra.classID or 15,
                subClassID = extra.subClassID or 0,
                sellPrice = extra.sellPrice or 10,
                ilvl = extra.ilvl or 1,
                equipLoc = extra.equipLoc or "",
                icon = extra.icon or 134400,
                bindText = extra.bindText,
                unusable = extra.unusable,
                redNote = extra.redNote,
            }
            cat = client.itemCatalog[itemID]
        end
        client.containers[bag][slot] = {
            itemID       = itemID,
            itemLink     = extra.itemLink or MakeItemLink(itemID, { name = cat.name, bonuses = extra.bonuses }),
            stackCount   = extra.stackCount or 1,
            quality      = extra.quality or cat.quality or 1,
            iconFileID   = extra.icon or cat.icon or 134400,
            isLocked     = extra.isLocked == true,
            hasNoValue   = extra.hasNoValue == true,
            isBound      = extra.isBound == true,
            isRefundable = extra.isRefundable == true,
            isQuestItem  = extra.isQuestItem == true,
        }
    end

    function client.slash(cmd)
        local fn = env.SlashCmdList and env.SlashCmdList.MONRABAGSYSTEM
        if fn then fn(cmd or "") end
    end

    function client.tooltipFor(itemID)
        if not client._tooltipPostCall then return GameTooltip._lines end
        GameTooltip:ClearLines()
        client._tooltipPostCall(GameTooltip, { id = itemID, hyperlink = MakeItemLink(itemID, CatalogOf(itemID)) })
        return GameTooltip._lines
    end

    function client.load(root)
        root = root or "."
        for _, lib in ipairs({ "MonraConflictCenter", "MonraConflicts" }) do
            local chunk = assert(loadfile(root .. "/../MonraLibraries/Libs/" .. lib .. ".lua", "t", env))
            chunk("MonraLibraries", {})
        end
        local tocPath = root .. "/MonraUIBags.toc"
        for line in io.lines(tocPath) do
            local rel = line:match("^(%S+%.lua)%s*$")
            if rel then
                local chunk, err = assert(loadfile(root .. "/" .. rel, "t", env))
                if not chunk then error(err) end
                chunk("MonraUIBags", client.ns)
            end
        end
        client.fire("ADDON_LOADED", "MonraUIBags")
        client.fire("PLAYER_LOGIN")
    end

    return client
end

return Wow
