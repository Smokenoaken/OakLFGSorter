local _, addonTable = ...
local L = addonTable.L

local OAK_LFG = addonTable.OAK_LFG
if not OAK_LFG then
    return
end

-- Dungeon Finder, Raid Finder and PvP queues in one Oak side panel.
--
-- Dungeon and raid queues are joined directly from the player's click. The game only
-- accepts battleground and rated joins from its own code, so for those a secure button
-- is laid over Oak's button while the mouse is on it, and the player's press is passed
-- to Blizzard's own hidden buttons. That cannot be set up in combat.

local PADDING = addonTable.SIDE_PANEL_PADDING
local CONTENT_WIDTH = 246
local PANEL_WIDTH = CONTENT_WIDTH + PADDING * 2
local PANEL_HEIGHT = 500
local HALF_WIDTH = (CONTENT_WIDTH - 6) / 2
local ROW_HEIGHT = 24
-- For a name that needs a second line.
local TALL_ROW_HEIGHT = 36
-- Added for the line with progress and rewards under the name.
local DETAILS_HEIGHT = 18
local PART_GAP = 8
local JOIN_WIDTH = 54
local SELECT_ALL_WIDTH = 78
local ENLISTMENT_BONUS_SPELL = BATTLEGROUND_ENLISTMENT_BONUS
local ROLES = { "TANK", "HEALER", "DAMAGER" }
local MAX_ROLE_SHORTAGE = 3

local LFD, RF = LE_LFG_CATEGORY_LFD, LE_LFG_CATEGORY_RF
local QUEUED_MODES = { queued = true, suspended = true, rolecheck = true }

local panel
local Refresh
local activeTab = "dungeon"
-- What is picked on each tab. Dungeons can hold several of one kind. Raid wings are
-- joined one at a time from their own button, so nothing is picked there.
local picked = { dungeon = {}, pvp = {} }
local pickedDungeonKind
local openHeaders = {}
local pvpNote
local isLoadingPvp

-- Passing a click to Blizzard's buttons -------------------------------------

local relay
local relayTargets = {}
local RELAY_STEPS = 3

local function HideRelay()
    if relay and relay.control and not InCombatLockdown() then
        relay:Hide()
        relay:ClearAllPoints()
        relay.control = nil
    end
end

local function CreateRelay()
    relay = CreateFrame("Button", "OakLFGSorterRelay", UIParent, "SecureActionButtonTemplate")
    relay:Hide()
    relay:SetFrameStrata("FULLSCREEN_DIALOG")
    relay:RegisterForClicks("LeftButtonUp")
    relay:SetAttribute("useOnKeyDown", false)
    relay:SetAttribute("type", "macro")
    relay.steps = {}
    for index = 1, RELAY_STEPS do
        local step = CreateFrame("Button", "OakLFGSorterRelayStep" .. index, UIParent, "SecureActionButtonTemplate")
        step:RegisterForClicks("AnyUp")
        step:SetAttribute("useOnKeyDown", false)
        step:SetAttribute("type", "click")
        relay.steps[index] = step
    end

    relay:SetScript("OnEnter", function(self)
        local onEnter = self.control and self.control:GetScript("OnEnter")
        if onEnter then
            onEnter(self.control)
        end
    end)
    relay:SetScript("OnLeave", function(self)
        local onLeave = self.control and self.control:GetScript("OnLeave")
        if onLeave then
            onLeave(self.control)
        end
        HideRelay()
    end)
    relay:SetScript("PostClick", function(self)
        local entry = self.control and relayTargets[self.control]
        HideRelay()
        if entry then
            entry.after()
        end
    end)
    relay:RegisterEvent("PLAYER_REGEN_DISABLED")
    relay:SetScript("OnEvent", HideRelay)
end

-- Placed by screen position: anchoring to an Oak frame would make that frame protected.
local function PlaceRelay(control)
    if InCombatLockdown() or (relay and relay.control == control) then
        return
    end
    local targets = relayTargets[control].getTargets()
    if not targets then
        return
    end
    if not relay then
        CreateRelay()
    end

    local lines = {}
    for index, target in ipairs(targets) do
        relay.steps[index]:SetAttribute("clickbutton", target)
        lines[index] = "/click " .. relay.steps[index]:GetName()
    end
    relay:SetAttribute("macrotext", table.concat(lines, "\n"))

    local scale = control:GetEffectiveScale() / UIParent:GetEffectiveScale()
    relay:ClearAllPoints()
    relay:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", control:GetLeft() * scale, control:GetBottom() * scale)
    relay:SetSize(control:GetWidth() * scale, control:GetHeight() * scale)
    relay.control = control
    relay:Show()
end

-- getTargets returns Blizzard's buttons to press, or nil while a plain click is enough.
local function RegisterRelay(control, getTargets, after)
    relayTargets[control] = { getTargets = getTargets, after = after }
    control:HookScript("OnEnter", PlaceRelay)
end

-- Loading Blizzard's PvP page from addon code would break its Join buttons, so the
-- player's press on Oak's PvP button opens it once and closes it again.
local function GetPvpLoadTargets()
    if not PVPUIFrame and PVEFrameTab2 and PVEFrame.CloseButton then
        return { PVEFrameTab2, PVEFrame.CloseButton }
    end
end

-- Shared checks -------------------------------------------------------------

local function IsQueued(mode)
    return QUEUED_MODES[mode] == true
end

local function GetSharedBlock()
    if C_LobbyMatchmakerInfo and C_LobbyMatchmakerInfo.IsInQueue() then
        return WOW_LABS_CANNOT_ENTER_NON_PLUNDER_QUEUE
    elseif C_LFGList.HasActiveEntryInfo() then
        return CANNOT_DO_THIS_WHILE_LFGLIST_LISTED
    end
end

local function GetRoles()
    if activeTab == "pvp" then
        return GetPVPRoles()
    end
    local _, tank, healer, damager = GetLFGRoles()
    return tank, healer, damager
end

local function ToggleRole(index)
    local roles = { GetRoles() }
    roles[index] = not roles[index]
    if activeTab == "pvp" then
        SetPVPRoles(roles[1], roles[2], roles[3])
    else
        local leader = GetLFGRoles()
        SetLFGRoles(leader, roles[1], roles[2], roles[3])
    end
end

