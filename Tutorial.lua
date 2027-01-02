local _, addonTable = ...

local OAK_LFG = addonTable.OAK_LFG
if not OAK_LFG then
    return
end

local L = addonTable.L
local FLAT = addonTable.FLAT_TEX

local WIDTH = 350
local STEP_HEIGHT = 156
local MARGIN = 16
local ROW_GAP = 32

-- Help is a menu of short topics. A step explains one thing and outlines it:
--   target  returns the first and last frame to outline
--   column  outlines a whole column of the list instead, by its sort key
--   panel   the side panel the step needs. It opens with the step
-- Help never searches, lists, queues or signs up by itself. An outline belongs
-- to the frame it surrounds, so it disappears when that frame is hidden.
local targets = addonTable.HelpTargets
local IS_MODERN = addonTable.IsModernTheme()

local function Target(first, last)
    return function()
        return targets[first], targets[last or first]
    end
end

local function PanelTarget(panelName, first, last)
    return function()
        local panel = addonTable[panelName]
        return panel and panel[first], panel and panel[last or first]
    end
end

local function OptionTarget(label)
    return function()
        return addonTable.OptionsPanel.controlsByLabel[label]
    end
end

local PANELS = {
    filters = {
        Get = function()
            return addonTable.GetCurrentViewMode() == "browser" and addonTable.BrowserFilterPanel or addonTable.FilterPanel
        end,
        Toggle = function() targets.filters:Click() end,
    },
    listing = { Get = function() return addonTable.ListingPanel end, Toggle = function() addonTable.ToggleListingPanel() end },
    queue = { Get = function() return addonTable.QueuePanel end, Toggle = function() addonTable.ToggleQueuePanel("dungeon") end },
    options = { Get = function() return addonTable.OptionsPanel end, Toggle = function() addonTable.ToggleOptionsPanel() end },
    -- Its own toggle also remembers whether the panel stays open next time.
    mythic = {
        Get = function() return addonTable.MythicPlusPanel end,
        Toggle = addonTable.ToggleMythicPlusPanel,
        Close = addonTable.ToggleMythicPlusPanel,
    },
}

-- The two themes keep their buttons in different places, so each has its own tour
-- of the window, and a few steps are worded for the theme in use.
local WINDOW_TOPIC = IS_MODERN and {
    key = "window", label = L["Find your way around"], steps = {
        { title = L["Everything is on the left"], target = Target("navFirst", "mythic"),
            text = L["Groups is the list you browse. The others open the dungeon, raid and PvP queues and your Mythic+ overview beside the window."] },
        { title = L["Links and options"], target = Target("navLinks", "navOptions"),
            text = L["Links has Oak's community pages and supporters. Options changes how Oak looks and works. The same options are in Blizzard's settings, under AddOns."] },
        { title = L["Work the list"], target = Target("category", "filters"),
            text = L["Choose a category, search again with Refresh, and narrow the list with Filters. Start a Group is on the right."] },
    },
} or {
    key = "windowClassic", label = L["Find your way around"], steps = {
        { title = L["Work the list"], target = Target("category", "filters"),
            text = L["Choose a category, search again with Refresh, and narrow the list with Filters."] },
        { title = L["Everything else is down here"], target = Target("footerFirst", "footerLast"),
            text = L["LFG is the Dungeon Finder and LFR the Raid Finder. M+ shows your season, the gear opens Options, List starts your own group, and PvP opens the PvP queues."] },
        { title = L["Move and resize"], target = function() return OAK_LFG.TitleContainer end,
            text = L["Drag the top of the window to move it, and the bottom right corner to resize it. Side panels open beside it and move along."] },
    },
}

