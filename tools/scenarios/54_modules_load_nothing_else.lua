-- MonraUI loads its modules from inside its own ADDON_LOADED. An OptionalDeps line on a module drags that addon in
-- there too, and the client then never tells it that it loaded: its saved settings stay unattached.
local n = 0
for line in io.lines("modules/MonraUI/Init.lua") do
    local folder = line:match('folder = "(MonraUI%a+)"')
    if folder and folder ~= "MonraUIBags" then
        n = n + 1
        for row in io.lines("modules/" .. folder .. "/" .. folder .. ".toc") do
            assert(not row:match("^## OptionalDeps:"), folder .. " must not pull other addons in")
        end
    end
end
assert(n > 0, "no modules found")
print("PASS module dependencies")