local function GetQueueBlock(ids, usesRandomCooldown)
    local shared = GetSharedBlock()
    if shared then
        return shared
    end
    if not LFD_IsEmpowered() then
        return ERR_NOT_LEADER
    end
    if #ids == 0 then
        return L["Choose what to queue for."]
    end
    local tank, healer, damager = GetRoles()
    if not (tank or healer or damager) then
        return INSTANCE_ROLE_WARNING_TITLE
    end
    local deserter = GetLFGDeserterExpiration()
    if deserter and deserter > GetTime() then
        return LFG_DESERTER_YOU .. " " .. SecondsToTime(math.ceil(deserter - GetTime()))
    end
    local cooldown = usesRandomCooldown and GetLFGRandomCooldownExpiration()
    if cooldown and cooldown > GetTime() then
        return LFG_RANDOM_COOLDOWN_YOU .. " " .. SecondsToTime(math.ceil(cooldown - GetTime()))
    end
    if C_PartyInfo.IsCrossFactionParty() then
        local message = LFG_TryGetCrossFactionQueueFailureMessage(ids)
        if message then
            return message
        end
    end
    local members = math.max(GetNumGroupMembers(), 1)
    for _, id in ipairs(ids) do
        local minPlayers = select(17, GetLFGDungeonInfo(id))
        if minPlayers and minPlayers ~= members then
            return ERR_LFG_MEMBERS_REQUIRED:format(minPlayers)
        end
        local tankLocked, healerLocked, damagerLocked = GetLFDRoleRestrictions(id)
        if not (tank and not tankLocked or healer and not healerLocked or damager and not damagerLocked) then
            return INSTANCE_ROLE_WARNING_TITLE
        end
    end
end

local function GetPickedDungeons()
    local ids = {}
    for id in pairs(picked.dungeon) do
        table.insert(ids, id)
    end
    table.sort(ids)
    return ids
end

-- Rewards -------------------------------------------------------------------

-- Each reward is added twice: as a part for the row, and in words for the row's tooltip.
-- A part's ShowTooltip fills in the game's own tooltip for that reward.
local function AddPart(parts, text, ShowTooltip)
    table.insert(parts, { text = text, ShowTooltip = ShowTooltip })
end

local function AddItemReward(parts, lines, ShowTooltip, name, texture, count, rewardType, rewardID, quality)
    if rewardType == "currency" and C_CurrencyInfo.IsCurrencyContainer(rewardID, count) then
        name, texture, count, quality = CurrencyContainerUtil.GetCurrencyContainerInfo(rewardID, count, name, texture, quality)
    end
    local hasCount = count and count > 1
    AddPart(parts, ("|T%s:16:16|t%s"):format(texture or QUESTION_MARK_ICON, hasCount and BreakUpLargeNumbers(count) or ""), ShowTooltip)
    local color = ITEM_QUALITY_COLORS[quality or 1]
    table.insert(lines, ("%s%s|r%s"):format(color and color.hex or "|cffffffff", name or "", hasCount and " x" .. BreakUpLargeNumbers(count) or ""))
end

local function AddMoneyAndXP(parts, lines, money, xp)
    if money and money > 0 then
        -- Copper and silver only take up space once there is gold.
        AddPart(parts, GetMoneyString(money >= COPPER_PER_GOLD and money - money % COPPER_PER_GOLD or money))
        table.insert(lines, GetMoneyString(money))
    end
    if xp and xp > 0 then
        local text = L["%s XP"]:format(BreakUpLargeNumbers(xp))
        AddPart(parts, text)
        table.insert(lines, text)
    end
end

-- Opens the rewards for short roles. roles: which of tank, healer and damage are short.
local function AddBonusLabel(parts, lines, roles)
    local icons, names = {}, {}
    for index, role in ipairs(ROLES) do
        if roles[index] then
            table.insert(icons, CreateAtlasMarkup(GetMicroIconForRole(role), 14, 14))
            table.insert(names, _G[role])
        end
    end
    AddPart(parts, L["Bonus: %s"]:format(table.concat(icons)))
    table.insert(lines, "|cffffd100" .. L["Bonus: %s"]:format(table.concat(names, ", ")) .. "|r")
end

-- What the game is paying extra for, by role.
local function AddShortageRewards(id, parts, lines)
    if IsInGroup(LE_PARTY_CATEGORY_HOME) then
        return
    end
    for index = 1, MAX_ROLE_SHORTAGE do
        local eligible, tank, healer, damager, itemCount, money, xp = GetLFGRoleShortageRewards(id, index)
        if eligible and (itemCount ~= 0 or money ~= 0 or xp ~= 0) then
            AddBonusLabel(parts, lines, { tank, healer, damager })
            for rewardIndex = 1, itemCount do
                local name, texture, count, _, rewardType, rewardID, quality = GetLFGDungeonShortageRewardInfo(id, index, rewardIndex)
                AddItemReward(parts, lines, function(tooltip)
                    tooltip:SetLFGDungeonShortageReward(id, index, rewardIndex)
                end, name, texture, count, rewardType, rewardID, quality)
            end
            AddMoneyAndXP(parts, lines, money, xp)
        end
    end
end

-- Blizzard's own sentence about when the rewards are earned. Specific dungeons have none.
local function GetRewardExplanation(id, isDone)
    local info = { GetLFGDungeonInfo(id) }
    local typeID, subtype, isHoliday, isTimewalking = info[2], info[3], info[15], info[18]
    if isTimewalking then
        return LFD_RANDOM_REWARD_EXPLANATION2
    elseif isHoliday then
        return isDone and LFD_HOLIDAY_REWARD_EXPLANATION2 or LFD_HOLIDAY_REWARD_EXPLANATION1
    elseif subtype == LFG_SUBTYPEID_RAID then
        return isDone and RF_REWARD_EXPLANATION2 or RF_REWARD_EXPLANATION1
    elseif typeID ~= TYPEID_RANDOM_DUNGEON then
        return nil
    end
    local remaining, isWeekly = LFGRewardsFrame_EstimateRemainingCompletions(id)
    if remaining <= 0 then
        return LFD_RANDOM_REWARD_EXPLANATION2
    end
    return (isWeekly and LFD_REWARD_DESCRIPTION_WEEKLY or LFD_REWARD_DESCRIPTION_DAILY):format(remaining)
end

-- Parts for the row, and the row tooltip's text, which is nil when there is no reward.
local function GetLfgRewards(id)
    local parts, lines = {}, {}
    local isDone, money, _, xp, _, rewardCount = GetLFGDungeonRewards(id)
    for index = 1, rewardCount or 0 do
        local name, texture, count, isBonus, rewardType, rewardID, quality = GetLFGDungeonRewardInfo(id, index)
        if not isBonus then
            AddItemReward(parts, lines, function(tooltip)
                tooltip:SetLFGDungeonReward(id, index)
            end, name, texture, count, rewardType, rewardID, quality)
        end
    end
    AddMoneyAndXP(parts, lines, money, xp)
    local explanation = #lines > 0 and GetRewardExplanation(id, isDone)
    if explanation then
        table.insert(lines, 1, explanation)
    end
    AddShortageRewards(id, parts, lines)
    return parts, #lines > 0 and table.concat(lines, "\n") or nil
end