local TOPICS = {
    WINDOW_TOPIC,
    { key = "join", label = L["Find a group to join"], steps = {
        { title = L["Choose what to run"], target = Target("category", "refresh"),
            text = L["Pick a category here: dungeons, raids, delves, PvP and more. Refresh searches again. The game only allows a search when you click, so Oak never does it for you."] },
        { title = L["See who is in the group"], column = "ilvl",
            text = L["Small groups show tank, healer, then three damage dealers. A faded spot is one the group still needs. Raids show how many of each role they have."] },
        { title = L["Sign up"], target = Target("list"),
            text = L["Click the green check on a row to sign up, and the red X to cancel. Groups you've signed up for stay at the top of the list."] },
        { title = L["Sign up faster"], target = Target("quickSignUp"),
            text = L["Turn on Quick Sign Up and pick your roles to skip Blizzard's sign-up window. Hold Shift when you click if you want that window for one group."] },
    } },
    { key = "list", label = L["Start your own group"], steps = {
        { title = L["Open the form"], target = Target("startGroup"),
            text = L["This button opens Oak's listing form beside the window. It starts on the category you're browsing."] },
        { title = L["Say what you're running"], panel = "listing", target = PanelTarget("ListingPanel", "category", "playstyle"),
            text = L["Pick the category, the activity and a playstyle. Oak remembers your last playstyle. With a keystone in your bags, Oak picks its dungeon and the game writes the title for you."] },
        { title = L["Add the details"], panel = "listing", target = PanelTarget("ListingPanel", "nameHost", "descriptionHost"),
            text = L["Type a title and details here. The game doesn't let addons write these for you, apart from the keystone title."] },
        { title = L["List it"], panel = "listing", target = PanelTarget("ListingPanel", "submit"),
            text = L["Nobody sees your group until you click this. Oak then shows the players who apply, where you can invite or decline them. Edit and Delist are at the top."] },
    } },
    { key = "queue", label = L["Queue for dungeons, raids and PvP"], steps = {
        { title = L["Open the queues"], target = Target("queueFirst", "queueLast"),
            text = IS_MODERN and L["These open the Dungeon Finder, the Raid Finder and the PvP queues, all in one panel."]
                or L["LFG opens the Dungeon Finder and LFR opens the Raid Finder. PvP, further right, opens the PvP queues. All three share one panel."] },
        { title = L["Pick roles and join"], panel = "queue", target = PanelTarget("QueuePanel", "join"),
            text = L["Choose your roles at the top and check what you want in the list. An arrow opens a section with more to pick from, and Select All picks every dungeon in it. Normal and Heroic dungeons have their own sections. Then click here. Raid wings are joined one at a time, each with its own Join button. Leave All Queues, which appears once you are in a queue, leaves every dungeon and raid queue. PvP queues can't be joined during combat."] },
    } },
    { key = "filters", label = L["Filter and sort the list"], steps = {
        { title = L["Narrow it down"], panel = "filters", target = Target("filters"),
            text = L["Filters opens this panel. Its number shows how many filters are on, and the x beside it resets them all. What it offers depends on the category. After you change dungeons, difficulty or rating, click Refresh to search with them."] },
        { title = L["Sort by any column"], column = "rating",
            text = L["Click a column's heading to sort by it, and click again to turn the order around."] },
        { title = L["See more about a group"], target = Target("list"),
            text = L["Point at a row for its members and details. Right-click it to whisper the leader or report the group."] },
    } },
    { key = "mythic", label = L["Mythic+ and party keys"], steps = {
        { title = L["Your season at a glance"], panel = "mythic", target = Target("mythic"),
            text = L["This panel shows your score, your best runs, this week's affixes and your vault. Click a dungeon you can teleport to and you're on your way."] },
        { title = L["Your party's keys"], target = function() return addonTable.PartyKeysPanel end,
            text = L["Below the window you'll see your party's keystones, when their addons share them. You can turn this off in Options."] },
    } },
    { key = "options", label = L["Make Oak your own"], steps = {
        { title = L["Pick a look"], panel = "options", target = OptionTarget(L["Theme"]),
            text = L["Choose the modern or the classic theme. Modern also has several styles and accent colors. Changing the theme reloads your interface, and Oak asks before it does."] },
        { title = L["Set the size"], panel = "options", target = OptionTarget(L["Scale"]),
            text = L["Scale makes everything bigger or smaller. You can also drag the bottom corner of the window to resize it."] },
        { title = L["Open Oak your way"], panel = "options", target = OptionTarget(L["LFG Eye Opens Oak"]),
            text = L["Turn this on to open Oak with Blizzard's LFG eye. You can also use the minimap button, a keybind, or type /lfg."] },
    } },
}

local help, outline
local topic, stepIndex
local openedPanel

