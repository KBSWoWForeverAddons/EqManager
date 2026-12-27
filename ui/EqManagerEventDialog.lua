--[[
    EqManagerEventDialog.lua
    A popup dialog to configure and add new Event Bindings.
]]

EqManagerEventDialog = CreateFrame("Frame", "EqManagerEventDialogFrame", UIParent, "BasicFrameTemplateWithInset")
EqManager:RegisterModule("EventDialog", EqManagerEventDialog)

local EVENT_TYPES = {
    { label = "Enter Combat", value = "COMBAT_ENTER" },
    { label = "Leave Combat", value = "COMBAT_LEAVE" },
    { label = "Enter Zone", value = "ZONE_ENTER" },
    { label = "Leave Zone", value = "ZONE_LEAVE" },
    { label = "Shapeshift / Stance", value = "SHAPESHIFT" },
    { label = "Leave Shapeshift", value = "SHAPESHIFT_OUT" },
    { label = "Enter Stealth", value = "STEALTH_ENTER" },
    { label = "Leave Stealth", value = "STEALTH_LEAVE" },
    { label = "Mount", value = "MOUNT" },
    { label = "Dismount", value = "DISMOUNT" },
    { label = "Spec Change", value = "SPEC_CHANGED" },
    { label = "Enter PvP", value = "PVP_ENTER" },
    { label = "Exit PvP", value = "PVP_LEAVE" },
    { label = "Enter AFK", value = "AFK_ENTER" },
    { label = "Leave AFK", value = "AFK_LEAVE" },
    { label = "Submerge (Water)", value = "SUBMERGE" },
    { label = "Emerge (Water)", value = "EMERGE" },
    { label = "Join Party", value = "PARTY_JOIN" },
    { label = "Leave Party", value = "PARTY_LEAVE" },
    { label = "Join Raid", value = "RAID_JOIN" },
    { label = "Leave Raid", value = "RAID_LEAVE" },
    { label = "Enter Battleground", value = "BG_ENTER" },
    { label = "Leave Battleground", value = "BG_LEAVE" },
}

if EqManager.Biomes:IsAvailable() then
    table.insert(EVENT_TYPES, 5, { label = "Enter Biome", value = "BIOME_ENTER" })
    table.insert(EVENT_TYPES, 6, { label = "Leave Biome", value = "BIOME_LEAVE" })
end

local function IsBiomeEvent(eventType)
    return eventType == "BIOME_ENTER" or eventType == "BIOME_LEAVE"
end

function EqManagerEventDialog:GetEventLabel(ev)
    local label = ev.type
    for _, trigger in ipairs(EVENT_TYPES) do
        if trigger.value == ev.type then label = trigger.label break end
    end
    local detail = ev.subType
    if ev.type == "SPEC_CHANGED" then
        if detail == "1" then detail = "Primary" end
        if detail == "2" then detail = "Secondary" end
    end
    if detail and detail ~= "" then return label .. "  •  " .. detail end
    return label
end

local function AddChoiceRow(parent, key, label, options, y)
    local row = CreateFrame("Frame", nil, parent)
    row:SetPoint("TOPLEFT", 0, y)
    row:SetSize(374, 26)
    local title = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT")
    title:SetText(label)
    local buttons = {}
    function row:Select(value)
        parent.draft[key] = value
        for id, button in pairs(buttons) do
            if id == value then
                button:LockHighlight()
                button:SetNormalFontObject(GameFontHighlight)
            else
                button:UnlockHighlight()
                button:SetNormalFontObject(GameFontNormalSmall)
            end
        end
    end
    for i, option in ipairs(options) do
        local button = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        button:SetSize(94, 25)
        button:SetPoint("LEFT", 84 + (i - 1) * 97, 0)
        button:SetText(option[2])
        button:SetScript("OnClick", function() row:Select(option[1]) end)
        buttons[option[1]] = button
    end
    return row
end

