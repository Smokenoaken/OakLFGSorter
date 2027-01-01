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
local ROLES = { "TANK", "HEALER", "DAMAGER" }
local MAX_ROLE_SHORTAGE = 3

local LFD, RF = LE_LFG_CATEGORY_LFD, LE_LFG_CATEGORY_RF
local QUEUED_MODES = { queued = true, suspended = true, rolecheck = true }

local panel
local Refresh
local activeTab = "dungeon"
-- What is picked on each tab. Dungeons can hold several of one kind.
local picked = { dungeon = {}, raid = {}, pvp = {} }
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

local function GetPickedIDs(tab)
    local ids = {}
    for id in pairs(picked[tab]) do
        table.insert(ids, id)
    end
    table.sort(ids)
    return ids
end

-- The roles the game is paying extra for: as icons for the row, and in words.
local function GetShortageText(id)
    if IsInGroup(LE_PARTY_CATEGORY_HOME) then
        return nil
    end
    local roles = {}
    for index = 1, MAX_ROLE_SHORTAGE do
        local eligible, tank, healer, damager, itemCount, money, xp = GetLFGRoleShortageRewards(id, index)
        if eligible and (itemCount ~= 0 or money ~= 0 or xp ~= 0) then
            if tank then table.insert(roles, "TANK") end
            if healer then table.insert(roles, "HEALER") end
            if damager then table.insert(roles, "DAMAGER") end
        end
    end
    if #roles == 0 then
        return nil
    end
    local icons, names = {}, {}
    for index, role in ipairs(roles) do
        icons[index] = CreateAtlasMarkup(GetMicroIconForRole(role), 14, 14)
        names[index] = _G[role]
    end
    return L["Bonus: %s"]:format(table.concat(icons)), L["Bonus: %s"]:format(table.concat(names, ", "))
end

-- Dungeon Finder ------------------------------------------------------------

local function AddDungeonRow(rows, id, kind, indent)
    local isJoinableByAll, isJoinableByPlayer = IsLFGDungeonJoinable(id)
    if not isJoinableByPlayer then
        return
    end
    local shortage, shortageTooltip
    if kind == "random" then
        shortage, shortageTooltip = GetShortageText(id)
    end
    table.insert(rows, {
        id = id,
        kind = kind,
        label = (GetLFGDungeonInfo(id)),
        note = shortage,
        indent = indent,
        isLocked = not isJoinableByAll,
        tooltip = not isJoinableByAll and LFGConstructDeclinedMessage(id) or shortageTooltip,
    })
end

