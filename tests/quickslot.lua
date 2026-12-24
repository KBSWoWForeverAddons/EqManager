local equal = dofile("tests/helpers.lua")
dofile("ui/EqManagerQuickslot.lua")

local ring, trinket, shield, unknown = "item:101", "item:102", "item:103", "item:104"
local bag = { ring, trinket, shield, unknown }
local locations = { [ring] = "INVTYPE_FINGER", [trinket] = "INVTYPE_TRINKET", [shield] = "INVTYPE_SHIELD" }
C_Container = {
    GetContainerNumSlots = function(id) return id == 0 and #bag or 0 end,
    GetContainerItemLink = function(id, slot) return id == 0 and bag[slot] or nil end,
}
local combat, equips = false, {}
InCombatLockdown = function() return combat end
C_Item = {
    GetItemInfo = function(item)
        if locations[item] then
            return "Test Item", item, 2, nil, nil, nil, nil, nil, locations[item], 123
        end
    end,
    EquipItemByName = function(item, slot)
        equips[#equips + 1] = { item = item, slot = slot }
    end,
}

local quickslot = EqManager.Quickslot
quickslot:Init()
equal(table.concat(quickslot:GetItemsForSlot(11), ","), ring, "first ring slot shows only rings")
equal(table.concat(quickslot:GetItemsForSlot(12), ","), ring, "second ring slot also shows rings")
equal(table.concat(quickslot:GetItemsForSlot(14), ","), trinket, "second trinket slot shows trinkets")
equal(table.concat(quickslot:GetItemsForSlot(17), ","), shield, "shield appears in the off-hand picker")
equal(#quickslot:GetItemsForSlot(1), 0, "unrelated and uncached items are excluded")

local button = CreateFrame()
quickslot:SetupButton(button, ring, 12)
combat = true
button:OnClick()
equal(#equips, 0, "a button prepared before combat still blocks the click in combat")
combat = false
button:OnClick()
equal(#equips, 1, "out-of-combat click equips once")
equal(equips[1].item, ring, "button sends the chosen item")
equal(equips[1].slot, 12, "button targets the chosen ring slot")
