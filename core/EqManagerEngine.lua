--[[
    EqManagerEngine.lua
    The core executing logic for swapping equipment slots.
]]

EqManagerEngine = {}
EqManager:RegisterModule("Engine", EqManagerEngine)

function EqManagerEngine:Init()
    -- Standard WoW Inventory Slots (Head to Tabard, Mainhand/Offhand, etc)
    self.INVSLOTS = {
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19
    }
    self.isInternalSwap = false
    self.lastInternalSwapTime = 0
    self.isPaused = (#(EqManager.Data.db.PendingTasks or {}) > 0)
    self.lastResumedMessageTime = 0
    
    self.targetState = {}
    self.targetHelm = nil
    self.targetCloak = nil
    self.consecutiveIdleFailures = 0

    EqManager:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    EqManager:HookScript("OnEvent", function(f, event, ...)
        if event == "PLAYER_EQUIPMENT_CHANGED" then
            self:OnEquipmentChanged(...)
        end
    end)

    -- Resume any pending tasks from a previous session or reload
    C_Timer.After(1.0, function() self:ResumeSwapping() end)
    C_Timer.After(2.0, function() self:CheckAutoDetectSets() end)
end

function EqManagerEngine:CheckAutoDetectSets()
    local activePartials = EqManager.Data:GetActivePartialSets()
    local changedState = false

    for _, setName in ipairs(EqManager.Data:GetSetNames()) do
        local pSet = EqManager.Data:GetSet(setName)
        if pSet and pSet.isPartial and pSet.autoDetect then
            local isFullyEquipped = true
            local hasAnyItems = false
            local failedSlot = nil
            local slotCount = 0
            local equippedCount = 0

            if EqManager.Options.Debug then
                print("|cFF00FFFFEqManager DEBUG|r: AutoDetect checking set: |cFFFFFF00" .. setName .. "|r")
            end

            for slotId, item in pairs(pSet.slots) do
                if item and item ~= "EMPTY" and item ~= "$NONE" then
                    hasAnyItems = true
                    slotCount = slotCount + 1
                    local currentlyEquippedLink = GetInventoryItemLink("player", slotId)
                    
                    local isMatch = false
                    if item == "VALUE_NONE" then
                        if currentlyEquippedLink == nil then
                           isMatch = true
                        end
                    else
                        local targetId = EqManager.Bags:GetItemIdFromLink(item)
                        local targetName = type(item) == "string" and item:match("%[(.-)%]") or nil
                        
                        local currentId = currentlyEquippedLink and EqManager.Bags:GetItemIdFromLink(currentlyEquippedLink)
                        local currentName = currentlyEquippedLink and currentlyEquippedLink:match("%[(.-)%]")
                        
                        if currentId and targetId and currentId == targetId then
                            isMatch = true
                        elseif currentName and targetName and currentName == targetName then
                            isMatch = true
                        end

                        if EqManager.Options.Debug then
                            print(string.format("|cFF00FFFFEqManager DEBUG|r:   Slot %d: target=%s (id=%s) vs equipped=%s (id=%s) -> %s",
                                slotId,
                                tostring(targetName or item),
                                tostring(targetId),
                                tostring(currentName or currentlyEquippedLink or "EMPTY"),
                                tostring(currentId),
                                isMatch and "|cFF00FF00MATCH|r" or "|cFFFF0000MISMATCH|r"))
                        end
                    end
                    
                    if not isMatch then
                        isFullyEquipped = false
                        if not failedSlot then
                            failedSlot = slotId
                        end
                    else
                        equippedCount = equippedCount + 1
                    end
                end
            end

            if EqManager.Options.Debug then
                print(string.format("|cFF00FFFFEqManager DEBUG|r:   Result: hasItems=%s, slots=%d, fullyEquipped=%s, failedSlot=%s, equippedCount=%d",
                    tostring(hasAnyItems), slotCount, tostring(isFullyEquipped), tostring(failedSlot), equippedCount))
            end

            -- Only consider valid partial sets that actually declare items
            if hasAnyItems then
                local isActive = false
                for _, a in ipairs(activePartials) do
                    if a == setName then isActive = true; break end
                end
                
                if isFullyEquipped and not isActive then
                    EqManager.Data:AddActivePartialSet(setName)
                    changedState = true
                    print("|cFF00FFFFEqManager|r: Detected partial set |cFFFFFF00" .. setName .. "|r as equipped.")
                    if EqManager.Options.Debug then
                        print("|cFF00FFFFEqManager DEBUG|r:   -> |cFF00FF00ACTIVATING|r set " .. setName)
                    end
                elseif equippedCount == 0 and isActive then
                    EqManager.Data:RemoveActivePartialSet(setName)
                    changedState = true
                    print("|cFF00FFFFEqManager|r: Partial set |cFFFFFF00" .. setName .. "|r no longer equipped.")
                    if EqManager.Options.Debug then
                        print("|cFF00FFFFEqManager DEBUG|r:   -> |cFFFF0000DEACTIVATING|r set " .. setName)
                    end
                end
            end
        end
    end

    if changedState and EqManager.UI and EqManager.UI.frame and EqManager.UI.frame:IsVisible() then
        EqManager.UI:RefreshSetsList()
    end
end

function EqManagerEngine:EquipSet(setName, callback, source)
    self.isInternalSwap = true
    local set = EqManager.Data:GetSet(setName)
    if not set then
        print("|cFF00FFFFEqManager|r: Set not found -> " .. tostring(setName))
        self.isInternalSwap = false
        if callback then callback() end
        return false
    end

    if source then
        print("|cFF00FFFFEqManager|r: Equipping |cFFFFFF00" .. setName .. "|r (caused by: |cFF00FF00" .. source .. "|r)")
    end

    local preservedPartials = {}
    if set.isPartial then
        EqManager.Data:AddActivePartialSet(setName)
    else
        local currentPartials = EqManager.Data:GetActivePartialSets()
        for _, pName in ipairs(currentPartials) do
            local pSet = EqManager.Data:GetSet(pName)
            if pSet and pSet.keepOnBaseSwap then
                table.insert(preservedPartials, pName)
            end
        end
        EqManager.Data:ClearActivePartialSets()
        for _, pName in ipairs(preservedPartials) do
             EqManager.Data:AddActivePartialSet(pName)
        end
        EqManager.Data.db.BaseFullSet = setName
    end
    EqManager.Data.db.CurrentSet = setName

    local finalSlots = {}
    local finalHelmValue = nil
    local finalCloakValue = nil

    for _, slotId in ipairs(self.INVSLOTS) do
        local item = set.slots[slotId]
        if item then finalSlots[slotId] = item end
    end
    if set.affectsHelmet then finalHelmValue = true end
    if set.affectsCloak then finalCloakValue = true end

    -- Overlay preserved partials if this is a base set swap
    if not set.isPartial then
        for _, pName in ipairs(preservedPartials) do
            local pSet = EqManager.Data:GetSet(pName)
            if pSet then
                for _, slotId in ipairs(self.INVSLOTS) do
                    local pItem = pSet.slots[slotId]
                    if pItem then finalSlots[slotId] = pItem end
                end
                if pSet.affectsHelmet then finalHelmValue = true end
                if pSet.affectsCloak then finalCloakValue = true end
            end
        end
    end

    if finalHelmValue ~= nil and finalHelmValue then EqManager.API.ShowHelm(true) end
    if finalCloakValue ~= nil and finalCloakValue then EqManager.API.ShowCloak(true) end

    self.targetState = finalSlots
    self.partialRestores = nil
    self.targetHelm = finalHelmValue
    self.targetCloak = finalCloakValue

    local itemsToSwap = {}
    for _, slotId in ipairs(self.INVSLOTS) do
        local targetItem = finalSlots[slotId]
        if targetItem and targetItem ~= "$NONE" then
            local currentlyEquippedLink = GetInventoryItemLink("player", slotId)

            if targetItem == "VALUE_NONE" or targetItem == "EMPTY" then
                -- Place in bag logic (not fully implemented in core yet)
            else
                local targetId = EqManager.Bags:GetItemIdFromLink(targetItem)
                local targetName = targetItem:match("%[(.-)%]")

                local currentId = currentlyEquippedLink and EqManager.Bags:GetItemIdFromLink(currentlyEquippedLink)
                local currentName = currentlyEquippedLink and currentlyEquippedLink:match("%[(.-)%]")

                local isMatch = false
                if currentId and targetId and currentId == targetId then
                    isMatch = true
                elseif currentName and targetName and currentName == targetName then
                    isMatch = true
                end

                if not currentlyEquippedLink or not isMatch then
                    table.insert(itemsToSwap, { slotId = slotId, targetItem = targetItem })
                end
            end
        end
    end

    if EqManager.UI and EqManager.UI.frame and EqManager.UI.frame:IsVisible() then
        EqManager.UI:RefreshSetsList()
    end

    self:StartProcessingTasks(itemsToSwap, callback)
    return true
end

local function IsTwoHandWeapon(link)
    if type(link) ~= "string" then return false end
    local instantFn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if instantFn then
        local _, _, _, equipLoc = instantFn(link)
        if equipLoc then
            return equipLoc == "INVTYPE_2HWEAPON"
        end
    end
    if EqManager.API and EqManager.API.GetItemInfo then
        local _, _, _, _, _, _, _, _, equipLoc = EqManager.API.GetItemInfo(link)
        return equipLoc == "INVTYPE_2HWEAPON"
    end
    return false
end

local function IsEmptyItem(item)
    return item == "VALUE_NONE" or item == "EMPTY"
end

local function MatchesSlotItem(equipped, item)
    if IsEmptyItem(item) then return equipped == nil end
    if not equipped or not item or item == "$NONE" then return false end
    if equipped == item then return true end

    local currentID = EqManager.Bags:GetItemIdFromLink(equipped)
    local itemID = EqManager.Bags:GetItemIdFromLink(item)
    if currentID and itemID then return currentID == itemID end

    local currentName = equipped:match("%[(.-)%]")
    local itemName = type(item) == "string" and (item:match("%[(.-)%]") or item)
    return currentName ~= nil and currentName == itemName
end

local pairedSlots = { [11] = 12, [12] = 11, [13] = 14, [14] = 13, [16] = 17, [17] = 16 }

local function CanRestoreSlot(task, equipped)
    if not MatchesSlotItem(equipped, task.expectedItem) then return false end

    if task.expectedMainHand and not MatchesSlotItem(GetInventoryItemLink("player", 16), task.expectedMainHand) then
        return false
    end

    if task.checkOffHand then
        local offHand = GetInventoryItemLink("player", 17)
        if offHand and not MatchesSlotItem(offHand, task.expectedOffHand) then return false end
    end

    -- Equipping from the other ring, trinket or weapon slot can disturb that slot.
    local pairedSlot = pairedSlots[task.slotId]
    if pairedSlot and not IsEmptyItem(task.targetItem)
        and MatchesSlotItem(GetInventoryItemLink("player", pairedSlot), task.targetItem) then
        return EqManager.Bags:GetItemLocationForSlot(task.targetItem, task.slotId) == "BAGS"
    end

    return true
end

function EqManagerEngine:UnequipPartialSet(setName, callback, source)
    local active = EqManager.Data:GetActivePartialSets()
    local activeIndex
    for index, name in ipairs(active) do
        if name == setName then
            activeIndex = index
            break
        end
    end

    if not activeIndex then
        if callback then callback() end
        return
    end

    EqManager.Data:RemoveActivePartialSet(setName)

    local baseSet = EqManager.Data.db.BaseFullSet
    local base = baseSet and EqManager.Data:GetSet(baseSet)
    if not base then
        print("|cFF00FFFFEqManager|r: Cannot unequip partial set - no Base Full Set recorded.")
        if callback then callback() end
        return
    end
    self.isInternalSwap = true

    local fallbackSlots = {}
    local coveredByNewerSet = {}
    local finalHelmValue = base.affectsHelmet or nil
    local finalCloakValue = base.affectsCloak or nil
    for slotId, item in pairs(base.slots) do
        fallbackSlots[slotId] = item
    end

    for index, partialName in ipairs(active) do
        local partial = EqManager.Data:GetSet(partialName)
        if partial then
            for slotId, item in pairs(partial.slots) do
                if item ~= "$NONE" then
                    fallbackSlots[slotId] = item
                    if index >= activeIndex then coveredByNewerSet[slotId] = true end
                end
            end
            if partial.affectsHelmet then finalHelmValue = true end
            if partial.affectsCloak then finalCloakValue = true end
        end
    end

    local removed = EqManager.Data:GetSet(setName)
    local restoreFrom = {}
    for slotId, item in pairs(removed and removed.slots or {}) do
        if not coveredByNewerSet[slotId] and MatchesSlotItem(GetInventoryItemLink("player", slotId), item) then
            restoreFrom[slotId] = item
        end
    end

    -- A two-handed partial set can leave the off hand empty without declaring that slot.
    local mainHandBefore = GetInventoryItemLink("player", 16)
    local mainHandAfter = fallbackSlots[16] or "EMPTY"
    local offHandAfter = fallbackSlots[17]
    local restoreDisplacedOffHand = restoreFrom[16] and IsTwoHandWeapon(mainHandBefore)
        and mainHandAfter ~= "$NONE" and not IsTwoHandWeapon(mainHandAfter)
        and not GetInventoryItemLink("player", 17) and not coveredByNewerSet[17]
        and offHandAfter and offHandAfter ~= "$NONE" and not IsEmptyItem(offHandAfter)
    if restoreDisplacedOffHand then
        restoreFrom[17] = "EMPTY"
    end

    local itemsToSwap = {}
    local finalSlots = {}
    local partialRestores = {}
    for _, slotId in ipairs(self.INVSLOTS) do
        local fromItem = restoreFrom[slotId]
        local targetItem = fallbackSlots[slotId] or "EMPTY"
        if fromItem and targetItem ~= "$NONE" and not MatchesSlotItem(GetInventoryItemLink("player", slotId), targetItem) then
            local task = { slotId = slotId, targetItem = targetItem, expectedItem = fromItem }
            if slotId == 16 and IsTwoHandWeapon(targetItem) then
                task.checkOffHand = true
                task.expectedOffHand = restoreFrom[17]
            elseif slotId == 17 and restoreDisplacedOffHand then
                task.expectedMainHand = mainHandAfter
            end
            table.insert(itemsToSwap, task)
            finalSlots[slotId] = targetItem
            partialRestores[slotId] = task
        end
    end

    local msg = "|cFF00FFFFEqManager|r: Unequipping partial set |cFFFFFF00" .. setName .. "|r"
    if source then
        msg = msg .. " (caused by: |cFF00FF00" .. source .. "|r)"
    end
    print(msg .. "...")

    if finalHelmValue ~= nil then EqManager.API.ShowHelm(finalHelmValue) end
    if finalCloakValue ~= nil then EqManager.API.ShowCloak(finalCloakValue) end

    self.targetState = finalSlots
    self.partialRestores = partialRestores
    self.targetHelm = finalHelmValue
    self.targetCloak = finalCloakValue

    EqManager.Data.db.CurrentSet = active[#active] or baseSet
    if EqManager.UI and EqManager.UI.frame and EqManager.UI.frame:IsVisible() then
        EqManager.UI:RefreshSetsList()
    end

    self:StartProcessingTasks(itemsToSwap, callback)
end

function EqManagerEngine:VerifySwap()
    local mismatches = {}
    
    for slotId, targetItem in pairs(self.targetState) do
        local currentlyEquippedLink = GetInventoryItemLink("player", slotId)
        
        local restore = self.partialRestores and self.partialRestores[slotId]
        local isMatch = false
        if restore then
            isMatch = MatchesSlotItem(currentlyEquippedLink, targetItem)
        elseif IsEmptyItem(targetItem) then
            if currentlyEquippedLink == nil then
                isMatch = true
            end
        else
            local targetId = EqManager.Bags:GetItemIdFromLink(targetItem)
            local targetName = targetItem:match("%[(.-)%]")

            local currentId = currentlyEquippedLink and EqManager.Bags:GetItemIdFromLink(currentlyEquippedLink)
            local currentName = currentlyEquippedLink and currentlyEquippedLink:match("%[(.-)%]")

            if currentId and targetId and currentId == targetId then
                isMatch = true
            elseif currentName and targetName and currentName == targetName then
                isMatch = true
            end
        end
        
        if not isMatch and (not restore or CanRestoreSlot(restore, currentlyEquippedLink)) then
            table.insert(mismatches, restore or { slotId = slotId, targetItem = targetItem })
        end
    end
    
    if #mismatches > 0 then
        -- 1. Check if any mismatched item is truly missing from bags
        local actualMismatches = {}
        for _, m in ipairs(mismatches) do
            local loc = EqManager.Bags:GetItemLocationForSlot(m.targetItem, m.slotId)
            if loc == "MISSING" then
                local itemName = m.targetItem:match("%[(.-)%]") or m.targetItem
                print("|cFF00FFFFEqManager|r: |cFFFF8800Warning|r: Item |cFFFFFF00" .. itemName .. "|r is missing from your bags. Skipping.")
            else
                table.insert(actualMismatches, m)
            end
        end

        if #actualMismatches == 0 then
            self:FinishSwap()
            return
        end
        
        mismatches = actualMismatches

        -- 2. Handle retries
        local isBusy = not EqManager.Queue:CanSwitch()
        if isBusy then
            -- While busy (casting/smelting), we retry indefinitely on events without incrementing failures
            if EqManager.Options.Debug then
                print("|cFF00FFFFEqManager DEBUG|r: Verification failed while busy. Re-queuing and waiting for next event...")
            end
        else
            self.consecutiveIdleFailures = self.consecutiveIdleFailures + 1
            if self.consecutiveIdleFailures >= 10 then
                print("|cFF00FFFFEqManager|r: |cFFFF0000Error|r: Failed to swap some items after 10 idle attempts.")
                for _, m in ipairs(mismatches) do
                     local itemName = m.targetItem:match("%[(.-)%]") or m.targetItem
                     print("  - Slot " .. m.slotId .. ": " .. tostring(itemName))
                end
                self:FinishSwap()
                return
            end

            if EqManager.Options.Debug then
                print("|cFF00FFFFEqManager DEBUG|r: Verification failed while idle. Retrying (Idle Attempt " .. self.consecutiveIdleFailures .. "/10)...")
            end
        end

        -- Re-add mismatched items to tasks
        local tasks = EqManager.Data.db.PendingTasks or {}
        for _, m in ipairs(mismatches) do
            table.insert(tasks, m)
        end
        EqManager.Data.db.PendingTasks = tasks
        
        -- Call ProcessNextTask; if we are busy, it will pause and wait for the next event
        self:ProcessNextTask()
        return
    end
    
    self:FinishSwap()
end

function EqManagerEngine:FinishSwap()
    self.isInternalSwap = false
    self.lastInternalSwapTime = GetTime()
    self.targetState = {}
    self.partialRestores = nil
    self.targetHelm = nil
    self.targetCloak = nil
    self.consecutiveIdleFailures = 0
    
    if self.currentCallback then 
        local cb = self.currentCallback
        self.currentCallback = nil
        cb() 
    end
end

function EqManagerEngine:StartProcessingTasks(items, callback)
    if not items or #items == 0 then
        self.isInternalSwap = false
        self.lastInternalSwapTime = GetTime()
        if callback then callback() end
        return
    end

    EqManager.Data.db.PendingTasks = items
    self.consecutiveIdleFailures = 0
    self.currentCallback = callback
    self:ProcessNextTask()
end

function EqManagerEngine:ProcessNextTask()
    local tasks = EqManager.Data.db.PendingTasks
    if not tasks or #tasks == 0 then
        self:VerifySwap()
        return
    end

    if not EqManager.Queue:CanSwitch() then
        self.isPaused = true
        return
    end

    local task = table.remove(tasks, 1)
    
    if not task.expectedItem or CanRestoreSlot(task, GetInventoryItemLink("player", task.slotId)) then
        if IsEmptyItem(task.targetItem) then
            if GetInventoryItemLink("player", task.slotId) then
                if EqManager.Options.Debug then
                    print("|cFF00FFFFEqManager DEBUG|r: Unequipping slot " .. task.slotId)
                end
                ClearCursor()
                PickupInventoryItem(task.slotId)
                PutItemInBackpack()
                ClearCursor()
            end
        else
            EqManager.API.EquipItemByName(task.targetItem, task.slotId)
        end
    end

    local delay = EqManager.Options.SwapDelay or 0
    if delay > 0 then
        C_Timer.After(delay, function() self:ProcessNextTask() end)
    else
        self:ProcessNextTask()
    end
end

function EqManagerEngine:ResumeSwapping()
    if #EqManager.Data.db.PendingTasks > 0 and self.isPaused then
        self.isPaused = false
        self.needsResumeMessage = true
        
        local delay = EqManager.Options.SwapDelay or 0.25
        if delay > 0 then
            C_Timer.After(delay, function()
                -- Ensure we are still not paused and still have tasks
                if not self.isPaused and #EqManager.Data.db.PendingTasks > 0 then
                    self.isInternalSwap = true
                    self:ProcessNextTask()
                end
            end)
        else
            self.isInternalSwap = true
            self:ProcessNextTask()
        end
    end
end

function EqManagerEngine:OnEquipmentChanged(slotId, hasItem)
    if self.isInternalSwap or (GetTime() - self.lastInternalSwapTime < 1.0) then 
        -- Smart Messaging: Only print resume message when a swap actually succeeds
        if self.isInternalSwap and self.needsResumeMessage then
            local now = GetTime()
            if now - self.lastResumedMessageTime > 5 then
                print("|cFF00FFFFEqManager|r: Resuming equipment swaps...")
                self.lastResumedMessageTime = now
            end
            self.needsResumeMessage = false
        end

        self.deferredSlots = self.deferredSlots or {}
        self.deferredSlots[slotId] = true
        
        if not self.deferredCheckPending then
            self.deferredCheckPending = true
            C_Timer.After(1.1, function()
                self.deferredCheckPending = false
                self:CheckAutoDetectSets()
                
                for dSlotId, _ in pairs(self.deferredSlots) do
                    self:RunAutoUpdate(dSlotId)
                end
                wipe(self.deferredSlots)
            end)
        end
        return 
    end
    
    self:CheckAutoDetectSets()
    self:RunAutoUpdate(slotId)
end

function EqManagerEngine:RunAutoUpdate(slotId)
    local condition = EqManager.Options.AutoUpdateCondition or "CHARACTER"
    if condition == "DISABLED" then return end

    if condition == "CHARACTER" then
        if not PaperDollFrame or not PaperDollFrame:IsVisible() then return end
    elseif condition == "SETS" then
        local frame = EqManager.UI and EqManager.UI.frame
        if not frame or not frame:IsVisible() then return end
    elseif condition == "BOTH" then
        local pdVisible = PaperDollFrame and PaperDollFrame:IsVisible()
        local frame = EqManager.UI and EqManager.UI.frame
        local mainVisible = frame and frame:IsVisible()
        if not pdVisible and not mainVisible then return end
    end
    -- "ALWAYS" falls through to execute update logic

    -- 1. Identify Which Set Should be Updated
    -- Priority: Active Partial Set covering this slot > CurrentSet (if full) > BaseFullSet
    local targetSet = nil
    local targetSetName = nil

    local activePartials = EqManager.Data:GetActivePartialSets()
    for i = #activePartials, 1, -1 do
        local partialName = activePartials[i]
        local pSet = EqManager.Data:GetSet(partialName)
        if pSet and pSet.slots[slotId] then
            targetSet = pSet
            targetSetName = partialName
            break
        end
    end

    if not targetSet then
        local currentSetName = EqManager.Data.db.CurrentSet
        if currentSetName then
            local candSet = EqManager.Data:GetSet(currentSetName)
            if candSet and not candSet.isPartial then
                targetSet = candSet
                targetSetName = currentSetName
            end
        end
    end

    if not targetSet then
        local baseSetName = EqManager.Data.db.BaseFullSet
        if baseSetName then
            local baseSet = EqManager.Data:GetSet(baseSetName)
            if baseSet and not baseSet.isPartial then
                targetSet = baseSet
                targetSetName = baseSetName
            end
        end
    end

    if not targetSet then return end

    local link = GetInventoryItemLink("player", slotId)
    if not targetSet.isPartial and slotId == 17 and link == nil then
        for _, partialName in ipairs(activePartials) do
            local pSet = EqManager.Data:GetSet(partialName)
            if pSet and pSet.slots[16] and IsTwoHandWeapon(GetInventoryItemLink("player", 16)) then
                return
            end
        end
    end

    local newItem = link or "EMPTY"

    -- 2. Update the target set
    local currentInSet = targetSet.slots[slotId]
    if currentInSet ~= newItem then
        targetSet.slots[slotId] = newItem

        print("|cFF00FFFFEqManager|r: Auto-updated |cFFFFFF00" .. (link or "(Empty)") .. "|r in set |cFFFFFF00" .. targetSetName .. "|r.")

        if EqManager.Options.Debug then
            print(string.format("|cFF00FFFFEqManager DEBUG|r: Auto-Updated slot %d in set |cFFFFFF00%s|r to %s",
                slotId, targetSetName, link or "(Empty)"))
        end

        if EqManager.UI and EqManager.UI.frame and EqManager.UI.frame:IsVisible() then
            EqManager.UI:RefreshSetsList()
        end

        -- Trigger highlight refresh immediately
        if EqManager.PaperDoll then
            EqManager.PaperDoll:UpdateHighlights()
        end
    end
end
