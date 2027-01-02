local _, addonTable = ...
local L = addonTable.L
local OAK_LFG = addonTable.OAK_LFG

-- Everything only the modern theme draws: icons, panel headers, sliders,
-- scroll bars, and the main window's header and navigation rail.

addonTable.ICON_SHEET = "Interface\\AddOns\\OakLFGSorter\\Media\\Icons.png"
local MEDIA = "Interface\\AddOns\\OakLFGSorter\\Media\\"
local FLAT = "Interface\\Buttons\\WHITE8X8"
local PANEL_HEADER_HEIGHT = 36

-- Icons.png is a 4x4 sheet.
local ICONS = {
    groups = 0, dungeon = 1, raid = 2, pvp = 3,
    keystone = 4, heart = 5, options = 6, close = 7,
    chevron = 8, refresh = 9, filter = 10, plus = 11,
    help = 12, check = 13, diamond = 14, edit = 15,
}

function addonTable.SetIcon(texture, name, isFlipped)
    local index = ICONS[name]
    local left, top = (index % 4) / 4, math.floor(index / 4) / 4
    local bottom = top + 0.25
    if isFlipped then
        top, bottom = bottom, top
    end
    texture:SetTexture(addonTable.ICON_SHEET, nil, nil, "TRILINEAR")
    texture:SetTexCoord(left, left + 0.25, top, bottom)
end

local function SetAccent(texture, alpha)
    local accent = addonTable.ClassColor
    texture:SetVertexColor(accent.r, accent.g, accent.b, alpha or 1)
end

local function CreateLine(parent, layer)
    local line = parent:CreateTexture(nil, layer or "BORDER")
    line:SetTexture(FLAT)
    line:SetHeight(1)
    return line
end

-- Puts an icon in front of a button's label.
function addonTable.SetButtonIcon(button, name)
    if not addonTable.IsModernTheme() then
        return
    end
    button.icon = button.icon or button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(14, 14)
    button.icon:SetPoint("LEFT", button, "LEFT", 8, 0)
    addonTable.SetIcon(button.icon, name)
    button.text:ClearAllPoints()
    button.text:SetPoint("LEFT", button.icon, "RIGHT", 5, 0)
    if button.OakPrimary then
        button.icon:SetVertexColor(0.07, 0.06, 0.04)
    end
    button:RefreshAutoWidth()
end

-- The night forest behind a title. The picture takes the style's tint and the
-- leaves and fireflies take the accent color. It is clipped to the header.
local function CreateArt(parent, height, width)
    local art = CreateFrame("Frame", nil, parent)
    art:SetClipsChildren(true)
    art:SetHeight(height)

    art.picture = art:CreateTexture(nil, "BACKGROUND")
    art.picture:SetTexture(MEDIA .. "HeaderArt.png")
    art.glow = art:CreateTexture(nil, "BORDER")
    art.glow:SetTexture(MEDIA .. "HeaderGlow.png")
    for _, texture in ipairs({ art.picture, art.glow }) do
        texture:SetPoint("TOPRIGHT")
        texture:SetSize(width, width / 8)
    end

    function art:Refresh()
        local tint = addonTable.OAK_COLOR_ART
        self.picture:SetVertexColor(tint[1], tint[2], tint[3])
        SetAccent(self.glow, 0.9)
    end
    return art
end

-- An accent line that fades out to the right, over a full hairline.
local function CreateHeaderRule(parent)
    local rule = CreateLine(parent, "ARTWORK")
    rule.accent = CreateLine(parent, "OVERLAY")
    rule.accent:SetPoint("TOPLEFT", rule)
    rule.accent:SetPoint("BOTTOMLEFT", rule)
    rule.accent:SetWidth(180)

    function rule:Refresh()
        local accent = addonTable.ClassColor
        self:SetVertexColor(unpack(addonTable.OAK_COLOR_BORDER))
        self.accent:SetGradient("HORIZONTAL", CreateColor(accent.r, accent.g, accent.b, 1), CreateColor(accent.r, accent.g, accent.b, 0))
    end
    return rule
end