-- Closes a side panel only if Help was the one that opened it.
local function CloseOpenedPanel(except)
    if openedPanel and openedPanel ~= except then
        local entry = PANELS[openedPanel]
        openedPanel = nil
        local panel = entry.Get()
        if panel and panel:IsShown() then
            if entry.Close then
                entry.Close()
            else
                panel:Hide()
            end
        end
    end
end

local function OpenPanel(name)
    local panel = PANELS[name].Get()
    if not (panel and panel:IsShown()) then
        PANELS[name].Toggle()
        openedPanel = name
    end
end

local function PlaceOutline(step)
    outline:Hide()
    outline:ClearAllPoints()
    local first, last
    if step and step.column then
        first = targets.GetHeader(step.column)
        if first then
            outline:SetPoint("TOPLEFT", first, "TOPLEFT", -2, 2)
            outline:SetPoint("BOTTOMRIGHT", first, "BOTTOMRIGHT", 2, targets.list:GetBottom() - first:GetBottom())
        end
    elseif step then
        first, last = step.target()
        if first then
            outline:SetPoint("TOPLEFT", first, "TOPLEFT", -4, 4)
            outline:SetPoint("BOTTOMRIGHT", last or first, "BOTTOMRIGHT", 4, -4)
        end
    end
    if first then
        outline:SetParent(first:GetParent())
        outline:SetFrameLevel(first:GetParent():GetFrameLevel() + 30)
        outline:SetShown(first:IsShown())
    end
end

