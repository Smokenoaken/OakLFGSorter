local _, addonTable = ...

if not addonTable.BuildOptions then
    return
end

local L = addonTable.L

-- The same settings as Oak's own options panel, on a page in Blizzard's
-- AddOns settings.
local page = CreateFrame("Frame")
page:Hide()

local title = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightHuge")
title:SetPoint("TOPLEFT", 16, -16)
title:SetText(L["OAK LFG Sorter"])

local openButton = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
openButton:SetSize(140, 24)
openButton:SetPoint("TOPRIGHT", -24, -16)
openButton:SetText(L["Open Oak"])
openButton:SetScript("OnClick", function()
    HideUIPanel(SettingsPanel)
    C_Timer.After(0, addonTable.OpenOakBrowser)
end)

addonTable.BuildOptions(page, 24, -60)

Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(page, L["OAK LFG Sorter"]))
