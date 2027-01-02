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

-- The season's dungeons, from the Mythic+ map list. That list can be empty right
-- after login, so Blizzard's own group finder list stands in for it.
function addonTable.GetLocalizedSeasonDungeonLabels()
    local labels = {}
    local seen = {}
    local getRaidFilterLabel = addonTable.GetSearchRaidFilterLabel
    local normalizeScoreTargetLabel = addonTable.NormalizeSearchScoreTargetLabel

    local function Add(name)
        local cleanName = getRaidFilterLabel({ fullName = name })
        local key = normalizeScoreTargetLabel(cleanName)
        if key ~= "" and not seen[key] then
            seen[key] = true
            labels[#labels + 1] = cleanName
        end
    end

    for _, mapID in ipairs(C_ChallengeMode.GetMapTable() or {}) do
        Add(C_ChallengeMode.GetMapUIInfo(mapID))
    end

    if #labels == 0 then
        local seasonFilter = bit.bor(Enum.LFGListFilter.CurrentSeason, Enum.LFGListFilter.PvE)
        for _, groupID in ipairs(C_LFGList.GetAvailableActivityGroups(GROUP_FINDER_CATEGORY_ID_DUNGEONS, seasonFilter) or {}) do
            Add(C_LFGList.GetActivityGroupInfo(groupID))
        end
    end

    return labels
end
