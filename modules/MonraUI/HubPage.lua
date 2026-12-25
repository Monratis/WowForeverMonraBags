-- Monra UI's page in Monra Addons (Esc menu): the main way in. Its switches are the modules: the bags on the first page,
-- the unfinished ones on Experimental.
local F = MonraUI
local UI = F.UI

local function build(api)
    local Settings = api.Settings
    local cat, layout = Settings.RegisterVerticalLayoutCategory("Monra UI")
    -- the bags are finished; every other module is on the Experimental page
    local experimental, expLayout = Settings.RegisterVerticalLayoutSubcategory(cat, "Experimental")
    expLayout:AddInitializer(api.CreateSettingsListSectionHeaderInitializer("Not finished - use at your own risk",
        "These modules are still being worked on."))
    for _, module in ipairs(UI.MODULES) do
        local page = module.flag and experimental or cat
        local setting = Settings.RegisterProxySetting(page, "MUI_" .. module.key, Settings.VarType.Boolean, module.label,
            not module.flag,
            function() return UI.ModuleOn(module.key) end,
            function(on) UI.SwitchModule(module.key, on) end)
        Settings.CreateCheckbox(page, setting, "Off switches the module's whole addon off. Takes a reload.")
    end
    local function reload(to)
        to:AddInitializer(api.CreateSettingsButtonInitializer("Apply what you switched", "Reload",
            function() ReloadUI() end, "Reloads the interface.", true))
    end
    reload(layout)
    -- (on until switched off; kept in our settings also while the module is not loaded)
    local back = Settings.RegisterProxySetting(experimental, "MUI_padback", Settings.VarType.Boolean,
        "Automatic Gamepad UI: back with the keyboard", true,
        function() return (UI.DB().inputMode or {}).back ~= false end,
        function(on)
            if UI.InputMode then return UI.InputMode.SetSwitchesBack(on) end
            local db = UI.DB()
            db.inputMode = db.inputMode or {}
            db.inputMode.back = on
        end)
    Settings.CreateCheckbox(experimental, back, "Off: once a controller turns the Gamepad UI on it stays, whatever you do with the keyboard.")
    reload(expLayout)
    -- (the Action Bars module loads after this page is built: looked up on the click)
    expLayout:AddInitializer(api.CreateSettingsButtonInitializer("Keyboard skills to the gamepad", "Open", function()
        if not UI.PadCopy then return UI.Say("Switch the Action Bars module on first.") end
        if MonraHub.frame then MonraHub.frame:Hide() end
        UI.PadCopy.Show()
    end, "Shows where each skill would land before it moves it.", true))
    expLayout:AddInitializer(api.CreateSettingsButtonInitializer("Frames: size, look and place", "Open", function()
        if MonraHub.frame then MonraHub.frame:Hide() end
        UI.Command("")
    end, "The settings window of the frames.", true))
end

if MonraHub then MonraHub:Register("MonraUI", build) end
