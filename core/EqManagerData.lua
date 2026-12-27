--[[
    EqManagerData.lua
    Manages DB schema initialization and interactions with SavedVariables.
]]

EqManagerData = {}
EqManager:RegisterModule("Data", EqManagerData)

local function DeepCopy(val, seen)
    if type(val) ~= "table" then return val end
    seen = seen or {}
    if seen[val] then return seen[val] end
    local copy = {}
    seen[val] = copy
    for k, v in pairs(val) do
        copy[DeepCopy(k, seen)] = DeepCopy(v, seen)
    end
    return copy
end

local function ExtractItemId(link)
    if not link or link == "" or link == "EMPTY" or link == "VALUE_NONE" or link == "$NONE" then
        return nil
    end
    local id = tonumber(link)
    if id then return id end
    if type(link) == "string" then
        local itemId = link:match("item:(%d+)")
        if itemId then return tonumber(itemId) end
    end
    return nil
end

local function GetCurrentInventoryItemIds()
    local equippedIds = {}
    local ownedIds = {}
    for slotId = 1, 19 do
        local link = GetInventoryItemLink and GetInventoryItemLink("player", slotId)
        local id = ExtractItemId(link)
        if id then
            equippedIds[id] = true
            ownedIds[id] = true
        end
    end

    local getNumSlots = EqManager.API and EqManager.API.GetContainerNumSlots
    local getLink = EqManager.API and EqManager.API.GetContainerItemLink
    if getNumSlots and getLink then
        for bag = 0, (NUM_BAG_SLOTS or 4) do
            local numSlots = getNumSlots(bag)
            if numSlots and numSlots > 0 then
                for slot = 1, numSlots do
                    local link = getLink(bag, slot)
                    local id = ExtractItemId(link)
                    if id then
                        ownedIds[id] = true
                    end
                end
            end
        end
    end
    return equippedIds, ownedIds
end

local function ScoreLegacyStoreMatch(legacyStore, equippedIds, ownedIds)
    if type(legacyStore) ~= "table" then return false, 0, 0 end
    local sets = legacyStore.Sets or legacyStore["FIELD_SETS"]
    if type(sets) ~= "table" or next(sets) == nil then
        return false, 0, 0
    end

    local uniqueItems = {}
    local totalUnique = 0
    local totalOwned = 0
    local totalEquipped = 0
    local bestSetRatio = 0

    for _, setData in pairs(sets) do
        if type(setData) == "table" then
            local slots = setData.slots or setData["FIELD_SLOTS"]
            if type(slots) == "table" then
                local setUnique = {}
                local setTotal = 0
                local setOwned = 0
                for _, itemString in pairs(slots) do
                    local id = ExtractItemId(itemString)
                    if id then
                        if not setUnique[id] then
                            setUnique[id] = true
                            setTotal = setTotal + 1
                            if ownedIds[id] then setOwned = setOwned + 1 end
                        end
                        if not uniqueItems[id] then
                            uniqueItems[id] = true
                            totalUnique = totalUnique + 1
                            if ownedIds[id] then totalOwned = totalOwned + 1 end
                            if equippedIds[id] then totalEquipped = totalEquipped + 1 end
                        end
                    end
                end
                if setTotal > 0 then
                    local ratio = setOwned / setTotal
                    if ratio > bestSetRatio then bestSetRatio = ratio end
                end
            end
        end
    end

    if totalUnique == 0 then
        return false, 0, 0
    end

    local isMatch = (totalEquipped >= 2)
        or (totalUnique == 1 and totalOwned == 1)
        or (totalOwned >= 3 and bestSetRatio >= 0.3)

    return isMatch, totalOwned, totalEquipped
end

function EqManagerData:Init()
    EM_CHAR_DATA = EM_CHAR_DATA or {}

    local charStore = EM_CHAR_DATA
    self.db = charStore

    charStore.Options = charStore.Options or {}
    self:MigrateOptions()

    self:PerformMigrations()

    charStore.Sets = charStore.Sets or {}
    charStore.Events = charStore.Events or {}
    charStore.InventoryCache = charStore.InventoryCache or {}

    charStore.CurrentSet = charStore.CurrentSet or nil
    charStore.BaseFullSet = charStore.BaseFullSet or nil
    charStore.ActivePartialSets = charStore.ActivePartialSets or {}
    charStore.SetOrder = charStore.SetOrder or nil
    charStore.PendingTasks = charStore.PendingTasks or {}
    charStore.LastAFKState = charStore.LastAFKState or false

    -- Expose character-specific options as EqManager.Options for easy access
    EqManager.Options = charStore.Options