local function CreateConditions(frame)
    local panel = CreateFrame("Frame", nil, frame)
    panel:SetPoint("TOPLEFT", 22, -92)
    panel:SetSize(376, 290)
    local heading = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heading:SetPoint("TOPLEFT")
    heading:SetText("Conditions  |cffaaaaaaAll rows must match|r")
    panel.pvp = AddChoiceRow(panel, "pvp", "PvP", {
        { "ANY", "Any" }, { "ENABLED", "Flagged" }, { "DISABLED", "Unflagged" },
    }, -22)
    panel.location = AddChoiceRow(panel, "location", "Location", {
        { "ANY", "Any" }, { "OUTLAND", "Outland" }, { "NON_OUTLAND", "Non-Outland" },
    }, -52)
    panel.mount = AddChoiceRow(panel, "mount", "Mount", {
        { "ANY", "Any" }, { "MOUNTED", "Mounted" }, { "UNMOUNTED", "Unmounted" },
    }, -82)

    local grid = CreateFrame("Frame", nil, panel)
    grid:SetSize(376, 158)
    local title = grid:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 0, -5)
    title:SetText("Biome  |cffaaaaaaMatch any selected|r")
    local clear = CreateFrame("Button", nil, grid, "UIPanelButtonTemplate")
    clear:SetPoint("TOPRIGHT", -2, 0)
    clear:SetSize(94, 22)
    local checks = {}
    local function UpdateBiomeLabel()
        clear:SetText(next(panel.draft.biomes) and "Clear all" or "Any biome")
        clear:SetEnabled(next(panel.draft.biomes) ~= nil)
    end
    clear:SetScript("OnClick", function()
        wipe(panel.draft.biomes)
        for _, check in pairs(checks) do check:SetChecked(false) end
        UpdateBiomeLabel()
    end)
    for i, name in ipairs(EqManager.Biomes.Names) do
        local check = CreateFrame("CheckButton", nil, grid, "ChatConfigCheckButtonTemplate")
        check:SetPoint("TOPLEFT", (i - 1) % 2 * 190, -29 - math.floor((i - 1) / 2) * 25)
        check:SetSize(22, 22)
        check:SetHitRectInsets(0, -159, 0, 0)
        local text = check:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        text:SetPoint("LEFT", check, "RIGHT", 3, 0)
        text:SetText(name)
        check:SetScript("OnClick", function(self)
            panel.draft.biomes[name] = self:GetChecked() or nil
            UpdateBiomeLabel()
        end)
        checks[name] = check
    end

    function panel:Load(ev, action)
        self.draft = { biomes = {} }
        self.pvp:Select(action.pvp or "ANY")
        self.location:Select(action.location or "ANY")
        local showMount = ev.type ~= "MOUNT" and ev.type ~= "DISMOUNT"
        self.mount:SetShown(showMount)
        self.mount:Select(showMount and action.mount or "ANY")
        local offset = showMount and 120 or 90
        grid:SetPoint("TOPLEFT", 0, -offset)
        for name in pairs(action.biomes or {}) do self.draft.biomes[name] = true end
        for name, check in pairs(checks) do check:SetChecked(self.draft.biomes[name] or false) end
        UpdateBiomeLabel()
        local showBiomes = EqManager.Biomes:IsAvailable() or next(self.draft.biomes) ~= nil
        grid:SetShown(showBiomes)
        return 92 + offset + (showBiomes and grid:GetHeight() or 0)
    end
    return panel
end

local function ConfigurePopup(frame)
    -- Let ordinary windows such as bags come forward when clicked.
    frame:SetFrameStrata("MEDIUM")
    frame:SetToplevel(true)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    local dragging = false
    frame:SetScript("OnDragStart", function(self)
        dragging = true
        self:StartMoving()
    end)
    local function StopDrag(self)
        if dragging then
            dragging = false
            self:StopMovingOrSizing()
        end
    end
    frame:SetScript("OnDragStop", StopDrag)
    frame:HookScript("OnHide", StopDrag)
end

