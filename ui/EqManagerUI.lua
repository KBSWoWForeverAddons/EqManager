--[[
    EqManagerUI.lua
    Builds the main graphical interface matching the original EqManager design.
]]

EqManagerUI = {}
EqManager:RegisterModule("UI", EqManagerUI)

function EqManagerUI:Init()
    self:CreateMainFrame()
    self:InstallRepositionHooks()
    
    -- Register for inventory changes to update the missing items status
    EqManager:RegisterEvent("BAG_UPDATE")
    EqManager:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    EqManager:HookScript("OnEvent", function(f, event, ...)
        if self.frame and self.frame:IsVisible() and self.currentMode == "SETS" then
            self:RefreshSetsList()
        end
    end)
end

function EqManagerUI:CreateMainFrame()
    local frame = CreateFrame("Frame", "EqManagerMainFrame", PaperDollFrame, "BasicFrameTemplateWithInset")
    frame:SetSize(340, 265)
    frame:SetFrameStrata("LOW")
    frame:Hide()
    
    if frame.CloseButton then
        frame.CloseButton:HookScript("OnClick", function()
            EqManager.Options.ShowUI = false
        end)
    end
    
    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.title:SetPoint("CENTER", frame.TitleBg, "CENTER", 0, 0)
    frame.title:SetText("EqManager")
    
    self.frame = frame

    frame:SetScript("OnShow", function()
        self:SetDynamicPosition()
        if self.currentMode == "EVENTS" then
            self:RefreshEventsList()
        else
            self:RefreshSetsList()
        end
    end)
    
    self.currentMode = "SETS"
    local modeBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    modeBtn:SetSize(80, 22)
    modeBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -15, -32)
    modeBtn:SetText("Events >")
    
    local setsContainer = CreateFrame("Frame", nil, frame)
    setsContainer:SetAllPoints()
    setsContainer:SetScript("OnHide", function()
        local ruleFrame = EqManager.EventDialog.ruleFrame
        if ruleFrame then ruleFrame:Hide() end
    end)
    self.setsContainer = setsContainer
    
    local eventsContainer = CreateFrame("Frame", nil, frame)
    eventsContainer:SetAllPoints()
    eventsContainer:Hide()
    eventsContainer:SetScript("OnHide", function()
        -- The dialog belongs to UIParent, so hiding the Events tab won't hide it automatically.
        EqManager.EventDialog:Hide()
    end)
    self.eventsContainer = eventsContainer
    
    modeBtn:SetScript("OnClick", function(self)
        if EqManager.UI.currentMode == "SETS" then
            EqManager.UI.currentMode = "EVENTS"
            self:SetText("< Sets")
            setsContainer:Hide()
            eventsContainer:Show()
            EqManager.UI:RefreshEventsList()
        else
            EqManager.UI.currentMode = "SETS"
            self:SetText("Events >")
            eventsContainer:Hide()
            setsContainer:Show()
            EqManager.UI:RefreshSetsList()
        end
    end)
    
    local border = CreateFrame("Frame", nil, setsContainer, "BackdropTemplate")
    border:SetSize(297, 140)
    border:SetPoint("TOPLEFT", 10, -60)
    border:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 }
    })
    border:SetBackdropColor(0, 0, 0, 0.5)

    self.scrollFrame = CreateFrame("ScrollFrame", "EqManagerMainScrollFrame", border, "UIPanelScrollFrameTemplate")
    self.scrollFrame:SetPoint("TOPLEFT", 5, -5)
    self.scrollFrame:SetPoint("BOTTOMRIGHT", -25, 5)

    self.content = CreateFrame("Frame", nil, self.scrollFrame)
    self.content:SetSize(260, 10)
    self.scrollFrame:SetScrollChild(self.content)
    
    -- Removed the legacy floating infoFrame -> moved to event/settings frame below

    
    local addBtn = CreateFrame("Button", nil, setsContainer, "UIPanelButtonTemplate")
    addBtn:SetSize(80, 22)
    addBtn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 15, 10)
    addBtn:SetText("Add set...")
    addBtn:SetScript("OnClick", function()
        EqManager.PaperDoll:PromptSaveSet(false) 
    end)

    local addPartialBtn = CreateFrame("Button", nil, setsContainer, "UIPanelButtonTemplate")
    addPartialBtn:SetSize(90, 22)
    addPartialBtn:SetPoint("BOTTOMLEFT", addBtn, "BOTTOMRIGHT", 5, 0)
    addPartialBtn:SetText("Add partial...")
    addPartialBtn:SetScript("OnClick", function()
        EqManager.PaperDoll:PromptSaveSet(true) 
    end)

    local upBtn = CreateFrame("Button", nil, setsContainer, "UIPanelButtonTemplate")
    upBtn:SetSize(22, 22)
    upBtn:SetPoint("TOPLEFT", border, "TOPRIGHT", 5, -30)
    upBtn:SetText("^")
    upBtn:SetScript("OnClick", function()
        local current = EqManager.Data.db.CurrentSet
        if current then
            EqManager.Data:MoveSet(current, -1)
            EqManager.UI:RefreshSetsList()
        end
    end)
    self.upBtn = upBtn

    local downBtn = CreateFrame("Button", nil, setsContainer, "UIPanelButtonTemplate")
    downBtn:SetSize(22, 22)
    downBtn:SetPoint("TOPLEFT", upBtn, "BOTTOMLEFT", 0, -2)
    downBtn:SetText("v")
    downBtn:SetScript("OnClick", function()
        local current = EqManager.Data.db.CurrentSet
        if current then
            EqManager.Data:MoveSet(current, 1)
            EqManager.UI:RefreshSetsList()
        end
    end)
    self.downBtn = downBtn
    
    local saveBtn = CreateFrame("Button", nil, setsContainer, "UIPanelButtonTemplate")
    saveBtn:SetSize(90, 22)
    saveBtn:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -15, 35)
    saveBtn:SetText("Save set")
    -- In older UI, 'Save Set' updated the actively targeted set with current gear.
    saveBtn:SetScript("OnClick", function()
        local current = EqManager.Data.db.CurrentSet
        if current then
            EqManager.PaperDoll:SaveCurrentEquipmentAsSet(current)
        end
    end)
    
    local removeBtn = CreateFrame("Button", nil, setsContainer, "UIPanelButtonTemplate")
    removeBtn:SetSize(90, 22)
    removeBtn:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -15, 10)
    removeBtn:SetText("Remove set")
    removeBtn:SetScript("OnClick", function()
        local current = EqManager.Data.db.CurrentSet
        if current then
            local isActive = false
            for _, name in ipairs(EqManager.Data:GetActivePartialSets()) do
                if name == current then isActive = true break end
            end
            if isActive then
                EqManager.Engine:UnequipPartialSet(current, nil, "Manual")
            end
            EqManager.Data:RemoveSet(current)
            EqManager.UI:RefreshSetsList()
        end
    end)

    local renameBtn = CreateFrame("Button", nil, setsContainer, "UIPanelButtonTemplate")
    renameBtn:SetSize(90, 22)
    renameBtn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 15, 35)
    renameBtn:SetText("Rename set...")
    renameBtn:SetScript("OnClick", function()
        self:PromptRenameSet()
    end)
    self.renameBtn = renameBtn
    
    self.setEntries = {}

    -- Set Settings Lower Frame
    local setSettingsFrame = CreateFrame("Frame", "EqManagerSetSettingsFrame", setsContainer, "BasicFrameTemplateWithInset")
    setSettingsFrame:SetSize(340, 280)
    setSettingsFrame:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, 5)
    if setSettingsFrame.CloseButton then setSettingsFrame.CloseButton:Hide() end
    setSettingsFrame:Hide()
    
    setSettingsFrame.title = setSettingsFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    setSettingsFrame.title:SetPoint("CENTER", setSettingsFrame.TitleBg, "CENTER", 0, 0)
    setSettingsFrame.title:SetText("Settings")

    -- Section: Set Settings
    local setHeader = setSettingsFrame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    setHeader:SetPoint("TOPLEFT", 15, -30)
    setHeader:SetText("SET-SPECIFIC")
    setHeader:SetTextColor(0.7, 0.7, 0.7)

    local cbInfoPartial = CreateFrame("CheckButton", nil, setSettingsFrame, "ChatConfigCheckButtonTemplate")
    cbInfoPartial:SetPoint("TOPLEFT", 15, -45)
    cbInfoPartial.text = cbInfoPartial:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    cbInfoPartial.text:SetPoint("LEFT", cbInfoPartial, "RIGHT", 5, 0)
    cbInfoPartial.text:SetText("Partial Set")

    cbInfoPartial:SetScript("OnClick", function(self)
        local current = EqManager.Data.db.CurrentSet
        if current then
            local set = EqManager.Data:GetSet(current)
            if set then
                EqManager.Data:SetPartial(current, self:GetChecked())
                if set.isPartial then
                    EqManager.PaperDoll:AutoDetectPartialSlots(current)
                    EqManager.PaperDoll:ShowSlotStateBoxes()
                else
                    local isActive = false
                    for _, name in ipairs(EqManager.Data:GetActivePartialSets()) do
                        if name == current then isActive = true break end
                    end
                    if isActive then
                        EqManager.Engine:UnequipPartialSet(current, nil, "Manual")
                    end
                    EqManager.PaperDoll:HideSlotStateBoxes()
                end
                EqManager.UI:RefreshSetsList()
            end
        end
    end)

    local cbKeepOnBaseSwap = CreateFrame("CheckButton", nil, setSettingsFrame, "ChatConfigCheckButtonTemplate")
    cbKeepOnBaseSwap:SetPoint("TOPLEFT", 15, -65)
    cbKeepOnBaseSwap.text = cbKeepOnBaseSwap:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    cbKeepOnBaseSwap.text:SetPoint("LEFT", cbKeepOnBaseSwap, "RIGHT", 5, 0)
    cbKeepOnBaseSwap.text:SetText("Keep Equipped on Base Swap")

    cbKeepOnBaseSwap:SetScript("OnClick", function(self)
        local current = EqManager.Data.db.CurrentSet
        if current then
            local set = EqManager.Data:GetSet(current)
            if set then
                set.keepOnBaseSwap = self:GetChecked()
            end
        end
    end)

    local cbAutoDetect = CreateFrame("CheckButton", nil, setSettingsFrame, "ChatConfigCheckButtonTemplate")
    cbAutoDetect:SetPoint("TOPLEFT", 15, -85)
    cbAutoDetect.text = cbAutoDetect:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    cbAutoDetect.text:SetPoint("LEFT", cbAutoDetect, "RIGHT", 5, 0)
    cbAutoDetect.text:SetText("Auto-Detect Equipped")

    cbAutoDetect:SetScript("OnClick", function(self)
        local current = EqManager.Data.db.CurrentSet
        if current then
            local set = EqManager.Data:GetSet(current)
            if set then
                set.autoDetect = self:GetChecked()
                -- If they just toggled this on, we should trigger a detection pass immediately
                if set.autoDetect and EqManager.Engine.CheckAutoDetectSets then
                    EqManager.Engine:CheckAutoDetectSets()
                end
            end
        end
    end)

    local ruleBtn = CreateFrame("Button", nil, setSettingsFrame, "UIPanelButtonTemplate")
    ruleBtn:SetSize(110, 22)
    ruleBtn:SetPoint("TOPLEFT", 15, -110)
    ruleBtn:SetText("Active While...")
    ruleBtn:SetScript("OnClick", function()
        local current = EqManager.Data.db.CurrentSet
        if current and EqManager.EventDialog and EqManager.EventDialog.ShowRuleDialog then
            EqManager.EventDialog:ShowRuleDialog(current)
        end
    end)

    local ruleSummary = setSettingsFrame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    ruleSummary:SetPoint("LEFT", ruleBtn, "RIGHT", 8, 0)
    ruleSummary:SetPoint("RIGHT", setSettingsFrame, "RIGHT", -15, 0)
    ruleSummary:SetJustifyH("LEFT")
    ruleSummary:SetWordWrap(false)

    cbInfoPartial:HookScript("OnClick", function(self)
        if self:GetChecked() then
            cbKeepOnBaseSwap:Show()
            cbKeepOnBaseSwap.text:Show()
            cbAutoDetect:Show()
            cbAutoDetect.text:Show()
            ruleBtn:Show()
            ruleSummary:Show()
        else
            cbKeepOnBaseSwap:Hide()
            cbKeepOnBaseSwap.text:Hide()
            cbAutoDetect:Hide()
            cbAutoDetect.text:Hide()
            ruleBtn:Hide()
            ruleSummary:Hide()
        end
    end)

    -- Separator
    local line = setSettingsFrame:CreateTexture(nil, "ARTWORK")
    line:SetSize(310, 1)
    line:SetPoint("TOPLEFT", 15, -140)
    line:SetColorTexture(1, 1, 1, 0.2)

    -- Section: Global Settings
    local globalHeader = setSettingsFrame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    globalHeader:SetPoint("TOPLEFT", 15, -150)
    globalHeader:SetText("GLOBAL SETTINGS")
    globalHeader:SetTextColor(0.7, 0.7, 0.7)

    local updateLabel = setSettingsFrame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    updateLabel:SetPoint("TOPLEFT", 15, -165)
    updateLabel:SetText("Auto-update gear:")

    local updateDropdown = CreateFrame("Frame", "EqManagerUpdateDropdown", setSettingsFrame, "UIDropDownMenuTemplate")
    updateDropdown:SetPoint("LEFT", updateLabel, "RIGHT", -10, -2)
    UIDropDownMenu_SetWidth(updateDropdown, 140)
    self.updateDropdown = updateDropdown

    local delayLabel = setSettingsFrame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    delayLabel:SetPoint("TOPLEFT", 15, -190)
    delayLabel:SetText("Swap delay (sec):")

    local delayEdit = CreateFrame("EditBox", nil, setSettingsFrame, "InputBoxTemplate")
    delayEdit:SetSize(45, 20)
    delayEdit:SetPoint("LEFT", delayLabel, "RIGHT", 10, 0)
    delayEdit:SetAutoFocus(false)
    -- We'll use a standard editbox since decimals are needed
    delayEdit:SetScript("OnEnterPressed", function(self)
        local val = tonumber(self:GetText())
        if val then
            EqManager.Options.SwapDelay = val
            print("|cFF00FFFFEqManager|r: Swap delay set to " .. val .. "s")
        end
        self:ClearFocus()
    end)
    delayEdit:SetScript("OnShow", function(self)
        self:SetText(tostring(EqManager.Options.SwapDelay or 0.1))
    end)
    self.delayEdit = delayEdit
    
    local dimmingLabel = setSettingsFrame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    dimmingLabel:SetPoint("TOPLEFT", 15, -215)
    dimmingLabel:SetText("Bag dimming:")

    local dimmingDropdown = CreateFrame("Frame", "EqManagerDimmingDropdown", setSettingsFrame, "UIDropDownMenuTemplate")
    dimmingDropdown:SetPoint("LEFT", dimmingLabel, "RIGHT", -10, -2)
    UIDropDownMenu_SetWidth(dimmingDropdown, 120)
    self.dimmingDropdown = dimmingDropdown
    
    local cbShowTooltips = CreateFrame("CheckButton", nil, setSettingsFrame, "ChatConfigCheckButtonTemplate")
    cbShowTooltips:SetPoint("TOPLEFT", 15, -240)
    cbShowTooltips.text = cbShowTooltips:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    cbShowTooltips.text:SetPoint("LEFT", cbShowTooltips, "RIGHT", 5, 0)
    cbShowTooltips.text:SetText("Show Tooltips")

    cbShowTooltips:SetScript("OnClick", function(self)
        EqManager.Options.ShowTooltips = self:GetChecked()
    end)
    self.cbShowTooltips = cbShowTooltips

    -- GearQuipper Import Button (shown only when GQ is loaded)
    local gqImportBtn = CreateFrame("Button", nil, setSettingsFrame, "UIPanelButtonTemplate")
    gqImportBtn:SetSize(200, 22)
    gqImportBtn:SetPoint("TOPLEFT", 15, -265)
    gqImportBtn:SetText("Import GearQuipper Sets")
    gqImportBtn:SetScript("OnClick", function()
        EqManagerGQImport:ShowImportDialog()
    end)
    -- Only show if GearQuipper is available
    gqImportBtn:SetScript("OnShow", function(self)
        if EqManagerGQImport:IsGQAvailable() then
            self:Show()
        else
            self:Hide()
        end
    end)
    self.gqImportBtn = gqImportBtn

    self.setSettingsFrame = setSettingsFrame
    self.cbInfoPartial = cbInfoPartial
    self.cbKeepOnBaseSwap = cbKeepOnBaseSwap
    self.cbAutoDetect = cbAutoDetect
    self.ruleBtn = ruleBtn
    self.ruleSummary = ruleSummary
    self.setHeader = setHeader
    
    -- === EVENTS TAB UI ===
    local evBorder = CreateFrame("Frame", nil, eventsContainer, "BackdropTemplate")
    evBorder:SetSize(320, 158)
    evBorder:SetPoint("TOPLEFT", 10, -60)
    evBorder:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 }
    })
    evBorder:SetBackdropColor(0, 0, 0, 0.5)

    self.evScrollFrame = CreateFrame("ScrollFrame", "EqManagerEventsScrollFrame", evBorder, "UIPanelScrollFrameTemplate")
    self.evScrollFrame:SetPoint("TOPLEFT", 5, -5)
    self.evScrollFrame:SetPoint("BOTTOMRIGHT", -25, 5)

    self.evContent = CreateFrame("Frame", nil, self.evScrollFrame)
    self.evContent:SetSize(290, 10)
    self.evScrollFrame:SetScrollChild(self.evContent)
    
    self.masterEventEntries = {}
    
    local evAddBtn = CreateFrame("Button", nil, eventsContainer, "UIPanelButtonTemplate")
    evAddBtn:SetSize(120, 22)
    evAddBtn:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 15, 10)
    evAddBtn:SetText("Add Event...")
    evAddBtn:SetScript("OnClick", function()
        if EqManager.EventDialog then
            EqManager.EventDialog.creatingAction = false
            EqManager.EventDialog:ShowDialog()
        end
    end)
    
    local evRemoveBtn = CreateFrame("Button", nil, eventsContainer, "UIPanelButtonTemplate")
    evRemoveBtn:SetSize(120, 22)
    evRemoveBtn:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -15, 10)
    evRemoveBtn:SetText("Remove Event")
    evRemoveBtn:SetScript("OnClick", function()
        if EqManager.Data.db.CurrentEventIndex then
            EqManager.Data:RemoveEvent(EqManager.Data.db.CurrentEventIndex)
            EqManager.Data.db.CurrentEventIndex = nil
            EqManager.UI:RefreshEventsList()
        end
    end)
    
    -- Event Actions Lower Frame
    local actionSettingsFrame = CreateFrame("Frame", "EqManagerActionFrame", eventsContainer, "BasicFrameTemplateWithInset")
    actionSettingsFrame:SetSize(340, 245)
    actionSettingsFrame:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, 5)
    if actionSettingsFrame.CloseButton then actionSettingsFrame.CloseButton:Hide() end
    actionSettingsFrame:Hide()
    
    actionSettingsFrame.title = actionSettingsFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    actionSettingsFrame.title:SetPoint("CENTER", actionSettingsFrame.TitleBg, "CENTER", 0, 0)
    actionSettingsFrame.title:SetText("Event Actions")

    local actBorder = CreateFrame("Frame", nil, actionSettingsFrame, "BackdropTemplate")
    actBorder:SetSize(320, 160)
    actBorder:SetPoint("TOPLEFT", 10, -35)
    actBorder:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 }
    })
    actBorder:SetBackdropColor(0, 0, 0, 0.5)

    self.actScrollFrame = CreateFrame("ScrollFrame", "EqManagerActionsScrollFrame", actBorder, "UIPanelScrollFrameTemplate")
    self.actScrollFrame:SetPoint("TOPLEFT", 5, -5)
    self.actScrollFrame:SetPoint("BOTTOMRIGHT", -25, 5)

    self.actContent = CreateFrame("Frame", nil, self.actScrollFrame)
    self.actContent:SetSize(290, 10)
    self.actScrollFrame:SetScrollChild(self.actContent)
    
    self.actionEntries = {}

    self.emptyActions = actBorder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    self.emptyActions:SetPoint("CENTER", -10, 0)
    self.emptyActions:SetWidth(240)
    self.emptyActions:SetText("Add an action to choose a gear set and when to use it.")

    local addActionBtn = CreateFrame("Button", nil, actionSettingsFrame, "UIPanelButtonTemplate")
    addActionBtn:SetSize(120, 22)
    addActionBtn:SetPoint("BOTTOMLEFT", 15, 12)
    addActionBtn:SetText("Add Action...")
    addActionBtn:SetScript("OnClick", function()
        EqManager.EventDialog.creatingAction = true
        EqManager.EventDialog:ShowDialog()
    end)

    self.actionSettingsFrame = actionSettingsFrame
    
    local disableEvtsBtn = CreateFrame("CheckButton", nil, eventsContainer, "ChatConfigCheckButtonTemplate")
    disableEvtsBtn:SetPoint("TOPLEFT", eventsContainer, "TOPLEFT", 15, -27)
    disableEvtsBtn.text = disableEvtsBtn:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    disableEvtsBtn.text:SetPoint("LEFT", disableEvtsBtn, "RIGHT", 5, 0)
    disableEvtsBtn.text:SetText("Disable events")
    disableEvtsBtn:SetScript("OnShow", function(self)
        self:SetChecked(EqManager.Options.DisableEvents)
    end)
    disableEvtsBtn:SetScript("OnClick", function(self)
        EqManager.Options.DisableEvents = self:GetChecked()
    end)
