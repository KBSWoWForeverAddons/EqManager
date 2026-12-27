local equal = dofile("tests/helpers.lua")
dofile("core/EqManagerData.lua")
dofile("core/EqManagerQueue.lua")

local inCombat, channeling = true, false
InCombatLockdown = function() return inCombat end
UnitCastingInfo = function() end
UnitChannelInfo = function() return channeling and "First Aid" or nil end
EqManager.Data:Init()
EqManager.Data:SaveSet("Base", {})
EqManager.Data:SaveSet("Mount", {}, { isPartial = true })
EqManager.Data:SaveSet("Fishing", {}, { isPartial = true })

local calls, finish = {}
EqManager.Engine = {
    ResumeSwapping = function() end,
    EquipSet = function(_, name, done, source)
        calls[#calls + 1] = { action = name, source = source }
        finish = done
    end,
    UnequipPartialSet = function(_, name, done, source)
        calls[#calls + 1] = { action = "[-] " .. name, source = source }
        finish = done
    end,
}

local queue = EqManager.Queue
queue:Init()
queue:QueueSet("Mount", "Mounting")
queue:QueueSet("mount", "Duplicate with different casing")
equal(#queue.pendingQueue, 1, "duplicate partial action is coalesced")
queue:QueueSet("[-] MOUNT", "Dismounting")
equal(#queue.pendingQueue, 0, "opposing partial actions cancel")
queue:QueueSet("[-] Base", "Manual")
equal(#queue.pendingQueue, 0, "a full set cannot be unequipped")

queue:QueueSet("Mount", "Mounting")
queue:QueueSet("Base", "Zone Change")
queue:QueueSet("[-] Fishing", "Manual")
equal(#calls, 0, "combat defers every swap")
equal(#queue.pendingQueue, 2, "full set supersedes earlier queued actions")

inCombat, channeling = false, true
queue:SetCombatLockdown(false)
equal(#calls, 0, "live channeling still blocks swaps after combat")
queue:SetCastingLockdown(true)
channeling = false
queue:ProcessQueue()
equal(#calls, 0, "casting event lockdown still applies")
queue:SetCastingLockdown(false)
equal(#calls, 1, "only one swap starts when the queue resumes")
equal(calls[1].action, "Base", "full set is processed first")
equal(calls[1].source, "Zone Change", "the queued action keeps its source")
queue:ProcessQueue()
equal(#calls, 1, "a busy queue waits for the engine callback")
finish()
equal(#calls, 2, "completing the first swap starts the next")
equal(calls[2].action, "[-] Fishing", "partial removal is sent to the unequip handler")
finish()
equal(#queue.pendingQueue, 0, "completed actions drain the queue")
equal(queue.isBusy, false, "drained queue becomes idle")