end

function EqManagerData:TryMigrateFromGlobal()
    local charStore = self.db
    if not charStore or charStore.MigratedFromGlobal then return false end

    -- If this character already has per-character sets or events, do not overwrite them
    if (charStore.Sets and next(charStore.Sets) ~= nil) or (charStore.Events and next(charStore.Events) ~= nil) then
        charStore.MigratedFromGlobal = true
        return false
    end

    if type(EM_DATA) ~= "table" then
        charStore.MigratedFromGlobal = true
        return false
    end

    local realm = GetRealmName and GetRealmName() or ""
    local char = UnitName and UnitName("player") or ""
    if char == "" then return false end

    local playerGUID = UnitGUID and UnitGUID("player") or nil

    -- Collect candidate legacy buckets for this character name:
    -- exact realm, empty-string realm (from early ADDON_LOADED), and "Unknown" fallback.
    local candidates = {}
    local seenStores = {}
    local function addCandidate(realmKey, priority)
        if realmKey ~= nil and type(EM_DATA[realmKey]) == "table" and type(EM_DATA[realmKey][char]) == "table" then
            local store = EM_DATA[realmKey][char]
            if not seenStores[store] then
                seenStores[store] = true
                if not store._migratedToGUID or store._migratedToGUID == playerGUID then
                    table.insert(candidates, { store = store, priority = priority })
                end
            end
        end
    end

    if realm ~= "" then addCandidate(realm, 2) end
    addCandidate("", 1)
    addCandidate("Unknown", 0)

    if #candidates == 0 then
        charStore.MigratedFromGlobal = true
        return false
    end

    -- Verify ownership against currently equipped/bag items so characters that share
    -- a UnitName("player") never inherit another character's sets.
    local equippedIds, ownedIds = GetCurrentInventoryItemIds()
    if next(ownedIds) == nil then
        -- Inventory not yet populated; wait for a future login/reload rather than misclassifying
        return false
    end

    local bestCandidate = nil
    local bestScore = -1
    local bestPriority = -1

    for _, cand in ipairs(candidates) do
        local isMatch, totalOwned, totalEquipped = ScoreLegacyStoreMatch(cand.store, equippedIds, ownedIds)
        if isMatch then
            local score = totalOwned * 10 + totalEquipped
            if score > bestScore or (score == bestScore and cand.priority > bestPriority) then
                bestCandidate = cand.store
                bestScore = score
                bestPriority = cand.priority
            end
        end
    end

    if not bestCandidate then
        charStore.MigratedFromGlobal = true
        return false
    end

    -- Deep-copy legacy character data into per-character storage
    if type(bestCandidate.Sets) == "table" then
        charStore.Sets = DeepCopy(bestCandidate.Sets)
    end
    if type(bestCandidate["FIELD_SETS"]) == "table" then
        charStore["FIELD_SETS"] = DeepCopy(bestCandidate["FIELD_SETS"])
    end
    if type(bestCandidate.Events) == "table" then
        charStore.Events = DeepCopy(bestCandidate.Events)
    end
    if type(bestCandidate["FIELD_EVENTS"]) == "table" then
        charStore["FIELD_EVENTS"] = DeepCopy(bestCandidate["FIELD_EVENTS"])
    end
    if type(bestCandidate.SetOrder) == "table" then
        charStore.SetOrder = DeepCopy(bestCandidate.SetOrder)
    end
    if type(bestCandidate.ActivePartialSets) == "table" then
        charStore.ActivePartialSets = DeepCopy(bestCandidate.ActivePartialSets)
    end
    if bestCandidate.CurrentSet ~= nil then
        charStore.CurrentSet = bestCandidate.CurrentSet
    end
    if bestCandidate.BaseFullSet ~= nil then
        charStore.BaseFullSet = bestCandidate.BaseFullSet
    end
    if bestCandidate.LastAFKState ~= nil then
        charStore.LastAFKState = bestCandidate.LastAFKState
    end
    if type(bestCandidate.Options) == "table" then
        charStore.Options = charStore.Options or {}
        for k, v in pairs(bestCandidate.Options) do
            charStore.Options[k] = DeepCopy(v)
        end
        EqManager.Options = charStore.Options
    end

    self:MigrateOptions()
    self:PerformMigrations()

    if playerGUID then
        bestCandidate._migratedToGUID = playerGUID
    end
    charStore.MigratedFromGlobal = true

    print("|cFF00FFFFEqManager|r: Migrated character sets to per-character storage.")

    if EqManager.Bags then
        EqManager.Bags:RefreshCache()
        if EqManager.Hooks then EqManager.Hooks:RefreshBags() end
    end
    if EqManager.UI and EqManager.UI.frame and EqManager.UI.frame:IsVisible() then
        EqManager.UI:RefreshSetsList()
    end
    if EqManager.PaperDoll then
        EqManager.PaperDoll:UpdateHighlights()
    end

    return true