function EqManagerEventDialog:Init()
    local frame = self
    local params = {}
    frame:SetSize(300, 250)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    ConfigurePopup(frame)
    frame:Hide()
    table.insert(UISpecialFrames, frame:GetName())
    
    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.title:SetPoint("CENTER", frame.TitleBg, "CENTER", 0, 0)
    frame.title:SetWordWrap(false)
    
    -- Event Type Dropdown
    local typeLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    typeLabel:SetPoint("TOPLEFT", 20, -40)
    typeLabel:SetText("Trigger Event:")
    
    local typeDropdown = CreateFrame("Frame", "EqManagerEventTypeDropdown", frame, "UIDropDownMenuTemplate")
    typeDropdown:SetPoint("TOPLEFT", 10, -55)
    UIDropDownMenu_SetWidth(typeDropdown, 200)
    UIDropDownMenu_SetText(typeDropdown, "Select Event")
    
    -- SubType Component (EditBox for easy text entry / flexibility)
    -- In the old addon, zones were map children. For simplicity and reliability across expansions,
    -- allowing text match covers zones, forms, partial names perfectly.
    local subTypeLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    subTypeLabel:SetPoint("TOPLEFT", 20, -90)
    subTypeLabel:SetText("Condition (Zone name, Form number, etc.):")
    subTypeLabel:Hide()
    
    local subTypeBox = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    subTypeBox:SetSize(200, 20)
    subTypeBox:SetPoint("TOPLEFT", 25, -105)
    subTypeBox:SetAutoFocus(false)
    subTypeBox:SetScript("OnEscapePressed", function() frame:Hide() end)
    subTypeBox:Hide()
    
    local subTypeDropdown = CreateFrame("Frame", "EqManagerEventSubTypeDropdown", frame, "UIDropDownMenuTemplate")
    subTypeDropdown:SetPoint("TOPLEFT", 10, -105)
    UIDropDownMenu_SetWidth(subTypeDropdown, 200)
    subTypeDropdown:Hide()

    local zonePickerBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    zonePickerBtn:SetSize(200, 22)
    zonePickerBtn:SetPoint("TOPLEFT", 25, -105)
    zonePickerBtn:SetText("Select Zone...")
    zonePickerBtn:Hide()
    
    -- Additional helper text
    local helperText = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    helperText:SetPoint("TOPLEFT", subTypeBox, "BOTTOMLEFT", 0, -2)
    helperText:SetWidth(200)
    helperText:SetJustifyH("LEFT")
    helperText:Hide()
    
    -- Target Set Dropdown
    local targetLabel = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    targetLabel:SetPoint("TOPLEFT", 20, -140)
    targetLabel:SetText("Target Set:")
    
    local targetDropdown = CreateFrame("Frame", "EqManagerEventTargetDropdown", frame, "UIDropDownMenuTemplate")
    targetDropdown:SetPoint("TOPLEFT", 10, -155)
    UIDropDownMenu_SetWidth(targetDropdown, 200)
    UIDropDownMenu_SetText(targetDropdown, "Select Set")
    
    self.conditions = CreateConditions(frame)
    self.hint = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    self.hint:SetWidth(376)
    self.hint:SetJustifyH("LEFT")
    local applyBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    applyBtn:SetSize(118, 25)
    applyBtn:SetPoint("BOTTOMRIGHT", -18, 15)
    self.applyBtn = applyBtn
    local cancel = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    cancel:SetSize(86, 25)
    cancel:SetPoint("RIGHT", applyBtn, "LEFT", -6, 0)
    cancel:SetText("Cancel")
    cancel:SetScript("OnClick", function() frame:Hide() end)

    local function GetZoneNames(selected)
        local names, seenNames, visited = {}, {}, {}
        local function Add(name)
            if name and name ~= "" and not seenNames[name] then
                seenNames[name] = true
                table.insert(names, name)
            end
        end
        local function Scan(mapID)
            if visited[mapID] then return end
            visited[mapID] = true
            for _, map in ipairs(C_Map.GetMapChildrenInfo(mapID) or {}) do
                if map.mapType == 3 then Add(map.name)
                elseif map.mapType == 2 then Scan(map.mapID) end
            end
        end
        if C_Map and C_Map.GetMapChildrenInfo then
            for _, id in ipairs({ 947, 1945, 113, 424, 572, 619, 875, 876, 1550, 1978 }) do Scan(id) end
        end
        Add(GetRealZoneText())
        if not selected and C_Map and C_Map.GetBestMapForUnit and C_Map.GetMapInfo then
            local id = C_Map.GetBestMapForUnit("player")
            local map = id and C_Map.GetMapInfo(id)
            if map then Add(map.name) end
        end
        for name in pairs(selected or {}) do Add(name) end
        table.sort(names)
        return names
    end

    -- Dropdown Initializers
    UIDropDownMenu_Initialize(typeDropdown, function(self, level, menuList)
        for _, ev in ipairs(EVENT_TYPES) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = ev.label
            info.value = ev.value
            info.checked = params.selectedType == ev.value
            info.func = function()
                UIDropDownMenu_SetText(typeDropdown, ev.label)
                params.selectedType = ev.value
                params.selectedSubType = nil

                -- Dynamic hide/show of condition UI
                zonePickerBtn:Hide()
                subTypeLabel:SetPoint("TOPLEFT", 20, -90)
                subTypeDropdown:SetPoint("TOPLEFT", 10, -105)
                if ev.value == "ZONE_ENTER" or ev.value == "ZONE_LEAVE" then
                    subTypeLabel:SetText("Zone")
                    subTypeLabel:Show()
                    subTypeBox:Hide()
                    subTypeDropdown:Hide()
                    zonePickerBtn:Show()
                    zonePickerBtn:SetText(params.selectedSubType or "Select Zone...")
                    helperText:SetText("Current zone: " .. (GetRealZoneText() or ""))
                    helperText:Show()
                elseif ev.value == "SHAPESHIFT" or ev.value == "SHAPESHIFT_OUT" then
                    subTypeLabel:Hide()
                    subTypeDropdown:Hide()
                    subTypeBox:Hide()
                    helperText:Hide()
                elseif IsBiomeEvent(ev.value) then
                    subTypeLabel:SetText("Biome")
                    subTypeLabel:Show()
                    subTypeBox:Hide()
                    subTypeDropdown:Show()
                    UIDropDownMenu_SetText(subTypeDropdown, "Select Biome")
                    helperText:Hide()
                elseif ev.value == "SPEC_CHANGED" then
                    subTypeLabel:SetText("Specialization")
                    subTypeLabel:Show()
                    subTypeBox:Hide()
                    subTypeDropdown:Show()
                    UIDropDownMenu_SetText(subTypeDropdown, "Select Spec")
                    helperText:Hide()
                else
                    subTypeLabel:Hide()
                    subTypeBox:Hide()
                    subTypeDropdown:Hide()
                    helperText:Hide()
                end
            end
            UIDropDownMenu_AddButton(info)
        end
    end)
    
    local function AddChoice(text, value, selected, onSelect)
        local info = UIDropDownMenu_CreateInfo()
        info.text = text
        info.value = value
        info.checked = value == selected
        info.func = function() onSelect(value, text) end
        UIDropDownMenu_AddButton(info)
    end

    local function SelectSubType(value, text)
        params.selectedSubType = value
        UIDropDownMenu_SetText(subTypeDropdown, text)
    end

    local function SelectForm(value, text)
        params.isCustomForm = false
        SelectSubType(value, text)
        subTypeBox:Hide()
        helperText:Hide()
    end

    UIDropDownMenu_Initialize(subTypeDropdown, function()
        local selected = params.selectedSubType
        if IsBiomeEvent(params.selectedType) then
            for _, biome in ipairs(EqManager.Biomes.Names) do
                AddChoice(biome, biome, selected, SelectSubType)
            end
        elseif params.selectedType == "SPEC_CHANGED" then
            AddChoice("Primary", "1", selected, SelectSubType)
            AddChoice("Secondary", "2", selected, SelectSubType)
        elseif params.event and (params.event.type == "SHAPESHIFT" or params.event.type == "SHAPESHIFT_OUT") then
            selected = params.isCustomForm and "CUSTOM" or tostring(selected or "ANY")
            AddChoice("Any", "ANY", selected, SelectForm)
            local addedForms = {}
            local function AddForm(name, id)
                if not id then return end
                local value = tostring(id)
                if addedForms[value] then return end
                addedForms[value] = true
                AddChoice(name .. " (" .. value .. ")", value, selected, function()
                    SelectForm(value, name)
                end)
            end

            local _, playerClass = UnitClass("player")
            for _, form in ipairs(EqManager.CLASS_STANCES[playerClass] or {}) do
                AddForm(form.name, form.id)
            end
            if GetNumShapeshiftForms and GetShapeshiftFormInfo then
                for i = 1, GetNumShapeshiftForms() do
                    local texture, name, _, _, spellID = EqManager.API.GetShapeshiftFormInfo(i)
                    if name then AddForm(name, EqManager:GetFormIDFromStanceInfo(name, texture, spellID)) end
                end
            end

            if selected ~= "ANY" and not addedForms[selected] then selected = "CUSTOM" end
            AddChoice("Custom...", "CUSTOM", selected, function()
                params.isCustomForm = true
                SelectSubType(subTypeBox:GetText(), "Custom...")
                subTypeBox:Show()
                helperText:SetText("Enter form ID (e.g., 1, 2, 3...)")
                helperText:Show()
            end)
        end
    end)

    local function SelectTarget(value)
        params.selectedTarget = value
        UIDropDownMenu_SetText(targetDropdown, value)
    end

    UIDropDownMenu_Initialize(targetDropdown, function()
        for _, setName in ipairs(EqManager.Data:GetSetNames()) do
            local setObj = EqManager.Data:GetSet(setName)
            AddChoice(setName, setName, params.selectedTarget, SelectTarget)
            if setObj and setObj.isPartial then
                local unequipName = "[-] " .. setName
                AddChoice(unequipName, unequipName, params.selectedTarget, SelectTarget)
            end
        end
    end)

    applyBtn:SetScript("OnClick", function()
        if EqManagerEventDialog.creatingAction then
            if not params.selectedTarget then
                print("|cFF00FFFFEqManager|r: Please select a Target Set.")
                return
            end
            
            local data = EqManager.Data
            local ev = data:GetEvents()[params.eventIndex]
            if ev ~= params.event or (params.actionIndex and ev.actions[params.actionIndex] ~= params.action) then
                print("|cFF00FFFFEqManager|r: The event changed. Please reopen the editor.")
                frame:Hide()
                return
            end
            local draft = frame.conditions.draft
            draft.setName = params.selectedTarget
            draft.stance = params.selectedSubType or "ANY"
            if params.isCustomForm then
                draft.stance = subTypeBox:GetText()
                if not draft.stance:match("^%d+$") then
                    subTypeBox:SetFocus()
                    return
                end
            end
            if data:SaveEventAction(params.eventIndex, params.actionIndex, draft) then
                data.db.CurrentEventIndex = params.eventIndex
                EqManager.UI:RefreshEventsList()
                frame:Hide()
            else
                print("|cFF00FFFFEqManager|r: This set already has the same conditions.")
            end
        else
            if not params.selectedType then
                print("|cFF00FFFFEqManager|r: Please select an Event Type.")
                return
            end
            
            local cond = nil
            if subTypeBox:IsVisible() then
                cond = subTypeBox:GetText()
            elseif subTypeDropdown:IsVisible() or zonePickerBtn:IsVisible() then
                cond = params.selectedSubType
            end
            
            if IsBiomeEvent(params.selectedType) and not cond then
                print("|cFF00FFFFEqManager|r: Please select a Biome.")
                return
            end

            local success = EqManager.Data:AddEvent(params.selectedType, cond)
            if success then
                EqManager.Data.db.CurrentEventIndex = #EqManager.Data.db.Events
                EqManager.UI:RefreshEventsList()
                frame:Hide()
            else
                print("|cFF00FFFFEqManager|r: That event already exists!")
            end
        end
    end)
    
    -- Zone Picker Frame Implementation
    local picker = CreateFrame("Frame", "EqManagerZonePicker", UIParent, "BasicFrameTemplateWithInset")
    picker:SetSize(250, 350)
    picker:SetPoint("CENTER")
    ConfigurePopup(picker)
    picker:Hide()
    picker.title = picker:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    picker.title:SetPoint("CENTER", picker.TitleBg, "CENTER", 0, 0)
    picker.title:SetText("Select Zone")

    local searchBox = CreateFrame("EditBox", nil, picker, "SearchBoxTemplate")
    searchBox:SetSize(210, 20)
    searchBox:SetPoint("TOPLEFT", 20, -35)
    searchBox:SetAutoFocus(false)
    searchBox:SetScript("OnEscapePressed", function() picker:Hide() end)

    local scrollFrame = CreateFrame("ScrollFrame", "EqManagerZonePickerScroll", picker, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 10, -65)
    scrollFrame:SetPoint("BOTTOMRIGHT", -30, 10)

    local scrollContent = CreateFrame("Frame", nil, scrollFrame)
    scrollContent:SetSize(210, 1)
    scrollFrame:SetScrollChild(scrollContent)

    local zoneButtons, zoneNames = {}, {}
    local selectedZones, onZonesChanged

    local done = CreateFrame("Button", nil, picker, "UIPanelButtonTemplate")
    done:SetSize(80, 22)
    done:SetPoint("BOTTOMRIGHT", -14, 12)
    done:SetText("Done")
    done:SetScript("OnClick", function() picker:Hide() end)
    local clear = CreateFrame("Button", nil, picker, "UIPanelButtonTemplate")
    clear:SetSize(80, 22)
    clear:SetPoint("BOTTOMLEFT", 14, 12)
    clear:SetText("Clear all")

    local function UpdateZoneButton(btn)
        local prefix = selectedZones and (selectedZones[btn.zoneName] and "[x] " or "[ ] ") or ""
        btn:SetText(prefix .. btn.zoneName)
    end
    clear:SetScript("OnClick", function()
        wipe(selectedZones)
        for _, btn in ipairs(zoneButtons) do UpdateZoneButton(btn) end
        onZonesChanged()
    end)
    local function GetOrCreateZoneButton(index)
        if zoneButtons[index] then return zoneButtons[index] end
        local btn = CreateFrame("Button", nil, scrollContent)
        btn:SetSize(210, 20)
        btn:SetNormalFontObject("GameFontNormal")
        btn:SetHighlightFontObject("GameFontHighlight")
        btn:SetText(" ") -- Ensure FontString is created
        local fs = btn:GetFontString()
        fs:SetJustifyH("LEFT")
        fs:SetPoint("LEFT", 5, 0)
        
        local tex = btn:CreateTexture(nil, "HIGHLIGHT")
        tex:SetAllPoints()
        tex:SetColorTexture(1, 1, 1, 0.1)
        
        btn:SetScript("OnClick", function()
            if selectedZones then
                selectedZones[btn.zoneName] = not selectedZones[btn.zoneName] or nil
                UpdateZoneButton(btn)
                onZonesChanged()
            else
                params.selectedSubType = btn.zoneName
                zonePickerBtn:SetText(btn.zoneName)
                picker:Hide()
            end
        end)
        
        zoneButtons[index] = btn
        return btn
    end

    local function RefreshPicker()
        local filter = (searchBox:GetText() or ""):lower()
        local yOffset = 0
        local count = 0
        
        for _, btn in ipairs(zoneButtons) do btn:Hide() end
        
        for _, name in ipairs(zoneNames) do
            if name:lower():find(filter, 1, true) then
                count = count + 1
                local btn = GetOrCreateZoneButton(count)
                btn.zoneName = name
                UpdateZoneButton(btn)
                btn:ClearAllPoints()
                btn:SetPoint("TOPLEFT", 0, yOffset)
                btn:Show()
                yOffset = yOffset - 20
            end
        end
        scrollContent:SetHeight(math.max(1, math.abs(yOffset)))
        scrollFrame:SetVerticalScroll(0)
    end

    searchBox:SetScript("OnTextChanged", RefreshPicker)
    function picker:Open(selection, onChanged)
        selectedZones, onZonesChanged = selection, onChanged
        zoneNames = GetZoneNames(selection)
        done:SetShown(selection ~= nil)
        clear:SetShown(selection ~= nil)
        scrollFrame:SetPoint("BOTTOMRIGHT", -30, selection and 42 or 10)
        picker:Show()
        searchBox:SetText("")
        RefreshPicker()
    end
    zonePickerBtn:SetScript("OnClick", function() picker:Open() end)

    frame:HookScript("OnHide", function()
        picker:Hide()
    end)

    self.params = params
    self.typeDropdown = typeDropdown
    self.targetDropdown = targetDropdown
    self.typeLabel = typeLabel
    self.targetLabel = targetLabel
    self.subTypeLabel = subTypeLabel
    self.subTypeBox = subTypeBox
    self.subTypeDropdown = subTypeDropdown
    self.zonePickerBtn = zonePickerBtn
    self.helperText = helperText
    self.picker = picker