end

-- Finds the rightmost visible frame within the CharacterFrame subtree
-- (e.g. Extended Character Stats, DejaCharacterStats, ElvUI panels, or even
-- Blizzard's own CharacterStatsPane) that is contiguous with the CharacterFrame.
-- Returns the right-edge pixel position so EqManager can position itself just past it.
function EqManagerUI:FindRightmostCharacterPanel()
    if not CharacterFrame then return nil end

    local baseRight = CharacterFrame:GetRight()
    if not baseRight then return nil end

    local candidates = {}

    -- Recursively walk every descendant of CharacterFrame.
    -- We skip our own frame subtree and quickslot bars.
    local function scanDescendants(parent)
        if not parent or not parent.GetChildren then return end
        local children = { parent:GetChildren() }
        for _, child in ipairs(children) do
            -- Skip the EqManager main frame subtree
            if child == self.frame then
                -- skip entirely, don't recurse
            else
                -- Skip EqManager quickslot bars
                local name = child.GetName and child:GetName()
                local isQuickbar = name and name:find("^EqManagerQuickBar_")

                if not isQuickbar
                   and child.IsVisible and child:IsVisible()
                   and child.GetLeft and child.GetRight then
                    local left = child:GetLeft()
                    local right = child:GetRight()
                    if left and right and right > baseRight then
                        table.insert(candidates, {
                            frame = child,
                            left = left,
                            right = right
                        })
                    end
                end

                scanDescendants(child)  -- always recurse (even into hidden parents with visible children)
            end
        end
    end

    scanDescendants(CharacterFrame)

    -- Sort candidates by their left edge in ascending order
    table.sort(candidates, function(a, b)
        return a.left < b.left
    end)

    local currentRight = baseRight
    local maxGap = 40 -- Threshold (in UI units) to determine a large gap

    for _, c in ipairs(candidates) do
        if c.left <= currentRight + maxGap then
            if c.right > currentRight then
                currentRight = c.right
            end
        else
            -- Since candidates are sorted by left edge, any subsequent candidate
            -- will have left >= c.left, which is also > currentRight + maxGap.
            -- So we can break here as the contiguous chain is broken.
            break
        end
    end

    return currentRight
end

function EqManagerUI:SetDynamicPosition()
    if not self.frame then return end

    local rightEdge = self:FindRightmostCharacterPanel()

    self.frame:ClearAllPoints()

    if rightEdge then
        -- Anchor top to PaperDollFrame's top, horizontal position to the
        -- rightmost edge of whatever panels are open.
        local scale = self.frame:GetEffectiveScale()
        local pdLeft = PaperDollFrame:GetLeft() or 0
        local xOffset = (rightEdge - pdLeft) * (PaperDollFrame:GetEffectiveScale() / scale)
        self.frame:SetPoint("TOPLEFT", PaperDollFrame, "TOPLEFT", xOffset, -14)
    else
        self.frame:SetPoint("TOPLEFT", PaperDollFrame, "TOPRIGHT", 0, -14)
    end
end

-- Install hooks on CharacterFrame's descendants so we reposition whenever
-- another side-panel addon shows or hides.  Called once during Init.
function EqManagerUI:InstallRepositionHooks()
    if self._hooksInstalled then return end
    self._hooksInstalled = true
    self._hookedFrames   = {}

    local function onChildVisibilityChanged()
        if self.frame and self.frame:IsVisible() then
            self:SetDynamicPosition()
        end
    end

    local function hookFrame(frame)
        if frame and not self._hookedFrames[frame] and frame ~= self.frame then
            self._hookedFrames[frame] = true
            if frame.HookScript then
                frame:HookScript("OnShow", onChildVisibilityChanged)
                frame:HookScript("OnHide", onChildVisibilityChanged)
            end
        end
    end

    -- Recursively hook all descendants of CharacterFrame, skipping
    -- our own frame subtree.
    local function hookDescendants(parent)
        if not parent or not parent.GetChildren then return end
        local children = { parent:GetChildren() }
        for _, child in ipairs(children) do
            if child ~= self.frame then
                hookFrame(child)
                hookDescendants(child)
            end
        end
    end

    -- Run the scan now.
    if CharacterFrame then
        hookDescendants(CharacterFrame)

        -- Re-scan every time CharacterFrame is shown, in case a lazily-loaded
        -- addon added new frames since the last scan.
        CharacterFrame:HookScript("OnShow", function()
            hookDescendants(CharacterFrame)
        end)
    end
end

function EqManagerUI:PromptRenameSet()
    local data = EqManager.Data
    local name = data.db.CurrentSet
    local set = data:GetSet(name)
    if not set then return end

    StaticPopupDialogs["EQMANAGER_RENAME_SET"] = StaticPopupDialogs["EQMANAGER_RENAME_SET"] or {
        text = "Enter a new name for this set.",
        button1 = "Rename",
        button2 = "Cancel",
        hasEditBox = true,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
        OnShow = function(dialog, target)
            target = target or dialog.data
            local edit = dialog.editBox or _G[dialog:GetName() .. "EditBox"]
            edit:SetText(target.name)
            edit:HighlightText()
            edit:SetFocus()
        end,
        OnAccept = function(dialog, target)
            target = target or dialog.data
            if data:GetSet(target.name) ~= target.set then return end
            local edit = dialog.editBox or _G[dialog:GetName() .. "EditBox"]
            local ok, message = data:RenameSet(target.name, edit:GetText())
            if not ok then
                print("|cFF00FFFFEqManager|r: " .. message)
                return true
            end
            local editor = EqManager.EventDialog
            if editor and editor:IsVisible() then editor:Hide() end
            if editor and editor.ruleFrame and editor.ruleFrame:IsVisible() then editor.ruleFrame:Hide() end
            self:RefreshSetsList()
            self:RefreshEventsList()
            if EqManager.PaperDoll then EqManager.PaperDoll:UpdateHighlights() end
        end,
    }
    StaticPopup_Show("EQMANAGER_RENAME_SET", nil, nil, { name = name, set = set })
end

function EqManagerUI:RefreshSetsList()
    if not self.frame or not self.frame:IsVisible() or self.currentMode ~= "SETS" then return end
    
    for _, btn in ipairs(self.setEntries) do btn:Hide() end
    
    local setNames = EqManager.Data:GetSetNames()
    local yOffset = 0
    
    local currentFound = false
    local invMap = EqManager.Bags:GetInventoryMap()
    
    for i, setName in ipairs(setNames) do
        local entry = self.setEntries[i]
        if not entry then
            entry = self:CreateSetEntry(i)
            self.setEntries[i] = entry
        end
        
        entry.setName = setName
        
        local set = EqManager.Data:GetSet(setName)
        if set and set.isPartial then
            entry.nameText:SetText(setName .. " (P)")
        else
            entry.nameText:SetText(setName)
        end

        -- Check for missing items
        local missing = EqManager.Bags:GetMissingItemsForSet(setName, invMap)
        entry.missingItems = missing
        
        if set then
            local isChecked = false
            if EqManager.Data.db.BaseFullSet == setName then
                isChecked = true
            end
            for _, partialName in ipairs(EqManager.Data:GetActivePartialSets()) do
                if partialName == setName then
                    isChecked = true
                    break
                end
            end
            entry.cbSelection:SetChecked(isChecked)
            
            -- Base set checkbox is now clickable for re-equip/reset
            entry.cbSelection:Enable()
            
            if EqManager.Data.db.CurrentSet == setName then 
                currentFound = true 
                if entry.selectedTex then entry.selectedTex:Show() end
                if missing then
                    entry.nameText:SetTextColor(1, 0.4, 0.4) -- Light red if selected and missing
                else
                    entry.nameText:SetTextColor(1, 1, 1) -- White if selected
                end
            else
                if entry.selectedTex then entry.selectedTex:Hide() end
                if missing then
                    entry.nameText:SetTextColor(1, 0.2, 0.2) -- Darker red if not selected and missing
                else
                    entry.nameText:SetTextColor(1, 0.82, 0) -- Default gold if not selected
                end
            end
        end
        
        entry:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, yOffset)
        entry:Show()
        yOffset = yOffset - 30
    end
    
    self.content:SetHeight(math.abs(yOffset))
    if self.renameBtn then self.renameBtn:SetEnabled(currentFound) end
    
    if currentFound then
        local set = EqManager.Data:GetSet(EqManager.Data.db.CurrentSet)
        self.cbInfoPartial:SetChecked(set and set.isPartial)
        self.cbInfoPartial:Show()
        self.cbInfoPartial.text:Show()
        self.setHeader:Show()
        
        if set and set.isPartial then
            EqManager.PaperDoll:ShowSlotStateBoxes()
            self.cbKeepOnBaseSwap:SetChecked(set.keepOnBaseSwap)
            self.cbKeepOnBaseSwap:Show()
            self.cbKeepOnBaseSwap.text:Show()
            self.cbAutoDetect:SetChecked(set.autoDetect)
            self.cbAutoDetect:Show()
            self.cbAutoDetect.text:Show()
            if self.ruleBtn then self.ruleBtn:Show() end
            if self.ruleSummary then
                local summary = EqManager.EventDialog and EqManager.EventDialog.FormatRuleSummary
                    and EqManager.EventDialog:FormatRuleSummary(set.activeWhile) or "Off"
                self.ruleSummary:SetText(summary)
                if set.activeWhile and set.activeWhile.enabled and summary ~= "Off" then
                    self.ruleSummary:SetTextColor(1, 0.82, 0)
                else
                    self.ruleSummary:SetTextColor(0.6, 0.6, 0.6)
                end
                self.ruleSummary:Show()
            end
        else
            EqManager.PaperDoll:HideSlotStateBoxes()
            self.cbKeepOnBaseSwap:Hide()
            self.cbKeepOnBaseSwap.text:Hide()
            self.cbAutoDetect:Hide()
            self.cbAutoDetect.text:Hide()
            if self.ruleBtn then self.ruleBtn:Hide() end
            if self.ruleSummary then self.ruleSummary:Hide() end
        end
    else
        self.cbInfoPartial:Hide()
        self.cbInfoPartial.text:Hide()
        self.setHeader:Hide()
        self.cbKeepOnBaseSwap:Hide()
        self.cbKeepOnBaseSwap.text:Hide()
        self.cbAutoDetect:Hide()
        self.cbAutoDetect.text:Hide()
        if self.ruleBtn then self.ruleBtn:Hide() end
        if self.ruleSummary then self.ruleSummary:Hide() end
        EqManager.PaperDoll:HideSlotStateBoxes()
    end

    -- Update reorder buttons
    local current = EqManager.Data.db.CurrentSet
    local idx
    if current then
        for i, name in ipairs(setNames) do
            if name == current then
                idx = i
                break
            end
        end
    end

    if idx then
        self.upBtn:Enable()
        self.downBtn:Enable()
        if idx == 1 then self.upBtn:Disable() end
        if idx == #setNames then self.downBtn:Disable() end
    else
        self.upBtn:Disable()
        self.downBtn:Disable()
    end
    
    local updateConditions = {
        { text = "Disabled", value = "DISABLED" },
        { text = "Character Frame", value = "CHARACTER" },
        { text = "Sets Frame", value = "SETS" },
        { text = "Either Frame", value = "BOTH" },
        { text = "Always", value = "ALWAYS" },
    }

    local currentCond = EqManager.Options.AutoUpdateCondition or "CHARACTER"
    local currentText = "Character Frame"
    for _, opt in ipairs(updateConditions) do
        if opt.value == currentCond then
            currentText = opt.text
            break
        end
    end

    UIDropDownMenu_SetText(self.updateDropdown, currentText)
    UIDropDownMenu_Initialize(self.updateDropdown, function(self, level)
        local selected = EqManager.Options.AutoUpdateCondition or "CHARACTER"
        for _, opt in ipairs(updateConditions) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = opt.text
            info.value = opt.value
            info.arg1 = opt.value
            info.func = function(self, arg1)
                EqManager.Options.AutoUpdateCondition = arg1
                UIDropDownMenu_SetText(EqManagerUI.updateDropdown, self:GetText())
                print("|cFF00FFFFEqManager|r: Auto-update gear set to |cFFFFFF00" .. self:GetText() .. "|r.")
            end
            info.checked = opt.value == selected
            UIDropDownMenu_AddButton(info)
        end
    end)
    local dimmingModes = {
        { text = "Disabled", value = "DISABLED" },
        { text = "Non-Set Items", value = "NON_SET" },
        { text = "Set Items", value = "SET" },
    }

    local currentDimMode = EqManager.Options.BagDimmingMode or "DISABLED"
    local currentDimText = "Disabled"
    for _, opt in ipairs(dimmingModes) do
        if opt.value == currentDimMode then
            currentDimText = opt.text
            break
        end
    end

    UIDropDownMenu_SetText(self.dimmingDropdown, currentDimText)
    UIDropDownMenu_Initialize(self.dimmingDropdown, function(self, level)
        local selected = EqManager.Options.BagDimmingMode or "DISABLED"
        for _, opt in ipairs(dimmingModes) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = opt.text
            info.value = opt.value
            info.arg1 = opt.value
            info.func = function(self, arg1)
                EqManager.Bags:SetDimmingMode(arg1)
                UIDropDownMenu_SetText(EqManagerUI.dimmingDropdown, self:GetText())
            end
            info.checked = opt.value == selected
            UIDropDownMenu_AddButton(info)
        end
    end)

    self.cbShowTooltips:SetChecked(EqManager.Options.ShowTooltips)
    self.setSettingsFrame:Show()
