local _, addonTable = ...
local L = addonTable.L

local OAK_LFG = addonTable.OAK_LFG
if not OAK_LFG then
    return
end

-- Oak's own form for creating and editing a group listing.
--
-- Listing calls only work from a real click, so they are made directly in the
-- submit button's OnClick. The group name and details must be typed by the player
-- into Blizzard's two protected text boxes, so those are moved into this form while
-- it is open and put back when it closes. Never call SetText on them.

local PADDING = addonTable.SIDE_PANEL_PADDING
local CONTENT_WIDTH = 252
local PANEL_WIDTH = CONTENT_WIDTH + PADDING * 2
-- Dropdowns carry their name on the left, so each one is clear before it is opened.
local CAPTION_WIDTH = 78
local DUNGEON_CATEGORY_ID = 2
local TARGET_CAPTIONS = { [DUNGEON_CATEGORY_ID] = L["Dungeon"], [3] = L["Raid"], [121] = L["Delve"] }
local CREATE_TIMEOUT = 10

local LFGListFilter = Enum.LFGListFilter
local SIDE_MASK = bit.bor(LFGListFilter.PvE, LFGListFilter.PvP)
local RECOMMENDED_MASK = bit.bor(LFGListFilter.Recommended, LFGListFilter.NotRecommended)

local PLAYSTYLES = {
    { id = Enum.LFGEntryGeneralPlaystyle.Learning, label = GROUP_FINDER_GENERAL_PLAYSTYLE1 },
    { id = Enum.LFGEntryGeneralPlaystyle.FunRelaxed, label = GROUP_FINDER_GENERAL_PLAYSTYLE2 },
    { id = Enum.LFGEntryGeneralPlaystyle.FunSerious, label = GROUP_FINDER_GENERAL_PLAYSTYLE3 },
    { id = Enum.LFGEntryGeneralPlaystyle.Expert, label = GROUP_FINDER_GENERAL_PLAYSTYLE4 },
}

-- category: an entry from GetListingCategories. edit: the active entry while editing.
local form = { voiceMode = 0 }
local panel
local borrowed
local Refresh

-- Categories and activities -------------------------------------------------

-- Built from the game's own list, so new categories show up without an update.
local function GetListingCategories()
    local options = {}
    for _, side in ipairs({ LFGListFilter.PvE, LFGListFilter.PvP }) do
        if side == LFGListFilter.PvP then
            table.insert(options, { label = PVP or L["PvP"], separator = true })
        end
        for _, categoryID in ipairs(C_LFGList.GetAvailableCategories(side) or {}) do
            local info = C_LFGList.GetLfgCategoryInfo(categoryID)
            if info then
                local splits = info.separateRecommended
                    and { LFGListFilter.Recommended, LFGListFilter.NotRecommended }
                    or { 0 }
                for _, recommended in ipairs(splits) do
                    local activities = recommended ~= 0
                        and C_LFGList.GetAvailableActivities(categoryID, nil, bit.bor(side, recommended))
                    if not activities or #activities > 0 then
                        table.insert(options, {
                            id = ("%d:%d:%d"):format(side, categoryID, recommended),
                            label = LFGListUtil_GetDecoratedCategoryName(info.name, recommended, false),
                            categoryID = categoryID,
                            side = side,
                            recommended = recommended,
                        })
                    end
                end
            end
        end
    end
    return options
end

local function FindListingCategory(categoryID, filters)
    local side = bit.band(filters, LFGListFilter.PvP) ~= 0 and LFGListFilter.PvP or LFGListFilter.PvE
    local fallback
    for _, option in ipairs(GetListingCategories()) do
        if option.categoryID == categoryID and option.side == side then
            if option.recommended == 0 or bit.band(filters, option.recommended) ~= 0 then
                return option
            end
            fallback = fallback or option
        end
    end
    return fallback
end

local function GetCategoryFilters()
    return bit.bor(form.category.side, form.category.recommended)
end

local function GetCategoryInfo()
    return form.category and C_LFGList.GetLfgCategoryInfo(form.category.categoryID)
end

local function GetSelectedActivityInfo()
    return form.activityID and C_LFGList.GetActivityInfoTable(form.activityID)
end

-- Groups and ungrouped activities share one menu, in the game's order.
local function CollectTargets(filters)
    local targets = {}
    for _, groupID in ipairs(C_LFGList.GetAvailableActivityGroups(form.category.categoryID, filters) or {}) do
        local name, order = C_LFGList.GetActivityGroupInfo(groupID)
        if name then
            table.insert(targets, { id = "g" .. groupID, groupID = groupID, label = name, order = order or 0 })
        end
    end
    for _, activityID in ipairs(C_LFGList.GetAvailableActivities(form.category.categoryID, 0, filters) or {}) do
        local info = C_LFGList.GetActivityInfoTable(activityID)
        if info then
            table.insert(targets, { id = "a" .. activityID, activityID = activityID, label = info.shortName, order = info.orderIndex or 0 })
        end
    end
    table.sort(targets, function(a, b)
        if a.order ~= b.order then
            return a.order < b.order
        end
        return a.id < b.id
    end)
    return targets