local function CreateCloseButton(parent, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(24, 24)
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(16, 16)
    button.icon:SetPoint("CENTER")
    addonTable.SetIcon(button.icon, "close")
    button.icon:SetAlpha(0.65)
    button:SetScript("OnEnter", function(self)
        self.icon:SetAlpha(1)
        SetAccent(self.icon)
    end)
    button:SetScript("OnLeave", function(self)
        self.icon:SetAlpha(0.65)
        self.icon:SetVertexColor(1, 1, 1)
    end)
    button:SetScript("OnClick", onClick)
    return button
end

-- Side panels ---------------------------------------------------------------

function addonTable.ApplyModernPanel(panel, title, hasOwnCorner)
    if not panel.OakHeader then
        local art = CreateArt(panel, PANEL_HEADER_HEIGHT, 560)
        art:SetPoint("TOPLEFT", 1, -1)
        art:SetPoint("TOPRIGHT", -1, -1)
        art:SetFrameLevel(panel:GetFrameLevel())
        panel.OakHeader = art

        local rule = CreateHeaderRule(panel)
        rule:SetPoint("TOPLEFT", 1, -PANEL_HEADER_HEIGHT)
        rule:SetPoint("TOPRIGHT", -1, -PANEL_HEADER_HEIGHT)
        panel.OakRule = rule

        if not hasOwnCorner then
            local close = CreateCloseButton(panel, function() panel:Hide() end)
            close:SetPoint("TOPRIGHT", -6, -6)
        end
    end

    panel.OakHeader:Refresh()
    panel.OakRule:Refresh()
    panel:SetBackdropBorderColor(unpack(addonTable.OAK_COLOR_BORDER))

    if title then
        title:ClearAllPoints()
        title:SetPoint("LEFT", panel, "TOPLEFT", 14, -PANEL_HEADER_HEIGHT / 2)
        title:SetFontObject("SorterClassic_FontLarge")
        title:SetTextColor(1, 1, 1)
    end
end

-- Small controls ------------------------------------------------------------

function addonTable.ApplyModernSlider(slider)
    if not slider.OakTrack then
        if slider.NineSlice then
            slider.NineSlice:Hide()
        end
        slider.OakTrack = CreateLine(slider, "BACKGROUND")
        slider.OakTrack:SetPoint("LEFT")
        slider.OakTrack:SetPoint("RIGHT")
        slider.OakTrack:SetHeight(3)
    end
    slider:SetThumbTexture(FLAT)
    local thumb = slider:GetThumbTexture()
    thumb:SetSize(8, 14)
    SetAccent(thumb)

    if not slider.OakFill then
        slider.OakFill = CreateLine(slider, "BORDER")
        slider.OakFill:SetPoint("LEFT")
        slider.OakFill:SetPoint("RIGHT", thumb, "CENTER")
        slider.OakFill:SetHeight(3)
    end
    slider.OakTrack:SetVertexColor(unpack(addonTable.OAK_COLOR_BORDER))
    SetAccent(slider.OakFill, 0.7)
    return thumb
end

-- Blizzard's dropdown with Oak's flat look. Its own art is hidden by alpha,
-- because the template swaps the arrow on hover.
function addonTable.ApplyModernDropdown(dropdown)
    dropdown.Background:SetAlpha(0)
    dropdown.Arrow:SetAlpha(0)
    dropdown:SetHeight(22)

    local fill = CreateFrame("Frame", nil, dropdown, "BackdropTemplate")
    fill:SetAllPoints()
    fill:SetFrameLevel(math.max(dropdown:GetFrameLevel() - 1, 0))
    fill:SetBackdrop(addonTable.GetBackdropStyle("button"))

    local arrow = dropdown:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(14, 14)
    arrow:SetPoint("RIGHT", -5, 0)
    addonTable.SetIcon(arrow, "chevron")

    dropdown.Text:SetFontObject("SorterClassic_FontRegular")
    dropdown.Text:ClearAllPoints()
    dropdown.Text:SetPoint("LEFT", 8, 0)
    dropdown.Text:SetPoint("RIGHT", arrow, "LEFT", -4, 0)

    addonTable.RegisterThemeRefresh("dropdown_" .. tostring(dropdown), function()
        fill:SetBackdropColor(unpack(addonTable.OAK_COLOR_PANE))
        fill:SetBackdropBorderColor(unpack(addonTable.OAK_COLOR_BORDER))
        SetAccent(arrow)
    end)
end

-- Hides Blizzard's pieces by alpha, because the bar swaps their art on hover.
local function HideRegions(frame)
    for _, region in ipairs({ frame:GetRegions() }) do
        if region ~= frame.OakBar then
            region:SetAlpha(0)
        end
    end
end

function addonTable.ApplyModernScrollBar(scrollBar)
    local thumb = scrollBar.Track and scrollBar.Track.Thumb
    if not thumb then
        return
    end
    if not thumb.OakBar then
        thumb.OakBar = thumb:CreateTexture(nil, "OVERLAY")
        thumb.OakBar:SetTexture(FLAT)
        thumb.OakBar:SetPoint("TOP")
        thumb.OakBar:SetPoint("BOTTOM")
        thumb.OakBar:SetWidth(4)
        HideRegions(thumb)
        HideRegions(scrollBar.Track)
        scrollBar.Back:SetAlpha(0)
        scrollBar.Forward:SetAlpha(0)
    end
    SetAccent(thumb.OakBar, 0.55)
end

if not addonTable.IsModernTheme() then
    return
end

-- Main window ---------------------------------------------------------------

local RAIL_WIDTH = 64
local HEADER_HEIGHT = 54

-- How far the window reaches past OAK_LFG's left edge.
addonTable.LeftInset = RAIL_WIDTH

local shell = addonTable.ModernShell
shell:ClearAllPoints()
shell:SetPoint("TOPLEFT", OAK_LFG, "TOPLEFT", -RAIL_WIDTH, 0)
shell:SetPoint("BOTTOMRIGHT")

local header = CreateFrame("Frame", nil, OAK_LFG)
header:SetPoint("TOPLEFT")
header:SetPoint("TOPRIGHT")
header:SetHeight(HEADER_HEIGHT)

local art = CreateArt(header, 96, 768)
art:SetPoint("TOPLEFT", 1, -1)
art:SetPoint("TOPRIGHT", -1, -1)
art:SetFrameLevel(OAK_LFG:GetFrameLevel())

local rule = CreateHeaderRule(header)
rule:SetPoint("BOTTOMLEFT")
rule:SetPoint("BOTTOMRIGHT", -1, 0)

local title = header:CreateFontString(nil, "OVERLAY", "SorterClassic_FontTitle")
title:SetPoint("TOPLEFT", 18, -10)
title:SetPoint("TOPRIGHT", -44, -10)
title:SetJustifyH("LEFT")
title:SetWordWrap(false)

local subtitle = header:CreateFontString(nil, "OVERLAY", "SorterClassic_FontSmall")
subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
subtitle:SetPoint("TOPRIGHT", title, "BOTTOMRIGHT", 0, -3)
subtitle:SetJustifyH("LEFT")
subtitle:SetWordWrap(false)

function addonTable.SetModernTitle(text, detail)
    title:SetText(text)
    if detail then
        subtitle:SetText(detail)
    end
end

local close = CreateCloseButton(header, function() OAK_LFG:Hide() end)
close:SetPoint("TOPRIGHT", -8, -8)

-- Navigation ----------------------------------------------------------------

local rail = CreateFrame("Frame", nil, OAK_LFG)
rail:SetPoint("TOPRIGHT", OAK_LFG, "TOPLEFT")
rail:SetPoint("BOTTOMRIGHT", OAK_LFG, "BOTTOMLEFT")
rail:SetWidth(RAIL_WIDTH)

rail.shade = rail:CreateTexture(nil, "BACKGROUND")
rail.shade:SetTexture(FLAT)
rail.shade:SetPoint("TOPLEFT", 1, -1)
rail.shade:SetPoint("BOTTOMRIGHT", 0, 1)
rail.shade:SetVertexColor(0, 0, 0, 0.28)

rail.edge = CreateLine(rail)
rail.edge:SetPoint("TOPRIGHT")
rail.edge:SetPoint("BOTTOMRIGHT")
rail.edge:SetWidth(1)

rail.logo = rail:CreateTexture(nil, "ARTWORK")
rail.logo:SetSize(42, 42)
rail.logo:SetPoint("TOP", 0, -8)
rail.logo:SetTexture(addonTable.GetOakLogo())

for _, frame in ipairs({ header, rail }) do
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function() OAK_LFG:GetScript("OnDragStart")(OAK_LFG) end)
    frame:SetScript("OnDragStop", function() OAK_LFG:GetScript("OnDragStop")(OAK_LFG) end)