end

function EqManagerEventDialog:FormatRuleSummary(rule)
    if not rule or not rule.enabled then return "Off" end
    local parts = {}
    local zones = {}
    for name in pairs(rule.zones or {}) do table.insert(zones, name) end
    if #zones > 0 then
        table.sort(zones)
        table.insert(parts, table.concat(zones, " or "))
    end
    local biomes = {}
    for name, enabled in pairs(rule.biomes or {}) do
        if enabled then table.insert(biomes, name) end
    end
    if #biomes > 0 then
        table.sort(biomes)
        table.insert(parts, table.concat(biomes, " or "))
    end
    if rule.mount == "MOUNTED" then table.insert(parts, "Mounted")
    elseif rule.mount == "UNMOUNTED" then table.insert(parts, "Unmounted") end
    if rule.pvp == "ENABLED" then table.insert(parts, "PvP on")
    elseif rule.pvp == "DISABLED" then table.insert(parts, "PvP off") end
    if rule.location == "OUTLAND" then table.insert(parts, "Outland")
    elseif rule.location == "NON_OUTLAND" then table.insert(parts, "Outside Outland") end
    if #parts == 0 then return "Off" end
    return table.concat(parts, " • ")
end

function EqManagerEventDialog:ShowRuleDialog(setName)
    local set = EqManager.Data:GetSet(setName)
    if not set or not set.isPartial then return end

    if not self.ruleFrame then
        local rf = CreateFrame("Frame", "EqManagerRuleDialogFrame", UIParent, "BasicFrameTemplateWithInset")
        rf:SetSize(420, 405)
        rf:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        ConfigurePopup(rf)
        rf:Hide()
        table.insert(UISpecialFrames, rf:GetName())

        rf.title = rf:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        rf.title:SetPoint("CENTER", rf.TitleBg, "CENTER", 0, 0)
        rf.title:SetWidth(350)
        rf.title:SetWordWrap(false)

        local enableCheck = CreateFrame("CheckButton", nil, rf, "ChatConfigCheckButtonTemplate")
        enableCheck:SetPoint("TOPLEFT", 20, -34)
        enableCheck.text = enableCheck:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        enableCheck.text:SetPoint("LEFT", enableCheck, "RIGHT", 5, 0)
        enableCheck.text:SetText("Auto-equip while conditions match (unequips when not)")
        rf.enableCheck = enableCheck

        rf.conditions = CreateConditions(rf)
        rf.conditions:ClearAllPoints()
        rf.conditions:SetPoint("TOPLEFT", 22, -94)

        local zoneLabel = rf:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        zoneLabel:SetPoint("TOPLEFT", 22, -67)
        zoneLabel:SetText("Current Zone")
        local zoneButton = CreateFrame("Button", nil, rf, "UIPanelButtonTemplate")
        zoneButton:SetPoint("TOPLEFT", 121, -63)
        zoneButton:SetSize(275, 23)
        function rf:UpdateZoneButton()
            local count, name = 0, nil
            for zone in pairs(self.conditions.draft.zones) do
                count, name = count + 1, zone
            end
            zoneButton:SetText(count == 0 and "Any zone (select zones…)"
                or count == 1 and name or count .. " zones selected")
        end
        zoneButton:SetScript("OnClick", function()
            self.picker:Open(rf.conditions.draft.zones, function() rf:UpdateZoneButton() end)
        end)
        rf.zoneButton = zoneButton
        rf:HookScript("OnHide", function() self.picker:Hide() end)

        local saveBtn = CreateFrame("Button", nil, rf, "UIPanelButtonTemplate")
        saveBtn:SetSize(110, 25)
        saveBtn:SetPoint("BOTTOMRIGHT", -18, 15)
        saveBtn:SetText("Save rule")
        saveBtn:SetScript("OnClick", function()
            local targetName = rf.setName
            local targetSet = targetName and EqManager.Data:GetSet(targetName)
            if not targetSet then
                rf:Hide()
                return
            end
            local draft = rf.conditions.draft
            local selectedBiomes = {}
            for name, enabled in pairs(draft.biomes or {}) do
                if enabled then selectedBiomes[name] = true end
            end
            local hasZones = next(draft.zones) ~= nil
            local hasBiomes = next(selectedBiomes) ~= nil
            local hasCondition = (draft.mount and draft.mount ~= "ANY")
                or (draft.pvp and draft.pvp ~= "ANY")
                or (draft.location and draft.location ~= "ANY")
                or hasBiomes or hasZones

            if rf.enableCheck:GetChecked() and not hasCondition then
                print("|cFF00FFFFEqManager|r: Select at least one condition to enable the Active While rule.")
                return
            end

            if hasCondition or rf.enableCheck:GetChecked() then
                targetSet.activeWhile = {
                    enabled = rf.enableCheck:GetChecked() or false,
                    pvp = draft.pvp or "ANY",
                    location = draft.location or "ANY",
                    mount = draft.mount or "ANY",
                    biomes = hasBiomes and selectedBiomes or nil,
                    zones = hasZones and draft.zones or nil,
                }
            else
                targetSet.activeWhile = nil
            end

            rf:Hide()
            if EqManager.UI and EqManager.UI.frame and EqManager.UI.frame:IsVisible() then
                EqManager.UI:RefreshSetsList()
            end
            if EqManager.Events and EqManager.Events.EvaluateActiveWhileRules then
                EqManager.Events:EvaluateActiveWhileRules("Rule Updated")
            end
        end)

        local cancelBtn = CreateFrame("Button", nil, rf, "UIPanelButtonTemplate")
        cancelBtn:SetSize(86, 25)
        cancelBtn:SetPoint("RIGHT", saveBtn, "LEFT", -6, 0)
        cancelBtn:SetText("Cancel")
        cancelBtn:SetScript("OnClick", function() rf:Hide() end)

        rf.saveBtn = saveBtn
        self.ruleFrame = rf
    end

    local rf = self.ruleFrame
    rf.setName = setName
    rf.title:SetText("Active While  •  " .. setName)
    local rule = set.activeWhile or {}
    rf.enableCheck:SetChecked(rule.enabled or false)
    local height = rf.conditions:Load({ type = "ACTIVE_WHILE" }, rule)
    self.picker:Hide()
    rf.conditions.draft.zones = {}
    for name, selected in pairs(rule.zones or {}) do
        if selected then rf.conditions.draft.zones[name] = true end
    end
    rf:UpdateZoneButton()
    rf:SetSize(420, height + 58)
    rf:Show()