end

-- Current content first, then everything else the category allows.
local function GetTargetOptions()
    if not form.category then
        return {}
    end
    local all = CollectTargets(GetCategoryFilters())
    if form.category.recommended ~= 0 or #all <= 5 then
        return all
    end

    local options = CollectTargets(bit.bor(GetCategoryFilters(), LFGListFilter.Recommended))
    if #options == 0 or #options == #all then
        return all
    end
    local listed = {}
    for _, option in ipairs(options) do
        listed[option.id] = true
    end
    table.insert(options, { label = OTHER, separator = true })
    for _, option in ipairs(all) do
        if not listed[option.id] then
            table.insert(options, option)
        end
    end
    return options
end

-- Keys say Mythic+ instead of the game's "Mythic Keystone", which is easy to take for Mythic.
local function GetDifficultyLabel(info)
    return info.isMythicPlusActivity and L["Mythic+"] or info.shortName
end

local function GetDifficultyOptions()
    local options = {}
    if not form.category or not form.groupID or form.groupID == 0 then
        return options
    end
    for _, activityID in ipairs(C_LFGList.GetAvailableActivities(form.category.categoryID, form.groupID, GetCategoryFilters()) or {}) do
        local info = C_LFGList.GetActivityInfoTable(activityID)
        if info then
            table.insert(options, { id = activityID, label = GetDifficultyLabel(info), order = info.orderIndex or 0 })
        end
    end
    table.sort(options, function(a, b)
        return a.order < b.order
    end)
    return options
end

-- The same preference order as Blizzard's form: current area, highest level, the best
-- item level the player meets, then one the group still fits in.
local function FindBestActivity(categoryID, groupID, filters)
    local itemLevel = GetAverageItemLevel()
    local members = math.max(GetNumGroupMembers(LE_PARTY_CATEGORY_HOME), 1)
    local best
    for _, activityID in ipairs(C_LFGList.GetAvailableActivities(categoryID, groupID, filters) or {}) do
        local info = C_LFGList.GetActivityInfoTable(activityID)
        if info then
            local suggested = info.ilvlSuggestion or 0
            local maxPlayers = info.maxNumPlayers or 0
            local meets = suggested <= itemLevel
            local rank = {
                C_LFGList.GetActivityInfoExpensive(activityID) and 1 or 0,
                info.minLevel or 0,
                meets and 1 or 0,
                meets and suggested or -suggested,
                (maxPlayers == 0 or members < maxPlayers) and 1 or 0,
                activityID = activityID,
            }
            local better = not best
            if best then
                for index = 1, #rank do
                    if rank[index] ~= best[index] then
                        better = rank[index] > best[index]
                        break
                    end
                end
            end
            if better then
                best = rank
            end
        end
    end
    return best and best.activityID
end

local function GetKeyActivity()
    return C_LFGList.GetOwnedKeystoneActivityAndGroupAndLevel()
        or C_LFGList.GetOwnedKeystoneActivityAndGroupAndLevel(true)
end

-- Someone with a key lists for Mythic+, so that is the difficulty a dungeon starts on.
local function PreferMythicPlus(activityID)
    local info = activityID and C_LFGList.GetActivityInfoTable(activityID)
    if not info or info.categoryID ~= DUNGEON_CATEGORY_ID or info.isMythicPlusActivity
        or not (GetKeyActivity() or C_MythicPlus.GetOwnedKeystoneLevel())
    then
        return activityID
    end
    for _, id in ipairs(C_LFGList.GetAvailableActivities(info.categoryID, info.groupFinderActivityGroupID, GetCategoryFilters()) or {}) do
        local other = C_LFGList.GetActivityInfoTable(id)
        if other and other.isMythicPlusActivity then
            return id
        end
    end
    return activityID
end

local function SelectActivity(activityID)
    local info = activityID and C_LFGList.GetActivityInfoTable(activityID)
    form.activityID = info and activityID or nil
    form.groupID = info and info.groupFinderActivityGroupID or nil
    form.failed = nil
end

local function SelectCategory(category)
    form.category = category
    C_LFGList.ClearCreationTextFields()

    form.keyActivityID = GetKeyActivity()
    SelectActivity(PreferMythicPlus(category.categoryID == DUNGEON_CATEGORY_ID and form.keyActivityID
        or FindBestActivity(category.categoryID, nil, bit.bor(GetCategoryFilters(), category.recommended == 0 and LFGListFilter.Recommended or 0))
        or FindBestActivity(category.categoryID, nil, GetCategoryFilters())))