local function AddHeaderRow(rows, key, label, countText, ids)
    local pickedCount = 0
    for _, id in ipairs(ids) do
        if picked[activeTab][id] then
            pickedCount = pickedCount + 1
        end
    end
    table.insert(rows, {
        header = key,
        label = label,
        note = pickedCount > 0 and L["%d picked"]:format(pickedCount) or countText:format(#ids),
        isOpen = openHeaders[key],
    })
    return openHeaders[key]
end

-- One pass over the game's own list, under the headers the game gives it.
local function AddDungeonSections(rows, wantsFollower)
    local title = {
        isTitle = true,
        label = wantsFollower and LFG_TYPE_FOLLOWER_DUNGEON or SPECIFIC_DUNGEONS,
        note = L["Pick one or more"],
    }
    local hidden = {}
    for _, lock in ipairs(C_LFGInfo.GetLFDLockStates()) do
        hidden[lock.lfgID] = lock.hideEntry
    end
    local header, entries
    local function Flush()
        if header and #entries > 0 then
            local key = (wantsFollower and "follower" or "specific") .. header
            if title then
                table.insert(rows, title)
                title = nil
            end
            if AddHeaderRow(rows, key, (GetLFGDungeonInfo(header)), L["Dungeons: %d"], entries) then
                for _, id in ipairs(entries) do
                    AddDungeonRow(rows, id, wantsFollower and "follower" or "specific", true)
                end
            end
        end
    end
    for _, id in ipairs(GetLFDChoiceOrder() or {}) do
        if id < 0 then
            Flush()
            header, entries = id, {}
        elseif entries and not hidden[id]
            and C_LFGInfo.IsLFGFollowerDungeon(id) == wantsFollower
            and select(2, IsLFGDungeonJoinable(id))
        then
            table.insert(entries, id)
        end
    end
    Flush()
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

local function GetDungeonBlock()
    local ids = GetPickedIDs("dungeon")
    local usesCooldown = false
    if pickedDungeonKind == "random" and ids[1] then
        local isHoliday, _, _, isTimewalking = select(15, GetLFGDungeonInfo(ids[1]))
        usesCooldown = not isHoliday or isTimewalking
    end
    return GetQueueBlock(ids, usesCooldown)
end

local function JoinDungeons()
    ClearAllLFGDungeons(LFD)
    for _, id in ipairs(GetPickedIDs("dungeon")) do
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
            local shortage, shortageTooltip = GetShortageText(id)
            table.insert(raids[raidName], {
                id = id,
                label = name,
                note = IsQueued(mode) and L["In queue"] or shortage and kills and (shortage .. "  " .. kills) or shortage or kills,
                isQueued = IsQueued(mode),
                indent = true,
                isLocked = not isJoinableByAll,
                tooltip = not isJoinableByAll and LFGConstructDeclinedMessage(id)
                    or shortageTooltip and (shortageTooltip .. "\n" .. bosses) or bosses,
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
        local ids = {}
        for _, row in ipairs(raids[order[index]]) do
            table.insert(ids, row.id)
        end
        if AddHeaderRow(rows, key, order[index], L["Wings: %d"], ids) then
            for _, row in ipairs(raids[order[index]]) do
                table.insert(rows, row)
            end
        end
    end
    return rows
end

local function PickSingle(row)
    wipe(picked[activeTab])
    picked[activeTab][row.id] = true
    pvpNote = nil
end

local function JoinRaid()
    local id = GetPickedIDs("raid")[1]
    ClearAllLFGDungeons(RF)
    SetLFGDungeon(RF, id)
    JoinSingleLFG(RF, id)
end

-- PvP -----------------------------------------------------------------------

-- button: its name on Blizzard's page. bracket: index for GetPersonalRatedInfo.
local PVP_MODES = {
    { header = "casual", label = L["Quick Match"] },
    { id = "randomBG", page = "quick", button = "RandomBGButton", label = RANDOM_BATTLEGROUNDS, GetInfo = function() return C_PvP.GetRandomBGInfo() end },
    { id = "epicBG", page = "quick", button = "RandomEpicBGButton", label = RANDOM_EPIC_BATTLEGROUND, GetInfo = function() return C_PvP.GetRandomEpicBGInfo() end },
    { id = "skirmish", page = "quick", button = "Arena1Button", label = SKIRMISH },
    { id = "brawl", page = "quick", button = "BrawlButton", isOptional = true, GetInfo = function() return C_PvP.GetAvailableBrawlInfo() end },
    { id = "specialBrawl", page = "quick", button = "BrawlButton2", isOptional = true, GetInfo = function() return C_PvP.GetSpecialEventBrawlInfo() end },
    { header = "rated", label = L["Rated"] },
    { id = "shuffle", page = "rated", button = "RatedSoloShuffle", label = PVP_RATED_SOLO_SHUFFLE, bracket = 7 },
    { id = "blitz", page = "rated", button = "RatedBGBlitz", label = PVP_RATED_BG_BLITZ, bracket = 9 },
    { id = "2v2", page = "rated", button = "Arena2v2", label = ARENA_BATTLES_2V2, bracket = 1 },
    { id = "3v3", page = "rated", button = "Arena3v3", label = ARENA_BATTLES_3V3, bracket = 2 },
    { id = "ratedBG", page = "rated", button = "RatedBG", label = PVP_RATED_BATTLEGROUNDS, bracket = 4 },
    { header = "training", label = L["Training Grounds"], page = "training" },
    { id = "trainingBG", page = "training", button = "RandomTrainingGroundBGButton", label = RANDOM_TRAINING_GROUNDS_BATTLEGROUNDS_LABEL },
    { id = "trainingArena", page = "training", button = "RandomTrainingGroundArenaButton", label = RANDOM_TRAINING_GROUNDS_ARENAS_LABEL },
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
                isLocked = info and not info.canQueue,
                tooltip = info and not info.canQueue and info.minLevel and FEATURE_BECOMES_AVAILABLE_AT_LEVEL:format(info.minLevel) or nil,
            })
        end
    end
    return rows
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
        Pick = PickSingle,
        GetBlock = function() return GetQueueBlock(GetPickedIDs("raid")) end,
        GetMode = function()
            local id = next(picked.raid)
            return id and GetLFGMode(RF, id) or nil
        end,
        GetStatus = function() return GetLfgStatus(RF, next(picked.raid)) end,
        Join = JoinRaid,
        Leave = function() LeaveSingleLFG(RF, next(picked.raid)) end,
    },
    pvp = {
        label = L["PvP"],
        GetRows = GetPvpRows,
        Pick = PickSingle,
        GetBlock = GetPvpBlock,
        GetMode = function() end,
        GetStatus = GetPvpStatus,
        -- Reached only when the secure button could not be laid over this one.
        Join = function() end,
    },
}
local TAB_ORDER = { "dungeon", "raid", "pvp" }