end

function EqManagerData:MigrateOptions()
    local options = self.db.Options

    -- If local options are empty but global EM_OPTIONS has data, migrate it
    -- Note: EM_OPTIONS will eventually be removed from .toc, but this handles the transition.
    if EM_OPTIONS and type(EM_OPTIONS) == "table" and not EM_OPTIONS[GetRealmName()] then
        -- This is the legacy flat EM_OPTIONS
        for k, v in pairs(EM_OPTIONS) do
            if options[k] == nil then
                options[k] = v
            end
        end
    end

    if options.ShowTooltips == nil then options.ShowTooltips = true end
    if options.ShowUI == nil then options.ShowUI = false end
    if options.AutoUpdateCondition == nil then
        if options.AutoUpdateBaseSet == false then
            options.AutoUpdateCondition = "DISABLED"
        else
            options.AutoUpdateCondition = "CHARACTER"
        end
    end
    if options.SwapDelay == nil then options.SwapDelay = 0.25 end
    if options.BagDimmingMode == nil then
        if options.EnableBagDimming == true then
            options.BagDimmingMode = "NON_SET"
        else
            options.BagDimmingMode = "DISABLED"
        end
    end
    options.EnableBagDimming = nil -- Cleanup legacy flag
end

function EqManagerData:PerformMigrations(realm, char)
    local charStore = self.db
    if not charStore then return end

    realm = realm or (GetRealmName and GetRealmName()) or ""
    char = char or (UnitName and UnitName("player")) or ""

    -- 1. Import Legacy EqManager / GearEquipper EqManager sets (FIELD_SETS)
    if charStore["FIELD_SETS"] then
        print("|cFF00FFFFEqManager|r: Migrating legacy datasets to clean-room schema...")
        charStore.Sets = charStore.Sets or {}
        for setName, setData in pairs(charStore["FIELD_SETS"]) do
            if setName and setData and not charStore.Sets[setName] then
                local newSlots = {}
                local oldSlots = setData["FIELD_SLOTS"] or {}
                local oldStates = setData["FIELD_SLOTSTATES"] or {}
                local isPartial = setData["FIELD_OPT_PARTIAL"] or false

                for slotId, itemString in pairs(oldSlots) do
                    -- For partials, only preserve slots that were explicitly active
                    if not isPartial or oldStates[slotId] == nil or oldStates[slotId] == true then
                        newSlots[slotId] = itemString
                    end
                end

                charStore.Sets[setName] = {
                    slots = newSlots,
                    isPartial = isPartial,
                    affectsHelmet = setData["FIELD_AFFECTS_HELMET"] or false,
                    affectsCloak = setData["FIELD_AFFECTS_CLOAK"] or false,
                }
            end
        end
        charStore["FIELD_SETS"] = nil
    end

    -- Cleanup other legacy EM fields to prevent DB bloat
    if charStore["FIELD_EVENTS"] then
        charStore.Events = charStore["FIELD_EVENTS"]
        charStore["FIELD_EVENTS"] = nil
    end
    charStore["FIELD_INVENTORY"] = nil
    charStore["FIELD_BANK"] = nil
    charStore["FIELD_IGNOREDSLOTS"] = nil
    charStore["FIELD_CURRENTSET"] = nil
    charStore["FIELD_LASTSET"] = nil
    charStore["FIELD_BASEFULLSET"] = nil
    charStore["FIELD_ACTIVEPARTIALSETS"] = nil

    -- 2. Import external GearQuipper sets
    -- Often GearQuipper stores per character directly in gearquipper_sets or GearquipperDB
    if realm ~= "" and char ~= "" and _G["gearquipper_sets"] then
        print("|cFF00FFFFEqManager|r: Importing GearQuipper generic sets...")
        charStore.Sets = charStore.Sets or {}
        -- Detect structure: [realm][char] or flat [setName]
        local gqSets = _G["gearquipper_sets"]
        if _G["gearquipper_sets"][realm] and _G["gearquipper_sets"][realm][char] then
            gqSets = _G["gearquipper_sets"][realm][char]
        end

        for setName, setData in pairs(gqSets) do
            if type(setData) == "table" and not self:FindSetName(setName) then
                charStore.Sets[setName] = {
                    slots = setData or {},
                    isPartial = false,
                    affectsHelmet = false,
                    affectsCloak = false,
                }
            end
        end
        -- We won't nil gearquipper_sets in case the user still tests both mods
    end
    if realm ~= "" and char ~= "" and _G["GQ_DATA"] and _G["GQ_DATA"][realm] and _G["GQ_DATA"][realm][char] then
        print("|cFF00FFFFEqManager|r: Importing GQ_DATA generic sets...")
        charStore.Sets = charStore.Sets or {}
        local gqSets = _G["GQ_DATA"][realm][char]
        for setName, setData in pairs(gqSets) do
            if type(setData) == "table" and not self:FindSetName(setName) then
                charStore.Sets[setName] = {
                    slots = setData or {},
                    isPartial = false,
                    affectsHelmet = false,
                    affectsCloak = false,
                }
            end
        end
    end

    -- 3. Normalize all existing sets to use strictly integer keys for slots
    --    Also strip invalid slot 0 (WoW serializer artifact for sparse tables)
    if charStore.Sets then
        for _, setData in pairs(charStore.Sets) do
            if setData.slots then
                local norm = {}
                for k, v in pairs(setData.slots) do
                    local numKey = tonumber(k)
                    if numKey and numKey >= 1 and numKey <= 19 then
                        norm[numKey] = v
                    end
                end
                setData.slots = norm
            end
        end
    end

    -- A selected or active partial can never be the fallback for its own removal.
    local base = charStore.Sets and charStore.Sets[charStore.BaseFullSet]
    if base and base.isPartial then charStore.BaseFullSet = nil end

    -- 4. Migrate Event-level SHAPESHIFT/SHAPESHIFT_OUT conditions to Action-level conditions,
    --    and merge duplicate SHAPESHIFT/SHAPESHIFT_OUT events.
    if charStore.Events then
        local mergedShapeshift = nil
        local mergedShapeshiftOut = nil
        local newEvents = {}

        for _, ev in ipairs(charStore.Events) do
            if ev.type == "SHAPESHIFT" then
                if not mergedShapeshift then
                    mergedShapeshift = { type = "SHAPESHIFT", actions = {} }
                    table.insert(newEvents, mergedShapeshift)
                end
                local cond = ev.subType or "ANY"
                if ev.actions then
                    for _, act in ipairs(ev.actions) do
                        if type(act) == "table" then
                            act.stance = act.stance or cond
                        elseif type(act) == "string" then
                            act = { setName = act, pvp = "ANY", location = "ANY", stance = cond }
                        end
                        table.insert(mergedShapeshift.actions, act)
                    end
                end
            elseif ev.type == "SHAPESHIFT_OUT" then
                if not mergedShapeshiftOut then
                    mergedShapeshiftOut = { type = "SHAPESHIFT_OUT", actions = {} }
                    table.insert(newEvents, mergedShapeshiftOut)
                end
                local cond = ev.subType or "ANY"
                if ev.actions then
                    for _, act in ipairs(ev.actions) do
                        if type(act) == "table" then
                            act.stance = act.stance or cond
                        elseif type(act) == "string" then
                            act = { setName = act, pvp = "ANY", location = "ANY", stance = cond }
                        end
                        table.insert(mergedShapeshiftOut.actions, act)
                    end
                end
            else
                table.insert(newEvents, ev)
            end
        end
        charStore.Events = newEvents
    end
    self:RenameCaseDuplicateSets()