end

-- What the form allows ------------------------------------------------------

local function IsTextLocked()
    return form.category and form.activityID
        and IsActivityLockedForCustomText(form.category.categoryID, form.activityID)
end

-- The game can write the title itself for keys and for accounts that may not type one.
local function UsesGeneratedTitle(info)
    return info.isMythicPlusActivity or IsTextLocked()
end

local function IsNameEmpty()
    local name = borrowed and borrowed.name:GetText()
    if not addonTable.CanAccessValue(name) then
        return false
    end
    return not (name and name:find("%S"))
end

-- Whether the name box still holds what the game wrote for the current selection.
local function HasGeneratedTitle()
    return borrowed and form.activityID and form.groupID
        and C_LFGList.DoesEntryTitleMatchPrebuiltTitle(form.activityID, form.groupID, nil, form.playstyle)
end

-- Has the game write the title, with the dungeon and the level of the player's
-- key. Like CreateListing, it is only allowed straight from a click.
local function FillTitle()
    local info = GetSelectedActivityInfo()
    if info and form.groupID and UsesGeneratedTitle(info) then
        C_LFGList.SetEntryTitle(form.activityID, form.groupID, nil, form.playstyle)
    end
end

-- "hidden": no choice. "forced": this activity is same-faction only. "free": player's choice.
local function GetFactionRule()
    local categoryInfo = GetCategoryInfo()
    if not (categoryInfo and categoryInfo.allowCrossFaction) then
        return "hidden"
    end
    local info = GetSelectedActivityInfo()
    return info and info.allowCrossFaction and "free" or "forced"
end

local REQUIREMENTS = {
    {
        key = "dungeonScore",
        label = GROUP_FINDER_MYTHIC_RATING_REQ_LABEL,
        IsUsed = function(info) return info.isMythicPlusActivity end,
        GetError = function(value)
            return not C_LFGList.ValidateRequiredDungeonScore(value) and LFG_LIST_DUNGEON_SCORE_ABOVE_YOURS
        end,
    },
    {
        key = "pvpRating",
        label = GROUP_FINDER_PVP_RATING_REQ_LABEL,
        IsUsed = function(info) return info.isRatedPvpActivity end,
        GetError = function(value)
            return not C_LFGList.ValidateRequiredPvpRatingForActivity(form.activityID, value) and LFG_LIST_PVP_RATING_ABOVE_YOURS
        end,
    },
    {
        key = "itemLevel",
        label = LFG_LIST_ITEM_LEVEL_REQ,
        IsUsed = function(info) return not info.isPvpActivity end,
        GetError = function(value)
            return value > GetAverageItemLevel() and LFG_LIST_ILVL_ABOVE_YOURS
        end,
    },
    {
        key = "pvpItemLevel",
        label = LFG_LIST_ITEM_LEVEL_PVP,
        IsUsed = function(info) return info.isPvpActivity end,
        GetError = function(value)
            return value > select(3, GetAverageItemLevel()) and LFG_LIST_PVP_ILVL_ABOVE_YOURS
        end,
    },
}

local function GetRequirement(key, info)
    for _, requirement in ipairs(REQUIREMENTS) do
        if requirement.key == key and requirement.IsUsed(info) then
            return tonumber(panel.requirements[key].box:GetText()) or 0
        end
    end
    return 0
end

-- Why the listing can't be sent yet, in the order Blizzard's form checks it.
local function GetBlockedReason()
    if IsInGroup(LE_PARTY_CATEGORY_HOME) and not UnitIsGroupLeader("player", LE_PARTY_CATEGORY_HOME) then
        return LFG_LIST_NOT_LEADER
    end
    if not borrowed then
        return L["Blizzard's group finder is not loaded yet. Try again in a moment."]
    end
    local info = GetSelectedActivityInfo()
    if not info then
        return L["Choose what to list."]
    end
    local maxPlayers = info.maxNumPlayers or 0
    if maxPlayers > 0 and GetNumGroupMembers(LE_PARTY_CATEGORY_HOME) >= maxPlayers then
        return LFG_LIST_TOO_MANY_FOR_ACTIVITY:format(maxPlayers)
    end
    if not form.playstyle then
        return GROUP_FINDER_PLAYSTYLE_REQUIRED
    end
    if info.isMythicPlusActivity
        and not C_LFGList.IsPlayerAuthenticatedForLFG(info.categoryID)
        and not C_LFGList.GetKeystoneForActivity(form.activityID)
    then
        return LFG_AUTHENTICATOR_BUTTON_MYTHIC_PLUS_TOOLTIP
    end
    if IsNameEmpty() and not UsesGeneratedTitle(info) then
        return LFG_LIST_MUST_HAVE_NAME
    end
    for _, requirement in ipairs(REQUIREMENTS) do
        if requirement.IsUsed(info) then
            local value = tonumber(panel.requirements[requirement.key].box:GetText())
            local problem = value and requirement.GetError(value)
            if problem then
                return problem
            end
        end
    end
    if form.edit and C_LFGList.IsCensoredActiveEntryUnresolved()
        and C_LFGList.DoesCensoredTextMatch(borrowed.name:GetText(), borrowed.description.EditBox:GetText())
    then
        return CENSORED_LFG_EDIT_UNCHANGED
    end
    return LFGListUtil_GetActiveQueueMessage(false)