end

local function IsQueueTab(tab)
    return function() return addonTable.GetQueuePanelTab() == tab end
end

local NAVIGATION = {
    {
        icon = "groups", helpTarget = "navFirst", label = L["Groups"], tooltip = PREMADE_GROUPS or L["Groups"],
        OnClick = function() addonTable.HideSidePanels() end,
        IsActive = function() return addonTable.GetQueuePanelTab() == nil end,
    },
    {
        icon = "dungeon", helpTarget = "queueFirst", label = L["Dungeons"], tooltip = LOOKING_FOR_DUNGEON_PVEFRAME,
        OnClick = function() addonTable.ToggleQueuePanel("dungeon") end, IsActive = IsQueueTab("dungeon"),
    },
    {
        icon = "raid", label = L["Raids"], tooltip = RAID_FINDER_PVEFRAME,
        OnClick = function() addonTable.ToggleQueuePanel("raid") end, IsActive = IsQueueTab("raid"),
    },
    {
        icon = "pvp", helpTarget = "queueLast", label = L["PvP"], tooltip = PLAYER_V_PLAYER, isPvp = true,
        OnClick = function() addonTable.ToggleQueuePanel("pvp") end, IsActive = IsQueueTab("pvp"),
    },
    {
        icon = "keystone", helpTarget = "mythic", label = L["Mythic+ Short"], tooltip = L["Mythic+ Overview"],
        OnClick = function() addonTable.ToggleMythicPlusPanel() end,
        IsActive = function() return addonTable.MythicPlusPanel and addonTable.MythicPlusPanel:IsShown() end,
    },
    {
        icon = "options", helpTarget = "navOptions", label = L["Options"], tooltip = L["Options"], isBottom = true,
        OnClick = function() addonTable.ToggleOptionsPanel() end,
        IsActive = function() return addonTable.OptionsPanel and addonTable.OptionsPanel:IsShown() end,
    },
    {
        icon = "heart", helpTarget = "navLinks", label = L["Links"], tooltip = L["Supporters & Links"], isBottom = true,
        OnClick = function() addonTable.ToggleSupportersPanel() end,
        IsActive = function() return addonTable.SupportersPanel and addonTable.SupportersPanel:IsShown() end,
    },
}

