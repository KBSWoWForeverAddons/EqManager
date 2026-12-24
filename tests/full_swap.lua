local equal = dofile("tests/helpers.lua")
dofile("core/EqManagerData.lua")
dofile("core/EqManagerBags.lua")
dofile("core/EqManagerQueue.lua")
dofile("core/EqManagerEngine.lua")
dofile("core/EqManagerEvents.lua")

local equipped, carried, attempts = {}, {}, {}
local combat, channeling, rejectedItem = false, false, nil
local now, timers = 100, {}
GetTime = function() return now end
InCombatLockdown = function() return combat end
UnitCastingInfo = function() end
UnitChannelInfo = function() return channeling and "First Aid" or nil end
GetInventoryItemLink = function(_, slot) return equipped[slot] end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and #carried or 0 end,
    GetContainerItemLink = function(bag, slot) return bag == 0 and carried[slot] or nil end,
}
C_Item = {
    EquipItemByName = function(item, slot)
        -- Simulate the server declining unavailable gear or a failed swap.
        attempts[#attempts + 1] = item
        if item == rejectedItem then return end
        for _, link in ipairs(carried) do
            if link == item then
                equipped[slot] = item
                return
            end
        end
    end,
}
C_Timer = {
    After = function(delay, callback)
        timers[#timers + 1] = { time = now + delay, callback = callback }
    end,
}

local function drainTimers()
    for _ = 1, 100 do
        if #timers == 0 then return end
        local nextIndex = 1
        for i = 2, #timers do
            if timers[i].time < timers[nextIndex].time then nextIndex = i end
        end
        local timer = table.remove(timers, nextIndex)
        now = timer.time
        timer.callback()
    end
    error("equipment timers did not settle")
end

local data, queue, engine, events = EqManager.Data, EqManager.Queue, EqManager.Engine, EqManager.Events
data:Init()
EqManager.Options.SwapDelay = 0.2
EqManager.Bags:Init()
queue:Init()
engine:Init()
drainTimers()

local helm, chest, baseRing, overlayRing = "item:101", "item:102", "item:103", "item:104"
local oldTrinket, newTrinket, missingBoots = "item:105", "item:106", "item:107"
carried = { helm, chest, baseRing, overlayRing, newTrinket }
equipped = { [8] = "item:108", [11] = overlayRing, [13] = oldTrinket }
data:SaveSet("Raid", {
    [1] = helm, [5] = chest, [8] = missingBoots, [11] = baseRing, [13] = newTrinket,
})
data:SaveSet("Ring", { [11] = overlayRing }, { isPartial = true, keepOnBaseSwap = true })
data:SaveSet("Travel", { [13] = oldTrinket }, { isPartial = true })
data:AddActivePartialSet("Ring")
data:AddActivePartialSet("Travel")
data.db.CurrentSet = "Travel"

queue:QueueSet("Raid", "Manual")
equal(equipped[1], helm, "first slot equips through the real queue and engine")
equal(#attempts, 1, "later swaps wait for the timer")
combat = true
events:OnSystemEvent("PLAYER_REGEN_DISABLED")
drainTimers()
equal(#attempts, 1, "combat starting mid-swap stops inventory writes")
equal(queue.isBusy, true, "unfinished swap retains the queue")
equal(#data.db.PendingTasks, 3, "remaining slots stay in saved pending tasks")

combat, channeling = false, true
events:OnSystemEvent("UNIT_SPELLCAST_CHANNEL_START", "player")
events:OnSystemEvent("PLAYER_REGEN_ENABLED")
drainTimers()
equal(#attempts, 1, "leaving combat while channeling keeps the swap paused")
channeling = false
events:OnSystemEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player")
drainTimers()
equal(equipped[5], chest, "remaining available gear equips on resume")
equal(equipped[8], "item:108", "old gear remains when the replacement is missing")
equal(equipped[11], overlayRing, "keep-on-swap partial overrides the full set")
equal(equipped[13], newTrinket, "ordinary partial is replaced by the full set")
equal(table.concat(data:GetActivePartialSets(), ", "), "Ring", "only the preserved partial stays active")
equal(data.db.BaseFullSet, "Raid", "full swap records its base set")
equal(data.db.CurrentSet, "Raid", "full swap records the current set")
equal(data:GetSet("Raid").slots[11], baseRing, "overlay leaves the saved base item intact")
equal(queue.isBusy, false, "missing gear does not strand the queue")
equal(#data.db.PendingTasks, 0, "completed swap drains saved tasks")

-- A present item that repeatedly fails must stop retrying and release the next request.
local rejected = "item:109"
local recovery = "item:110"
carried[#carried + 1] = rejected
carried[#carried + 1] = recovery
data:SaveSet("Rejected", { [1] = rejected })
data:SaveSet("Recovery", { [1] = recovery })
rejectedItem = rejected
queue:QueueSet("Rejected")
queue:QueueSet("Recovery")
drainTimers()
local failedAttempts = 0
for _, item in ipairs(attempts) do
    if item == rejected then failedAttempts = failedAttempts + 1 end
end
equal(failedAttempts, 10, "failed available item stops at the idle retry limit")
equal(data.db.CurrentSet, "Recovery", "next queued request runs after retry exhaustion")
equal(equipped[1], recovery, "next request can equip its item")
equal(queue.isBusy, false, "queue becomes idle after the next set")
equal(#data.db.PendingTasks, 0, "retry exhaustion leaves no stale tasks")

-- Replay of persisted tasks on initialization uses a fresh queue and engine.
equipped[5], equipped[13] = nil, nil
data.db.PendingTasks = {
    { slotId = 5, targetItem = chest },
    { slotId = 13, targetItem = newTrinket },
}
dofile("core/EqManagerQueue.lua")
dofile("core/EqManagerEngine.lua")
data:Init()
EqManager.Queue:Init()
EqManager.Engine:Init()
drainTimers()
equal(equipped[5], chest, "login resumes the first persisted task")
equal(equipped[13], newTrinket, "login resumes the second persisted task")
equal(#data.db.PendingTasks, 0, "resumed tasks are cleared from saved data")
