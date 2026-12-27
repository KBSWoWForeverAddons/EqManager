-- Run from the repository root. The inventory and timer APIs are mocked.
CreateFrame = function() return { RegisterEvent = function() end, SetScript = function() end } end
SlashCmdList = {}
GetTime = function() return 100 end
UnitCastingInfo = function() end
UnitChannelInfo = function() end

dofile("eqmanager.lua")
dofile("core/EqManagerData.lua")
dofile("core/EqManagerBags.lua")
dofile("core/EqManagerQueue.lua")
dofile("core/EqManagerEngine.lua")

local engine = EqManager.Engine
local queue = EqManager.Queue
engine.INVSLOTS = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19 }

local function Item(id, name)
    return "item:" .. id .. "|h[" .. (name or id) .. "]|h"
end


local baseTrinket = Item(1)
local mountTrinket = Item(2, "Trinket")
local manualTrinket = Item(3, "Trinket")
local baseRing = Item(4)
local mountRing = Item(5)
local otherRing = Item(6)
local twoHand = Item(7)
local oneHand = Item(8)
local shield = Item(9)

local equipped, timers, swaps, combat, failSwap
GetInventoryItemLink = function(_, slot) return equipped[slot] end
InCombatLockdown = function() return combat end
GetItemInfoInstant = function(item)
    return nil, nil, nil, item == twoHand and "INVTYPE_2HWEAPON" or "INVTYPE_WEAPON"
end
EquipItemByName = function(item, slot)
    table.insert(swaps, slot)
    if failSwap then
        failSwap = false
        return
    end
    equipped[slot] = item
    if slot == 16 and item == twoHand then equipped[17] = nil end
end
ClearCursor = function() end
PutItemInBackpack = function() end
PickupInventoryItem = function(slot) equipped[slot] = nil end
C_Timer = { After = function(_, callback) table.insert(timers, callback) end }

local function Setup(current, base, mount, overlay, active)
    equipped, timers, swaps, combat, failSwap = current, {}, {}, false, false
    EqManager.Options = { SwapDelay = 0.1 }
    EqManager.Data.db = {
        Sets = {
            Base = { slots = base },
            Mount = { slots = mount, isPartial = true },
            Overlay = { slots = overlay or {}, isPartial = true },
        },
        BaseFullSet = "Base",
        CurrentSet = "Mount",
        ActivePartialSets = active or { "Mount" },
        PendingTasks = {},
    }
    queue:Init()
    engine.isPaused = false
end

local function RunTimers()
    while #timers > 0 do
        table.remove(timers, 1)()
    end
    assert(not queue.isBusy)
end

local function UnequipMount()
    queue:QueueSet("[-] Mount", "Manual")
    RunTimers()
end

-- A different item with the same name and a change outside the set both stay equipped.
Setup({ [11] = otherRing, [13] = manualTrinket, [14] = mountTrinket },
      { [11] = baseRing, [13] = baseTrinket, [14] = "EMPTY" },
      { [13] = mountTrinket, [14] = mountTrinket })