end

function EqManagerUI:RefreshEventsList()
    if not self.frame or not self.frame:IsVisible() or self.currentMode ~= "EVENTS" then return end
    
    for _, btn in ipairs(self.masterEventEntries) do btn:Hide() end
    
    local events = EqManager.Data:GetEvents()
    local yOffset = 0
    local currentFound = false
    
    for i, ev in ipairs(events) do
        local entry = self.masterEventEntries[i]
        if not entry then
            entry = self:CreateEventEntry()
            self.masterEventEntries[i] = entry
        end
        
        entry.dbIndex = i
        entry.label = EqManager.EventDialog:GetEventLabel(ev)
        entry.nameText:SetText(entry.label)

        if EqManager.Data.db.CurrentEventIndex == i then
            currentFound = true
            if entry.selectedTex then entry.selectedTex:Show() end
        else
            if entry.selectedTex then entry.selectedTex:Hide() end
        end
        
        entry:SetPoint("TOPLEFT", self.evContent, "TOPLEFT", 0, yOffset)
        entry:Show()
        yOffset = yOffset - 30
    end
    
    self.evContent:SetHeight(math.abs(yOffset))
    
    if currentFound then
        self.actionSettingsFrame:Show()
        self:RefreshEventActionsList()
    else
        self.actionSettingsFrame:Hide()
    end