local function AddCurrencyReward(parts, lines, currencyID, amount)
    local info = amount and amount > 0 and C_CurrencyInfo.GetCurrencyInfo(currencyID)
    if info then
        AddItemReward(parts, lines, function(tooltip)
            tooltip:SetCurrencyByID(currencyID, amount)
        end, info.name, info.iconFileID, amount, "currency", currencyID, info.quality)
    end
end

-- The same, from what the game's PvP reward functions return.
local function GetPvpRewards(hasEnlistmentBonus, honor, xp, items, currencies, shortage)
    local parts, lines = {}, {}
    -- Below the top level, PvP pays experience and no honor is shown.
    if xp and xp > 0 then
        AddMoneyAndXP(parts, lines, 0, xp)
    else
        AddCurrencyReward(parts, lines, Constants.CurrencyConsts.HONOR_CURRENCY_ID, honor)
    end
    for _, reward in ipairs(currencies or {}) do
        AddCurrencyReward(parts, lines, reward.id, reward.quantity)
    end
    for _, reward in ipairs(items or {}) do
        AddItemReward(parts, lines, function(tooltip)
            tooltip:SetItemByID(reward.id)
        end, reward.name, reward.texture, reward.quantity, "item", reward.id, C_Item.GetItemQualityByID(reward.id))
    end

    if hasEnlistmentBonus then
        AddPart(parts, ("|T%s:16:16|t"):format(C_Spell.GetSpellTexture(ENLISTMENT_BONUS_SPELL) or QUESTION_MARK_ICON), function(tooltip)
            tooltip:SetSpellByID(ENLISTMENT_BONUS_SPELL)
        end)
        table.insert(lines, "|cffffd100" .. (C_Spell.GetSpellName(ENLISTMENT_BONUS_SPELL) or "") .. "|r")
    end
    if shortage then
        local available = { C_LFGList.GetAvailableRoles() }
        local roles, hasRole = {}, false
        for index, role in ipairs(ROLES) do
            roles[index] = available[index] and tContains(shortage.validRoles, role)
            hasRole = hasRole or roles[index]
        end
        if hasRole then
            local itemID = shortage.rewardItemID
            AddBonusLabel(parts, lines, roles)
            AddItemReward(parts, lines, function(tooltip)
                tooltip:SetItemByID(itemID)
            end, C_Item.GetItemNameByID(itemID), C_Item.GetItemIconByID(itemID), 1, "item", itemID, C_Item.GetItemQualityByID(itemID))
        end
    end
    return parts, #lines > 0 and table.concat(lines, "\n") or nil
end

-- Dungeon Finder ------------------------------------------------------------

local function AddDungeonRow(rows, id, kind, indent)
    local isJoinableByAll, isJoinableByPlayer = IsLFGDungeonJoinable(id)
    if not isJoinableByPlayer then
        return
    end
    table.insert(rows, {
        id = id,
        kind = kind,
        label = (GetLFGDungeonInfo(id)),
        indent = indent,
        isSingle = kind == "random",
        GetRewards = GetLfgRewards,
        isLocked = not isJoinableByAll,
        tooltip = not isJoinableByAll and LFGConstructDeclinedMessage(id) or nil,
    })
end

-- selectable and kind: the dungeons a header's own box picks. Raid headers have none.
local function AddHeaderRow(rows, key, label, note, isNoteGreen, selectable, kind)
    table.insert(rows, {
        header = key,
        selectable = selectable,
        kind = kind,
        label = label,
        note = note,
        isNoteGreen = isNoteGreen,
        isOpen = openHeaders[key],
    })
    return openHeaders[key]
end

