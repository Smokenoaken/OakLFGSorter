local _, addonTable = ...

local DELVE_CATEGORY_ID = 121

-- The expansion's delves, from Blizzard's group finder.
function addonTable.GetSeasonDelveLabels()
    local labels, seen = {}, {}
    local activities = C_LFGList.GetAvailableActivities(DELVE_CATEGORY_ID, nil, Enum.LFGListFilter.CurrentExpansion)
    if not activities or #activities == 0 then
        activities = C_LFGList.GetAvailableActivities(DELVE_CATEGORY_ID) or {}
    end
    for _, activityID in ipairs(activities) do
        local info = C_LFGList.GetActivityInfoTable(activityID)
        local label = info and strtrim((info.fullName:gsub("%s*%b()", ""))) or ""
        if label ~= "" and not seen[label] then
            seen[label] = true
            labels[#labels + 1] = label
        end
    end
    table.sort(labels)
    return labels
end

-- Midnight's delve zones, plus any other zone on the world map that has delves.
-- The map is checked once, because it asks the game about each zone.
local COSMIC_MAP_ID = 946
local delveZoneMapIDs = { 2393, 2395, 2405, 2413, 2424, 2437, 2443, 2512 }
local worldMapChecked = false

local function GetDelveZoneMapIDs()
    if not worldMapChecked then
        worldMapChecked = true
        local known = tInvert(delveZoneMapIDs)
        for _, map in ipairs(C_Map.GetMapChildrenInfo(COSMIC_MAP_ID, Enum.UIMapType.Zone, true) or {}) do
            if not known[map.mapID] and #(C_AreaPoiInfo.GetDelvesForMap(map.mapID) or {}) > 0 then
                delveZoneMapIDs[#delveZoneMapIDs + 1] = map.mapID
            end
        end
    end
    return delveZoneMapIDs
end

local function NormalizeDelveLabel(label)
    return addonTable.GetPendingNativeActivityKey(label)
end

local bountifulDelves = {}
local bountifulDelvesChecked = false

function addonTable.RefreshCurrentBountifulDelves()
    bountifulDelvesChecked = true
    local lookup = bountifulDelves
    local nextLookup = {}

    if not (C_AreaPoiInfo and C_AreaPoiInfo.GetDelvesForMap and C_AreaPoiInfo.GetAreaPOIInfo) then
        return false
    end

    for _, mapID in ipairs(GetDelveZoneMapIDs()) do
        local delvePoiIDs = C_AreaPoiInfo.GetDelvesForMap(mapID)
        if type(delvePoiIDs) == "table" then
            for _, poiID in ipairs(delvePoiIDs) do
                local poiInfo = C_AreaPoiInfo.GetAreaPOIInfo(mapID, poiID)
                if poiInfo and poiInfo.atlasName == "delves-bountiful" and poiInfo.name then
                    local normalized = NormalizeDelveLabel(poiInfo.name)
                    if normalized ~= "" then
                        nextLookup[normalized] = true
                    end
                end
            end
        end
    end

    local changed = false
    for key in pairs(lookup) do
        if not nextLookup[key] then
            changed = true
            break
        end
    end
    if not changed then
        for key in pairs(nextLookup) do
            if not lookup[key] then
                changed = true
                break
            end
        end
    end

    if changed then
        wipe(lookup)
        for key in pairs(nextLookup) do
            lookup[key] = true
        end
    end

    return changed
end

function addonTable.IsCurrentBountifulDelve(label)
    local normalized = NormalizeDelveLabel(label)
    if normalized == "" then
        return false
    end

    if not bountifulDelvesChecked then
        addonTable.RefreshCurrentBountifulDelves()
    end

    return bountifulDelves[normalized] == true
end

function addonTable.HasBountifulDelves()
    if not bountifulDelvesChecked then
        addonTable.RefreshCurrentBountifulDelves()
    end
    return next(bountifulDelves) ~= nil
end