end

function EqManagerUI:CreateEventEntry()
    local entry = CreateFrame("Button", nil, self.evContent)
    entry:SetSize(290, 25)
    
    entry:SetScript("OnClick", function(self)
        EqManager.Data.db.CurrentEventIndex = self.dbIndex
        EqManager.UI:RefreshEventsList()
    end)
    
    local highlight = entry:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.1)

    local selected = entry:CreateTexture(nil, "ARTWORK")
    selected:SetAllPoints()
    selected:SetColorTexture(1, 0.8, 0, 0.3)
    entry.selectedTex = selected
    
    entry.nameText = entry:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    entry.nameText:SetPoint("LEFT", 7, 0)
    entry.nameText:SetWidth(276)
    entry.nameText:SetJustifyH("LEFT")
    entry.nameText:SetWordWrap(false)
    entry:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.label, 1, 0.82, 0, 1, true)
        GameTooltip:Show()
    end)
    entry:SetScript("OnLeave", function() GameTooltip:Hide() end)

    return entry
end

local conditionLabels = {
    MOUNTED = "Mounted", UNMOUNTED = "Unmounted",
    ENABLED = "PvP on", DISABLED = "PvP off",
    OUTLAND = "Outland", NON_OUTLAND = "Outside Outland",
}

local function ActionSummary(action)
    local conditions = {}
    local biomes = {}
    for name, enabled in pairs(action.biomes or {}) do
        if enabled then table.insert(biomes, name) end
    end
    if #biomes > 0 then
        table.sort(biomes)
        table.insert(conditions, table.concat(biomes, " or "))
    end
    for _, field in ipairs({ "mount", "pvp", "location" }) do
        local label = conditionLabels[action[field]]
        if label then table.insert(conditions, label) end
    end
    if action.stance and action.stance ~= "ANY" and action.stance ~= "" then
        table.insert(conditions, EqManager:GetFormNameByID(action.stance) or tostring(action.stance))
    end
    if #conditions == 0 then return "Always" end
    return table.concat(conditions, "  •  ")