end

-- Sending -------------------------------------------------------------------

local function StopWaiting(failed)
    form.waiting = nil
    form.failed = failed
    if panel:IsShown() then
        Refresh()
    end
end

-- Call only from a click.
local function Submit()
    if form.waiting or GetBlockedReason() then
        Refresh()
        return
    end

    local info = GetSelectedActivityInfo()
    local edit = form.edit
    local isCrossFaction = GetFactionRule() == "free" and not form.sameFaction
    local data = {
        activityIDs = { form.activityID },
        questID = 0,
        isAutoAccept = false,
        isCrossFactionListing = isCrossFaction,
        isPrivateGroup = form.private == true,
        playstyle = Enum.LFGEntryPlaystyle.None,
        generalPlaystyle = form.playstyle,
        requiredDungeonScore = GetRequirement("dungeonScore", info),
        requiredPvpRating = GetRequirement("pvpRating", info),
        requiredItemLevel = math.max(GetRequirement("itemLevel", info), GetRequirement("pvpItemLevel", info)),
        voiceMode = form.voiceMode,
    }

    if IsNameEmpty() then
        FillTitle()
    end

    -- The answer can arrive during the call, so the wait has to start before it.
    local waiting = {}
    form.failed = nil
    form.waiting = waiting
    local accepted
    if edit then
        data.questID = edit.questID
        data.isAutoAccept = edit.autoAccept
        if edit.isCrossFactionListing == isCrossFaction then
            accepted = C_LFGList.UpdateListing(data)
        else
            -- The server keeps the two kinds of listing apart, so this one is listed again.
            C_LFGList.RemoveListing()
            accepted = C_LFGList.CreateListing(data)
        end
    else
        accepted = C_LFGList.CreateListing(data)
    end

    if not accepted then
        StopWaiting(true)
        return
    end
    if LFGVoiceChatUtil then
        LFGVoiceChatUtil.UpdateLeaderVoiceProvider(form.voiceMode)
    end
    if edit and edit.isCrossFactionListing == isCrossFaction then
        form.waiting = nil
        panel:Hide()
    elseif form.waiting == waiting then
        Refresh()
        C_Timer.After(CREATE_TIMEOUT, function()
            if form.waiting == waiting then
                StopWaiting(true)
            end
        end)
    end
end

-- Blizzard's text boxes -----------------------------------------------------

local NAME_ART = { "Left", "Middle", "Right" }

local function HideArt(art, texture)
    if texture and texture.IsObjectType and texture:IsObjectType("Texture") then
        art[texture] = texture:GetAlpha()
        texture:SetAlpha(0)
    end
end

local function MoveBox(frame, host)
    local home = { parent = frame:GetParent(), level = frame:GetFrameLevel(), width = frame:GetWidth(), point = { frame:GetPoint(1) } }
    frame:SetWidth(CONTENT_WIDTH - 14)
    frame:SetParent(host)
    frame:ClearAllPoints()
    frame:SetPoint("LEFT", host, "LEFT", 7, 0)
    frame:SetFrameLevel(host:GetFrameLevel() + 2)
    frame:Show()
    return home
end

local function ReturnBox(frame, home)
    frame:SetParent(home.parent)
    frame:ClearAllPoints()
    frame:SetPoint(unpack(home.point))
    frame:SetFrameLevel(home.level)
    frame:SetWidth(home.width)
    frame:Show()
end

-- The text inside the details box has its own width, set the way Blizzard's template does.
local function FitDescription(description)
    description.EditBox:SetWidth(description:GetWidth() - 18)
    description.EditBox.Instructions:SetWidth(description:GetWidth())
end