end

local function RewriteSetReferences(db, rename)
    local function RenameAction(target)
        if type(target) ~= "string" then return target end
        if target:sub(1, 4) == "[-] " then
            local name = rename(target:sub(5))
            return name and ("[-] " .. name) or target
        end
        return rename(target) or target
    end

    db.CurrentSet = rename(db.CurrentSet) or db.CurrentSet
    db.BaseFullSet = rename(db.BaseFullSet) or db.BaseFullSet
    for _, field in ipairs({ "SetOrder", "ActivePartialSets" }) do
        for index, name in ipairs(db[field] or {}) do
            db[field][index] = rename(name) or name
        end
    end
    for _, event in ipairs(db.Events or {}) do
        event.setName = RenameAction(event.setName)
        for index, action in ipairs(event.actions or {}) do
            if type(action) == "table" then
                action.setName = RenameAction(action.setName)
            elseif type(action) == "string" then
                event.actions[index] = RenameAction(action)
            end
        end
    end

    for _, entry in ipairs(EqManager.Queue and EqManager.Queue.pendingQueue or {}) do
        entry.action = RenameAction(entry.action)
    end
end

function EqManagerData:RenameCaseDuplicateSets()
    local db = self.db
    if not db.Sets then return end

    local names, reserved = {}, {}
    for name in pairs(db.Sets) do
        if type(name) == "string" then
            table.insert(names, name)
            reserved[name:lower()] = true
        end
    end
    table.sort(names)

    local seen, renamed = {}, {}
    for _, name in ipairs(names) do
        local key = name:lower()
        if seen[key] then
            local suffix, replacement = 2, name .. " (2)"
            while reserved[replacement:lower()] do
                suffix = suffix + 1
                replacement = name .. " (" .. suffix .. ")"
            end
            reserved[replacement:lower()] = true
            renamed[name] = replacement
            db.Sets[replacement], db.Sets[name] = db.Sets[name], nil
        end
        seen[key] = true
    end
    if not next(renamed) then return end

    RewriteSetReferences(db, function(name) return renamed[name] end)

    -- GearQuipper's saved bindings still refer to the original spelling.
    db.CaseDuplicateRenames = db.CaseDuplicateRenames or {}
    for original, current in pairs(db.CaseDuplicateRenames) do
        db.CaseDuplicateRenames[original] = renamed[current] or current
    end
    for original, current in pairs(renamed) do
        db.CaseDuplicateRenames[original] = current
        print(("|cFF00FFFFEqManager|r: Renamed duplicate set %q to %q."):format(original, current))
    end