-- Panel ---------------------------------------------------------------------

local function CreateRow()
    local row = CreateFrame("Button", nil, panel.list)
    row:SetHeight(ROW_HEIGHT)
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.bg:SetTexture(addonTable.FLAT_TEX)
    row.note = row:CreateFontString(nil, "OVERLAY", "SorterClassic_FontSmall")
    row.note:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.label = row:CreateFontString(nil, "OVERLAY", "SorterClassic_FontRegular")
    row.label:SetJustifyH("LEFT")
    row.label:SetMaxLines(2)
    -- What the row does: an arrow opens a section, a box picks an entry.
    row.arrow = row:CreateTexture(nil, "ARTWORK")
    row.arrow:SetSize(12, 12)
    row.arrow:SetPoint("LEFT", row, "LEFT", 8, 0)
    row.box = CreateFrame("Frame", nil, row, "BackdropTemplate")
    row.box:SetSize(13, 13)
    addonTable.ApplyBackdropStyle(row.box, "button")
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
        elseif not data.isTitle and not data.isLocked then
            TABS[activeTab].Pick(data)
        else
            return
        end
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        Refresh()
    end)
    row:SetScript("OnEnter", function(self)
        if self.data.tooltip and self.data.tooltip ~= "" then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.data.label, 1, 1, 1)
            GameTooltip:AddLine(self.data.tooltip, 1, 0.82, 0, true)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

local function DrawRow(row, data)
    row.data = data
    local accent = addonTable.ClassColor
    local isPicked = data.id and picked[activeTab][data.id]
    local isPickable = not (data.header or data.isTitle)
    local indent = data.indent and 22 or 8

    row.arrow:SetShown(data.header ~= nil)
    if data.header then
        addonTable.SetIcon(row.arrow, "chevron", data.isOpen)
    end
    row.line:SetShown(data.isTitle == true)
    row.line:SetVertexColor(accent.r, accent.g, accent.b, 0.5)
    row.box:SetShown(isPickable)
    row.box:SetPoint("LEFT", row, "LEFT", indent, 0)
    addonTable.ApplyToggleVisual(row.box, nil, isPicked)
    row.box:SetAlpha(data.isLocked and 0.4 or 1)
    row:GetHighlightTexture():SetAlpha(data.isTitle and 0 or 0.06)

    local labelX = isPickable and indent + 20 or data.header and 26 or 2
    row.note:SetText(data.note or "")
    row.label:SetText(data.label or "")
    row.label:SetPoint("LEFT", row, "LEFT", labelX, 0)
    local labelWidth = CONTENT_WIDTH - labelX - row.note:GetUnboundedStringWidth() - 12
    row.label:SetWidth(labelWidth)
    row:SetHeight(row.label:GetUnboundedStringWidth() > labelWidth and TALL_ROW_HEIGHT or ROW_HEIGHT)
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
    if data.isQueued then
        row.note:SetTextColor(0.4, 1, 0.4)
    else
        row.note:SetTextColor(unpack(addonTable.OAK_COLOR_TEXT_MUTED))
    end
end

local function UpdateStatus()
    local tab = TABS[activeTab]
    local isInQueue = IsQueued(tab.GetMode())
    local status = (isInQueue or activeTab == "pvp") and tab.GetStatus()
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

    -- Shares the bottom line with the join button while there is a queue to leave.
    local canLeaveAll = activeTab ~= "pvp" and #GetQueuedCategories() > 0
    panel.leaveAll:SetShown(canLeaveAll)
    panel.join:SetWidth(canLeaveAll and HALF_WIDTH or CONTENT_WIDTH)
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
        "PVP_RATED_STATS_UPDATE", "PVP_ROLE_UPDATE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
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
