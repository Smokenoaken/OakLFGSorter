local _, addonTable = ...

local OAK_LFG = addonTable.OAK_LFG
if not OAK_LFG then
    return
end

local L = addonTable.L

local BINDING_COMMAND = "OAKLFGSORTER_TOGGLEBROWSER"
local COLUMN_WIDTH = 176
local COLUMN_GAP = 14

-- Every setting is described once here. Oak's options panel and its page in
-- Blizzard's settings both build their controls from these two columns.

local function SaveAndRedraw(key)
    return function(value)
        OakLFGSorterDB[key] = value
        addonTable.UpdateDisplay()
    end
end

local function FindLabel(options, id)
    for _, option in ipairs(options) do
        if option.id == id then
            return option.label
        end
    end
    return id
end

local function FormatPercent(value)
    return string.format("%d%%", value * 100 + 0.5)
end

StaticPopupDialogs["OAK_LFG_CHANGE_THEME"] = {
    text = L["Switch Oak to the %s theme?\n\nThis reloads your interface. Anything you're typing will be lost."],
    button1 = L["Switch and Reload"],
    button2 = CANCEL,
    OnAccept = function(_, theme) addonTable.SetThemeMode(theme) end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

local function AskToChangeTheme(theme)
    if theme ~= addonTable.GetThemeMode() then
        StaticPopup_Show("OAK_LFG_CHANGE_THEME", FindLabel(addonTable.ThemeModes, theme), nil, theme)
    end
end

local MYTHIC_SIDES = {
    { id = "RIGHT", label = L["Right of Oak"] },
    { id = "LEFT", label = L["Left of Oak"] },
}

local COLUMNS = {
    {
        { kind = "heading", label = L["General"] },
        {
            kind = "toggle", label = L["Show Regions"],
            tooltip = L["Show visible region tags in Oak rows and region details in tooltips. Region is derived from the leader realm, similar to Premade Regions."],
            Get = function() return OakLFGSorterDB.showRegions end,
            Set = SaveAndRedraw("showRegions"),
        },
        {
            kind = "toggle", label = L["Show Flags Instead of Tags"], indent = 16,
            tooltip = L["Show country-style flags instead of Oak's region tags. This uses realm lookup data provided by GroupfinderFlags when that addon is installed and enabled."],
            Get = function() return addonTable.ShouldShowRegionFlags() end,
            Set = SaveAndRedraw("showRegionFlags"),
            IsEnabled = function() return addonTable.ShouldShowRegions() and addonTable.CanShowRegionFlags() end,
        },
        {
            kind = "toggle", label = L["Show Spec Icons"],
            tooltip = L["Show specialization icons instead of abbreviated names in the applicant list."],
            Get = function() return OakLFGSorterDB.showSpecIcons end,
            Set = SaveAndRedraw("showSpecIcons"),
        },
        {
            kind = "toggle", label = L["Show Minimap Button"],
            tooltip = L["Show Oak's minimap button for quick access to the browser and options."],
            Get = function() return not OakLFGSorterDB.hideMinimapButton end,
            Set = function(value)
                OakLFGSorterDB.hideMinimapButton = not value
                addonTable.UpdateMinimapButtonVisibility()
            end,
        },
        {
            kind = "toggle", label = L["LFG Eye Opens Oak"],
            tooltip = L["Left-click Blizzard's LFG eye to open or close Oak. Right-click still opens its menu, where you can leave a queue."],
            Get = function() return OakLFGSorterDB.openFromEye end,
            Set = function(value)
                OakLFGSorterDB.openFromEye = value
                addonTable.UpdateEyes()
            end,
        },
        {
            kind = "toggle", label = L["Show Party Keys"],
            tooltip = L["Show the Party Keys panel while browsing dungeons or listing groups."],
            Get = function() return OakLFGSorterDB.showPartyKeys end,
            Set = function(value)
                OakLFGSorterDB.showPartyKeys = value
                addonTable.UpdatePartyKeysPanel()
            end,
        },
        {
            kind = "toggle", label = L["Tooltip on Cursor"],
            tooltip = L["When enabled, browser row tooltips follow the mouse cursor. When disabled, they anchor to the right of Oak's rightmost visible panel."],
            Get = function() return OakLFGSorterDB.attachBrowserTooltipToCursor end,
            Set = function(value) OakLFGSorterDB.attachBrowserTooltipToCursor = value end,
        },
        {
            kind = "toggle", label = L["Keep Delisted/Cancelled/Filtered"],
            tooltip = L["Keeps visible browser rows stable during live updates when they become delisted, cancelled, full, or filtered. Manual Refresh loads a fresh list."],
            Get = function() return addonTable.GetCharacterBrowserFilters().keepUnavailable end,
            Set = function(value)
                addonTable.GetCharacterBrowserFilters().keepUnavailable = value
                if C_LFGList.HasActiveEntryInfo() then
                    addonTable.FetchApplicantData()
                end
                addonTable.UpdateDisplay()
            end,
        },
        {
            kind = "toggle", label = L["Keep Note This Session"],
            tooltip = L["Keeps Blizzard's sign-up note when switching between groups until you reload or log out."],
            Get = function() return addonTable.GetPersistSignupNoteEnabled() end,
            Set = function(value) addonTable.SetPersistSignupNoteEnabled(value) end,
        },
        {
            kind = "dropdown", label = L["M+ Panel Side"],
            tooltip = L["Choose whether the Mythic+ panel opens to the left or right of Oak."],
            GetText = function() return FindLabel(MYTHIC_SIDES, OakLFGSorterDB.mythicPlusPanelSide or "RIGHT") end,
            GetOptions = function() return MYTHIC_SIDES end,
            Set = function(id)
                OakLFGSorterDB.mythicPlusPanelSide = id
                addonTable.PositionMythicPlusPanel()
                addonTable.UpdateAuxPanelAnchors()
            end,
        },
        { kind = "keybind", label = L["Browser Keybind"], tooltip = L["Sets the key that opens and closes Oak. Blizzard's Keybindings has more, in the OAK LFG Sorter section."] },
    },
    {
        { kind = "heading", label = L["Appearance"] },
        {
            kind = "dropdown", label = L["Theme"], tooltip = L["Changing the theme reloads your interface. Oak asks first."],
            GetText = function() return addonTable.GetThemeModeLabel() end,
            GetOptions = function() return addonTable.ThemeModes end,
            Set = AskToChangeTheme,
        },
        {
            kind = "dropdown", label = L["Modern Style"], isModernOnly = true,
            GetText = function() return addonTable.GetThemeStyleLabel() end,
            GetOptions = function() return addonTable.ThemeStyles end,
            Set = function(id) addonTable.SetThemeStyle(id) end,
        },
        {
            kind = "dropdown", label = L["Modern Accent"], isModernOnly = true,
            GetText = function() return addonTable.GetThemePresetLabel() end,
            GetOptions = function() return addonTable.ThemePresets end,
            Set = function(id) addonTable.SetThemePreset(id) end,
        },
        {
            kind = "button", label = L["Custom Accent"], isModernOnly = true,
            tooltip = L["Choose a custom accent color for the Modern theme."],
            OnClick = function() addonTable.OpenThemeColorPicker() end,
        },
        { kind = "font", label = L["Addon Font"] },
        {
            kind = "slider", label = L["Font Size"], min = 10, max = 18, step = 1,
            tooltip = L["Adjust the base Oak font size used throughout the addon."],
            Get = function() return addonTable.GetFontSize() end,
            Set = function(value) addonTable.SetFontSize(value) end,
            Format = tostring,
        },
        {
            kind = "slider", label = L["Window Opacity"], min = 0.35, max = 1, step = 0.05,
            tooltip = L["Adjust the background opacity used by Oak's windows and side panels."],
            Get = function() return addonTable.GetWindowOpacity() end,
            Set = function(value) addonTable.SetWindowOpacity(value) end,
            Format = FormatPercent,
        },
        {
            -- Applied on release: the slider would move under the mouse.
            kind = "slider", label = L["Scale"], min = 0.5, max = 1.5, step = 0.01, isSetOnRelease = true,
            Get = function() return OakLFGSorterDB.scale or 1 end,
            Set = function(value) addonTable.SetScalePreference(value) end,
            Format = FormatPercent,
        },
        {
            kind = "dropdown", label = L["Frame Strata"],
            tooltip = L["Controls how high Oak sits relative to other UI windows. Lower strata lets other frames appear above it."],
            GetText = function() return FindLabel(addonTable.GetFrameStrataOptions(), addonTable.GetFrameStrata()) end,
            GetOptions = function() return addonTable.GetFrameStrataOptions() end,
            Set = function(id) addonTable.ApplyFrameStrata(id) end,
        },
        {
            kind = "button", label = L["Reset Position & Scale"],
            OnClick = function() addonTable.ResetWindowPosition() end,
        },
    },
}

-- Controls --------------------------------------------------------------------

local pages = {}

function addonTable.RefreshOptionsPanel()
    for _, page in ipairs(pages) do
        if page:IsVisible() then
            for _, control in ipairs(page.controls) do
                control:Refresh()
            end
        end
    end
end

local function AddTooltip(frame, setting)
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(setting.label, 1, 1, 1)
        if setting.tooltip then
            GameTooltip:AddLine(setting.tooltip, 0.85, 0.85, 0.85, true)
        end
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", GameTooltip_Hide)
end

local function CreateLabel(parent, x, y, text)
    local label = parent:CreateFontString(nil, "OVERLAY", "SorterClassic_FontSmall")
    label:SetPoint("TOPLEFT", x, y)
    label:SetText(text)
    return label
end

-- Each builder places its control at x, y and returns it with the height used.
local BUILDERS = {}

function BUILDERS.heading(parent, setting, x, y)
    local heading = parent:CreateFontString(nil, "OVERLAY", "SorterClassic_FontRegular")
    heading:SetPoint("TOPLEFT", x, y)
    heading:SetText(setting.label)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetTexture(addonTable.FLAT_TEX)
    line:SetPoint("TOPLEFT", x, y - 17)
    line:SetSize(COLUMN_WIDTH, 1)

    function heading:Refresh()
        local accent = addonTable.ClassColor
        self:SetTextColor(accent.r, accent.g, accent.b)
        line:SetVertexColor(unpack(addonTable.OAK_COLOR_BORDER))
    end
    return heading, 26
end

function BUILDERS.toggle(parent, setting, x, y)
    local indent = setting.indent or 0
    local row = CreateFrame("Button", nil, parent)
    row:SetPoint("TOPLEFT", x + indent, y)
    row:SetSize(COLUMN_WIDTH - indent, 20)

    local box = CreateFrame("Frame", nil, row, "BackdropTemplate")
    box:SetSize(14, 14)
    box:SetPoint("LEFT")
    box:SetBackdrop({ bgFile = addonTable.FLAT_TEX, edgeFile = addonTable.FLAT_TEX, edgeSize = 1 })
    local label = row:CreateFontString(nil, "OVERLAY", "SorterClassic_FontRegular")
    label:SetPoint("LEFT", box, "RIGHT", 7, 0)
    label:SetPoint("RIGHT")
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    label:SetText(setting.label)

    row:SetScript("OnClick", function()
        setting.Set(not setting.Get())
        addonTable.RefreshOptionsPanel()
    end)
    AddTooltip(row, setting)

    function row:Refresh()
        local isEnabled = not setting.IsEnabled or setting.IsEnabled()
        self:SetEnabled(isEnabled)
        self:SetAlpha(isEnabled and 1 or 0.4)
        addonTable.ApplyToggleVisual(box, label, setting.Get() == true)
    end
    return row, 22
end

function BUILDERS.dropdown(parent, setting, x, y)
    CreateLabel(parent, x, y, setting.label)
    local dropdown = addonTable.CreateSimpleDropdown(parent, COLUMN_WIDTH, setting.GetText, setting.GetOptions, function(id)
        setting.Set(id)
        addonTable.RefreshOptionsPanel()
    end)
    dropdown:SetPoint("TOPLEFT", x, y - 14)
    AddTooltip(dropdown, setting)
    dropdown.Refresh = dropdown.RefreshSelection
    return dropdown, 44
end

function BUILDERS.font(parent, setting, x, y)
    CreateLabel(parent, x, y, setting.label)
    local dropdown = addonTable.CreateFontDropdown(parent, COLUMN_WIDTH)
    dropdown:SetPoint("TOPLEFT", x, y - 14)
    dropdown.Refresh = dropdown.RefreshSelection
    return dropdown, 44
end

function BUILDERS.button(parent, setting, x, y)
    local button = addonTable.CreateFlatButton(parent, setting.label, COLUMN_WIDTH)
    button:SetPoint("TOPLEFT", x, y)
    button:SetScript("OnClick", setting.OnClick)
    AddTooltip(button, setting)
    button.Refresh = nop
    return button, 30
end

function BUILDERS.slider(parent, setting, x, y)
    CreateLabel(parent, x, y, setting.label)
    local valueText = CreateLabel(parent, 0, 0, "")
    valueText:ClearAllPoints()
    valueText:SetPoint("TOPRIGHT", parent, "TOPLEFT", x + COLUMN_WIDTH, y)

    local slider = CreateFrame("Slider", nil, parent, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", x, y - 17)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(setting.min, setting.max)
    slider:SetValueStep(setting.step)
    slider:SetObeyStepOnDrag(true)
    for _, key in ipairs({ "Low", "High", "Text" }) do
        if slider[key] then
            slider[key]:Hide()
        end
    end

    local function GetRoundedValue()
        return math.floor(slider:GetValue() * 100 + 0.5) / 100
    end
    slider:SetScript("OnValueChanged", function(_, _, isUserInput)
        valueText:SetText(setting.Format(GetRoundedValue()))
        if isUserInput and not setting.isSetOnRelease then
            setting.Set(GetRoundedValue())
        end
    end)
    if setting.isSetOnRelease then
        slider:SetScript("OnMouseUp", function() setting.Set(GetRoundedValue()) end)
    end
    AddTooltip(slider, setting)

    function slider:Refresh()
        addonTable.ApplySliderChrome(self, COLUMN_WIDTH, 10, 16)
        self:SetValue(setting.Get())
        valueText:SetText(setting.Format(GetRoundedValue()))
    end
    return slider, 38
end

-- Key binding -----------------------------------------------------------------

local function GetBindingLabel()
    local key1, key2 = GetBindingKey(BINDING_COMMAND)
    if not key1 then
        return L["Set Key"]
    end
    return GetBindingText(key1) .. (key2 and ", " .. GetBindingText(key2) or "")
end

local function SaveBinding(key)
    if InCombatLockdown() then
        UIErrorsFrame:AddMessage(L["Cannot change bindings in combat."], 1, 0.2, 0.2)
        return
    end
    local key1, key2 = GetBindingKey(BINDING_COMMAND)
    if key1 then SetBinding(key1) end
    if key2 then SetBinding(key2) end
    if key then SetBinding(key, BINDING_COMMAND) end
    SaveBindings(GetCurrentBindingSet())
end

function BUILDERS.keybind(parent, setting, x, y)
    CreateLabel(parent, x, y, setting.label)
    local button = addonTable.CreateFlatButton(parent, "", COLUMN_WIDTH - 66)
    button:SetPoint("TOPLEFT", x, y - 14)
    AddTooltip(button, setting)

    -- The button only takes the keyboard while it waits for a key, so chat and
    -- movement keep working.
    local function SetCapturing(isCapturing)
        button.isCapturing = isCapturing
        button:EnableKeyboard(isCapturing)
        button:Refresh()
    end
    function button:Refresh()
        self:SetLabel(self.isCapturing and L["Press Key..."] or GetBindingLabel())
    end

    button:EnableKeyboard(false)
    button:SetScript("OnClick", function(self)
        SetCapturing(not self.isCapturing)
        if self.isCapturing then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetText(L["Press a key combination. Esc cancels. Backspace clears."], 1, 1, 1, 1, true)
        else
            GameTooltip:Hide()
        end
    end)
    button:SetScript("OnHide", function() SetCapturing(false) end)
    button:SetScript("OnKeyDown", function(_, key)
        if IsMetaKey(key) then
            return
        end
        if key == "BACKSPACE" then
            SaveBinding(nil)
        elseif key ~= "ESCAPE" then
            SaveBinding(CreateKeyChordStringUsingMetaKeyState(key))
        end
        GameTooltip:Hide()
        SetCapturing(false)
    end)

    local clear = addonTable.CreateFlatButton(parent, L["Clear"], 60)
    clear:SetPoint("LEFT", button, "RIGHT", 6, 0)
    clear:SetScript("OnClick", function() SaveBinding(nil) end)
    return button, 44
end

-- Pages -----------------------------------------------------------------------

-- Returns the size the controls take.
function addonTable.BuildOptions(page, left, top)
    page.controls = {}
    page.controlsByLabel = {}
    local bottom = top
    for index, settings in ipairs(COLUMNS) do
        local x = left + (index - 1) * (COLUMN_WIDTH + COLUMN_GAP)
        local y = top
        for _, setting in ipairs(settings) do
            if not setting.isModernOnly or addonTable.IsModernTheme() then
                local control, height = BUILDERS[setting.kind](page, setting, x, y)
                table.insert(page.controls, control)
                page.controlsByLabel[setting.label] = control
                y = y - height
            end
        end
        bottom = math.min(bottom, y)
    end
    page:HookScript("OnShow", addonTable.RefreshOptionsPanel)
    table.insert(pages, page)
    return left + #COLUMNS * (COLUMN_WIDTH + COLUMN_GAP) - COLUMN_GAP, -bottom
end

local panel = addonTable.CreateSidePanel(L["Options"])
addonTable.OptionsPanel = panel
local width, height = addonTable.BuildOptions(panel, addonTable.SIDE_PANEL_PADDING, -48)
panel:SetSize(width + addonTable.SIDE_PANEL_PADDING, height + 10)

local bindingEvents = CreateFrame("Frame")
bindingEvents:RegisterEvent("UPDATE_BINDINGS")
bindingEvents:SetScript("OnEvent", addonTable.RefreshOptionsPanel)

function addonTable.ToggleOptionsPanel()
    addonTable.ToggleSidePanel(panel)
end