end

-- Sets Data API
function EqManagerData:GetSetNames()
    if not self.db.SetOrder then
        -- Initial population: Full sets first (alphabetical), then Partial sets (alphabetical)
        local full = {}
        local partial = {}
        for name, data in pairs(self.db.Sets) do
            if data.isPartial then
                table.insert(partial, name)
            else
                table.insert(full, name)
            end
        end
        table.sort(full)
        table.sort(partial)

        self.db.SetOrder = {}
        for _, name in ipairs(full) do table.insert(self.db.SetOrder, name) end
        for _, name in ipairs(partial) do table.insert(self.db.SetOrder, name) end
    end

    -- Sync check
    local order = self.db.SetOrder
    local exists = {}
    local synced = {}
    for _, name in ipairs(order) do
        if self.db.Sets[name] then
            table.insert(synced, name)
            exists[name] = true
        end
    end

    local missing = {}
    for name, _ in pairs(self.db.Sets) do
        if not exists[name] then
            table.insert(missing, name)
        end
    end
    if #missing > 0 then
        table.sort(missing)
        for _, name in ipairs(missing) do
            table.insert(synced, name)
        end
    end
    self.db.SetOrder = synced
    return self.db.SetOrder
end

function EqManagerData:MoveSet(setName, direction)
    local order = self:GetSetNames() -- ensures synced
    if not order then return end

    local idx
    for i, name in ipairs(order) do
        if name == setName then
            idx = i
            break
        end
    end
    if not idx then return end

    local targetIdx = idx + direction
    if targetIdx < 1 or targetIdx > #order then return end

    order[idx], order[targetIdx] = order[targetIdx], order[idx]