local function Refresh()
    local step = topic and topic.steps[stepIndex]
    local isLast = step and stepIndex == #topic.steps
    local learned = OakLFGSorterDB.helpLearned

    CloseOpenedPanel(step and step.panel)
    if step and step.panel then
        OpenPanel(step.panel)
    end
    if isLast then
        learned[topic.key] = true
    end

    help.title:SetText(step and step.title or L["What would you like to learn?"])
    help.text:SetText(step and step.text or L["Pick a topic. Each one is a few short steps."])
    help.count:SetText(step and string.format("%d / %d", stepIndex, #topic.steps) or "")
    for _, row in ipairs(help.topics) do
        row:SetShown(not step)
        row.done:SetShown(learned[row.topic.key] == true)
    end
    help.menu:SetShown(step ~= nil)
    help.back:SetShown(step ~= nil and stepIndex > 1)
    help.next:SetShown(step ~= nil)
    help.next:SetLabel(isLast and DONE or NEXT)
    help:SetHeight(step and STEP_HEIGHT or 78 + #TOPICS * ROW_GAP)
    PlaceOutline(step)
end

local function ShowMenu()
    topic, stepIndex = nil, nil
    Refresh()
end

local function CreateHelp()
    help = CreateFrame("Frame", nil, OAK_LFG, "BackdropTemplate")
    help:Hide()
    help:SetWidth(WIDTH)
    help:SetPoint("CENTER", OAK_LFG, "CENTER", 0, -36)
    help:SetFrameLevel(OAK_LFG:GetFrameLevel() + 60)
    help:EnableMouse(true)
    help:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })

    outline = CreateFrame("Frame", nil, OAK_LFG, "BackdropTemplate")
    outline:SetBackdrop({ edgeFile = FLAT, edgeSize = 2 })

    help.title = help:CreateFontString(nil, "OVERLAY", "SorterClassic_FontLarge")
    help.title:SetPoint("TOPLEFT", MARGIN, -14)
    help.text = help:CreateFontString(nil, "OVERLAY", "SorterClassic_FontRegular")
    help.text:SetPoint("TOPLEFT", MARGIN, -40)
    help.text:SetWidth(WIDTH - MARGIN * 2)
    help.text:SetJustifyH("LEFT")
    help.count = help:CreateFontString(nil, "OVERLAY", "SorterClassic_FontSmall")
    help.count:SetPoint("TOPRIGHT", -44, -17)

    local close = CreateFrame("Button", nil, help, "UIPanelCloseButtonNoScripts")
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", function() help:Hide() end)

    help.topics = {}
    for index, entry in ipairs(TOPICS) do
        local row = addonTable.CreateFlatButton(help, entry.label, WIDTH - MARGIN * 2)
        row:SetHeight(26)
        row:SetPoint("TOPLEFT", MARGIN, -64 - (index - 1) * ROW_GAP)
        row.topic = entry
        row.done = row:CreateTexture(nil, "OVERLAY")
        row.done:SetSize(14, 14)
        row.done:SetPoint("RIGHT", -8, 0)
        row.done:SetAtlas("common-icon-checkmark")
        row:SetScript("OnClick", function()
            topic, stepIndex = entry, 1
            Refresh()
        end)
        help.topics[index] = row
    end

    help.menu = addonTable.CreateFlatButton(help, L["All Topics"], 90)
    help.menu:SetPoint("BOTTOMLEFT", MARGIN, 14)
    help.menu:SetScript("OnClick", ShowMenu)

    help.next = addonTable.CreateFlatButton(help, NEXT, 76)
    addonTable.SetButtonPrimary(help.next)
    help.next:SetPoint("BOTTOMRIGHT", -MARGIN, 14)
    help.next:SetScript("OnClick", function()
        if stepIndex == #topic.steps then
            ShowMenu()
        else
            stepIndex = stepIndex + 1
            Refresh()
        end
    end)

    help.back = addonTable.CreateFlatButton(help, BACK, 64)
    help.back:SetPoint("RIGHT", help.next, "LEFT", -6, 0)
    help.back:SetScript("OnClick", function()
        stepIndex = stepIndex - 1
        Refresh()
    end)

    help:SetScript("OnHide", function()
        -- Also runs when Oak itself closes, so Help is not left open behind it.
        help:Hide()
        outline:Hide()
        CloseOpenedPanel()
    end)

    local function ApplyColors()
        local accent, background = addonTable.ClassColor, addonTable.OAK_COLOR_BG
        help:SetBackdropColor(background[1], background[2], background[3], 1)
        help:SetBackdropBorderColor(accent.r, accent.g, accent.b, 1)
        outline:SetBackdropColor(0, 0, 0, 0)
        outline:SetBackdropBorderColor(accent.r, accent.g, accent.b, 1)
        help.title:SetTextColor(accent.r, accent.g, accent.b)
        help.text:SetTextColor(0.92, 0.92, 0.92)
        help.count:SetTextColor(0.7, 0.7, 0.7)
    end
    ApplyColors()
    addonTable.RegisterThemeRefresh("help_panel", ApplyColors)
end

function addonTable.ToggleHelp()
    if help and help:IsShown() then
        help:Hide()
        return
    end
    if not help then
        CreateHelp()
    end
    OakLFGSorterDB.helpLearned = OakLFGSorterDB.helpLearned or {}
    OAK_LFG:Show()
    help:Show()
    ShowMenu()
end

-- The button, in the top right corner of the window.
local button = CreateFrame("Button", nil, OAK_LFG)
button:SetSize(24, 24)
button:SetFrameLevel(OAK_LFG:GetFrameLevel() + 20)
button.text = button:CreateFontString(nil, "OVERLAY", "SorterClassic_FontLarge")
button.text:SetPoint("CENTER")
button.text:SetText("?")
button.text:SetTextColor(0.75, 0.75, 0.75)
if IS_MODERN then
    button:SetPoint("TOPRIGHT", OAK_LFG, "TOPRIGHT", -34, -8)
else
    button:SetPoint("RIGHT", OAK_LFG.CloseButton, "LEFT", -2, 0)
end
button:SetScript("OnEnter", function(self)
    local accent = addonTable.ClassColor
    self.text:SetTextColor(accent.r, accent.g, accent.b)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(L["Help"], 1, 1, 1)
    GameTooltip:AddLine(L["Short guides to everything Oak can do."], 1, 1, 1, true)
    GameTooltip:Show()
end)
button:SetScript("OnLeave", function(self)
    self.text:SetTextColor(0.75, 0.75, 0.75)
    GameTooltip:Hide()
end)
button:SetScript("OnClick", addonTable.ToggleHelp)

-- Help introduces itself once in each theme, the first time the window opens in a
-- calm moment.
local SEEN_KEY = IS_MODERN and "helpSeen" or "helpSeenClassic"
OAK_LFG:HookScript("OnShow", function()
    if not OakLFGSorterDB[SEEN_KEY] and not InCombatLockdown() and not addonTable.IsInInstance() then
        OakLFGSorterDB[SEEN_KEY] = true
        C_Timer.After(0.5, function()
            if OAK_LFG:IsShown() and not (help and help:IsShown()) then
                addonTable.ToggleHelp()
            end
        end)
    end
end)
