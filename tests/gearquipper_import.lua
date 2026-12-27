local equal = dofile("tests/helpers.lua")
dofile("core/EqManagerData.lua")
dofile("core/EqManagerBags.lua")
dofile("core/EqManagerGQImport.lua")

local realm, character = "Realm", "Other"
GetRealmName = function() return realm end
UnitName = function() return character end
C_Map = { GetMapInfo = function(id) return id == 42 and { name = "Test Zone" } or nil end }

local unregisters = 0
gearquipper = {
    initFinished = true,
    eventFrame = { UnregisterAllEvents = function() unregisters = unregisters + 1 end },
}
GQ_DATA = {
    Realm = {
        Buyer = {
            FIELD_SETS = {
                Travel = {
                    FIELD_OPT_PARTIAL = true,
                    FIELD_AFFECTS_HELMET = false,
                    FIELD_SLOTS = { ["11"] = "item:101", [12] = "item:102", [0] = "item:103", [17] = "VALUE_NONE" },
                    FIELD_SLOTSTATES = { [11] = true, [12] = false, [0] = true, [17] = true },
                },
                ["$PREVIOUSEQUIPMENT"] = { FIELD_SLOTS = { [1] = "item:201" } },
            },
            FIELD_EVENTS = {
                { FIELD_TYPE = "EVENT_ZONE_ENTER", FIELD_SUBTYPE = { mapID = 42 }, FIELD_NAME = "Travel", FIELD_PVE = true },
                { FIELD_TYPE = "EVENT_TALENTS_CHANGED", FIELD_SUBTYPE = "Secondary", FIELD_NAME = "Travel", FIELD_PVP = true },
                { FIELD_TYPE = "EVENT_ZONE_LEAVE", FIELD_SUBTYPE = { mapID = 42 }, FIELD_NAME = "Travel" },
                { FIELD_TYPE = "EVENT_MOUNT", FIELD_NAME = "$PREVIOUS" },
                { FIELD_TYPE = "UNKNOWN_EVENT", FIELD_NAME = "Travel" },
            },
        },
    },
}

local data, importer = EqManager.Data, EqManager.GQImport
data:Init()
EqManager.Bags:Init()
importer:Import()
equal(next(data.db.Sets), nil, "import for a different character makes no changes")
equal(unregisters, 0, "failed availability check leaves GearQuipper active")

character = "Buyer"
importer:Import()
local travel = data:GetSet("Travel")
equal(travel.isPartial, true, "GearQuipper partial stays partial")
equal(travel.slots[11], "item:101", "active mixed-format slot is imported")
equal(travel.slots[12], nil, "disabled partial slot is excluded")
equal(travel.slots[0], nil, "invalid slot is excluded")
equal(travel.slots[17], nil, "GearQuipper empty sentinel is excluded")
equal(travel.affectsHelmet, false, "explicit appearance preference survives import")
equal(data:GetSet("$PREVIOUSEQUIPMENT"), nil, "internal previous-equipment set is excluded")
equal(EqManager.Bags:GetSetsForItem("item:101")[1], "Travel (P)", "import refreshes bag membership")