local function BorrowTextBoxes()
    local creation = LFGListFrame and LFGListFrame.EntryCreation
    if borrowed or not (creation and creation.Name and creation.Description) then
        return
    end

    local name, description = creation.Name, creation.Description
    borrowed = { name = name, description = description, art = {} }
    for _, key in ipairs(NAME_ART) do
        HideArt(borrowed.art, name[key])
    end
    for _, region in ipairs({ description:GetRegions() }) do
        HideArt(borrowed.art, region)
    end

    -- Blizzard's handler looks for the rest of its own form through GetParent().
    borrowed.onNameChanged = name:GetScript("OnTextChanged")
    name:SetScript("OnTextChanged", function(self)
        InputBoxInstructions_OnTextChanged(self)
        Refresh()
    end)
    borrowed.nameHome = MoveBox(name, panel.nameHost)
    borrowed.descriptionHome = MoveBox(description, panel.descriptionHost)
    FitDescription(description)

    if not panel.watchesBlizzardForm then
        panel.watchesBlizzardForm = true
        creation:HookScript("OnShow", function()
            panel:Hide()
        end)
    end
end

local function ReturnTextBoxes()
    if not borrowed then
        return
    end
    local state = borrowed
    borrowed = nil
    state.name:ClearFocus()
    state.description.EditBox:ClearFocus()
    state.name:SetScript("OnTextChanged", state.onNameChanged)
    if state.name.Instructions then
        state.name.Instructions:SetText("")
    end
    ReturnBox(state.name, state.nameHome)
    ReturnBox(state.description, state.descriptionHome)
    FitDescription(state.description)
    for texture, alpha in pairs(state.art) do
        texture:SetAlpha(alpha)
    end
end

-- Panel ---------------------------------------------------------------------

local function CreateLabel(text)
    local label = panel:CreateFontString(nil, "OVERLAY", "SorterClassic_FontRegular")
    label:SetJustifyH("LEFT")
    label:SetText(text)
    return label
end

local function CreateDropdown(caption, getLabel, getOptions, onSelect)
    local button, list = addonTable.CreateSimpleDropdown(panel, CONTENT_WIDTH - CAPTION_WIDTH, getLabel, getOptions, function(id, option)
        -- A title the player typed stays as it is.
        local isOurs = IsNameEmpty() or HasGeneratedTitle()
        onSelect(id, option)
        if isOurs then
            FillTitle()
        end
        Refresh()
    end)
    if list then
        table.insert(panel.dropdownLists, list)
        button:HookScript("OnClick", function()
            for _, other in ipairs(panel.dropdownLists) do
                if other ~= list then
                    other:Hide()
                end
            end
        end)
    end
    button.caption = button:CreateFontString(nil, "OVERLAY", "SorterClassic_FontRegular")
    button.caption:SetPoint("LEFT", button, "LEFT", -CAPTION_WIDTH, 0)
    button.caption:SetWidth(CAPTION_WIDTH - 6)
    button.caption:SetJustifyH("LEFT")
    button.caption:SetWordWrap(false)
    button.caption:SetText(caption)
    table.insert(panel.labels, button.caption)
    return button
end

local function CreateToggle(text, onClick)
    local row = CreateFrame("Button", nil, panel)
    row:SetSize(CONTENT_WIDTH, 20)
    row.box = CreateFrame("Frame", nil, row, "BackdropTemplate")
    row.box:SetSize(16, 16)
    row.box:SetPoint("LEFT")
    addonTable.ApplyBackdropStyle(row.box, "button")
    row.label = row:CreateFontString(nil, "OVERLAY", "SorterClassic_FontRegular")
    row.label:SetPoint("LEFT", row.box, "RIGHT", 7, 0)
    row.label:SetPoint("RIGHT")
    row.label:SetJustifyH("LEFT")
    row.label:SetText(text)
    row:SetScript("OnClick", function()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        onClick()
        Refresh()
    end)
    row:SetScript("OnEnter", function(self)
        if self.tooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.tooltip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

local function CreateRequirement(requirement)
    local row = CreateFrame("Frame", nil, panel)
    row:SetSize(CONTENT_WIDTH, 22)
    row.label = row:CreateFontString(nil, "OVERLAY", "SorterClassic_FontRegular")
    row.label:SetPoint("LEFT")
    row.label:SetText(requirement.label)

    local box = CreateFrame("EditBox", nil, row, "BackdropTemplate")
    box:SetSize(54, 20)
    box:SetPoint("RIGHT")
    box:SetFontObject("SorterClassic_FontRegular")
    box:SetJustifyH("CENTER")
    box:SetAutoFocus(false)
    box:SetNumeric(true)
    box:SetMaxLetters(4)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnTextChanged", function(_, userInput)
        if userInput then
            Refresh()
        end
    end)
    row.box = box
    return row
end