end

local ACTION_ROW_HEIGHT = 37

function EqManagerUI:RefreshEventActionsList()
    local ev = EqManager.Data:GetEvents()[EqManager.Data.db.CurrentEventIndex]
    if not ev then return end

    if self.displayedEvent ~= ev then
        self.actScrollFrame:SetVerticalScroll(0)
        self.displayedEvent = ev
    end
    self.emptyActions:SetShown(#ev.actions == 0)
    for i, action in ipairs(ev.actions) do
        local entry = self.actionEntries[i]
        if not entry then
            entry = self:CreateActionEntry(i)
            self.actionEntries[i] = entry
        end
        local unequip = action.setName:match("^%[%-%] (.+)$")
        entry.target = unequip and ("Unequip " .. unequip) or ("Equip " .. action.setName)
        entry.nameText:SetText(entry.target)
        entry.summary = ActionSummary(action)
        entry.summaryText:SetText(entry.summary)
        entry:Show()
    end
    for i = #ev.actions + 1, #self.actionEntries do self.actionEntries[i]:Hide() end
    self.actContent:SetHeight(math.max(1, #ev.actions * ACTION_ROW_HEIGHT))
end

function EqManagerUI:CreateActionEntry(index)
    local entry = CreateFrame("Button", nil, self.actContent)
    entry:SetSize(290, ACTION_ROW_HEIGHT - 1)
    entry:SetPoint("TOPLEFT", 0, -(index - 1) * ACTION_ROW_HEIGHT)
    entry:SetScript("OnClick", function()
        GameTooltip:Hide()
        EqManager.EventDialog.creatingAction = true
        EqManager.EventDialog:ShowDialog(index)
    end)
    entry:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.target, 1, 0.82, 0, 1, true)
        GameTooltip:AddLine(self.summary, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    entry:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local background = entry:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.34, 0.41, 0.48, index % 2 == 1 and 0.20 or 0.09)
    local highlight = entry:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 0.8, 0, 0.14)

    entry.nameText = entry:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    entry.nameText:SetPoint("TOPLEFT", 7, -4)
    entry.nameText:SetWidth(220)
    entry.nameText:SetWordWrap(false)
    entry.nameText:SetJustifyH("LEFT")
    entry.summaryText = entry:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    entry.summaryText:SetPoint("BOTTOMLEFT", 7, 4)
    entry.summaryText:SetWidth(220)
    entry.summaryText:SetWordWrap(false)
    entry.summaryText:SetJustifyH("LEFT")

    local edit = entry:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    edit:SetPoint("RIGHT", -30, 0)
    edit:SetText("Edit")

    local removeBtn = CreateFrame("Button", nil, entry, "UIPanelCloseButton")
    removeBtn:SetSize(22, 22)
    removeBtn:SetPoint("RIGHT", -2, 0)
    removeBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Remove action")
        GameTooltip:Show()
    end)
    removeBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    removeBtn:SetScript("OnClick", function()
        GameTooltip:Hide()
        EqManager.Data:RemoveEventAction(EqManager.Data.db.CurrentEventIndex, index)
        EqManager.UI:RefreshEventActionsList()
    end)

    return entry