-- One section per difficulty for specific dungeons and one for follower dungeons. Inside them the
-- dungeons keep the game's own order and headers.
local function AddDungeonSections(rows, wantsFollower)
    local kind = wantsFollower and "follower" or "specific"
    local hidden = {}
    for _, lock in ipairs(C_LFGInfo.GetLFDLockStates()) do
        hidden[lock.lfgID] = lock.hideEntry
    end

    local sections, sectionsByName = {}, {}
    local header
    for _, id in ipairs(GetLFDChoiceOrder() or {}) do
        if id < 0 then
            header = id
        elseif header and not hidden[id]
            and C_LFGInfo.IsLFGFollowerDungeon(id) == wantsFollower
            and select(2, IsLFGDungeonJoinable(id))
        then
            local difficultyID = not wantsFollower and select(12, GetLFGDungeonInfo(id)) or 0
            local name = difficultyID > 0 and GetDifficultyInfo(difficultyID) or ""
            local section = sectionsByName[name]
            if not section then
                section = { name = name, difficultyID = difficultyID, groups = {}, selectable = {} }
                sectionsByName[name] = section
                table.insert(sections, section)
            end
            local group = section.groups[#section.groups]
            if not group or group.header ~= header then
                group = { header = header, ids = {}, selectable = {}, pickedCount = 0 }
                table.insert(section.groups, group)
            end
            table.insert(group.ids, id)
            group.pickedCount = group.pickedCount + (picked.dungeon[id] and 1 or 0)
            if IsLFGDungeonJoinable(id) then
                table.insert(group.selectable, id)
                table.insert(section.selectable, id)
            end
        end
    end
    table.sort(sections, function(left, right)
        return left.difficultyID < right.difficultyID
    end)

    for _, section in ipairs(sections) do
        local label = wantsFollower and LFG_TYPE_FOLLOWER_DUNGEON or SPECIFIC_DUNGEONS
        if section.name ~= "" then
            label = L["Specific: %s"]:format(section.name)
        end
        table.insert(rows, { isTitle = true, label = label, selectable = section.selectable, kind = kind })
        for _, group in ipairs(section.groups) do
            local note = group.pickedCount > 0 and L["%d picked"]:format(group.pickedCount) or L["Dungeons: %d"]:format(#group.ids)
            local key = kind .. section.name .. group.header
            if AddHeaderRow(rows, key, (GetLFGDungeonInfo(group.header)), note, false, group.selectable, kind) then
                for _, id in ipairs(group.ids) do
                    AddDungeonRow(rows, id, kind, true)
                end
            end
        end
    end
end

local function GetDungeonRows()
    local rows = {}
    for index = 1, GetNumRandomDungeons() do
        local id = GetLFGRandomDungeonInfo(index)
        AddDungeonRow(rows, id, "random")
    end
    if #rows > 0 then
        table.insert(rows, 1, { isTitle = true, label = LFG_TYPE_RANDOM_DUNGEON, note = L["Pick one"] })
    end
    AddDungeonSections(rows, false)
    if GameRulesUtil.ShouldShowFollowerDungeonOptionInLFG() then
        AddDungeonSections(rows, true)
    end
    return rows
end

local function PickDungeon(row)
    if row.kind ~= pickedDungeonKind or row.kind == "random" then
        local wasPicked = picked.dungeon[row.id]
        wipe(picked.dungeon)
        picked.dungeon[row.id] = wasPicked
        pickedDungeonKind = row.kind
    end
    picked.dungeon[row.id] = not picked.dungeon[row.id] or nil
end

local function AreAllPicked(ids)
    for _, id in ipairs(ids) do
        if not picked.dungeon[id] then
            return false
        end
    end
    return #ids > 0
end

-- Picks every dungeon of a section or header, or clears them when all are picked already.
local function ToggleAll(data)
    local isPicked = not AreAllPicked(data.selectable) or nil
    if data.kind ~= pickedDungeonKind then
        wipe(picked.dungeon)
        pickedDungeonKind = data.kind
    end
    for _, id in ipairs(data.selectable) do
        picked.dungeon[id] = isPicked
    end
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    Refresh()
end

local function GetDungeonBlock()
    local ids = GetPickedDungeons()
    local usesCooldown = false
    if pickedDungeonKind == "random" and ids[1] then
        local isHoliday, _, _, isTimewalking = select(15, GetLFGDungeonInfo(ids[1]))
        usesCooldown = not isHoliday or isTimewalking
    end
    return GetQueueBlock(ids, usesCooldown)
end

local function JoinDungeons()
    ClearAllLFGDungeons(LFD)
    for _, id in ipairs(GetPickedDungeons()) do
        SetLFGDungeon(LFD, id)
    end
    JoinLFG(LFD)
end

-- Raid Finder ---------------------------------------------------------------

local function GetRaidKillText(id)
    local total = GetLFGDungeonNumEncounters(id) or 0
    local killed, names = 0, {}
    for index = 1, total do
        local name, _, isKilled = GetLFGDungeonEncounterInfo(id, index)
        if isKilled then
            killed = killed + 1
        end
        table.insert(names, ("|cff%s%s|r"):format(isKilled and "ff6060" or "60ff60", name or ""))
    end
    return total > 0 and ("%d/%d"):format(killed, total) or nil, table.concat(names, "\n")
end

local function GetRaidRows()
    local raids, order = {}, {}
    for index = 1, GetNumRFDungeons() do
        local info = { GetRFDungeonInfo(index) }
        local id, name, raidName = info[1], info[2], info[20] or ""
        local isJoinableByAll, isJoinableByPlayer = IsLFGDungeonJoinable(id)
        if isJoinableByPlayer then
            if not raids[raidName] then
                raids[raidName] = {}
                table.insert(order, raidName)
            end
            local kills, bosses = GetRaidKillText(id)
            local mode = GetLFGMode(RF, id)
            local isQueued = IsQueued(mode)
            local block = not isQueued and isJoinableByAll and GetQueueBlock({ id }) or nil
            table.insert(raids[raidName], {
                id = id,
                label = name,
                isWing = true,
                isQueued = isQueued,
                details = isQueued and "|cff66ff66" .. L["In queue"] .. "|r" or kills and L["Bosses: %s"]:format(kills),
                GetRewards = GetLfgRewards,
                isLocked = not isJoinableByAll,
                -- Once a group is found, the wing is left from the game's own popup.
                canPress = isJoinableByAll and not block and mode ~= "proposal" and mode ~= "listed"
                    or isQueued and LFD_IsEmpowered(),
                tooltip = not isJoinableByAll and LFGConstructDeclinedMessage(id)
                    or block and ("|cffff6060" .. block .. "|r\n" .. bosses) or bosses,
            })
        end
    end

    -- The game lists the newest raid first, so its order is kept. The newest starts open.
    -- Map IDs are no help here: a new raid can reuse an old one.
    local rows = {}
    for index = 1, #order do
        local key = "raid" .. order[index]
        if openHeaders[key] == nil then
            openHeaders[key] = index == 1
        end
        local wings = raids[order[index]]
        local queuedCount = 0
        for _, row in ipairs(wings) do
            queuedCount = queuedCount + (row.isQueued and 1 or 0)
        end
        local note = queuedCount > 0 and L["%d in queue"]:format(queuedCount) or L["Wings: %d"]:format(#wings)
        if AddHeaderRow(rows, key, order[index], note, queuedCount > 0) then
            for _, row in ipairs(wings) do
                table.insert(rows, row)
            end
        end
    end
    return rows
end

-- One press is one sign-up. Other wings stay queued.
local function PressWing(id)
    if IsQueued((GetLFGMode(RF, id))) then
        LeaveSingleLFG(RF, id)
    elseif not GetQueueBlock({ id }) then
        ClearAllLFGDungeons(RF)
        SetLFGDungeon(RF, id)
        JoinSingleLFG(RF, id)
    end
end

-- PvP -----------------------------------------------------------------------

local function GetBrawlRewards(info)
    if not info.shouldHideRewardIcon then
        return C_PvP.GetBrawlRewards(info.brawlType)
    end
end

-- button: its name on Blizzard's page. bracket: index for GetPersonalRatedInfo.
-- GetRewards: the game's reward function. bonus: which result of the enlistment check applies.
local PVP_MODES = {
    { header = "casual", label = L["Quick Match"] },
    { id = "randomBG", page = "quick", button = "RandomBGButton", label = RANDOM_BATTLEGROUNDS, GetInfo = C_PvP.GetRandomBGInfo, GetRewards = C_PvP.GetRandomBGRewards, bonus = 1 },
    { id = "epicBG", page = "quick", button = "RandomEpicBGButton", label = RANDOM_EPIC_BATTLEGROUND, GetInfo = C_PvP.GetRandomEpicBGInfo, GetRewards = C_PvP.GetRandomEpicBGRewards },
    { id = "skirmish", page = "quick", button = "Arena1Button", label = SKIRMISH, GetRewards = C_PvP.GetArenaSkirmishRewards },
    { id = "brawl", page = "quick", button = "BrawlButton", isOptional = true, GetInfo = C_PvP.GetAvailableBrawlInfo, GetRewards = GetBrawlRewards, bonus = 2 },
    { id = "specialBrawl", page = "quick", button = "BrawlButton2", isOptional = true, GetInfo = C_PvP.GetSpecialEventBrawlInfo, GetRewards = GetBrawlRewards, bonus = 2 },
    { header = "rated", label = L["Rated"] },
    { id = "shuffle", page = "rated", button = "RatedSoloShuffle", label = PVP_RATED_SOLO_SHUFFLE, bracket = 7, GetRewards = C_PvP.GetRatedSoloShuffleRewards },
    { id = "blitz", page = "rated", button = "RatedBGBlitz", label = PVP_RATED_BG_BLITZ, bracket = 9, GetRewards = C_PvP.GetRatedSoloRBGRewards },
    { id = "2v2", page = "rated", button = "Arena2v2", label = ARENA_BATTLES_2V2, bracket = 1, GetRewards = function() return C_PvP.GetArenaRewards(2) end },
    { id = "3v3", page = "rated", button = "Arena3v3", label = ARENA_BATTLES_3V3, bracket = 2, GetRewards = function() return C_PvP.GetArenaRewards(3) end },
    { id = "ratedBG", page = "rated", button = "RatedBG", label = PVP_RATED_BATTLEGROUNDS, bracket = 4, GetRewards = C_PvP.GetRatedBGRewards },
    { header = "training", label = L["Training Grounds"], page = "training" },
    { id = "trainingBG", page = "training", button = "RandomTrainingGroundBGButton", label = RANDOM_TRAINING_GROUNDS_BATTLEGROUNDS_LABEL, GetRewards = C_PvP.GetRandomTrainingGroundBGRewards },
    { id = "trainingArena", page = "training", button = "RandomTrainingGroundArenaButton", label = RANDOM_TRAINING_GROUNDS_ARENAS_LABEL, GetRewards = C_PvP.GetRandomTrainingGroundArenaRewards },
}

local function GetPvpRows()
    local rows = {}
    local hasTraining = C_PvP.AreTrainingGroundsEnabled and C_PvP.AreTrainingGroundsEnabled()
    for _, mode in ipairs(PVP_MODES) do
        local info = mode.GetInfo and mode.GetInfo()
        local isShown = (mode.page ~= "training" or hasTraining) and (not mode.isOptional or info and info.canQueue)
        if isShown and mode.header then
            table.insert(rows, { label = mode.label, isTitle = true })
        elseif isShown then
            local rating = mode.bracket and GetPersonalRatedInfo(mode.bracket)
            table.insert(rows, {
                id = mode.id,
                label = mode.label or info.name,
                note = rating and rating > 0 and tostring(rating) or nil,
                indent = true,
                isSingle = true,
                GetRewards = function()
                    local hasBonus = mode.bonus and select(mode.bonus, C_PvP.IsBattlegroundEnlistmentBonusActive())
                    return GetPvpRewards(hasBonus, mode.GetRewards(info))
                end,
                isLocked = info and not info.canQueue,
                tooltip = info and not info.canQueue and info.minLevel and FEATURE_BECOMES_AVAILABLE_AT_LEVEL:format(info.minLevel) or nil,
            })
        end
    end
    return rows
end

local function PickPvp(row)
    wipe(picked.pvp)
    picked.pvp[row.id] = true
    pvpNote = nil
end

local function GetPickedPvpMode()
    local id = next(picked.pvp)
    for _, mode in ipairs(PVP_MODES) do
        if mode.id and mode.id == id then
            return mode
        end
    end
end

-- Blizzard's button for the mode, its Join button, and whether the mode is selected there.
local function GetPvpButtons(mode)
    if mode.page == "quick" then
        local modeButton = HonorFrame.BonusFrame[mode.button]
        return modeButton, HonorFrame.QueueButton, HonorFrame.BonusFrame.selectedButton == modeButton
    elseif mode.page == "rated" then
        local modeButton = ConquestFrame[mode.button]
        return modeButton, ConquestFrame.JoinButton, ConquestFrame.selectedButton == modeButton
    end
    local list = TrainingGroundsFrame.BonusTrainingGroundList
    local modeButton = list[mode.button]
    return modeButton, TrainingGroundsFrame.QueueButton, list:GetSelectedQueueOption() == modeButton.queueOption
end

local function GetPvpBlock()
    local mode = GetPickedPvpMode()
    if InCombatLockdown() then
        return L["PvP queues can't be joined from Oak during combat."]
    end
    local shared = GetSharedBlock()
    if shared and not (mode and mode.id == "shuffle") then
        return shared
    end
    if not mode then
        return L["Choose what to queue for."]
    end
    local tank, healer, damager = GetPVPRoles()
    if not (tank or healer or damager) then
        return INSTANCE_ROLE_WARNING_TITLE
    end
    if PVPUIFrame and mode.page == "quick" and HonorFrame.type ~= "bonus" then
        return L["Blizzard's PvP window is showing specific battlegrounds. Switch it back to bonus battlegrounds to queue from Oak."]
    end
end

-- A join pressed together with its selection is not always accepted, so the selection is
-- only pressed while Blizzard's page has something else picked.
local function GetPvpJoinTargets()
    local mode = activeTab == "pvp" and GetPickedPvpMode()
    if not mode or GetPvpBlock() then
        return nil
    end
    isLoadingPvp = not PVPUIFrame
    if isLoadingPvp then
        return GetPvpLoadTargets()
    end
    local modeButton, joinButton, isSelected = GetPvpButtons(mode)
    if isSelected and joinButton:IsEnabled() then
        return { joinButton }
    end
    return { modeButton, joinButton }
end

local function AfterPvpPress()
    local mode = GetPickedPvpMode()
    if isLoadingPvp then
        pvpNote = PVPUIFrame and L["PvP queues are ready. Press the button again to join."] or nil
    else
        local _, joinButton = GetPvpButtons(mode)
        pvpNote = not joinButton:IsEnabled() and (joinButton.tooltip) or nil
    end
    Refresh()
end

local function GetPvpStatus()
    local lines = {}
    for index = 1, GetMaxBattlefieldID() do
        local status, name = GetBattlefieldStatus(index)
        if status == "queued" then
            local waited = (GetBattlefieldTimeWaited(index) or 0) / 1000
            table.insert(lines, ("%s: %s %s"):format(name or "", L["In queue"], SecondsToTime(waited)))
        end
    end
    return #lines > 0 and table.concat(lines, "\n") or nil
end

-- Leaving everything --------------------------------------------------------

-- Dungeon Finder and Raid Finder only. The game accepts leaving a PvP queue from its own
-- code alone.
local function GetQueuedCategories()
    local categories = {}
    if IsQueued((GetLFGMode(LFD))) then
        table.insert(categories, LFD)
    end
    for index = 1, GetNumRFDungeons() do
        if IsQueued((GetLFGMode(RF, (GetRFDungeonInfo(index))))) then
            table.insert(categories, RF)
            break
        end
    end
    return categories
end

local function LeaveAllQueues()
    for _, category in ipairs(GetQueuedCategories()) do
        LeaveLFG(category)
    end
end

-- Tabs ----------------------------------------------------------------------

local function GetLfgStatus(category, id)
    local stats = { GetLFGQueueStats(category, id) }
    if not stats[1] then
        return L["In queue"]
    end
    local myWait, queuedTime = stats[16], stats[17]
    local text = ("%s %s"):format(L["In queue"], SecondsToTime(math.max(GetTime() - (queuedTime or GetTime()), 0)))
    if myWait and myWait > 0 then
        text = text .. "\n" .. L["Estimated wait: %s"]:format(SecondsToTime(myWait))
    end
    return text
end

-- Every wing in the queue, each with its own clock.
local function GetRaidStatus()
    local lines = {}
    for index = 1, GetNumRFDungeons() do
        local id, name = GetRFDungeonInfo(index)
        if IsQueued((GetLFGMode(RF, id))) then
            local queuedTime = select(17, GetLFGQueueStats(RF, id)) or GetTime()
            table.insert(lines, ("%s: %s"):format(name, SecondsToTime(math.max(GetTime() - queuedTime, 0))))
        end
    end
    return #lines > 0 and table.concat(lines, "\n") or nil
end

-- What keeps the player out of every wing, such as no role. Checked on the first open one.
local function GetRaidBlock()
    for index = 1, GetNumRFDungeons() do
        local id = GetRFDungeonInfo(index)
        if IsLFGDungeonJoinable(id) then
            return GetQueueBlock({ id })
        end
    end
end

local TABS = {
    dungeon = {
        label = LOOKING_FOR_DUNGEON_PVEFRAME,
        GetRows = GetDungeonRows,
        Pick = PickDungeon,
        GetBlock = GetDungeonBlock,
        GetMode = function() return (GetLFGMode(LFD)) end,
        GetStatus = function() return GetLfgStatus(LFD) end,
        Join = JoinDungeons,
        Leave = function() LeaveLFG(LFD) end,
    },
    raid = {
        label = RAID_FINDER_PVEFRAME,
        GetRows = GetRaidRows,
        GetBlock = GetRaidBlock,
        GetMode = function() end,
        GetStatus = GetRaidStatus,
    },
    pvp = {
        label = L["PvP"],
        GetRows = GetPvpRows,
        Pick = PickPvp,
        GetBlock = GetPvpBlock,
        GetMode = function() end,
        GetStatus = GetPvpStatus,
        -- Reached only when the secure button could not be laid over this one.
        Join = function() end,
    },
}
local TAB_ORDER = { "dungeon", "raid", "pvp" }

-- Panel ---------------------------------------------------------------------

-- One piece of the line under a row's name. Rewards have a tooltip of their own; clicks
-- always go to the row.
local function CreatePart(row)
    local part = CreateFrame("Frame", nil, row)
    part:SetHeight(16)
    part.text = part:CreateFontString(nil, "OVERLAY", "SorterClassic_FontSmall")
    part.text:SetPoint("LEFT")
    part:SetScript("OnEnter", function(self)
        row:LockHighlight()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        self.ShowTooltip(GameTooltip)
        GameTooltip:Show()
    end)
    part:SetScript("OnLeave", function()
        row:UnlockHighlight()
        GameTooltip:Hide()
    end)
    return part
end

-- Lays the parts out from left to right, on more lines when they don't fit.
-- Returns the height they need.
local function DrawParts(row, parts, left, width)
    local x, line = 0, 1
    for index, data in ipairs(parts) do
        local part = row.parts[index]
        if not part then
            part = CreatePart(row)
            row.parts[index] = part
        end
        part.ShowTooltip = data.ShowTooltip
        part.text:SetText(data.text)
        part.text:SetTextColor(unpack(addonTable.OAK_COLOR_TEXT_MUTED))
        part:SetMouseMotionEnabled(data.ShowTooltip ~= nil)
        part:SetMouseClickEnabled(false)
        local partWidth = part.text:GetUnboundedStringWidth()
        if x > 0 and x + partWidth > width then
            x, line = 0, line + 1
        end
        part:SetWidth(partWidth)
        part.x, part.line = x, line
        x = x + partWidth + PART_GAP
        part:Show()
    end
    for index = 1, #parts do
        local part = row.parts[index]
        part:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", left + part.x, 3 + (line - part.line) * DETAILS_HEIGHT)
    end
    for index = #parts + 1, #row.parts do
        row.parts[index]:Hide()
    end
    return #parts > 0 and line * DETAILS_HEIGHT or 0
end

local function CreateRow()
    local row = CreateFrame("Button", nil, panel.list)
    row:SetHeight(ROW_HEIGHT)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.bg:SetTexture(addonTable.FLAT_TEX)
    row.note = row:CreateFontString(nil, "OVERLAY", "SorterClassic_FontSmall")
    row.note:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.parts = {}
    row.label = row:CreateFontString(nil, "OVERLAY", "SorterClassic_FontRegular")
    row.label:SetJustifyH("LEFT")
    row.label:SetMaxLines(2)
    -- What the row does: an arrow opens a section, a box picks one of several, a round
    -- button picks the only one, and a raid wing is joined from its own button.
    row.arrow = row:CreateTexture(nil, "ARTWORK")
    row.arrow:SetSize(12, 12)
    row.arrow:SetPoint("LEFT", row, "LEFT", 8, 0)
    row.box = CreateFrame("Frame", nil, row, "BackdropTemplate")
    row.box:SetSize(13, 13)
    addonTable.ApplyBackdropStyle(row.box, "button")
    -- A header's box picks its whole group, while the rest of the header opens it.
    row.boxButton = CreateFrame("Button", nil, row)
    row.boxButton:SetSize(20, ROW_HEIGHT)
    row.boxButton:SetPoint("CENTER", row.box, "CENTER")
    row.boxButton:SetScript("OnClick", function()
        ToggleAll(row.data)
    end)
    row.selectAll = addonTable.CreateFlatButton(row, L["Select All"], SELECT_ALL_WIDTH)
    row.selectAll:SetHeight(20)
    row.selectAll:SetPoint("RIGHT", row, "RIGHT", -2, 1)
    row.selectAll:SetScript("OnClick", function()
        ToggleAll(row.data)
    end)
    row.radio = row:CreateTexture(nil, "ARTWORK")
    row.radio:SetSize(16, 16)
    row.radio:SetAtlas("common-radiobutton-circle")
    row.radioDot = row:CreateTexture(nil, "OVERLAY")
    row.radioDot:SetSize(16, 16)
    row.radioDot:SetAtlas("common-radiobutton-dot")
    row.radioDot:SetPoint("CENTER", row.radio, "CENTER")
    row.join = addonTable.CreateFlatButton(row, L["Join"], JOIN_WIDTH)
    row.join:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.join:SetScript("OnClick", function()
        PressWing(row.data.id)
    end)
    row.line = row:CreateTexture(nil, "ARTWORK")
    row.line:SetTexture(addonTable.FLAT_TEX)
    row.line:SetPoint("BOTTOMLEFT")
    row.line:SetPoint("BOTTOMRIGHT")
    row.line:SetHeight(1)
    row:SetHighlightTexture(addonTable.FLAT_TEX, "ADD")
    row:SetScript("OnClick", function(self)
        local data = self.data
        if data.header then
            openHeaders[data.header] = not openHeaders[data.header]
        elseif not data.isTitle and not data.isWing and not data.isLocked then
            TABS[activeTab].Pick(data)
        else
            return
        end
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        Refresh()
    end)
    row:SetScript("OnEnter", function(self)
        local data = self.data
        local rewards = data.GetRewards and select(2, data.GetRewards(data.id))
        local hasTooltip = data.tooltip and data.tooltip ~= ""
        if rewards or hasTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(data.label, 1, 1, 1)
            if hasTooltip then
                GameTooltip:AddLine(data.tooltip, 1, 0.82, 0, true)
            end
            if rewards then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(REWARDS, 1, 1, 1)
                GameTooltip:AddLine(rewards, 1, 0.82, 0, true)
            end
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

local function DrawRow(row, data)
    row.data = data
    local accent = addonTable.ClassColor
    local isPicked = data.isQueued or picked[activeTab] and picked[activeTab][data.id]
    local isPickable = not (data.header or data.isTitle or data.isWing)
    local indent = data.indent and 22 or 8

    row.arrow:SetShown(data.header ~= nil)
    if data.header then
        addonTable.SetIcon(row.arrow, "chevron", data.isOpen)
    end
    row.line:SetShown(data.isTitle == true)
    row.line:SetVertexColor(accent.r, accent.g, accent.b, 0.5)
    row.radio:SetShown(isPickable and data.isSingle == true)
    row.radio:SetPoint("LEFT", row, "LEFT", indent - 2, 0)
    row.radio:SetAlpha(data.isLocked and 0.4 or 1)
    row.radioDot:SetShown(isPickable and data.isSingle and isPicked or false)
    row.join:SetShown(data.isWing == true)
    if data.isWing then
        row.join:SetLabel(data.isQueued and L["Leave"] or L["Join"])
        row.join:SetEnabled(data.canPress)
        row.join:SetAlpha(data.canPress and 1 or 0.4)
    end
    local hasSelectable = data.selectable ~= nil and #data.selectable > 0
    local isGroup = hasSelectable and data.header ~= nil
    local areAllPicked = hasSelectable and AreAllPicked(data.selectable)
    row.boxButton:SetShown(isGroup)
    row.selectAll:SetShown(hasSelectable and data.isTitle == true)
    row.selectAll:SetLabel(areAllPicked and L["Clear All"] or L["Select All"])
    row.box:SetShown(isGroup or isPickable and not data.isSingle)
    row.box:SetPoint("LEFT", row, "LEFT", isGroup and 26 or indent, 0)
    addonTable.ApplyToggleVisual(row.box, nil, isPicked or areAllPicked)
    row.box:SetAlpha(data.isLocked and 0.4 or 1)
    row:GetHighlightTexture():SetAlpha((data.isTitle or data.isWing) and 0 or 0.06)

    local labelX = isPickable and indent + 20 or isGroup and 46 or data.header and 26 or data.isWing and 10 or 2
    row.note:SetText(data.note or "")
    row.label:SetText(data.label or "")
    local rightWidth = data.isWing and JOIN_WIDTH or data.isTitle and hasSelectable and SELECT_ALL_WIDTH or row.note:GetUnboundedStringWidth()
    local labelWidth = CONTENT_WIDTH - labelX - rightWidth - 12
    row.label:SetWidth(labelWidth)
    local parts = data.GetRewards and data.GetRewards(data.id) or {}
    if data.details then
        table.insert(parts, 1, { text = data.details })
    end
    local partsHeight = DrawParts(row, parts, labelX, labelWidth)
    row.label:SetPoint("LEFT", row, "LEFT", labelX, partsHeight > 0 and partsHeight / 2 - 1 or 0)
    row:SetHeight((row.label:GetUnboundedStringWidth() > labelWidth and TALL_ROW_HEIGHT or ROW_HEIGHT) + partsHeight)
    if isPicked then
        row.bg:SetVertexColor(accent.r, accent.g, accent.b, 0.30)
    elseif data.header then
        row.bg:SetVertexColor(unpack(addonTable.OAK_COLOR_PANE))
    else
        row.bg:SetVertexColor(0, 0, 0, 0)
    end
    if data.isLocked then
        row.label:SetTextColor(0.5, 0.5, 0.5)
    elseif data.isTitle then
        row.label:SetTextColor(accent.r, accent.g, accent.b)
    else
        row.label:SetTextColor(unpack(addonTable.OAK_COLOR_TEXT))
    end
    if data.isNoteGreen then
        row.note:SetTextColor(0.4, 1, 0.4)
    else
        row.note:SetTextColor(unpack(addonTable.OAK_COLOR_TEXT_MUTED))
    end
end

local function UpdateStatus()
    local tab = TABS[activeTab]
    local isInQueue = IsQueued(tab.GetMode())
    local status = (isInQueue or activeTab ~= "dungeon") and tab.GetStatus()
    local block = not isInQueue and tab.GetBlock()
    panel.status:SetText(pvpNote and activeTab == "pvp" and pvpNote or status or block or "")
    return isInQueue, block
end

Refresh = function()
    local tab = TABS[activeTab]
    for key, button in pairs(panel.tabs) do
        if addonTable.IsModernTheme() then
            addonTable.SetModernButtonActive(button, key == activeTab)
        else
            button:SetAlpha(key == activeTab and 1 or 0.6)
        end
    end

    local roles = { GetRoles() }
    local available = { C_LFGList.GetAvailableRoles() }
    for index, button in ipairs(panel.roles) do
        button:SetEnabled(available[index])
        button:SetAlpha(available[index] and 1 or 0.35)
        addonTable.ApplyToggleVisual(button.box, nil, roles[index] and available[index])
    end

    local rows = tab.GetRows()
    local listHeight = 0
    for index, data in ipairs(rows) do
        local row = panel.rows[index]
        if not row then
            row = CreateRow()
            row:SetWidth(CONTENT_WIDTH)
            panel.rows[index] = row
        end
        DrawRow(row, data)
        row:SetPoint("TOPLEFT", panel.list, "TOPLEFT", 0, -listHeight)
        listHeight = listHeight + row:GetHeight() + 1
        row:Show()
    end
    for index = #rows + 1, #panel.rows do
        panel.rows[index]:Hide()
    end
    panel.list:SetHeight(math.max(listHeight, 1))

    local isInQueue, block = UpdateStatus()
    local isEnabled = isInQueue or not block
    panel.join:SetLabel(isInQueue and LEAVE_QUEUE or IsInGroup() and JOIN_AS_PARTY or FIND_A_GROUP)
    panel.join:SetEnabled(isEnabled)
    panel.join:SetAlpha(isEnabled and 1 or 0.5)

    -- Shares the bottom line with the join button while there is a queue to leave. Raid
    -- wings have their own buttons, so there it has the line to itself.
    local canLeaveAll = activeTab ~= "pvp" and #GetQueuedCategories() > 0
    panel.leaveAll:SetShown(canLeaveAll)
    panel.leaveAll:SetWidth(activeTab == "raid" and CONTENT_WIDTH or HALF_WIDTH)
    panel.join:SetWidth(canLeaveAll and HALF_WIDTH or CONTENT_WIDTH)
    panel.join:SetShown(activeTab ~= "raid")
    -- In a party only the leader can leave the queue.
    local isEmpowered = LFD_IsEmpowered()
    panel.leaveAll:SetEnabled(isEmpowered)
    panel.leaveAll:SetAlpha(isEmpowered and 1 or 0.5)
end

local function SelectTab(key)
    activeTab = key
    pvpNote = nil
    panel.scroll:SetVerticalScroll(0)
    Refresh()
    if addonTable.RefreshModernNavigation then
        addonTable.RefreshModernNavigation()
    end
end

function addonTable.GetQueuePanelTab()
    return panel and panel:IsShown() and activeTab or nil
end

local function ApplyTheme()
    addonTable.ApplyPanelChrome(panel, panel.title)
    if panel:IsShown() then
        Refresh()
    end
end

local function CreatePanel()
    panel = CreateFrame("Frame", nil, OAK_LFG, "BackdropTemplate")
    addonTable.QueuePanel = panel
    panel:Hide()
    panel:SetSize(PANEL_WIDTH, PANEL_HEIGHT)
    panel:SetFrameLevel(math.max(OAK_LFG:GetFrameLevel() - 1, 0))
    panel:EnableMouse(true)
    panel.rows = {}
    panel.tabs = {}
    panel.roles = {}

    panel.title = panel:CreateFontString(nil, "OVERLAY", "SorterClassic_FontLarge")
    panel.title:SetText(L["Queues"])

    local tabWidth = (CONTENT_WIDTH - 8) / #TAB_ORDER
    for index, key in ipairs(TAB_ORDER) do
        local button = addonTable.CreateFlatButton(panel, TABS[key].label, tabWidth)
        button:SetPoint("TOPLEFT", panel, "TOPLEFT", PADDING + (index - 1) * (tabWidth + 4), -44)
        button:SetScript("OnClick", function()
            SelectTab(key)
        end)
        panel.tabs[key] = button
    end
    RegisterRelay(panel.tabs.pvp, GetPvpLoadTargets, function()
        SelectTab("pvp")
    end)

    for index, role in ipairs(ROLES) do
        local button = CreateFrame("Button", nil, panel)
        button:SetSize(50, 24)
        button:SetPoint("TOP", panel, "TOP", (index - 2) * 62, -74)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(22, 22)
        button.icon:SetPoint("LEFT")
        button.icon:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES")
        button.icon:SetTexCoord(unpack(addonTable.RoleTexCoords[role]))
        button.box = CreateFrame("Frame", nil, button, "BackdropTemplate")
        button.box:SetSize(16, 16)
        button.box:SetPoint("LEFT", button.icon, "RIGHT", 5, 0)
        addonTable.ApplyBackdropStyle(button.box, "button")
        button:SetScript("OnClick", function()
            ToggleRole(index)
            Refresh()
        end)
        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(_G[role], 1, 1, 1)
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", GameTooltip_Hide)
        panel.roles[index] = button
    end

    panel.scroll = addonTable.CreateScrollFrame(panel)
    panel.scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", PADDING, -106)
    panel.scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -PADDING, 84)
    panel.list = CreateFrame("Frame", nil, panel.scroll)
    panel.list:SetSize(CONTENT_WIDTH, 1)
    panel.scroll:SetScrollChild(panel.list)

    panel.status = panel:CreateFontString(nil, "OVERLAY", "SorterClassic_FontSmall")
    panel.status:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", PADDING, 40)
    panel.status:SetSize(CONTENT_WIDTH, 40)
    panel.status:SetTextColor(1, 0.82, 0)

    panel.join = addonTable.CreateFlatButton(panel, FIND_A_GROUP, CONTENT_WIDTH)
    addonTable.SetButtonPrimary(panel.join)
    panel.join:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", PADDING, PADDING)
    panel.join:SetScript("OnClick", function()
        local tab = TABS[activeTab]
        if IsQueued(tab.GetMode()) then
            tab.Leave()
        elseif not tab.GetBlock() then
            tab.Join()
        end
    end)
    RegisterRelay(panel.join, GetPvpJoinTargets, AfterPvpPress)

    panel.leaveAll = addonTable.CreateFlatButton(panel, LEAVE_ALL_QUEUES, HALF_WIDTH)
    panel.leaveAll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -PADDING, PADDING)
    panel.leaveAll:SetScript("OnClick", LeaveAllQueues)

    panel:SetScript("OnShow", function()
        RequestLFDPlayerLockInfo()
        RequestLFDPartyLockInfo()
        RequestRatedInfo()
        RequestPVPRewards()
        addonTable.UpdateAuxPanelAnchors()
        Refresh()
        -- Only the clock needs a timer, and only while the panel is open.
        panel.ticker = C_Timer.NewTicker(1, UpdateStatus)
    end)
    panel:SetScript("OnHide", function()
        HideRelay()
        panel.ticker:Cancel()
    end)
    for _, event in ipairs({
        "LFG_UPDATE", "LFG_LOCK_INFO_RECEIVED", "LFG_UPDATE_RANDOM_INFO", "LFG_ROLE_UPDATE", "LFG_PROPOSAL_UPDATE",
        "LFG_ROLE_CHECK_HIDE", "LFG_LIST_ACTIVE_ENTRY_UPDATE", "GROUP_ROSTER_UPDATE", "UPDATE_BATTLEFIELD_STATUS",
        "PVP_RATED_STATS_UPDATE", "PVP_REWARDS_UPDATE", "PVP_ROLE_UPDATE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    }) do
        panel:RegisterEvent(event)
    end
    -- Several of these arrive together, so they share one redraw.
    panel:SetScript("OnEvent", function()
        if panel:IsShown() and not panel.isRefreshQueued then
            panel.isRefreshQueued = true
            C_Timer.After(0.1, function()
                panel.isRefreshQueued = nil
                if panel:IsShown() then
                    Refresh()
                end
            end)
        end
    end)

    ApplyTheme()
    addonTable.RegisterSidePanel(panel)
    addonTable.RegisterThemeRefresh("queue_panel_theme", ApplyTheme)
end

-- Opens the panel on a tab, or closes it when that tab is already showing.
function addonTable.ToggleQueuePanel(tab)
    if panel and panel:IsShown() and activeTab == tab then
        panel:Hide()
        return
    end
    if not panel then
        CreatePanel()
    end
    addonTable.HideSidePanels()
    activeTab = tab
    pvpNote = nil
    panel.scroll:SetVerticalScroll(0)
    panel:Show()
end

-- Oak's PvP button also loads Blizzard's PvP page with the same press, once.
RegisterRelay(addonTable.PvpFooterButton, GetPvpLoadTargets, function()
    addonTable.ToggleQueuePanel("pvp")
end)