end

function EqManagerEventDialog:ShowDialog(actionIndex)
    local params = self.params
    wipe(params)
    self.picker:Hide()
    self.subTypeLabel:Hide()
    self.subTypeBox:Hide()
    self.subTypeBox:SetText("")
    self.subTypeDropdown:Hide()
    self.zonePickerBtn:Hide()
    self.helperText:Hide()
    self.typeLabel:SetShown(not self.creatingAction)
    self.typeDropdown:SetShown(not self.creatingAction)
    self.targetLabel:SetShown(self.creatingAction)
    self.targetDropdown:SetShown(self.creatingAction)
    self.conditions:SetShown(self.creatingAction)
    self.hint:Hide()
    if self.creatingAction then
        params.eventIndex = EqManager.Data.db.CurrentEventIndex
        local ev = EqManager.Data:GetEvents()[params.eventIndex]
        if not ev or (actionIndex and not ev.actions[actionIndex]) then self:Hide() return end
        params.event = ev
        params.actionIndex = actionIndex
        local action = ev.actions[actionIndex] or {}
        params.action = action
        params.selectedTarget = action.setName
        self.title:SetWidth(350)
        self.title:SetText(self:GetEventLabel(ev))
        self.applyBtn:SetText(actionIndex and "Save changes" or "Add action")
        self.targetLabel:SetPoint("TOPLEFT", 22, -35)
        self.targetLabel:SetText("Equipment set")
        self.targetDropdown:SetPoint("TOPLEFT", 5, -49)
        UIDropDownMenu_SetWidth(self.targetDropdown, 347)
        UIDropDownMenu_SetText(self.targetDropdown, action.setName or "Select set")
        local offset = self.conditions:Load(ev, action)
        if ev.type == "SHAPESHIFT" or ev.type == "SHAPESHIFT_OUT" then
            self.subTypeLabel:SetText("Stance or form")
            self.subTypeLabel:SetPoint("TOPLEFT", 22, -offset)
            self.subTypeLabel:Show()
            self.subTypeDropdown:SetPoint("TOPLEFT", 5, -offset - 16)
            self.subTypeDropdown:Show()
            local stance = action.stance or "ANY"
            params.selectedSubType = stance
            UIDropDownMenu_SetText(self.subTypeDropdown, stance == "ANY" and "Any" or EqManager:GetFormNameByID(stance))
            self.subTypeBox:SetPoint("TOPLEFT", 265, -offset - 20)
            self.subTypeBox:SetSize(120, 20)
            self.subTypeBox:SetText(stance ~= "ANY" and stance or "")
            self.helperText:SetWidth(135)
            offset = offset + 80
        end
        if IsBiomeEvent(ev.type) then
            self.hint:SetPoint("TOPLEFT", 22, -offset)
            self.hint:SetText(ev.type == "BIOME_LEAVE"
                and "Filters check the destination. Leave all biomes unchecked to run wherever you go."
                or "The trigger already checks the entered biome. Select other biomes here to require an overlap.")
            self.hint:Show()
            offset = offset + 34
        end
        self:SetSize(420, offset + 56)
    else
        self.title:SetWidth(230)
        self.title:SetText("New event")
        self.applyBtn:SetText("Create event")
        self:SetSize(300, 220)
        self.subTypeBox:SetPoint("TOPLEFT", 25, -105)
        self.helperText:SetWidth(220)
        UIDropDownMenu_SetText(self.typeDropdown, "Select event")
    end
    self:Show()
end