end

function EqManagerData:FindSetName(setName)
    if type(setName) ~= "string" or not self.db.Sets then return end
    if self.db.Sets[setName] then return setName end
    local match, canonical = setName:lower(), nil
    for name in pairs(self.db.Sets) do
        if type(name) == "string" and name:lower() == match and (not canonical or name < canonical) then
            canonical = name
        end
    end
    return canonical
end

function EqManagerData:GetSet(setName)
    return self.db.Sets[self:FindSetName(setName)]
end

function EqManagerData:RenameSet(oldName, newName)
    oldName = self:FindSetName(oldName)
    if not oldName then return false, "The set no longer exists." end

    newName = type(newName) == "string" and newName:match("^%s*(.-)%s*$") or ""
    if newName == "" then return false, "Enter a set name." end
    if newName:sub(1, 4) == "[-] " then return false, "Choose a set name without the unequip prefix." end
    local existing = self:FindSetName(newName)
    if existing and existing ~= oldName then return false, "A set with that name already exists." end
    if newName == oldName then return true end

    local db = self.db
    local oldKey = oldName:lower()
    local function RenameReference(name)
        if type(name) == "string" and name:lower() == oldKey then return newName end
    end
    RewriteSetReferences(db, RenameReference)
    db.Sets[newName], db.Sets[oldName] = db.Sets[oldName], nil

    -- Keep old GearQuipper imports pointing at the same set across repeated renames.
    db.CaseDuplicateRenames = db.CaseDuplicateRenames or {}
    for original, current in pairs(db.CaseDuplicateRenames) do
        db.CaseDuplicateRenames[original] = RenameReference(current) or current
    end
    db.CaseDuplicateRenames[oldName] = newName

    if EqManager.Bags then
        EqManager.Bags:RefreshCache()
        if EqManager.Hooks then EqManager.Hooks:RefreshBags() end
    end
    return true
end

function EqManagerData:SetPartial(setName, isPartial)
    setName = self:FindSetName(setName)
    if not setName then return end
    local set = self.db.Sets[setName]
    set.isPartial = not not isPartial
    if set.isPartial and self.db.BaseFullSet == setName then self.db.BaseFullSet = nil end
end

function EqManagerData:SaveSet(setName, itemStrings, opts)
    local existing = self:FindSetName(setName)
    if existing and existing ~= setName then return false end
    local set = self.db.Sets[setName] or {
        isPartial = false, affectsHelmet = false, affectsCloak = false,
        keepOnBaseSwap = false, autoDetect = false,
    }
    -- Equipment-only saves leave the set type and rule settings intact.
    set.slots = itemStrings
    for _, key in ipairs({ "affectsHelmet", "affectsCloak", "keepOnBaseSwap", "autoDetect", "activeWhile" }) do
        if opts and opts[key] ~= nil then set[key] = opts[key] end
    end
    self.db.Sets[setName] = set
    if opts and opts.isPartial ~= nil then self:SetPartial(setName, opts.isPartial) end
    if EqManager.Bags then
        EqManager.Bags:RefreshCache()
        if EqManager.Hooks then EqManager.Hooks:RefreshBags() end
    end
    return true
end

function EqManagerData:RemoveSet(setName)
    setName = self:FindSetName(setName)
    if not setName then return end
    self.db.Sets[setName] = nil
    if EqManager.Bags then
        EqManager.Bags:RefreshCache()
        if EqManager.Hooks then EqManager.Hooks:RefreshBags() end
    end
