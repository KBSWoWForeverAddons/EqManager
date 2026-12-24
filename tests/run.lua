-- Run from the repository root with Lua 5.1 or newer.
local manifest = assert(io.open("EqManager.toc", "r"))
local runtimeFiles = 0
for line in manifest:lines() do
    local path = line:match("^%s*(.-)%s*$")
    if path:sub(1, 1) ~= "#" and path:match("%.lua$") then
        assert(loadfile((path:gsub("\\", "/"))))
        runtimeFiles = runtimeFiles + 1
    end
end
manifest:close()
assert(runtimeFiles > 0, "EqManager.toc lists no Lua files")
print(("Syntax checked %d addon files (%s)"):format(runtimeFiles, _VERSION))

local specs = {
    "compatibility",
    "partial_unequip",
    "queue",
    "full_swap",
    "auto_update",
    "data_and_bags",
    "legacy_migration",
    "gearquipper_import",
    "event_bindings",
    "event_dialog",
    "biome_events",
    "quickslot",
}

local function runSpec(path)
    -- Each spec and its addon modules get their own WoW globals.
    local env = setmetatable({}, { __index = _G })
    env._G = env
    local assertions = 0
    env.assert = function(...)
        assertions = assertions + 1
        return assert(...)
    end
    env.dofile = function(filename)
        if _VERSION == "Lua 5.1" then
            return setfenv(assert(loadfile(filename)), env)()
        end
        return assert(loadfile(filename, "t", env))()
    end
    local ok, err = xpcall(function()
        env.dofile(path)
    end, debug.traceback)
    return ok, err, assertions
end

local failures, totalAssertions = 0, 0
for _, name in ipairs(specs) do
    local ok, err, assertions = runSpec("tests/" .. name .. ".lua")
    totalAssertions = totalAssertions + assertions
    local result = ("%s (%d assertions)"):format(name, assertions)
    if ok then
        print("PASS " .. result)
    else
        failures = failures + 1
        io.stderr:write("FAIL ", result, "\n", err, "\n")
    end
end
print(("%d/%d test files passed, %d assertions run"):format(#specs - failures, #specs, totalAssertions))
if failures > 0 then os.exit(1) end
