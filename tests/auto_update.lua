local equal = dofile("tests/helpers.lua")
dofile("core/EqManagerData.lua")
dofile("core/EqManagerBags.lua")
dofile("core/EqManagerEngine.lua")

local equipped, characterVisible, setsVisible = {}, false, false
GetInventoryItemLink = function(_, slot) return equipped[slot] end
GetTime = function() return 100 end
C_Timer = { After = function() end }
PaperDollFrame = { IsVisible = function() return characterVisible end }
EqManager.UI = {
    frame = { IsVisible = function() return setsVisible end },
    RefreshSetsList = function() end,
}
GetItemInfoInstant = function(link)
    return nil, nil, nil, link == "item:300" and "INVTYPE_2HWEAPON" or "INVTYPE_WEAPON"
end

local data, engine = EqManager.Data, EqManager.Engine
data:Init()
EqManager.Bags:Init()
engine:Init()
data:SaveSet("Base", { [1] = "item:100", [11] = "item:110", [17] = "item:170" })
data:SaveSet("First", { [11] = "item:111" }, { isPartial = true })
data:SaveSet("Recent", { [11] = "item:112", [16] = "item:300" }, { isPartial = true })
data:AddActivePartialSet("First")
data:AddActivePartialSet("Recent")
data.db.BaseFullSet = "Base"
data.db.CurrentSet = "Recent"

local function equipmentChanged(slot)
    EqManager:OnEvent("PLAYER_EQUIPMENT_CHANGED", slot, equipped[slot] ~= nil)
end

equipped[1] = "item:101"
equipmentChanged(1)
equal(data:GetSet("Base").slots[1], "item:100", "hidden character panel blocks default auto-save")
characterVisible = true
equipmentChanged(1)
equal(data:GetSet("Base").slots[1], "item:101", "uncovered slot is saved to the base set")

EqManager.Options.AutoUpdateCondition = "SETS"
equipped[11] = "item:113"
equipmentChanged(11)
equal(data:GetSet("Recent").slots[11], "item:112", "sets-only auto-save requires the sets panel")
setsVisible = true
equipmentChanged(11)
equal(data:GetSet("Recent").slots[11], "item:113", "most recent active partial owns the overlapping slot")
equal(data:GetSet("First").slots[11], "item:111", "earlier partial keeps its saved ring")
equal(data:GetSet("Base").slots[11], "item:110", "base set keeps its saved ring")

EqManager.Options.AutoUpdateCondition = "DISABLED"
equipped[11] = "item:114"
equipmentChanged(11)
equal(data:GetSet("Recent").slots[11], "item:113", "disabled auto-save blocks updates with both panels open")

EqManager.Options.AutoUpdateCondition = "ALWAYS"
setsVisible, characterVisible = false, false
equipped[16] = "item:300"
equipmentChanged(17)
equal(data:GetSet("Base").slots[17], "item:170", "two-handed partial does not erase the base off-hand")
equipped[16] = "item:160"
equipmentChanged(17)
equal(data:GetSet("Base").slots[17], "EMPTY", "ordinary removal saves an empty base slot")

EqManager.Options.AutoUpdateCondition = "DISABLED"
data:SaveSet("Detected", { [12] = "item:120", [13] = "item:130" }, {
    isPartial = true, autoDetect = true,
})
equipped[12] = "item:120"
equipmentChanged(12)
equal(#data:GetActivePartialSets(), 2, "incomplete partial is not automatically activated")
equipped[13] = "item:130"
equipmentChanged(13)
equal(data:GetActivePartialSets()[3], "Detected", "all matching slots activate the partial")
equipped[13] = nil
equipmentChanged(13)
equal(data:GetActivePartialSets()[3], "Detected", "detected partial stays active with a matching slot left")
equipped[12] = nil
equipmentChanged(12)
equal(#data:GetActivePartialSets(), 2, "losing the final matching slot deactivates the partial")

local deferred = {}
C_Timer.After = function(_, callback) deferred[#deferred + 1] = callback end
EqManager.Options.AutoUpdateCondition = "ALWAYS"
engine.lastInternalSwapTime = GetTime()
equipped[1] = "item:102"
equipmentChanged(1)
equipped[1] = "item:103"
equipmentChanged(1)
equal(#deferred, 1, "equipment events following an internal swap share one deferred check")
equal(data:GetSet("Base").slots[1], "item:101", "intermediate equipment changes are not saved immediately")
deferred[1]()
equal(data:GetSet("Base").slots[1], "item:103", "deferred check saves the final equipped item")