local function ApplyTheme()
    addonTable.ApplyPanelChrome(panel, panel.title)
    addonTable.ApplyEditBoxChrome(panel.nameHost)
    addonTable.ApplyEditBoxChrome(panel.descriptionHost)
    for _, row in pairs(panel.requirements) do
        addonTable.ApplyEditBoxChrome(row.box)
    end
    for _, label in ipairs(panel.labels) do
        label:SetTextColor(unpack(addonTable.OAK_COLOR_TEXT_MUTED))
    end
end

local function GetPlaystyleLabel()
    for _, option in ipairs(PLAYSTYLES) do
        if option.id == form.playstyle then
            return option.label
        end
    end
    return GROUP_FINDER_PLAYSTYLE_REQUIRED
end

local function GetVoiceOptions()
    local options = {}
    for _, mode in ipairs({
        Enum.LFGEntryVoiceMode.None,
        Enum.LFGEntryVoiceMode.Discord,
        Enum.LFGEntryVoiceMode.Legacy,
        Enum.LFGEntryVoiceMode.Custom,
    }) do
        if mode ~= Enum.LFGEntryVoiceMode.Discord or C_Discord.IsVoiceEnabled() then
            table.insert(options, { id = mode, label = LFGVoiceChatUtil.GetVoiceModeLabel(mode) })
        end
    end
    return options
end

local function CreatePanel()
    panel = CreateFrame("Frame", nil, OAK_LFG, "BackdropTemplate")
    addonTable.ListingPanel = panel
    panel:Hide()
    panel:SetWidth(PANEL_WIDTH)
    panel:SetFrameLevel(math.max(OAK_LFG:GetFrameLevel() - 1, 0))
    panel:EnableMouse(true)
    panel.dropdownLists = {}
    panel.labels = {}
    panel.requirements = {}

    panel.title = panel:CreateFontString(nil, "OVERLAY", "SorterClassic_FontLarge")

    panel.category = CreateDropdown(CATEGORY, function()
        return form.category and form.category.label or CATEGORY
    end, GetListingCategories, function(_, option)
        SelectCategory(option)
    end)

    panel.target = CreateDropdown(L["Activity"], function()
        local groupName = form.groupID and form.groupID ~= 0 and C_LFGList.GetActivityGroupInfo(form.groupID)
        local info = GetSelectedActivityInfo()
        return groupName or info and info.shortName or NONE
    end, GetTargetOptions, function(_, option)
        SelectActivity(option.activityID
            or PreferMythicPlus(FindBestActivity(form.category.categoryID, option.groupID, GetCategoryFilters())))
    end)

    panel.difficulty = CreateDropdown(L["Difficulty"], function()
        local info = GetSelectedActivityInfo()
        return info and GetDifficultyLabel(info) or NONE
    end, GetDifficultyOptions, SelectActivity)

    panel.playstyle = CreateDropdown(L["Playstyle"], GetPlaystyleLabel, function()
        return PLAYSTYLES
    end, function(id)
        form.playstyle = id
        OakLFGSorterDB.listingPlaystyle = id
    end)

    panel.nameLabel = CreateLabel(LFG_LIST_TITLE)
    panel.nameHost = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    panel.nameHost:SetSize(CONTENT_WIDTH, 26)
    panel.descriptionLabel = CreateLabel(LFG_LIST_DETAILS)
    panel.descriptionHost = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    panel.descriptionHost:SetSize(CONTENT_WIDTH, 58)
    table.insert(panel.labels, panel.nameLabel)
    table.insert(panel.labels, panel.descriptionLabel)

    for _, requirement in ipairs(REQUIREMENTS) do
        panel.requirements[requirement.key] = CreateRequirement(requirement)
    end

    if LFGVoiceChatUtil then
        panel.voice = CreateDropdown(LFG_LIST_VOICE_CHAT, function()
            return LFGVoiceChatUtil.GetVoiceModeLabel(form.voiceMode)
        end, GetVoiceOptions, function(id)
            form.voiceMode = id
        end)
    end

    panel.private = CreateToggle(LFG_LIST_PRIVATE, function()
        form.private = not form.private
    end)
    panel.private.tooltip = LFG_LIST_PRIVATE_TOOLTIP
    panel.sameFaction = CreateToggle(nil, function()
        form.sameFaction = not form.sameFaction
    end)

    panel.status = panel:CreateFontString(nil, "OVERLAY", "SorterClassic_FontRegular")
    panel.status:SetWidth(CONTENT_WIDTH)
    panel.status:SetTextColor(1, 0.45, 0.35)

    panel.submit = addonTable.CreateFlatButton(panel, LIST_GROUP, (CONTENT_WIDTH - 6) / 2)
    addonTable.SetButtonPrimary(panel.submit)
    panel.submit:SetScript("OnClick", Submit)
    panel.cancel = addonTable.CreateFlatButton(panel, CANCEL, (CONTENT_WIDTH - 6) / 2)
    panel.cancel:SetScript("OnClick", function()
        panel:Hide()
    end)

    panel:SetScript("OnShow", function()
        BorrowTextBoxes()
        addonTable.UpdateAuxPanelAnchors()
        Refresh()
    end)
    panel:SetScript("OnHide", function()
        ReturnTextBoxes()
        for _, list in ipairs(panel.dropdownLists) do
            list:Hide()
        end
    end)
    panel:RegisterEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
    panel:RegisterEvent("LFG_LIST_ENTRY_CREATION_FAILED")
    panel:RegisterEvent("GROUP_ROSTER_UPDATE")
    panel:SetScript("OnEvent", function(self, event)
        if event == "LFG_LIST_ENTRY_CREATION_FAILED" then
            if form.waiting then
                StopWaiting(true)
            end
        elseif event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" then
            local isListed = C_LFGList.HasActiveEntryInfo()
            if isListed and (form.waiting or not form.edit) or not isListed and form.edit and not form.waiting then
                form.waiting = nil
                form.edit = nil
                self:Hide()
            end
        elseif self:IsShown() then
            Refresh()
        end
    end)

    ApplyTheme()
    addonTable.RegisterSidePanel(panel)
    addonTable.RegisterThemeRefresh("listing_panel_theme", ApplyTheme)