UnequipMount()
assert(equipped[11] == otherRing and equipped[13] == manualTrinket and equipped[14] == nil)
assert(EqManager.Data.db.CurrentSet == "Base" and #EqManager.Data:GetActivePartialSets() == 0)
assert(EqManager.Data:GetSet("Base").slots[13] == baseTrinket)

-- Restore a lower partial and leave a more recently applied partial in place.
Setup({ [11] = mountRing }, { [11] = baseRing }, { [11] = mountRing }, { [11] = otherRing }, { "Overlay", "Mount" })
UnequipMount()
assert(equipped[11] == otherRing)
Setup({ [11] = mountRing }, { [11] = baseRing }, { [11] = mountRing }, { [11] = otherRing }, { "Mount", "Overlay" })
UnequipMount()
assert(equipped[11] == mountRing and #swaps == 0)

-- Check eligibility again after combat and between scheduled swaps.
Setup({ [11] = mountRing, [13] = mountTrinket }, { [11] = baseRing, [13] = baseTrinket },
      { [11] = mountRing, [13] = mountTrinket })
combat = true
queue:SetCombatLockdown(true)
queue:QueueSet("[-] Mount", "Manual")
assert(#swaps == 0 and #EqManager.Data:GetActivePartialSets() == 1)
combat = false
queue:SetCombatLockdown(false)
equipped[13] = manualTrinket
RunTimers()
assert(equipped[11] == baseRing and equipped[13] == manualTrinket and #swaps == 1)

-- A failed swap may retry while the original set item is still present.
Setup({ [13] = mountTrinket }, { [13] = baseTrinket }, { [13] = mountTrinket })
EqManager.Bags.GetItemLocationForSlot = function() return "BAGS" end
failSwap = true
UnequipMount()
assert(equipped[13] == baseTrinket and #swaps == 2)
Setup({ [13] = mountTrinket }, { [13] = baseTrinket }, { [13] = mountTrinket })
failSwap = true
queue:QueueSet("[-] Mount", "Manual")
equipped[13] = manualTrinket
RunTimers()
assert(equipped[13] == manualTrinket and #swaps == 1)

-- Restore the off hand displaced by a two-hander. Keep a manually equipped off hand.
Setup({ [16] = twoHand }, { [16] = oneHand, [17] = shield }, { [16] = twoHand })
UnequipMount()
assert(equipped[16] == oneHand and equipped[17] == shield)
Setup({ [16] = oneHand, [17] = shield }, { [16] = twoHand }, { [16] = oneHand })
UnequipMount()
assert(equipped[16] == oneHand and equipped[17] == shield)

-- A fallback trinket already worn in the other slot should not move out of it.
Setup({ [13] = mountTrinket, [14] = baseTrinket }, { [13] = baseTrinket }, { [13] = mountTrinket })
EqManager.Bags.GetItemLocationForSlot = function() return "MISSING" end
UnequipMount()
assert(equipped[13] == mountTrinket and equipped[14] == baseTrinket and #swaps == 0)

print("Partial unequip checks passed")

-- Exercise Active While through the login handler, queue and swap engine.
dofile("core/EqManagerBiomes.lua")
dofile("core/EqManagerEvents.lua")
GetRealZoneText = function() return "Town" end
GetSubZoneText = function() return "" end
IsInInstance = function() return false, "none" end
GetInstanceInfo = function() end
UnitIsPVP = function() return false end
UnitOnTaxi = function() return false end
local mounted = true
IsMounted = function() return mounted end
Setup({ [13] = baseTrinket }, { [13] = baseTrinket }, { [13] = mountTrinket }, nil, {})
EqManager.Bags.GetItemLocationForSlot = function() return "BAGS" end
local data = EqManager.Data
EM_CHAR_DATA = data.db
data.db.CurrentSet = "Base"
data:GetSet("Mount").activeWhile = { enabled = true, mount = "MOUNTED" }
for _, riding in ipairs({ true, true, false }) do
    mounted = riding
    data:Init()
    EqManager.Events:OnSystemEvent("PLAYER_ENTERING_WORLD")
    RunTimers()
    assert(data:GetSet("Mount").isPartial and data:GetSet("Mount").activeWhile.enabled)
    assert(data.db.BaseFullSet == "Base" and data:GetSet("Base").slots[13] == baseTrinket)
    assert(#data:GetActivePartialSets() == (riding and 1 or 0))
    assert(equipped[13] == (riding and mountTrinket or baseTrinket))
end

-- Zone-only Active While rules also work as a group of alternatives.
local zone = "Town"
GetRealZoneText = function() return zone end
Setup({ [13] = baseTrinket }, { [13] = baseTrinket }, { [13] = mountTrinket }, nil, {})
data:GetSet("Mount").activeWhile = { enabled = true, zones = { Town = true, Woods = true } }
EM_CHAR_DATA = data.db
data:Init()
local function ChangeZone(name, expected)
    zone = name
    EqManager.Events:OnSystemEvent("ZONE_CHANGED")
    RunTimers()
    assert(equipped[13] == expected)
end
ChangeZone("Woods", mountTrinket)
ChangeZone("Town", mountTrinket)
ChangeZone("", mountTrinket)
ChangeZone("Other Town", baseTrinket)
combat = true
ChangeZone("Town", baseTrinket)
assert(#queue.pendingQueue == 1)
ChangeZone("Other Town", baseTrinket)
assert(#queue.pendingQueue == 0)
