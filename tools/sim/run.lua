-- Test runner for all scenarios under tools/scenarios/*.lua
package.path = "tools/sim/?.lua;tools/?.lua;" .. package.path

local lfsOk = pcall(function() return io.popen end)
assert(lfsOk)

local function ListScenarios(filter)
    local list = {}
    -- CI runs on Linux, local checks on Windows: pick the matching directory listing.
    local isWindows = package.config:sub(1, 1) == "\\"
    local p = io.popen(isWindows
        and 'cmd /c dir /b /on "tools\\scenarios\\*.lua" 2>nul'
        or 'ls -1 tools/scenarios 2>/dev/null | grep "[.]lua$" | sort')
    if p then
        for line in p:lines() do
            if not filter or line:find(filter, 1, true) then
                list[#list + 1] = "tools/scenarios/" .. line
            end
        end
        p:close()
    end
    return list
end

local filter = arg[1]
local files = ListScenarios(filter)
if #files == 0 then
    print("No scenarios found under tools/scenarios/")
    os.exit(1)
end

local passed, failed = 0, 0
for _, path in ipairs(files) do
    local chunk, err = loadfile(path)
    if not chunk then
        failed = failed + 1
        print("FAIL " .. path .. ": " .. tostring(err))
    else
        local ok, runErr = xpcall(chunk, debug.traceback)
        if ok then
            passed = passed + 1
            print("PASS " .. path)
        else
            failed = failed + 1
            print("FAIL " .. path .. "\n" .. tostring(runErr))
        end
    end
end

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
