local _, addonTable = ...
local L = addonTable.L

function addonTable.GetPendingNativeActivityKey(label)
    local text = strlower(tostring(label or ""))
    text = text:gsub("%s*%b()", "")
    text = text:gsub("[%(%)%[%]%-_:;,%.%!%?]", " ")
    text = text:gsub("%s+", " ")
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    return text
end

function addonTable.GetSearchDifficultyOptions(mode)
    local config = addonTable.SearchConfig or {}
    local optionsByMode = config.DifficultyOptionsByMode or {}
    return optionsByMode[mode] or {}
end

function addonTable.GetSearchQueryLabel(mode)
    if mode == "mythic_plus" then
        return L["Examples: 12-13, <10, 12 pit"], ""
    elseif mode == "dungeon" then
        return L["Examples: 10-11, <10, <12"], ""
    elseif mode == "delve" then
        return L["Examples: tier 8, bountiful, healer"], ""
    elseif mode == "generic" then
        return L["Examples: chill, farm, quest, weekly"], ""
    end

    return "", ""
end

function addonTable.GetNeedsMyClassLabel()
    local _, classToken = UnitClass("player")
    local pluralLabel = ({
        DEATHKNIGHT = L["No DKs"],
        DEMONHUNTER = L["No DHs"],
        DRUID = L["No Druids"],
        EVOKER = L["No Evokers"],
        HUNTER = L["No Hunters"],
        MAGE = L["No Mages"],
        MONK = L["No Monks"],
        PALADIN = L["No Pallies"],
        PRIEST = L["No Priests"],
        ROGUE = L["No Rogues"],
        SHAMAN = L["No Shammies"],
        WARLOCK = L["No Locks"],
        WARRIOR = L["No Warriors"],
    })[classToken or ""]
    if pluralLabel and pluralLabel ~= "" then
        return pluralLabel
    end

    return L["No [class]"]
end

function addonTable.GetLocalizedSeasonDungeonLabels()
    local config = addonTable.SearchConfig or {}
    local currentLocale = GetLocale and GetLocale() or "enUS"
    local localizedDefaults = config.LocalizedSeasonDungeons and config.LocalizedSeasonDungeons[currentLocale]
    local fallbackDefaults = config.DefaultSeasonDungeons or {}

    if not (C_ChallengeMode and C_ChallengeMode.GetMapTable and C_ChallengeMode.GetMapUIInfo) then
        return localizedDefaults or fallbackDefaults
    end

    local labels = {}
    local seen = {}
    local mapIDs = C_ChallengeMode.GetMapTable()
    if type(mapIDs) ~= "table" then
        return localizedDefaults or fallbackDefaults
    end

    local getRaidFilterLabel = addonTable.GetSearchRaidFilterLabel
    local normalizeScoreTargetLabel = addonTable.NormalizeSearchScoreTargetLabel

    for _, mapID in ipairs(mapIDs) do
        local name = C_ChallengeMode.GetMapUIInfo(mapID)
        local cleanName = getRaidFilterLabel and getRaidFilterLabel({ fullName = name }) or tostring(name or "")
        local key = normalizeScoreTargetLabel and normalizeScoreTargetLabel(cleanName) or strlower(cleanName)
        if cleanName ~= "" and key ~= "" and not seen[key] then
            seen[key] = true
            table.insert(labels, cleanName)
        end
    end

    if #labels > 0 then
        return labels
    end

    return localizedDefaults or fallbackDefaults
end