local events = data:GetEvents()
equal(#events, 3, "unsupported events and previous-set actions are skipped")
equal(events[1].type, "ZONE_ENTER", "zone entry stays separate from exit")
equal(events[1].subType, "Test Zone", "zone map ID resolves to its name")
equal(events[1].actions[1].setName, "Travel", "zone action targets the imported set")
equal(events[1].actions[1].pvp, "DISABLED", "PvE-only binding retains its filter")
equal(events[2].subType, "2", "named specialization is converted to its index")
equal(events[2].actions[1].pvp, "ENABLED", "PvP-only binding retains its filter")
equal(events[3].type, "ZONE_LEAVE", "zone exit imports as Leave Zone")
equal(events[3].subType, "Test Zone", "zone exit resolves the same map name")
equal(unregisters, 1, "successful import disables the source addon's event processing")
equal(gearquipper.initFinished, false, "successful import disables source slash handling")

importer:Import()
equal(#data:GetEvents(), 3, "repeated import does not duplicate event triggers")
equal(#data:GetEvents()[1].actions, 1, "repeated import does not duplicate event actions")
equal(unregisters, 1, "source event processing is disabled only once")

-- A pre-fix import can group actions from both directions under Enter Zone.
GQ_DATA.Realm.Buyer.FIELD_EVENTS = {
    { FIELD_TYPE = "EVENT_ZONE_LEAVE", FIELD_SUBTYPE = { mapID = 42 }, FIELD_NAME = "Exit", FIELD_PVE = true },
    { FIELD_TYPE = "EVENT_ZONE_ENTER", FIELD_SUBTYPE = { mapID = 42 }, FIELD_NAME = "Entry" },
    { FIELD_TYPE = "EVENT_ZONE_ENTER", FIELD_SUBTYPE = { mapID = 42 }, FIELD_NAME = "Shared" },
    { FIELD_TYPE = "EVENT_ZONE_LEAVE", FIELD_SUBTYPE = { mapID = 42 }, FIELD_NAME = "Shared" },
    { FIELD_TYPE = "EVENT_ZONE_LEAVE", FIELD_SUBTYPE = { mapID = 42 }, FIELD_NAME = "Edited" },
    { FIELD_TYPE = "EVENT_ZONE_LEAVE", FIELD_SUBTYPE = "Another Zone", FIELD_NAME = "Exit" },
}
data.db.RepairedGQZoneImports = nil
data.db.CurrentEventIndex = 2
data.db.Events = {
    { type = "ZONE_ENTER", subType = "Test Zone", actions = {
        { setName = "Exit", pvp = "DISABLED" },
        { setName = "Entry", pvp = "ANY" },
        { setName = "Shared", pvp = "ANY" },
        { setName = "Edited", pvp = "ANY", mount = "MOUNTED" },
    } },
    { type = "ZONE_ENTER", subType = "Another Zone", actions = {{ setName = "Exit", pvp = "ANY" }} },
}
character = "Other"
importer:RepairZoneImports()
equal(data.db.RepairedGQZoneImports, nil, "missing source does not mark the character repaired")
character = "Buyer"
importer:RepairZoneImports()
events = data:GetEvents()
equal(#events, 3, "repair splits shared triggers and removes an empty entry trigger")
equal(events[1].actions[1].setName, "Entry", "real entry action stays in place")
equal(events[1].actions[2].setName, "Shared", "ambiguous action stays in place")
equal(events[1].actions[3].setName, "Edited", "edited action stays in place")
equal(events[2].type, "ZONE_LEAVE", "selected exit has the right event type")
equal(data.db.CurrentEventIndex, 2, "selection follows repaired event")
equal(events[3].actions[1].pvp, "DISABLED", "moved exit preserves PvP filter")
importer:RepairZoneImports()
equal(#events[3].actions, 1, "repair runs only once per character")

-- A later import still targets the gear setup that was renamed.
assert(data:SaveSet("travel (2)", { [11] = "item:501" }))
data.db.CaseDuplicateRenames = { travel = "travel (2)" }
GQ_DATA.Realm.Buyer.FIELD_SETS.travel = { FIELD_SLOTS = { [11] = "item:502" } }
GQ_DATA.Realm.Buyer.FIELD_EVENTS = { { FIELD_TYPE = "EVENT_MOUNT", FIELD_NAME = "travel" } }
importer:Import()
equal(data:GetSet("travel (2)").slots[11], "item:502", "import updates the renamed setup")
equal(data:GetSet("Travel").slots[11], "item:101", "import keeps the original setup separate")
events = data:GetEvents()
equal(events[#events].actions[1].setName, "travel (2)", "imported binding follows the renamed setup")
