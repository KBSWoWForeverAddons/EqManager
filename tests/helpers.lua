-- Minimal shared WoW setup. Each spec supplies its own game state.
CreateFrame = function()
    return {
        RegisterEvent = function() end,
        HookScript = function(self, name, hook)
            local previous = self[name]
            self[name] = function(...)
                if previous then previous(...) end
                hook(...)
            end
        end,
        SetScript = function(self, name, script) self[name] = script end,
    }
end
SlashCmdList = {}
wipe = function(values)
    for key in pairs(values) do values[key] = nil end
end
dofile("eqmanager.lua")
EqManager.Options = {}

return function(actual, expected, message)
    assert(actual == expected, ("%s (expected %s, got %s)"):format(message, tostring(expected), tostring(actual)))
end
