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
