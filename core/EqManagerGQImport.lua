--[[
    EqManagerGQImport.lua
    Handles detection, import of GearQuipper sets/events, and runtime disablement of GQ.
]]

EqManagerGQImport = {}
EqManager:RegisterModule("GQImport", EqManagerGQImport)

-- GQ event type -> EqManager event type mapping
local GQ_EVENT_MAP = {
    EVENT_MOUNT         = "MOUNT",
    EVENT_DISMOUNT      = "DISMOUNT",
    EVENT_STEALTH       = "STEALTH_ENTER",
    EVENT_UNSTEALTH     = "STEALTH_LEAVE",
    EVENT_COMBAT_ENTER  = "COMBAT_ENTER",
    EVENT_COMBAT_LEAVE  = "COMBAT_LEAVE",
    EVENT_ZONE_ENTER    = "ZONE_ENTER",
    EVENT_ZONE_LEAVE    = "ZONE_LEAVE",
    EVENT_PVP_ENABLE    = "PVP_ENTER",
    EVENT_PVP_DISABLE   = "PVP_LEAVE",
    EVENT_AFK_ENABLE    = "AFK_ENTER",
    EVENT_AFK_DISABLE   = "AFK_LEAVE",
    EVENT_SHAPESHIFT_IN = "SHAPESHIFT",
    EVENT_SHAPESHIFT_OUT = "SHAPESHIFT_OUT",
    EVENT_TALENTS_CHANGED = "SPEC_CHANGED",
    EVENT_SUBMERGE      = "SUBMERGE",
    EVENT_EMERGE        = "EMERGE",
    EVENT_PARTY_JOIN    = "PARTY_JOIN",
    EVENT_PARTY_LEAVE   = "PARTY_LEAVE",
    EVENT_RAID_JOIN     = "RAID_JOIN",
    EVENT_RAID_LEAVE    = "RAID_LEAVE",
    EVENT_BG_ENTER      = "BG_ENTER",
    EVENT_BG_LEAVE      = "BG_LEAVE",
    EVENT_STANCE_CHANGED = "SHAPESHIFT",
    EVENT_AURA_CHANGED  = "SHAPESHIFT",
    EVENT_PRESENCE_CHANGED = "SHAPESHIFT",
}

function EqManagerGQImport:Init()
    -- nothing to do here; import is user-triggered
end

local function ResolveImportedSetName(name)
    local renames = EqManager.Data.db.CaseDuplicateRenames
    return (renames and renames[name]) or name
end

-- Returns true if GearQuipper is loaded and has data for the current character
function EqManagerGQImport:IsGQAvailable()
    if not _G["gearquipper"] or not _G["GQ_DATA"] then return false end
    local realm = GetRealmName() or "Unknown"
    local char = UnitName("player") or "Unknown"
    if GQ_DATA[realm] and GQ_DATA[realm][char] then
        return true
    end
    return false
end

-- Main entry point: imports sets and events, then disables GQ
function EqManagerGQImport:Import()
    if not self:IsGQAvailable() then
        print("|cFF00FFFFEqManager|r: GearQuipper data not found for this character.")
        return
    end

    local setsImported = self:ImportSets()
    local eventsImported, eventsSkipped = self:ImportEvents()
    self:DisableGearQuipper()

    -- Rebuild set order to pick up new sets (append missing)
    EqManager.Data:GetSetNames()

    print("|cFF00FFFFEqManager|r: GearQuipper import complete!")
    print(string.format("|cFF00FFFFEqManager|r:   Sets imported: |cFFFFFF00%d|r", setsImported))
    print(string.format("|cFF00FFFFEqManager|r:   Events imported: |cFFFFFF00%d|r", eventsImported))
    if eventsSkipped > 0 then
        print(string.format("|cFF00FFFFEqManager|r:   Events skipped (unsupported): |cFFFF8800%d|r", eventsSkipped))
    end

    if EqManager.UI then
        if EqManager.UI.frame and EqManager.UI.frame:IsVisible() then
            EqManager.UI:RefreshSetsList()
        end
    end

    if EqManager.Bags then
        EqManager.Bags:RefreshCache()
        if EqManager.Hooks then EqManager.Hooks:RefreshBags() end
    end
end

