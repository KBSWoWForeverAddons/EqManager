local equal = dofile("tests/helpers.lua")
local function noop() end
local frame = CreateFrame
UISpecialFrames = {}
local searchBox
local zoneRows = {}
CreateFrame = function(kind, name, parent, template)
    local widget = frame()
    if name then _G[name] = widget end
    if template == "SearchBoxTemplate" then searchBox = widget end
    if kind == "Button" and parent and template == nil then table.insert(zoneRows, widget) end
    function widget:SetFrameStrata(value) self.strata = value end
    function widget:SetToplevel(value) self.topLevel = value end
    function widget:SetMovable(value) self.movable = value end
    function widget:SetClampedToScreen(value) self.clamped = value end
    function widget:EnableMouse(value) self.mouse = value end
    function widget:RegisterForDrag(button) self.dragButton = button end
    function widget:StartMoving() self.moving = true end
    function widget:StopMovingOrSizing() self.moving = false end
    function widget:GetName() return name end
    widget.CreateFontString = CreateFrame
    widget.CreateTexture = CreateFrame
    function widget:SetText(text) self.caption = text end
    function widget:GetText() return self.caption end
    function widget:GetHeight() return 158 end
    function widget:GetFontString() return self end
    function widget:SetChecked(value) self.checked = value end
    function widget:GetChecked() return self.checked end
    function widget:Show() self.visible = true end
    function widget:Hide()
        local shown = self.visible
        self.visible = false
        if shown == true then self:OnHide() end
    end
    function widget:IsVisible() return self.visible == true end
    return setmetatable(widget, { __index = function(_, key) if key:match("^%u") then return noop end end })
end
EqManager.Biomes = { Names = { "Desert", "Snowy" }, IsAvailable = function() return true end }
dofile("core/EqManagerData.lua")
local data = EqManager.Data
local getStoredSet = data.GetSet
data.db = { Events = {} }
local sets = { "Travel", "Combat" }
function data:GetSetNames() return sets end
function data:GetSet(name) return { isPartial = name == "Travel" } end
EqManager.UI = { RefreshEventsList = noop }

UIDropDownMenu_SetWidth = noop
UIDropDownMenu_SetText = noop
UIDropDownMenu_SetSelectedID = function(menu, id) menu.selectedID = id end
UIDropDownMenu_Initialize = function(menu, init) menu.init = init end
UIDropDownMenu_CreateInfo = function() return {} end
local rows
function UIDropDownMenu_AddButton(info)
    -- The menu can write its resolved check state back to the supplied table.
    local id = #rows + 1
    if rows.selectedID == id then info.checked = true end
    rows[id] = { value = info.value, checked = info.checked, func = info.func,
        arg1 = info.arg1, GetText = function() return info.text end, GetID = function() return id end }
end