end

-- Active Partial Management
function EqManagerData:GetActivePartialSets()
    return self.db.ActivePartialSets
end

function EqManagerData:ClearActivePartialSets()
    self.db.ActivePartialSets = {}
end

function EqManagerData:AddActivePartialSet(setName)
    for _, name in ipairs(self.db.ActivePartialSets) do
        if name == setName then return end
    end
    table.insert(self.db.ActivePartialSets, setName)
end

function EqManagerData:RemoveActivePartialSet(setName)
    for i, name in ipairs(self.db.ActivePartialSets) do
        if name == setName then
            table.remove(self.db.ActivePartialSets, i)
            break
        end
    end
end

-- Event Bindings Management
function EqManagerData:GetEvents()
    for _, ev in ipairs(self.db.Events) do
        if not ev.actions then
            ev.actions = {}
            if ev.setName then
                table.insert(ev.actions, { setName = ev.setName, pvp = "ANY", location = "ANY", stance = "ANY" })
                ev.setName = nil
            end
        else
            for i, action in ipairs(ev.actions) do
                if type(action) == "string" then
                    ev.actions[i] = { setName = action, pvp = "ANY", location = "ANY", stance = "ANY" }
                else
                    action.location = action.location or "ANY"
                    action.stance = action.stance or "ANY"
                end
            end
        end
    end
    return self.db.Events
end

function EqManagerData:AddEvent(type, subType)
    -- Check for exact duplicate event trigger
    for _, ev in ipairs(self.db.Events) do
        if ev.type == type and ev.subType == subType then return false end
    end
    table.insert(self.db.Events, {
        type = type,
        subType = subType,
        actions = {}
    })
    return true
end

function EqManagerData:RemoveEvent(index)
    if self.db.Events[index] then
        table.remove(self.db.Events, index)
    end
end

local function SameConditions(a, b)
    for _, key in ipairs({ "pvp", "location", "stance", "mount" }) do
        if (a[key] or "ANY") ~= (b[key] or "ANY") then return false end
    end
    for name in pairs(a.biomes or {}) do
        if not (b.biomes and b.biomes[name]) then return false end
    end
    for name in pairs(b.biomes or {}) do
        if not (a.biomes and a.biomes[name]) then return false end
    end
    return true
end

function EqManagerData:SaveEventAction(eventIndex, actionIndex, changes)
    local ev = self:GetEvents()[eventIndex]
    if not ev or (actionIndex and not ev.actions[actionIndex]) then return false end

    local action = { pvp = "ANY", location = "ANY", stance = "ANY", mount = "ANY" }
    for key, value in pairs(ev.actions[actionIndex] or {}) do action[key] = value end
    for key, value in pairs(changes) do action[key] = value end
    if not action.setName then return false end
    local unequip = action.setName:sub(1, 4) == "[-] "
    local canonical = self:FindSetName(unequip and action.setName:sub(5) or action.setName)
    if canonical then action.setName = unequip and ("[-] " .. canonical) or canonical end
    if action.biomes then
        local selected = {}
        for name, enabled in pairs(action.biomes) do
            if enabled then selected[name] = true end
        end
        action.biomes = next(selected) and selected or nil
    end
    for i, other in ipairs(ev.actions) do
        if i ~= actionIndex and other.setName and other.setName:lower() == action.setName:lower()
            and SameConditions(other, action) then
            return false
        end
    end
    ev.actions[actionIndex or #ev.actions + 1] = action
    return true
end

function EqManagerData:AddEventAction(eventIndex, targetSet, pvp, location, stance)
    return self:SaveEventAction(eventIndex, nil, {
        setName = targetSet, pvp = pvp, location = location, stance = stance,
    })
end

function EqManagerData:UpdateEventAction(eventIndex, actionIndex, actionData)
    if not actionIndex then return false end
    return self:SaveEventAction(eventIndex, actionIndex, actionData)
end

function EqManagerData:RemoveEventAction(eventIndex, actionIndex)
    local ev = self.db.Events[eventIndex]
    if ev and ev.actions and ev.actions[actionIndex] then
        table.remove(ev.actions, actionIndex)
    end
end