-----------------------------------------------------------------------
-- SET IMPORT
-----------------------------------------------------------------------
function EqManagerGQImport:ImportSets()
    local realm = GetRealmName()
    local char = UnitName("player")
    local gqCharData = GQ_DATA[realm][char]
    local gqSets = gqCharData["FIELD_SETS"]
    if not gqSets then return 0 end

    local count = 0
    for setName, setData in pairs(gqSets) do
        -- Skip GQ's internal previous-equipment pseudo-set
        if setName ~= "$PREVIOUSEQUIPMENT" and type(setData) == "table" then
            local isPartial = setData["FIELD_OPT_PARTIAL"] or false
            local slots = {}
            local gqSlots = setData["FIELD_SLOTS"] or {}
            local gqStates = setData["FIELD_SLOTSTATES"] or {}

            for slotId, itemString in pairs(gqSlots) do
                local numSlot = tonumber(slotId)
                if numSlot and numSlot >= 1 and numSlot <= 19 then
                    -- For partial sets, only import slots that are explicitly active
                    local isActive = gqStates[slotId] == true or gqStates[numSlot] == true or gqStates[tostring(numSlot)] == true
                    if not isPartial or isActive then
                        -- GQ uses "VALUE_NONE" for empty slots
                        if itemString ~= "VALUE_NONE" then
                            slots[numSlot] = itemString
                        end
                    end
                end
            end

            -- Determine helmet/cloak affects
            -- GQ defaults to true (affects) unless explicitly set to false
            local affectsHelmet = true
            if setData["FIELD_AFFECTS_HELMET"] == false then
                affectsHelmet = false
            end
            local affectsCloak = true
            if setData["FIELD_AFFECTS_CLOAK"] == false then
                affectsCloak = false
            end

            local saved = EqManager.Data:SaveSet(ResolveImportedSetName(setName), slots, {
                isPartial = isPartial,
                affectsHelmet = affectsHelmet,
                affectsCloak = affectsCloak,
                keepOnBaseSwap = false,
                autoDetect = false,
            })
            if saved then count = count + 1 end
        end
    end

    return count
end

-----------------------------------------------------------------------
-- EVENT IMPORT
-----------------------------------------------------------------------
local function ResolveSubType(binding)
    local value = binding.FIELD_SUBTYPE
    if type(value) == "table" then
        if value.mapID then
            local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(value.mapID)
            return info and info.name or tostring(value.mapID)
        elseif value.spellId then
            return value.name or tostring(value.spellId)
        end
        return value.FIELD_NAME
    elseif type(value) == "string" or type(value) == "number" then
        return tostring(value)
    end
end

local function PvPFilter(binding)
    if binding.FIELD_PVP and not binding.FIELD_PVE then return "ENABLED" end
    if binding.FIELD_PVE and not binding.FIELD_PVP then return "DISABLED" end
    return "ANY"
end