end

function EqManagerUI:CreateSetEntry(index)
    local entry = CreateFrame("Button", nil, self.content)
    entry:SetSize(260, 25)
    
    entry:SetScript("OnClick", function(self)
        if IsShiftKeyDown() and self.missingItems and #self.missingItems > 0 then
            local chatFrame = ChatEdit_GetActiveWindow()
            if chatFrame and chatFrame:IsVisible() then
                for _, itemRef in ipairs(self.missingItems) do
                    local _, link = EqManager.API.GetItemInfo(itemRef)
                    if link then
                        chatFrame:Insert(link .. " ")
                    end
                end
            else
                print("|cFF00FFFFEqManager|r: Missing items for |cFFFFFF00" .. self.setName .. "|r:")
                for _, itemRef in ipairs(self.missingItems) do
                    local _, link = EqManager.API.GetItemInfo(itemRef)
                    print("  - " .. (link or itemRef))
                end
            end
            return
        end

        EqManager.Data.db.CurrentSet = self.setName
        
        local isBase = (EqManager.Data.db.BaseFullSet == self.setName)
        
        if isBase then
            -- Re-equip base: Clear all partials and force re-equip
            EqManager.Data:ClearActivePartialSets()
            EqManager.Queue:QueueSet(self.setName, "Manual")
        else
            -- Auto-activate if not active
            local isActive = false
            for _, pName in ipairs(EqManager.Data:GetActivePartialSets()) do
                if pName == self.setName then
                    isActive = true
                    break
                end
            end
            
            if not isActive then
                EqManager.Queue:QueueSet(self.setName, "Manual")
            end
        end
        
        EqManager.UI:RefreshSetsList()
    end)
    
    local highlight = entry:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.1)

    local selected = entry:CreateTexture(nil, "ARTWORK")
    selected:SetAllPoints()
    selected:SetColorTexture(1, 0.8, 0, 0.3)
    entry.selectedTex = selected
    
    local cbSelection = CreateFrame("CheckButton", nil, entry, "ChatConfigCheckButtonTemplate")
    cbSelection:SetPoint("LEFT", 0, 0)
    cbSelection:SetHitRectInsets(0, 0, 0, 0)
    cbSelection:SetScript("OnClick", function(self)
        EqManager.Data.db.CurrentSet = entry.setName
        
        local isBase = (EqManager.Data.db.BaseFullSet == entry.setName)
        
        if isBase then
            -- Force check and re-equip (clearing partials)
            self:SetChecked(true)
            EqManager.Data:ClearActivePartialSets()
            EqManager.Queue:QueueSet(entry.setName, "Manual")
        elseif self:GetChecked() then
            EqManager.Queue:QueueSet(entry.setName, "Manual")
        else
            local set = EqManager.Data:GetSet(entry.setName)
            if set and set.isPartial then
                EqManager.Queue:QueueSet("[-] " .. entry.setName, "Manual")
            end
        end
        
        EqManager.UI:RefreshSetsList()
    end)
    entry.cbSelection = cbSelection
    
    entry.nameText = entry:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    entry.nameText:SetPoint("LEFT", cbSelection, "RIGHT", 5, 0)
    
    entry:SetScript("OnEnter", function(self)
        if self.missingItems and #self.missingItems > 0 then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("|cFFFF0000Missing Items|r")
            GameTooltip:AddLine("The following items are missing from your bags:", 1, 0.82, 0, true)
            GameTooltip:AddLine(" ")
            
            for _, itemRef in ipairs(self.missingItems) do
                local name, link, quality, _, _, _, _, _, _, texture = EqManager.API.GetItemInfo(itemRef)
                if name then
                    local r, g, b = EqManager.API.GetItemQualityColor(quality)
                    local icon = "|T" .. (texture or "Interface\\Icons\\INV_Misc_QuestionMark") .. ":16:16:0:0:64:64:4:60:4:60|t"
                    GameTooltip:AddLine(icon .. " " .. name, r, g, b)
                else
                    -- Fallback for items not in cache
                    local fallbackName = itemRef:match("%[(.-)%]") or ("Item " .. (itemRef:match("item:(%d+)") or itemRef))
                    GameTooltip:AddLine("|TInterface\\Icons\\INV_Misc_QuestionMark:16:16:0:0:64:64:4:60:4:60|t " .. fallbackName, 0.7, 0.7, 0.7)
                end
            end
            
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("|cFF00FF00<Shift-Click to link missing items to chat>|r", 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    entry:SetScript("OnLeave", function(self)
        GameTooltip:Hide()
    end)

    return entry
end
