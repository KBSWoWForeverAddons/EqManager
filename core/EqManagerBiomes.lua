local Biomes = {}
EqManager.Biomes = Biomes

-- AreaGroupMember and AreaTable, WoW Forever build 1.60.1.71309.
-- https://github.com/RGXMods/RGXTerrainTypeDisplay/blob/main/data/areas.lua
-- These are AreaTable IDs, which C_Map.GetAreaInfo resolves in the client's locale.
local areaIDsByBiome = {
    ["Forest and Grassland"] = {
        1, 8, 10, 11, 12, 15, 16, 28, 33, 35, 38, 40,
        44, 45, 47, 85, 130, 139, 141, 148, 209, 215, 267, 331,
        357, 361, 406, 489, 490, 493, 616, 618, 1519, 1657, 1977, 2557,
        2597, 3277, 3358, 16554, 16591, 16593, 16597, 16603, 16606, 16638, 16651, 16667,
        16732, 16756, 16842, 16870, 17065, 17183, 17185, 17188,
    },
    ["Marsh and Swamp"] = {
        8, 11, 15, 148, 357, 490, 718, 1477, 2100, 16550, 16591, 16667,
        16732, 16805, 17183, 17185, 17187, 17188,
    },
    ["Wasteland"] = {
        3, 4, 14, 17, 28, 40, 41, 46, 51, 85, 130, 139,
        361, 405, 440, 491, 722, 1176, 1377, 1497, 1637, 2017, 16611, 16651,
        17181, 17182,
    },
    ["Desert"] = {
        3, 4, 14, 17, 400, 405, 440, 1176, 1337, 1377, 1637, 3428,
        3429, 3478, 16017, 16076, 16115,
    },
    ["Snowy"] = {
        1, 36, 618, 2597, 16587, 17179, 17184, 17186,
    },
    ["Mountainous"] = {
        1, 3, 16, 17, 25, 33, 36, 38, 41, 44, 45, 46,
        47, 51, 215, 267, 400, 406, 616, 618, 1638, 2597, 3358, 16554,
        16593, 16597, 16842, 16870,
    },
    ["Haunted"] = {
        8, 10, 28, 41, 85, 130, 139, 209, 361, 722, 796, 1176,
        1477, 1497, 1977, 2017, 2057, 2100, 2557, 3456, 16394, 16550, 16590, 16611,
        16651, 16756, 16805, 16919, 17065, 17180, 17191,
    },
    ["Cavernous or Underground"] = {
        717, 718, 721, 1337, 1497, 1537, 1581, 1583, 1584, 2100, 2159, 2437,
        2677, 2717, 16554, 16620, 16805, 16871, 16919, 17179, 17180, 17181, 17182, 17184,
        17186,
    },
    ["Stronghold or City"] = {
        25, 35, 209, 491, 717, 719, 721, 722, 796, 976, 1176, 1337,
        1477, 1497, 1519, 1537, 1581, 1583, 1584, 1637, 1638, 1657, 1977, 2017,
        2057, 2255, 2557, 2677, 3277, 3428, 3429, 3456, 3478, 16076, 16394, 16544,
        16550, 16554, 16558, 16560, 16603, 16611, 16620, 16638, 16756, 16842, 16919, 17065,
        17181, 17182, 17184, 17191,
    },
    ["Volcanic"] = {
        25, 46, 51, 1537, 1583, 1584, 2159, 2677, 2717,
    },
}

Biomes.Names = {}
for name in pairs(areaIDsByBiome) do
    table.insert(Biomes.Names, name)
end
table.sort(Biomes.Names)

function Biomes:IsAvailable()
    if WOW_PROJECT_CAMELOT and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT then
        return true
    end
    local version = GetBuildInfo and GetBuildInfo()
    return version and version:match("^1%.60%.") ~= nil
end

local biomesByPlace
local function GetBiomesByPlace()
    if biomesByPlace then return biomesByPlace end

    local biomesByAreaID = {}
    for biome, areaIDs in pairs(areaIDsByBiome) do
        for _, areaID in ipairs(areaIDs) do
            biomesByAreaID[areaID] = biomesByAreaID[areaID] or {}
            biomesByAreaID[areaID][biome] = true
        end
    end

    biomesByPlace = {}
    local areaIDByPlace = {}
    for areaID, biomes in pairs(biomesByAreaID) do
        local name = C_Map.GetAreaInfo(areaID)
        -- Prefer the original area when multiple AreaTable entries share its name.
        if name and name ~= "" and (not areaIDByPlace[name] or areaID < areaIDByPlace[name]) then
            areaIDByPlace[name] = areaID
            biomesByPlace[name] = biomes
        end
    end

    return biomesByPlace
end

local noBiomes = {}

function Biomes:GetCurrent(zone, subZone)
    if not self:IsAvailable() or not (C_Map and C_Map.GetAreaInfo) then return end

    local places = GetBiomesByPlace()
    local subZoneBiomes = places[subZone]
    if subZoneBiomes then return subZoneBiomes end

    local instance, instanceType = GetInstanceInfo()
    if instance and instance ~= "" and instanceType and instanceType ~= "none" then
        return places[instance] or places[zone] or noBiomes
    end

    -- An empty zone during loading is not evidence that the player left a biome.
    if zone and zone ~= "" then
        return places[zone] or noBiomes
    end
end
