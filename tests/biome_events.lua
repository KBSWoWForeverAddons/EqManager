local equal = dofile("tests/helpers.lua")
dofile("core/EqManagerData.lua")
dofile("core/EqManagerBiomes.lua")
dofile("core/EqManagerEvents.lua")

local build, zone, subZone = "1.15.9", "Swamp", ""
local instance, instanceType = "", "none"
local areaNames = { [8] = "Swamp", [36] = "Pass", [1] = "Foothills", [717] = "Dungeon", [440] = "Tanaris" }
GetBuildInfo = function() return build end
C_Map = { GetAreaInfo = function(areaID) return areaNames[areaID] end }
GetRealZoneText = function() return zone end
GetSubZoneText = function() return subZone end
local mapID
GetInstanceInfo = function() return instance, instanceType, nil, nil, nil, nil, nil, mapID end
IsInInstance = function() return instanceType ~= "none", instanceType end
local function inactive() return false end
IsMounted, UnitIsPVP, IsSwimming = inactive, inactive, inactive
IsInGroup, IsInRaid, UnitIsAFK = inactive, inactive, inactive
GetShapeshiftFormID = function() end

local data = EqManager.Data
data:Init()
local function bind(event, biome, setName, pvp)
    assert(data:AddEvent(event, biome))
    assert(data:AddEventAction(#data:GetEvents(), setName, pvp))
end
bind("BIOME_ENTER", "Forest and Grassland", "Forest")
bind("BIOME_ENTER", "Marsh and Swamp", "Swamp")
bind("BIOME_LEAVE", "Marsh and Swamp", "Dry")
bind("BIOME_ENTER", "Snowy", "Snow")
bind("BIOME_LEAVE", "Snowy", "Warm")
bind("BIOME_ENTER", "Cavernous or Underground", "Cave")
bind("BIOME_ENTER", "Stronghold or City", "PvP City", "ENABLED")
bind("BIOME_ENTER", "Forest", "Partial biome name")

local queued = {}
EqManager.Queue = {
    QueueSet = function(_, action, source)
        queued[#queued + 1] = { action = action, source = source }
    end,
}
local events = EqManager.Events
events:Init()
events:OnEvent("PLAYER_ENTERING_WORLD")
equal(#queued, 0, "non-Forever client skips biome bindings")

build = "1.60.1"
events:OnEvent("PLAYER_ENTERING_WORLD")
equal(#queued, 2, "login queues both matching biome bindings")
equal(queued[1].action, "Forest", "first biome is recognized")
equal(queued[2].action, "Swamp", "second biome is recognized")
equal(queued[2].source, "Entering Biome (Marsh and Swamp)", "queue source identifies the biome")
events:OnEvent("ZONE_CHANGED")
equal(#queued, 2, "repeated zone events do not reapply the same biome")

zone = ""
events:OnEvent("ZONE_CHANGED_NEW_AREA")
equal(#queued, 2, "empty location during loading does not fire leave actions")

zone, subZone = "Swamp", "Pass"
events:OnEvent("ZONE_CHANGED_INDOORS")
equal(#queued, 4, "known subzone overrides the parent zone")
equal(queued[3].action, "Dry", "leave action runs before the enter action")
equal(queued[4].action, "Snow", "subzone's biome action runs")

subZone = "Foothills"
events:OnEvent("ZONE_CHANGED")
equal(#queued, 5, "shared snowy biome does not fire again")
equal(queued[5].action, "Forest", "only newly entered bound biome fires")

subZone, instance, instanceType = "", "Dungeon", "party"
events:OnEvent("ZONE_CHANGED_NEW_AREA")
equal(#queued, 7, "instance takes precedence and PvP-only action is filtered")
equal(queued[6].action, "Warm", "leaving the snowy biome fires its action")
equal(queued[7].action, "Cave", "instance biome action runs")

EqManager.Options.DisableEvents = true
subZone, instance, instanceType = "", "", "none"
events:OnEvent("ZONE_CHANGED_NEW_AREA")
equal(#queued, 7, "global event toggle suppresses biome actions")

EqManager.Options.DisableEvents = false
data.db.Events = {}
queued = {}
local mounted, taxi, pvp = false, false, false
IsMounted = function() return mounted end
UnitOnTaxi = function() return taxi end
UnitIsPVP = function() return pvp end

assert(data:AddEvent("MOUNT"))
local selected = { Desert = true, Snowy = true }
assert(data:SaveEventAction(1, nil, {
    setName = "Travel", biomes = selected, pvp = "ENABLED", location = "NON_OUTLAND",
}))
selected.Desert = nil
assert(data:GetEvents()[1].actions[1].biomes.Desert, "editing a draft must not mutate a saved biome selection")
assert(data:AddEvent("DISMOUNT"))
assert(data:SaveEventAction(2, nil, { setName = "[-] Travel", biomes = { Desert = true } }))

local function ride(value)
    mounted = value
    events:OnEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
end

zone = "Tanaris"
ride(true)
equal(#queued, 0, "mount action needs PvP as well as a qualifying biome")
ride(false)
equal(queued[1].action, "[-] Travel", "dismount checks its own biome filter before any zone update")
pvp, mapID = true, 530
ride(true)
equal(#queued, 1, "location can veto a matching PvP and Desert mount")
subZone, mapID = "Pass", nil
ride(false)
equal(#queued, 1, "Snowy subzone blocks Desert-only dismount")
ride(true)
equal(queued[2].action, "Travel", "either selected biome can match")
zone, subZone = "Swamp", ""
ride(false)
ride(true)
equal(#queued, 2, "mount outside both selected biomes is ignored")
ride(false)
zone = "Tanaris"
ride(true)
equal(#queued, 3, "mounting in Desert runs the action once even when Wasteland is also active")
equal(queued[3].action, "Travel", "Desert mount equips the specified set")

queued = {}
assert(data:AddEvent("BIOME_ENTER", "Desert"))
assert(data:SaveEventAction(3, nil, { setName = "Riding", mount = "MOUNTED" }))
assert(data:SaveEventAction(3, nil, { setName = "Riding", mount = "UNMOUNTED" }))
assert(not data:UpdateEventAction(3, 2, { mount = "MOUNTED" }))
assert(data:UpdateEventAction(3, 2, { setName = "Walking" }))
events:OnEvent("ZONE_CHANGED")
equal(#queued, 1, "only the mounted action runs on entering Desert")
equal(queued[1].action, "Riding", "riding into a biome checks current mount state")
zone = "Swamp"
events:OnEvent("ZONE_CHANGED")
taxi, zone = true, "Tanaris"
events:OnEvent("ZONE_CHANGED")
equal(#queued, 2, "taxi travel counts as unmounted")
equal(queued[2].action, "Walking", "rejected duplicate edit preserves the old mount condition")

assert(data:SaveEventAction(3, nil, { setName = "Walking", mount = "UNMOUNTED", biomes = selected }))
assert(not data:SaveEventAction(3, nil, {
    setName = "Walking", mount = "UNMOUNTED", biomes = { Snowy = true, Desert = false },
}))
assert(data:UpdateEventAction(3, 3, { biomes = {}, mount = "ANY" }))
assert(not data:AddEventAction(3, "Walking"), "cleared filters match a legacy unrestricted action")
