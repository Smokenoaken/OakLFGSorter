local _, addonTable = ...

if not addonTable.OAK_LFG then
    return
end

local L = addonTable.L

local PADDING = addonTable.SIDE_PANEL_PADDING
local PANEL_WIDTH = 304 + PADDING * 2
local COLUMNS = 4
local ROW_HEIGHT = 14
local GOLD = { 0.96, 0.82, 0.36 }
local RAINBOW = { "f5d15c", "87abfc", "ba8ff7", "7dd4ff", "ed69b5", "c2ed73" }

local panel = addonTable.CreateSidePanel(L["Supporters & Links"])
addonTable.SupportersPanel = panel

local y = -50
local function AddText(font, color, text, height)
    local line = panel:CreateFontString(nil, "OVERLAY", font)
    line:SetPoint("TOPLEFT", PADDING, y)
    line:SetWidth(PANEL_WIDTH - PADDING * 2)
    line:SetJustifyH("LEFT")
    line:SetText(text)
    line:SetTextColor(unpack(color))
    y = y - height
end

local function GetRainbowText(text)
    local index = 0
    return (text:gsub(".", function(letter)
        index = index % #RAINBOW + 1
        return "|cff" .. RAINBOW[index] .. letter .. "|r"
    end))
end

AddText("SorterClassic_FontRegular", GOLD, L["Special Thanks"], 18)
for _, entry in ipairs(addonTable.SpecialThanks) do
    AddText("SorterClassic_FontSmall", { 0.84, 0.84, 0.84 }, L[entry.textKey], 28)
end

local names = {}
for _, name in ipairs(addonTable.Patreons) do
    if name == "Mandos" then
        AddText("SorterClassic_FontRegular", GOLD, L["Top Supporters"], 18)
        AddText("SorterClassic_FontLarge", { 1, 1, 1 }, GetRainbowText(name), 28)
    else
        table.insert(names, name)
    end
end

AddText("SorterClassic_FontRegular", GOLD, L["Supporters"], 20)
local rows = math.ceil(#names / COLUMNS)
local columnWidth = (PANEL_WIDTH - PADDING * 2) / COLUMNS
for index, name in ipairs(names) do
    local column = math.floor((index - 1) / rows)
    local text = panel:CreateFontString(nil, "OVERLAY", "SorterClassic_FontSmall")
    text:SetPoint("TOPLEFT", PADDING + column * columnWidth, y - (index - 1) % rows * ROW_HEIGHT)
    text:SetWidth(columnWidth - 4)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    text:SetText(name)
    text:SetTextColor(0.8, 0.8, 0.8)
end
y = y - rows * ROW_HEIGHT - 14

local BUTTONS_PER_ROW = 3
local buttonWidth = (PANEL_WIDTH - PADDING * 2 - 12) / BUTTONS_PER_ROW
for index, social in ipairs(addonTable.Socials) do
    local column = (index - 1) % BUTTONS_PER_ROW
    local row = math.floor((index - 1) / BUTTONS_PER_ROW)
    local button = addonTable.CreateFlatButton(panel, social.name, buttonWidth)
    button:SetPoint("TOPLEFT", PADDING + column * (buttonWidth + 6), y - row * 28)
    button:SetScript("OnClick", function()
        StaticPopup_Show("OAK_LFG_URL_COPY", "", "", social.url)
    end)
end
y = y - math.ceil(#addonTable.Socials / BUTTONS_PER_ROW) * 28

panel:SetSize(PANEL_WIDTH, 14 - y)

function addonTable.ToggleSupportersPanel()
    addonTable.ToggleSidePanel(panel)
end