end

-- Shows the rows the selected activity uses and stacks them from the top.
Refresh = function()
    local info = GetSelectedActivityInfo()
    local categoryInfo = GetCategoryInfo()
    local y = -46

    local function Place(row, isUsed, gap, x)
        row:SetShown(isUsed and true or false)
        if isUsed then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", panel, "TOPLEFT", PADDING + (x or 0), y)
            y = y - row:GetHeight() - (gap or 6)
        end
    end

    local canChoose = categoryInfo and not categoryInfo.autoChooseActivity
    local isGrouped = form.groupID and form.groupID ~= 0
    panel.target.caption:SetText(form.category and TARGET_CAPTIONS[form.category.categoryID] or L["Activity"])
    Place(panel.category, true, nil, CAPTION_WIDTH)
    Place(panel.target, canChoose, nil, CAPTION_WIDTH)
    Place(panel.difficulty, canChoose and isGrouped, nil, CAPTION_WIDTH)
    Place(panel.playstyle, true, 10, CAPTION_WIDTH)
    for _, dropdown in ipairs({ panel.category, panel.target, panel.difficulty, panel.playstyle }) do
        dropdown:RefreshSelection()
    end
    for _, dropdown in ipairs({ panel.category, panel.target, panel.difficulty }) do
        dropdown:SetEnabled(not form.edit)
        dropdown:SetAlpha(form.edit and 0.6 or 1)
    end

    Place(panel.nameLabel, true, 3)
    Place(panel.nameHost, true, 8)
    Place(panel.descriptionLabel, true, 3)
    Place(panel.descriptionHost, true, 10)
    if borrowed then
        -- Blizzard's lock button and tooltips read the selection from the box's parent.
        for _, host in ipairs({ panel.nameHost, panel.descriptionHost }) do
            host.selectedActivity = form.activityID
            host.selectedCategory = form.category and form.category.categoryID
        end
        local isLocked = IsTextLocked()
        borrowed.description:UpdateEnabledState()
        borrowed.name:UpdateEnabledState()
        borrowed.name:SetEnabled(not isLocked and not (form.edit and form.edit.questID))
        if borrowed.name.Instructions then
            borrowed.name.Instructions:SetText(info and UsesGeneratedTitle(info) and L["Leave empty for the game's own title"] or "")
        end
    end

    for _, requirement in ipairs(REQUIREMENTS) do
        Place(panel.requirements[requirement.key], info and requirement.IsUsed(info), 4)
    end
    if panel.voice then
        Place(panel.voice, true, 8, CAPTION_WIDTH)
        panel.voice:RefreshSelection()
    end

    Place(panel.private, true, 2)
    addonTable.ApplyToggleVisual(panel.private.box, panel.private.label, form.private)

    local factionRule = GetFactionRule()
    Place(panel.sameFaction, factionRule ~= "hidden", 2)
    if factionRule ~= "hidden" then
        local _, faction = UnitFactionGroup("player")
        local isForced = factionRule == "forced"
        panel.sameFaction.label:SetText(LFG_LIST_CROSS_FACTION:format(faction))
        panel.sameFaction.tooltip = (isForced and LFG_LIST_CROSS_FACTION_DISABLE_TOOLTIP or LFG_LIST_CROSS_FACTION_TOOLTIP):format(faction)
        panel.sameFaction:SetEnabled(not isForced)
        panel.sameFaction:SetAlpha(isForced and 0.6 or 1)
        addonTable.ApplyToggleVisual(panel.sameFaction.box, panel.sameFaction.label, isForced or form.sameFaction)
    end

    local reason = GetBlockedReason()
    if form.waiting then
        panel.status:SetText(LFG_LIST_CREATING_ENTRY)
    elseif reason then
        panel.status:SetText(reason)
    else
        panel.status:SetText(form.failed and L["Blizzard did not accept this listing. Check the fields and try again."] or "")
    end
    y = y - 6
    Place(panel.status, panel.status:GetText() and panel.status:GetText() ~= "", 8)

    local canSubmit = not reason and not form.waiting
    panel.title:SetText(form.edit and L["Edit Listing"] or START_A_GROUP)
    panel.submit:SetLabel(form.edit and DONE_EDITING or LIST_GROUP)
    panel.submit:SetEnabled(canSubmit)
    panel.submit:SetAlpha(canSubmit and 1 or 0.5)
    panel.submit:ClearAllPoints()
    panel.submit:SetPoint("TOPLEFT", panel, "TOPLEFT", PADDING, y)
    panel.cancel:ClearAllPoints()
    panel.cancel:SetPoint("LEFT", panel.submit, "RIGHT", 6, 0)
    panel:SetHeight(-y + 22 + PADDING)