dofile("ui/EqManagerEventDialog.lua")
local dialog = EqManagerEventDialog
dialog:Init()
dialog.creatingAction = false
dialog:ShowDialog()
dialog.picker:Show()
searchBox:OnEscapePressed()
assert(dialog:IsVisible() and not dialog.picker:IsVisible(), "Escape in zone search closes the picker")
dialog.picker:Show()
for _, name in ipairs(UISpecialFrames) do _G[name]:Hide() end
assert(not dialog:IsVisible() and not dialog.picker:IsVisible(), "Escape closes the event dialog and picker")
equal(#data.db.Events, 0, "Escape cancels the event")
local function check(menu, expected, choose)
    rows = { selectedID = rawget(menu, "selectedID") }
    menu:init()
    local selected, choice
    for _, row in ipairs(rows) do
        local checked = row.checked
        if type(checked) == "function" then checked = checked() end
        if checked then
            assert(not selected, "Multiple options checked")
            selected = row.value
        end
        if row.value == choose then choice = row end
    end
    equal(selected, expected, "Checked option")
    if choose then choice:func(choice.arg1) end
end

dialog:ShowDialog()
check(dialog.typeDropdown, nil, "BIOME_LEAVE")
check(dialog.typeDropdown, "BIOME_LEAVE", "MOUNT")
check(dialog.typeDropdown, "MOUNT")
dialog.applyBtn:OnClick()
equal(data.db.Events[1].type, "MOUNT", "Saved trigger")
dialog:ShowDialog()
check(dialog.typeDropdown, nil, "DISMOUNT")
check(dialog.typeDropdown, "DISMOUNT")
dialog.applyBtn:OnClick()
equal(data.db.Events[2].type, "DISMOUNT", "Second trigger")

-- Specializations and biomes share a widget but never a selection.
local subtype, target = dialog.subTypeDropdown, dialog.targetDropdown
dialog:ShowDialog()
check(dialog.typeDropdown, nil, "SPEC_CHANGED")
check(subtype, nil, "1")
check(subtype, "1", "2")
check(subtype, "2")
check(dialog.typeDropdown, "SPEC_CHANGED", "BIOME_ENTER")
check(subtype, nil, "Desert")
check(subtype, "Desert")
dialog.applyBtn:OnClick()
equal(data.db.Events[3].subType, "Desert", "Saved biome")

UnitClass = function() return "Test", "TEST" end
EqManager.CLASS_STANCES.TEST = { { name = "First", id = 1 } }
GetNumShapeshiftForms = function() return 2 end
GetShapeshiftFormInfo = function(i) return 1, "Form " .. i, false, true, i end
function EqManager:GetFormIDFromStanceInfo(name, texture, spellID) return spellID end
assert(data:AddEvent("SHAPESHIFT"))
data.db.CurrentEventIndex = 4
dialog.creatingAction = true
dialog:ShowDialog()
check(subtype, "ANY", "1")
check(subtype, "1", "2")
check(subtype, "2", "CUSTOM")
dialog.subTypeBox:SetText("88")
check(subtype, "CUSTOM")
dialog.subTypeBox:OnEscapePressed()
assert(not dialog:IsVisible() and #data.db.Events[4].actions == 0, "Escape cancels the custom form")
dialog:ShowDialog()
check(subtype, "ANY", "CUSTOM")
dialog.subTypeBox:SetText("88")
check(target, nil, "[-] Travel")
sets = { "Combat", "Travel" }
check(target, "[-] Travel")
dialog.applyBtn:OnClick()
equal(data.db.Events[4].actions[1].stance, "88", "Saved custom form")
dialog:ShowDialog(1)
check(subtype, "CUSTOM", "ANY")
check(target, "[-] Travel", "Combat")
dialog.applyBtn:OnClick()
equal(data.db.Events[4].actions[1].setName, "Combat", "Edited target")
equal(data.db.Events[4].actions[1].stance, "ANY", "Edited form")
dialog:ShowDialog()
check(target, nil)
check(subtype, "ANY")

-- Menu defaults and live selections must agree with the settings.
dofile("ui/EqManagerUI.lua")
local ui = EqManagerUI
sets = {}
EqManager.Bags = { GetInventoryMap = noop, SetDimmingMode = function(_, mode)
    EqManager.Options.BagDimmingMode = mode
end }
EqManager.PaperDoll = { HideSlotStateBoxes = noop }
ui.currentMode, ui.setEntries = "SETS", {}
for _, key in ipairs({ "frame", "content", "cbInfoPartial", "cbKeepOnBaseSwap", "cbAutoDetect",
    "setHeader", "upBtn", "downBtn", "updateDropdown", "dimmingDropdown", "cbShowTooltips", "setSettingsFrame" }) do
    ui[key] = CreateFrame()
    ui[key].text = CreateFrame()
end
ui.frame:Show()
ui:RefreshSetsList()
check(ui.updateDropdown, "CHARACTER", "ALWAYS")
check(ui.updateDropdown, "ALWAYS")
check(ui.dimmingDropdown, "DISABLED", "NON_SET")
check(ui.dimmingDropdown, "NON_SET")

-- Clicking a summary should reopen that action with its filters intact.
GameTooltip = CreateFrame()
ui.actScrollFrame, ui.actContent, ui.emptyActions = CreateFrame(), CreateFrame(), CreateFrame()
ui.actionEntries = {}
sets = { "Combat", "Travel" }
assert(data:SaveEventAction(4, nil, {
    setName = "[-] Travel", mount = "MOUNTED", biomes = { Desert = true, Snowy = true },
}))
ui:RefreshEventActionsList()
local entry = ui.actionEntries[2]
equal(entry.target, "Unequip Travel", "Partial action label")
equal(entry.summary, "Desert or Snowy  •  Mounted", "Condition summary")
entry:OnClick()
check(target, "[-] Travel", "Travel")
dialog.applyBtn:OnClick()
local saved = data.db.Events[4].actions[2]
equal(saved.setName, "Travel", "Edited second action")
equal(saved.mount, "MOUNTED", "Preserved mount filter")
assert(saved.biomes.Desert and saved.biomes.Snowy)

-- The Active While editor is separate from the event/action popup.
local travel = { isPartial = true, activeWhile = { enabled = true, mount = "MOUNTED" } }
function data:GetSet(name) if name == "Travel" then return travel end end
dialog:ShowRuleDialog("Travel")
local ruleFrame = dialog.ruleFrame
assert(ruleFrame:IsVisible())
ruleFrame.conditions.mount:Select("UNMOUNTED")
for _, name in ipairs(UISpecialFrames) do _G[name]:Hide() end
assert(not ruleFrame:IsVisible(), "Escape closes Active While")
equal(travel.activeWhile.mount, "MOUNTED", "Escape discards the draft")
dialog:ShowRuleDialog("Travel")
equal(ruleFrame.conditions.draft.mount, "MOUNTED", "Reopening loads the saved rule")

GetRealZoneText = function() return "Durotar" end
dialog.creatingAction = false
dialog:ShowDialog()
check(dialog.typeDropdown, nil, "ZONE_LEAVE")
assert(dialog.zonePickerBtn:IsVisible(), "Leave Zone uses the zone picker")
dialog.params.selectedSubType = "Durotar"
dialog.applyBtn:OnClick()
local exit = data.db.Events[5]
equal(exit.type, "ZONE_LEAVE", "Saved Leave Zone trigger")
equal(dialog:GetEventLabel(exit), "Leave Zone  •  Durotar", "Exit label includes the selected zone")

GetRealZoneText = function() return "Durotar" end
C_Map = { GetMapChildrenInfo = function(id)
    if id == 947 then return {{ mapType = 3, name = "Orgrimmar" }} end
end }
ruleFrame.zoneButton:OnClick()
searchBox:SetText("ORG")
searchBox:OnTextChanged()
local function ChooseZone(name)
    for _, widget in ipairs(zoneRows) do
        if widget.zoneName == name and widget:IsVisible() then widget:OnClick() return end
    end
    error("Zone missing from picker: " .. name)
end
ChooseZone("Orgrimmar")
assert(dialog.picker:IsVisible(), "the picker stays open for multiple selections")
searchBox:SetText("dur")
searchBox:OnTextChanged()
ChooseZone("Durotar")
assert(ruleFrame.conditions.draft.zones.Orgrimmar and ruleFrame.conditions.draft.zones.Durotar)
assert(not travel.activeWhile.zones, "a draft does not change the saved selection")
ruleFrame.conditions.mount:Select("ANY")
ui.frame:Hide()
ruleFrame.saveBtn:OnClick()
assert(not dialog.picker:IsVisible() and travel.activeWhile.enabled)
equal(dialog:FormatRuleSummary(travel.activeWhile), "Durotar or Orgrimmar", "a zone-only rule can be saved")
dialog:ShowRuleDialog("Travel")
assert(ruleFrame.conditions.draft.zones.Orgrimmar)

for _, popup in ipairs({ dialog, dialog.picker, ruleFrame }) do
    equal(popup.strata, "MEDIUM", "Popup shares normal window layer")
    assert(popup.topLevel and popup.mouse and popup.movable and popup.clamped)
    equal(popup.dragButton, "LeftButton", "Drag with left mouse button")
    popup:Show()
    popup:OnDragStart()
    assert(popup.moving)
    popup:OnDragStop()
    assert(not popup.moving)
    popup:OnDragStart()
    popup:Hide()
    assert(not popup.moving, "Closing mid-drag stops movement")
end

data.GetSet = getStoredSet
data.db.Sets, data.db.CurrentSet = { Travel = travel }, "Travel"
EqManager.Bags.RefreshCache = noop
EqManager.PaperDoll.UpdateHighlights = noop
local renamePopup, renameTarget
StaticPopupDialogs = {}
StaticPopup_Show = function(key, _, _, target)
    renamePopup, renameTarget = StaticPopupDialogs[key], target
end
ui:PromptRenameSet()
local popup = { editBox = CreateFrame() }
renamePopup.OnShow(popup, renameTarget)
equal(popup.editBox:GetText(), "Travel", "rename prompt starts with the selected name")
popup.editBox:SetText("Travel Gear")
renamePopup.OnAccept(popup, renameTarget)
equal(data.db.CurrentSet, "Travel Gear", "accepting the prompt renames the set")
equal(data:GetSet("Travel Gear"), travel, "renaming preserves the setup")
