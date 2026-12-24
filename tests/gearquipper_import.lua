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
equal(#events, 2, "unsupported events and previous-set actions are skipped")
equal(events[1].subType, "Test Zone", "zone map ID resolves to its name")
equal(events[1].actions[1].setName, "Travel", "zone action targets the imported set")
equal(events[1].actions[1].pvp, "DISABLED", "PvE-only binding retains its filter")
equal(events[2].subType, "2", "named specialization is converted to its index")
equal(events[2].actions[1].pvp, "ENABLED", "PvP-only binding retains its filter")
equal(unregisters, 1, "successful import disables the source addon's event processing")
equal(gearquipper.initFinished, false, "successful import disables source slash handling")

importer:Import()
equal(#data:GetEvents(), 2, "repeated import does not duplicate event triggers")
equal(#data:GetEvents()[1].actions, 1, "repeated import does not duplicate event actions")
equal(unregisters, 1, "source event processing is disabled only once")
