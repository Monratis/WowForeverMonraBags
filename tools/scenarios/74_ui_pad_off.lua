-- The one switch for the controller: off, Monra UI draws and binds nothing for the pad, while what only has to know
-- that the game's gamepad interface is up still sees it. And the experimental modules as one switch.
local function check(got, want, what)
    assert(got == want, ("%s: got %s, want %s"):format(what, tostring(got), tostring(want)))
end

local style = 1
_G.Enum = _G.Enum or {}
Enum.InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 }
_G.C_InputInterfaceStyle = { GetCurrentStyle = function() return style end }
_G.MonraLibrariesDB = nil
dofile("../MonraLibraries/Libs/MonraGamepad.lua")
local G = MonraGamepad

check(G.IsOff(), false, "on until switched off")
check(G.IsGamepadStyle(), true, "pad in use")
G.SetOff(true)
check(G.IsOff(), true, "switched off")
check(G.IsGamepadStyle(), false, "nothing of ours treats it as ours to handle")
check(G.IsPadInterface(), true, "the game's interface is still seen")
G.SetOff(false)
check(G.IsGamepadStyle(), true, "back on")
print("PASS pad switch")