end

local function ShowPanel()
    addonTable.HideSidePanels()
    panel:Show()
end

local function PreparePanel()
    if not LFGListFrame then
        C_AddOns.LoadAddOn("Blizzard_GroupFinder")
    end
    if not panel then
        CreatePanel()
    end
    form.failed = nil
end

local function SetRequirementText(key, value)
    panel.requirements[key].box:SetText(value and value > 0 and tostring(value) or "")
end

-- Opens the form for the category the player is browsing, or closes it.
function addonTable.ToggleListingPanel()
    if panel and panel:IsShown() then
        panel:Hide()
        return
    end
    PreparePanel()

    local config = addonTable.GetBrowserCategoryConfig()
    local browsed = FindListingCategory(config.categoryID, bit.bor(config.preferredFilters or 0, bit.band(config.filters or 0, RECOMMENDED_MASK)))
        or GetListingCategories()[1]
    -- Coming back to the same category with the same key keeps what was filled in.
    if browsed and (form.wasEdit or not form.category or form.browsedID ~= browsed.id or form.keyActivityID ~= GetKeyActivity()) then
        form.playstyle = OakLFGSorterDB.listingPlaystyle or Enum.LFGEntryGeneralPlaystyle.FunRelaxed
        form.private = false
        form.sameFaction = false
        form.voiceMode = LFGVoiceChatUtil and LFGVoiceChatUtil.GetDefaultVoiceMode() or 0
        for _, requirement in ipairs(REQUIREMENTS) do
            SetRequirementText(requirement.key)
        end
        SelectCategory(browsed)
        form.browsedID = browsed.id
    end
    form.edit = nil
    form.wasEdit = nil
    ShowPanel()
    if IsNameEmpty() then
        FillTitle()
    end
end

-- Opens the form with the active listing filled in.
function addonTable.EditCurrentListing()
    if panel and panel:IsShown() then
        panel:Hide()
        return
    end
    local entry = C_LFGList.GetActiveEntryInfo()
    if not entry then
        return
    end
    if not addonTable.CanAccessTable(entry) or not addonTable.CanAccessValue(entry.requiredItemLevel) then
        UIErrorsFrame:AddMessage(L["The game hides your listing's details right now. Try again after the fight."], 1, 0.35, 0.35)
        return
    end
    local activityID = entry.activityIDs[1]
    local info = C_LFGList.GetActivityInfoTable(activityID)
    if not info then
        return
    end

    PreparePanel()
    form.edit = entry
    form.wasEdit = true
    form.category = FindListingCategory(info.categoryID, bit.band(info.filters, bit.bor(SIDE_MASK, RECOMMENDED_MASK)))
    SelectActivity(activityID)
    form.playstyle = entry.generalPlaystyle ~= Enum.LFGEntryGeneralPlaystyle.None and entry.generalPlaystyle or nil
    form.private = entry.privateGroup
    form.sameFaction = not entry.isCrossFactionListing
    form.voiceMode = entry.voiceMode or 0
    SetRequirementText("dungeonScore", entry.requiredDungeonScore)
    SetRequirementText("pvpRating", entry.requiredPvpRating)
    SetRequirementText("itemLevel", entry.requiredItemLevel)
    SetRequirementText("pvpItemLevel", entry.requiredItemLevel)
    C_LFGList.CopyActiveEntryInfoToCreationFields()
    ShowPanel()
end
