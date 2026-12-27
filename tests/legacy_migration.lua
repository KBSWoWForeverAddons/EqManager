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

local duplicate = { slots = { [13] = "item:202" }, isPartial = true,
    activeWhile = { enabled = true, zones = { Town = true } } }
EM_CHAR_DATA = {
    Sets = {
        ["Argent EPL"] = { slots = { [13] = "item:101" } },
        ["argent epl"] = duplicate,
        ["Argent EPL (2)"] = { slots = { [13] = "item:303" } },
        ["Raid"] = { slots = { [13] = "item:404" } },
        ["raid"] = { slots = { [13] = "item:505" } },
    },
    SetOrder = { "argent epl", "Argent EPL", "Argent EPL (2)", "Raid", "raid" },
    CurrentSet = "argent epl",
    BaseFullSet = "raid",
    ActivePartialSets = { "argent epl" },
    Events = {
        { type = "ZONE_ENTER", actions = {
            { setName = "Argent EPL" },
            { setName = "argent epl", pvp = "DISABLED" },
        } },
        { type = "ZONE_LEAVE", actions = { "[-] argent epl" } },
        { type = "MOUNT", setName = "argent epl" },
    },
}
login()
local renamed = "argent epl (3)"
equal(data.db.Sets["argent epl"], nil, "old duplicate name is removed")
equal(data:GetSet("Argent EPL").slots[13], "item:101", "keeper retains its equipment")
equal(data:GetSet(renamed), duplicate, "renamed set retains its data and skips occupied suffix")
equal(duplicate.slots[13], "item:202", "renamed set retains its equipment")
assert(duplicate.isPartial and duplicate.activeWhile.zones.Town)
equal(data.db.CurrentSet, renamed, "current selection follows renamed set")
equal(data.db.BaseFullSet, "raid (2)", "base follows renamed full set")
equal(data.db.ActivePartialSets[1], renamed, "active partial follows renamed set")
equal(data:GetSetNames()[1], renamed, "renamed set keeps its list position")
local events = data:GetEvents()
equal(events[1].actions[1].setName, "Argent EPL", "exact keeper binding is preserved")
equal(events[1].actions[2].setName, renamed, "equip binding follows renamed set")
equal(events[1].actions[2].pvp, "DISABLED", "event action keeps its filter")
equal(events[2].actions[1].setName, "[-] " .. renamed, "unequip binding follows renamed set")
equal(events[3].actions[1].setName, renamed, "legacy binding follows renamed set")
login()
equal(#data:GetSetNames(), 5, "reload does not create extra sets")
equal(data:GetSetNames()[1], renamed, "reload preserves the assigned name")

events = data:GetEvents()
events[2].actions[1].setName = "[-] ARGENT EPL (3)"
local queued = { action = "[-] ARGENT EPL (3)", source = "Zone Change" }
EqManager.Queue = { pendingQueue = { queued } }
equal(data:RenameSet(renamed, "ARGENT epl (2)"), false, "rename rejects an occupied name in any case")
equal(queued.action, "[-] ARGENT EPL (3)", "failed rename does not change the queue")
assert(data:RenameSet(renamed, "  Eastern Plaguelands  "))
local newName = "Eastern Plaguelands"
equal(data:GetSet("eastern plaguelands"), duplicate, "new name resolves in any case")
equal(data:GetSetNames()[1], newName, "renamed set keeps its list position")
equal(data.db.ActivePartialSets[1], newName, "active partial is renamed")
equal(events[1].actions[2].setName, newName, "equip binding follows the new name")
equal(events[2].actions[1].setName, "[-] " .. newName, "unequip binding follows the new name despite mixed case")
equal(queued.action, "[-] " .. newName, "queued action follows the new name")
equal(data.db.CaseDuplicateRenames["argent epl"], newName, "original import name follows repeated renames")
equal(data:AddEventAction(2, "[-] EASTERN PLAGUELANDS"), false, "event actions reject casing-only duplicates")
assert(data:RenameSet("raid (2)", "RAID (2)"))
equal(data.db.BaseFullSet, "RAID (2)", "capitalization-only rename updates the base")