local navButtons = {}

local function RefreshNavButton(button, isHovered)
    local isActive = button.entry.IsActive()
    local muted = addonTable.OAK_COLOR_TEXT_MUTED
    button.bg:SetShown(isActive or isHovered)
    button.bar:SetShown(isActive)
    if isActive then
        SetAccent(button.icon)
        SetAccent(button.bar)
        button.label:SetTextColor(1, 1, 1)
    elseif isHovered then
        button.icon:SetVertexColor(1, 1, 1)
        button.label:SetTextColor(1, 1, 1)
    else
        button.icon:SetVertexColor(muted[1], muted[2], muted[3])
        button.label:SetTextColor(muted[1], muted[2], muted[3])
    end
end

function addonTable.RefreshModernNavigation()
    for _, button in ipairs(navButtons) do
        RefreshNavButton(button, button:IsMouseOver())
    end
end

local topCount, bottomCount = 0, 0
for index, entry in ipairs(NAVIGATION) do
    local button = CreateFrame("Button", nil, rail)
    button.entry = entry
    button:SetSize(RAIL_WIDTH - 2, 48)
    if entry.isBottom then
        button:SetPoint("BOTTOM", 0, 4 + bottomCount * 48)
        bottomCount = bottomCount + 1
    else
        button:SetPoint("TOP", 0, -(HEADER_HEIGHT + 4) - topCount * 48)
        topCount = topCount + 1
    end

    button.bg = button:CreateTexture(nil, "BACKGROUND")
    button.bg:SetAllPoints()
    button.bg:SetTexture(FLAT)
    button.bg:SetVertexColor(1, 1, 1, 0.06)

    button.bar = button:CreateTexture(nil, "ARTWORK")
    button.bar:SetTexture(FLAT)
    button.bar:SetPoint("TOPLEFT")
    button.bar:SetPoint("BOTTOMLEFT")
    button.bar:SetWidth(2)

    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(22, 22)
    button.icon:SetPoint("TOP", 0, -6)
    addonTable.SetIcon(button.icon, entry.icon)

    button.label = button:CreateFontString(nil, "OVERLAY", "SorterClassic_FontSmall")
    button.label:SetPoint("TOP", button.icon, "BOTTOM", 0, -2)
    button.label:SetWidth(RAIL_WIDTH - 4)
    button.label:SetWordWrap(false)
    button.label:SetText(entry.label)

    button:SetScript("OnClick", entry.OnClick)
    button:SetScript("OnEnter", function(self)
        RefreshNavButton(self, true)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(entry.tooltip, 1, 1, 1)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function(self)
        RefreshNavButton(self, false)
        GameTooltip:Hide()
    end)
    if entry.isPvp then
        addonTable.PvpFooterButton = button
    end
    if entry.helpTarget then
        addonTable.HelpTargets[entry.helpTarget] = button
    end
    navButtons[index] = button
end

addonTable.RegisterThemeRefresh("modern_window", function()
    local border = addonTable.OAK_COLOR_BORDER
    art:Refresh()
    rule:Refresh()
    rail.edge:SetVertexColor(unpack(border))
    title:SetTextColor(1, 1, 1)
    subtitle:SetTextColor(unpack(addonTable.OAK_COLOR_TEXT_MUTED))
    addonTable.RefreshModernNavigation()
end)
