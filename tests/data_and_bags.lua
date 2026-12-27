local equal = dofile("tests/helpers.lua")
dofile("core/EqManagerData.lua")
dofile("core/EqManagerBags.lua")

local ring = "item:101:0|h[Test Ring]|h"
local trinket = "item:202:0|h[Test Trinket]|h"
EM_CHAR_DATA = {
    Options = { AutoUpdateBaseSet = false, EnableBagDimming = true, ShowTooltips = false },
    FIELD_SETS = {
        Travel = {
            FIELD_SLOTS = { ["11"] = ring, ["13"] = trinket, ["0"] = trinket },
            FIELD_SLOTSTATES = { ["13"] = false },
            FIELD_OPT_PARTIAL = true,
        },
    },
    FIELD_EVENTS = {
        { type = "MOUNT", setName = "Travel" },
        { type = "SHAPESHIFT", subType = "1", actions = { "Travel" } },
        { type = "SHAPESHIFT", subType = "2", actions = { "[-] Travel" } },
    },
}

local data, bags = EqManager.Data, EqManager.Bags
data:Init()
local travel = data:GetSet("Travel")
equal(travel.isPartial, true, "legacy set stays partial")
equal(travel.slots[11], ring, "legacy slot keys become numbers")
equal(travel.slots[13], nil, "disabled partial slot is dropped")
equal(travel.slots[0], nil, "invalid slot is dropped")
equal(EqManager.Options.AutoUpdateCondition, "DISABLED", "legacy auto-update preference carries over")
equal(EqManager.Options.BagDimmingMode, "NON_SET", "legacy bag dimming preference carries over")
equal(EqManager.Options.ShowTooltips, false, "explicit false preference survives initialization")

data:Init() -- Reload after migration.
local events = data:GetEvents()
equal(#events, 2, "legacy form triggers merge once across reload")
equal(events[1].actions[1].setName, "Travel", "legacy single-action binding stays usable")
equal(#events[2].actions, 2, "both legacy form actions survive")
equal(events[2].actions[1].stance, "1", "first action retains its form")
equal(events[2].actions[2].stance, "2", "second action retains its form")

bags:Init()
equal(bags:GetSetsForItem(ring)[1], "Travel (P)", "migrated partial is listed in item membership")
data:SaveSet("Raid", { [11] = ring, [12] = ring, [13] = trinket, [17] = "EMPTY" })
equal(#bags:GetSetsForItem(ring), 2, "two slots in one set contribute a single membership")
equal(table.concat(data:GetSetNames(), ", "), "Raid, Travel", "full sets default ahead of partials")
data:MoveSet("Travel", -1)
data:Init()
equal(table.concat(data:GetSetNames(), ", "), "Travel, Raid", "custom set order survives reload")

local backpack = { trinket }
GetInventoryItemLink = function(_, slot) return slot == 11 and ring or nil end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and #backpack or 0 end,
    GetContainerItemLink = function(bag, slot) return bag == 0 and backpack[slot] or nil end,
}
equal(bags:GetItemLocationForSlot(ring, 11), "EQUIPPED", "item matches its equipped slot")
equal(bags:GetItemLocationForSlot(trinket, 13), "BAGS", "carried item can be found in bags")
equal(bags:GetItemLocationForSlot(ring, 12), "MISSING", "ring in another slot is unavailable for this slot")

local inventory = bags:GetInventoryMap()
local missing = bags:GetMissingItemsForSet("Raid", inventory)
equal(#missing, 1, "one equipped ring leaves a second copy missing")
equal(missing[1], ring, "the missing item is the duplicate ring")
equal(inventory[101], 1, "missing-item check leaves inventory counts intact")
backpack[2] = ring
equal(bags:GetMissingItemsForSet("Raid", bags:GetInventoryMap()), nil, "bag copy fulfills the second slot")

data:RemoveSet("Raid")
assert(data:SaveSet("Argent EPL", { [1] = "item:101" }))
equal(data:SaveSet("argent epl", { [1] = "item:102" }), false, "reject a capitalization-only duplicate")
equal(data.db.Sets["argent epl"], nil, "only the original spelling is stored")
equal(data:GetSet("ARGENT EPL").slots[1], "item:101", "case-insensitive lookup preserves the existing set")
data:RemoveSet("argent epl")
equal(bags:IsItemInAnySet(trinket), false, "deleting a set updates item membership")
equal(table.concat(data:GetSetNames(), ", "), "Travel", "deleting a set updates saved order")
