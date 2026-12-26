local equal = dofile("tests/helpers.lua")
dofile("core/EqManagerData.lua")

EqManager.UnregisterEvent = function() end
local equipped, carried = {}, {}
local guid = "Player-1"
GetRealmName = function() return "Home" end
UnitName = function() return "SharedName" end
UnitGUID = function() return guid end
GetInventoryItemLink = function(_, slot) return equipped[slot] end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and #carried or 0 end,
    GetContainerItemLink = function(bag, slot) return bag == 0 and carried[slot] or nil end,
}

local function login()
    EqManager:OnEvent("ADDON_LOADED", "EqManager")
    EqManager:OnEvent("PLAYER_ENTERING_WORLD")
end

local matching = {
    Sets = { Raid = { slots = { ["1"] = "item:101", ["5"] = "item:105", ["8"] = "item:108" } } },
    Events = { { type = "MOUNT", setName = "Raid" } },
    Options = { ShowTooltips = false, SwapDelay = 0.75 },
    SetOrder = { "Raid" },
    CurrentSet = "Raid",
    BaseFullSet = "Raid",
}
local sameName = {
    Sets = { Other = { slots = { [1] = "item:901", [5] = "item:905" } } },
}
EM_DATA = {
    Home = { SharedName = sameName },
    Unknown = { SharedName = matching },
}

login()
equal(EM_CHAR_DATA.MigratedFromGlobal, nil, "empty login inventory leaves migration eligible for reload")
equal(next(EM_CHAR_DATA.Sets), nil, "no store is copied before ownership can be checked")

equipped = { [1] = "item:101" }
carried = { "item:105", "item:108" }
login()
equal(EM_CHAR_DATA.MigratedFromGlobal, true, "inventory match migrates on reload")
equal(EM_CHAR_DATA.Sets.Raid.slots[5], "item:105", "matching fallback bucket migrates and normalizes slots")
equal(EM_CHAR_DATA.Sets.Other, nil, "unrelated same-name set from the current realm is skipped")
equal(EM_CHAR_DATA.BaseFullSet, "Raid", "base set survives")
equal(EM_CHAR_DATA.CurrentSet, "Raid", "current set survives")
equal(EM_CHAR_DATA.SetOrder[1], "Raid", "set order survives")
equal(EqManager.Options.ShowTooltips, false, "explicit false option survives")
equal(EqManager.Options.SwapDelay, 0.75, "legacy custom delay survives")
equal(EqManager.Data:GetEvents()[1].actions[1].setName, "Raid", "legacy binding is usable after migration")
equal(matching._migratedToGUID, guid, "legacy bucket is claimed by the matching character")
equal(sameName._migratedToGUID, nil, "unmatched bucket stays unclaimed")

EM_CHAR_DATA.Sets.Raid.slots[5] = "item:205"
EqManager.Options.SwapDelay = 0.5
login()
equal(matching.Sets.Raid.slots["5"], "item:105", "editing migrated gear does not change legacy data")
equal(matching.Options.SwapDelay, 0.75, "editing migrated options does not change legacy data")
equal(EM_CHAR_DATA.Sets.Raid.slots[5], "item:205", "subsequent reload preserves local edits")

EM_DATA.Home = nil
guid, EM_CHAR_DATA = "Player-2", nil
login()
equal(next(EM_CHAR_DATA.Sets), nil, "another GUID cannot inherit the claimed store even with matching gear")

guid = "Player-1"
EM_CHAR_DATA = { Sets = { Local = { slots = { [1] = "item:777" } } } }
login()
equal(EM_CHAR_DATA.Sets.Local.slots[1], "item:777", "existing character set is protected")
equal(EM_CHAR_DATA.Sets.Raid, nil, "migration skips a character with existing data")

EM_CHAR_DATA = { Events = { { type = "MOUNT", setName = "Local" } } }
login()
equal(next(EM_CHAR_DATA.Sets), nil, "existing bindings alone also prevent migration")
equal(EqManager.Data:GetEvents()[1].actions[1].setName, "Local", "existing binding is protected")

-- A stale legacy copy must never overwrite the character's newer partial set.
EM_CHAR_DATA = {
    Sets = {
        Base = { slots = { [13] = "item:111" } },
        Travel = { isPartial = true, slots = { [13] = "item:222" }, autoDetect = true,
            keepOnBaseSwap = true, activeWhile = { enabled = true, mount = "MOUNTED" } },
    },
    FIELD_SETS = { Travel = { FIELD_SLOTS = { [13] = "item:333" } } },
    BaseFullSet = "Base", CurrentSet = "Travel", ActivePartialSets = { "Travel" },
}
login()
local data = EqManager.Data
equal(data:GetSet("Travel").isPartial, true, "legacy collision preserves partial status")
equal(data:GetSet("Travel").slots[13], "item:222", "legacy collision preserves equipment")
data:SaveSet("Travel", { [13] = "item:444" })
data:SaveSet("Travel", { [13] = "item:555" }, { keepOnBaseSwap = false })
login()
local travel = data:GetSet("Travel")
assert(travel.isPartial and travel.autoDetect and travel.activeWhile.enabled)
equal(travel.keepOnBaseSwap, false, "explicit false overrides a saved option")
equal(data.db.BaseFullSet, "Base", "selected partial never replaces the base")
equal(data:GetActivePartialSets()[1], "Travel", "active partial survives reload")
data.db.BaseFullSet = "Travel"
login()
equal(data.db.BaseFullSet, nil, "a stale reference cannot make a partial the base")
assert(data:GetSet("Travel").isPartial)
data.db.BaseFullSet = "Base"
data:SetPartial("Base", true)
equal(data.db.BaseFullSet, nil, "converting a base to partial clears its base designation")
data:SetPartial("Base", false)
login()
equal(data:GetSet("Base").isPartial, false, "intentional full set conversion survives reload")
equal(data:GetSet("Travel").isPartial, true, "other partial sets remain untouched")