-- Old imports combined entry and exit actions under one ZONE_ENTER trigger.
-- Only the original character's bindings can tell us which actions to move.
function EqManagerGQImport:RepairZoneImports()
    local data = EqManager.Data
    if data.db.RepairedGQZoneImports or not GQ_DATA then return end
    local realm = GQ_DATA[GetRealmName()]
    local character = realm and realm[UnitName("player")]
    local bindings = character and character.FIELD_EVENTS
    if type(bindings) ~= "table" or not next(bindings) then return end

    local exits = {}
    for _, binding in ipairs(bindings) do
        local kind = type(binding) == "table" and binding.FIELD_TYPE
        if kind == "EVENT_ZONE_ENTER" or kind == "EVENT_ZONE_LEAVE" then
            local zone, name = ResolveSubType(binding), ResolveImportedSetName(binding.FIELD_NAME)
            if zone and zone ~= "" and name and name ~= "$PREVIOUS" and name ~= "$PREVIOUSEQUIPMENT" then
                exits[zone] = exits[zone] or {}
                local previous = exits[zone][name]
                local filter = PvPFilter(binding)
                -- An entry for the same set, or conflicting filters, makes this ambiguous.
                if kind == "EVENT_ZONE_ENTER" or (previous ~= nil and previous ~= filter) then
                    exits[zone][name] = false
                else
                    exits[zone][name] = filter
                end
            end
        end
    end

    local events, destinations = data:GetEvents(), {}
    local selected = events[data.db.CurrentEventIndex]
    for _, event in ipairs(events) do
        if event.type == "ZONE_LEAVE" and event.subType then destinations[event.subType] = event end
    end
    local moved = 0
    for i = #events, 1, -1 do
        local event = events[i]
        local filters = event.type == "ZONE_ENTER" and exits[event.subType]
        if filters and #event.actions > 0 then
            local keep = {}
            for _, action in ipairs(event.actions) do
                local filter = filters[action.setName]
                -- The importer wrote only setName and pvp. GetEvents fills in location and stance.
                if filter and action.pvp == filter and action.location == "ANY" and action.stance == "ANY"
                    and not action.mount and not action.biomes then
                    local dest = destinations[event.subType]
                    if not dest then
                        data:AddEvent("ZONE_LEAVE", event.subType)
                        dest = events[#events]
                        destinations[event.subType] = dest
                    end
                    local exists = false
                    for _, other in ipairs(dest.actions) do
                        if other.setName == action.setName then exists = true break end
                    end
                    if not exists then table.insert(dest.actions, action) end
                    moved = moved + 1
                else
                    table.insert(keep, action)
                end
            end
            event.actions = keep
            if #keep == 0 then
                if selected == event then selected = destinations[event.subType] end
                table.remove(events, i)
            end
        end
    end
    data.db.RepairedGQZoneImports = true
    if moved > 0 then
        for i, event in ipairs(events) do
            if event == selected then data.db.CurrentEventIndex = i end
        end
        print(("|cFF00FFFFEqManager|r: Corrected %d GearQuipper Leave Zone action(s)."):format(moved))
    end
end

function EqManagerGQImport:ImportEvents()
    local realm = GetRealmName()
    local char = UnitName("player")
    local gqCharData = GQ_DATA[realm][char]
    local gqEvents = gqCharData["FIELD_EVENTS"]
    if not gqEvents then return 0, 0 end
    self:RepairZoneImports()

    local imported = 0
    local skipped = 0

    for _, binding in ipairs(gqEvents) do
        if type(binding) == "table" then
            local gqType = binding["FIELD_TYPE"]
            local emType = GQ_EVENT_MAP[gqType]

            if emType then
                local subType = ResolveSubType(binding)
                local pvpFilter = PvPFilter(binding)
                -- Translate spec names to indices for GearQuipper imports
                if emType == "SPEC_CHANGED" and subType then
                    if string.lower(subType) == "primary" then subType = "1"
                    elseif string.lower(subType) == "secondary" then subType = "2"
                    end
                end

                -- Get the target set name
                local targetSet = ResolveImportedSetName(binding["FIELD_NAME"])
                if targetSet == "$PREVIOUS" or targetSet == "$PREVIOUSEQUIPMENT" then
                    -- Skip previous-set references (no equivalent in EM)
                    skipped = skipped + 1
                elseif targetSet then
                    -- Check if this event already exists (avoid exact duplicates)
                    local eventExists = false
                    local eventIndex = nil
                    local events = EqManager.Data:GetEvents()
                    for i, ev in ipairs(events) do
                        if ev.type == emType and (ev.subType or "") == (subType or "") then
                            eventExists = true
                            eventIndex = i
                            break
                        end
                    end

                    if not eventExists then
                        EqManager.Data:AddEvent(emType, subType)
                        eventIndex = #EqManager.Data.db.Events
                    end

                    -- Add the action to this event
                    if eventIndex then
                        local ev = EqManager.Data.db.Events[eventIndex]
                        if ev then
                            ev.actions = ev.actions or {}
                            -- Check for duplicate action
                            local actionExists = false
                            for _, act in ipairs(ev.actions) do
                                if type(act) == "table" and act.setName == targetSet then
                                    actionExists = true
                                    break
                                end
                            end
                            if not actionExists then
                                table.insert(ev.actions, { setName = targetSet, pvp = pvpFilter })
                            end
                        end
                    end

                    imported = imported + 1
                else
                    skipped = skipped + 1
                end
            else
                -- Unmappable event type
                if gqType then
                    print(string.format("|cFF00FFFFEqManager|r: Skipped unsupported GQ event type: |cFFFF8800%s|r", gqType))
                end
                skipped = skipped + 1
            end
        end
    end

    return imported, skipped
end

-----------------------------------------------------------------------
-- GQ DISABLEMENT
-----------------------------------------------------------------------
function EqManagerGQImport:DisableGearQuipper()
    if self.gqDisabled then return end
    self.gqDisabled = true

    -- Hide GQ's PaperDoll button
    local gqBtn = _G["GQ_PaperDollButton"]
    if gqBtn then
        gqBtn:Hide()
        gqBtn:SetScript("OnShow", function(self) self:Hide() end)
    end

    -- Hide GQ's PaperDoll label
    local gqLabel = _G["GQ_PaperDollLabel"]
    if gqLabel then
        gqLabel:Hide()
        gqLabel:SetScript("OnShow", function(self) self:Hide() end)
    end

    -- Hide GQ's main frame
    local gqFrame = _G["GqUiFrame"]
    if gqFrame then
        gqFrame:Hide()
        gqFrame:SetScript("OnShow", function(self) self:Hide() end)
    end

    -- Hide GQ's event frame (the options/events lower panel)
    local gqEventFrame = _G["GqUiEventFrame"]
    if gqEventFrame then
        gqEventFrame:Hide()
        gqEventFrame:SetScript("OnShow", function(self) self:Hide() end)
    end

    -- Hide watermark
    local gqWatermark = _G["GQ_Watermark"]
    if gqWatermark then
        gqWatermark:Hide()
        gqWatermark:SetScript("OnShow", function(self) self:Hide() end)
    end

    -- Disable GQ's event processing by unregistering all events from its event frame
    local gq = _G["gearquipper"]
    if gq and gq.eventFrame then
        gq.eventFrame:UnregisterAllEvents()
    end

    -- Prevent GQ from processing slash commands
    if gq then
        gq.initFinished = false
    end

    print("|cFF00FFFFEqManager|r: GearQuipper UI and events disabled.")
end

-----------------------------------------------------------------------
-- CONFIRMATION DIALOG
-----------------------------------------------------------------------
function EqManagerGQImport:ShowImportDialog()
    StaticPopupDialogs["EQMANAGER_GQ_IMPORT"] = StaticPopupDialogs["EQMANAGER_GQ_IMPORT"] or {
        text = "Import all GearQuipper sets and events into EqManager?\n\nSets with the same name will be overwritten.\nGearQuipper will be disabled while EqManager is active.",
        button1 = "Import",
        button2 = "Cancel",
        OnAccept = function()
            EqManagerGQImport:Import()
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
    StaticPopup_Show("EQMANAGER_GQ_IMPORT")
end
