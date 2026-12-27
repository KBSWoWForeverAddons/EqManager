local equal = dofile("tests/helpers.lua")
dofile("core/EqManagerData.lua")
dofile("core/EqManagerEvents.lua")

local mounted, taxi, pvp, afk = false, false, false, false
local form, mapID
IsMounted = function() return mounted end
UnitOnTaxi = function() return taxi end
UnitIsPVP = function() return pvp end
UnitIsAFK = function() return afk end
GetShapeshiftFormID = function() return form end
GetInstanceInfo = function() return nil, nil, nil, nil, nil, nil, nil, mapID end
local function inactive() return false end
IsSwimming, IsInGroup, IsInRaid = inactive, inactive, inactive

local actions = {}
EqManager.Queue = {
    QueueSet = function(_, action, source)
        actions[#actions + 1] = { action = action, source = source }
    end,
}

local data = EqManager.Data
data:Init()
local function bind(event, subtype, action, pvpFilter, location, stance)
    assert(data:AddEvent(event, subtype))
    assert(data:AddEventAction(#data:GetEvents(), action, pvpFilter, location, stance))
    return #data:GetEvents()
end
bind("MOUNT", nil, "Travel")
bind("DISMOUNT", nil, "[-] Travel")
local shift = bind("SHAPESHIFT", nil, "Outland Cat", "ENABLED", "OUTLAND", "1")
assert(data:AddEventAction(shift, "Bear", nil, nil, "5"))
bind("SHAPESHIFT_OUT", nil, "[-] Outland Cat", nil, nil, "1")
bind("SPEC_CHANGED", "Primary", "Primary Gear")
bind("SPEC_CHANGED", "Secondary", "Secondary Gear")
bind("AFK_ENTER", nil, "Away")
bind("AFK_LEAVE", nil, "[-] Away")

local events = EqManager.Events
events:Init()
mounted, taxi = true, true
events:OnEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
equal(#actions, 0, "a taxi ride does not count as mounting")
taxi = false
events:OnEvent("UNIT_AURA", "party1")
equal(#actions, 0, "another unit's aura does not process the player's mount")
events:OnEvent("UNIT_AURA", "player")
equal(actions[1].action, "Travel", "player mount applies the travel binding")
events:OnEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
equal(#actions, 1, "mount event and aura update coalesce for the same state")
mounted = false
events:OnEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
equal(actions[2].action, "[-] Travel", "dismount emits the configured removal")

form = 1
events:OnEvent("UPDATE_SHAPESHIFT_FORM")
equal(#actions, 2, "cat action requires both PvP and Outland")
form = 5
events:OnEvent("UPDATE_SHAPESHIFT_FORM")
equal(actions[3].action, "Bear", "the correct action runs within a shared shapeshift binding")
form, pvp = 1, true
events:OnEvent("UPDATE_SHAPESHIFT_FORM")
equal(#actions, 3, "PvP alone does not satisfy the location condition")
form = 5
events:OnEvent("UPDATE_SHAPESHIFT_FORM")
equal(actions[4].action, "Bear", "switching directly between forms runs the new form action")
form, mapID = 1, 530
events:OnEvent("UPDATE_SHAPESHIFT_FORM")
equal(actions[5].action, "Outland Cat", "matching stance, PvP and location run the cat action")
form = nil
events:OnEvent("UPDATE_SHAPESHIFT_FORM")
equal(actions[6].action, "[-] Outland Cat", "leaving a form uses the previous form for filtering")

GetActiveTalentGroup = function() return 2 end
events:OnEvent("ACTIVE_TALENT_GROUP_CHANGED")
equal(actions[7].action, "Secondary Gear", "Classic talent group matches the named spec binding")
GetSpecialization = function() return 1 end
events:OnEvent("PLAYER_SPECIALIZATION_CHANGED", "party1")
equal(#actions, 7, "other units cannot trigger spec actions")
events:OnEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
equal(actions[8].action, "Primary Gear", "modern specialization change matches the same binding format")

afk = true
events:OnEvent("PLAYER_FLAGS_CHANGED")
equal(actions[9].action, "Away", "going AFK emits the enter action")
equal(data.db.LastAFKState, true, "AFK state is recorded for reload")
events:Init()
equal(#actions, 9, "reload while still AFK does not reapply the gear")
afk = false
events:Init()
equal(actions[10].action, "[-] Away", "cleared AFK during reload runs the leave action")
equal(data.db.LastAFKState, false, "cleared AFK state is saved")

dofile("core/EqManagerBiomes.lua")
local zone, subZone = "Durotar", "Razor Hill"
GetRealZoneText = function() return zone end
GetSubZoneText = function() return subZone end
IsInInstance = function() return false, "none" end
actions = {}
bind("ZONE_ENTER", "Durotar", "Travel")
bind("ZONE_LEAVE", "Durotar", "[-] Travel")
bind("ZONE_ENTER", "Orgrimmar", "City")
bind("ZONE_LEAVE", "Orgrimmar", "[-] City")

events:OnEvent("PLAYER_ENTERING_WORLD")
equal(#actions, 1, "login inside a subzone only enters the current zone")
equal(actions[1].action, "Travel", "login matches the surrounding zone")
subZone = "Gates of Orgrimmar"
events:OnEvent("ZONE_CHANGED_INDOORS")
subZone = ""
events:OnEvent("ZONE_CHANGED")
events:OnEvent("ZONE_CHANGED_NEW_AREA")
equal(#actions, 1, "indoor, subzone and duplicate updates do not retrigger the zone")

zone = ""
events:OnEvent("ZONE_CHANGED_NEW_AREA")
zone = nil
events:OnEvent("PLAYER_ENTERING_WORLD")
equal(#actions, 1, "loading does not cause an early exit")
zone, subZone = "Orgrimmar", "Valley of Strength"
events:OnEvent("PLAYER_ENTERING_WORLD")
events:OnEvent("ZONE_CHANGED_NEW_AREA")
equal(#actions, 3, "a transition fires each binding once")
equal(actions[2].action, "[-] Travel", "the old zone's leave action runs first")
equal(actions[2].source, "Leaving Durotar", "leave source names the previous zone")
equal(actions[3].action, "City", "the destination's enter action runs last")
equal(actions[3].source, "Entering Orgrimmar", "enter source names the new zone")

bind("ZONE_LEAVE", nil, "Any exit")
bind("ZONE_ENTER", "The Drag", "Market")
bind("ZONE_LEAVE", "The Drag", "[-] Market")
subZone = "The Drag"
events:OnEvent("ZONE_CHANGED")
equal(#actions, 4, "a named subzone still works without triggering a generic zone exit")
equal(actions[4].action, "Market", "subzone action matches by name")
subZone = "Valley of Strength"
events:OnEvent("ZONE_CHANGED")
equal(actions[5].source, "Leaving The Drag", "a named subzone exit uses the old subzone")
EqManager.Options.DisableEvents = true
zone, subZone = "Durotar", ""
events:OnEvent("ZONE_CHANGED_NEW_AREA")
equal(#actions, 5, "disabled events suppress zone actions")
EqManager.Options.DisableEvents = false
zone = "Orgrimmar"
events:OnEvent("ZONE_CHANGED_NEW_AREA")
equal(actions[6].source, "Leaving Durotar", "zone tracking continues while events are disabled")
equal(actions[7].action, "Any exit", "an unfiltered exit runs on a zone change")
equal(#actions, 8, "a return trip fires both exit bindings and one entry")
