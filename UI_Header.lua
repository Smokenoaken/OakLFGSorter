local _, addonTable = ...
local L = addonTable.L
local NormalizeFrameAnchorForMovement
local VALID_FRAME_STRATA = {
    BACKGROUND = true,
    LOW = true,
    MEDIUM = true,
    HIGH = true,
    DIALOG = true,
    FULLSCREEN = true,
    FULLSCREEN_DIALOG = true,
    TOOLTIP = true,
}
local function NormalizeOakFrameStrata(strata)
    local normalized = tostring(strata or ""):upper()
    if VALID_FRAME_STRATA[normalized] then
        return normalized
    end
    return "DIALOG"
end

local OAK_LFG = CreateFrame("Frame", "SorterClassicFrame", UIParent, "PortraitFrameTemplate")
addonTable.OAK_LFG = OAK_LFG 
OAK_LFG:SetSize(660, 444)
OAK_LFG:SetPoint("CENTER")
OAK_LFG:SetMovable(true)
OAK_LFG:SetResizable(true)
OAK_LFG:SetToplevel(true)
OAK_LFG:HookScript("OnMouseDown", function(self)
    self:Raise()
end)
if OAK_LFG.SetClipsChildren then
    OAK_LFG:SetClipsChildren(false)
end
OAK_LFG:SetResizeBounds(460, 444, 1100, 800) 
OAK_LFG:EnableMouse(true)
OAK_LFG:RegisterForDrag("LeftButton")
OAK_LFG:SetScript("OnDragStart", function(self)
    if addonTable.IsRestrictedCombatInInstance and addonTable.IsRestrictedCombatInInstance() then
        return
    end

    OakLFGSorterDB = OakLFGSorterDB or {}
    OakLFGSorterDB.frameUserPlaced = true
    self.isOakDragging = true
    self:StartMoving()
end)
OAK_LFG:SetFrameStrata(NormalizeOakFrameStrata(OakLFGSorterDB and OakLFGSorterDB.frameStrata))
-- Avoid Blizzard's live drag clamp, which makes the frame feel "bouncy"
-- near screen edges. We clamp only after drag/resize completes.
OAK_LFG:SetClampedToScreen(false)
OAK_LFG:Hide()

OAK_LFG.PortraitContainer.portrait:SetTexture(addonTable.GetOakLogo())
OAK_LFG.TopTileStreaks:Hide()
OAK_LFG:SetTitle("|cffe03d02OAK|r LFG Sorter")
OAK_LFG.CloseButton:SetScript("OnClick", function()
    OAK_LFG:Hide()
end)

function addonTable.GetFrameStrata()
    return NormalizeOakFrameStrata(OakLFGSorterDB and OakLFGSorterDB.frameStrata)
end

function addonTable.GetFrameStrataOptions()
    return {
        { id = "MEDIUM", label = "Medium" },
        { id = "HIGH", label = "High" },
        { id = "DIALOG", label = "Default (Dialog)" },
        { id = "LOW", label = "Low" },
        { id = "BACKGROUND", label = "Background" },
        { id = "FULLSCREEN", label = "Fullscreen" },
        { id = "FULLSCREEN_DIALOG", label = "Fullscreen Dialog" },
        { id = "TOOLTIP", label = "Tooltip" },
    }
end

function addonTable.ApplyFrameStrata(strata)
    local resolved = NormalizeOakFrameStrata(strata or (OakLFGSorterDB and OakLFGSorterDB.frameStrata))
    if OakLFGSorterDB then
        OakLFGSorterDB.frameStrata = resolved
    end

    local function ApplyTo(frame)
        if frame then
            frame:SetFrameStrata(resolved)
        end
    end

    ApplyTo(addonTable.OAK_LFG)
    ApplyTo(addonTable.MythicPlusPanel)
    ApplyTo(addonTable.PartyKeysPanel)
    for _, panel in ipairs(addonTable.SidePanels) do
        ApplyTo(panel)
    end
end

_G["SorterClassicFrame"] = OAK_LFG
tinsert(UISpecialFrames, "SorterClassicFrame")

local titleHeader = CreateFrame("Frame", nil, OAK_LFG)
local modernShell = CreateFrame("Frame", nil, OAK_LFG, "BackdropTemplate")
modernShell:SetFrameLevel(math.max(1, OAK_LFG:GetFrameLevel() - 1))
modernShell:Hide()
addonTable.ModernShell = modernShell

titleHeader:SetPoint("TOPLEFT", OAK_LFG, "TOPLEFT", 46, -28)
titleHeader:SetPoint("TOPRIGHT", OAK_LFG, "TOPRIGHT", -36, -30)
titleHeader:SetHeight(22)
titleHeader:Hide()
local thTop = titleHeader:CreateTexture(nil, "BORDER")
thTop:SetColorTexture(0.42, 0.42, 0.42, 0.65)
thTop:SetPoint("TOPLEFT", titleHeader, "TOPLEFT", 2, 0)
thTop:SetPoint("TOPRIGHT", titleHeader, "TOPRIGHT", -2, 0)
thTop:SetHeight(1)
local thBottom = titleHeader:CreateTexture(nil, "BORDER")
thBottom:SetColorTexture(0, 0, 0, 0.9)
thBottom:SetPoint("BOTTOMLEFT", titleHeader, "BOTTOMLEFT", 2, 0)
thBottom:SetPoint("BOTTOMRIGHT", titleHeader, "BOTTOMRIGHT", -2, 0)
thBottom:SetHeight(1)

local controlsRow = CreateFrame("Frame", nil, OAK_LFG)
addonTable.ControlsRow = controlsRow
controlsRow:SetHeight(22)
if addonTable.IsModernTheme() then
    controlsRow:SetPoint("TOPLEFT", OAK_LFG, "TOPLEFT", 18, -66)
    controlsRow:SetPoint("TOPRIGHT", OAK_LFG, "TOPRIGHT", -18, -66)
else
    controlsRow:SetPoint("TOPLEFT", OAK_LFG, "TOPLEFT", 16, -31)
    controlsRow:SetPoint("TOPRIGHT", OAK_LFG, "TOPRIGHT", -46, -33)
end

local titleBar = CreateFrame("Frame", nil, OAK_LFG, "PanelDragBarTemplate")
titleBar:SetPoint("TOPLEFT", 0, 0)
titleBar:SetPoint("BOTTOMRIGHT", OAK_LFG, "TOPRIGHT", 0, -32)
titleBar:RegisterForDrag("LeftButton")
titleBar:SetScript("OnDragStart", function()
    local dragStart = OAK_LFG:GetScript("OnDragStart")
    if dragStart then
        dragStart(OAK_LFG)
    end
end)
titleBar:SetScript("OnDragStop", function()
    local dragStop = OAK_LFG:GetScript("OnDragStop")
    if dragStop then
        dragStop(OAK_LFG)
    else
        OAK_LFG:StopMovingOrSizing()
        OAK_LFG.isOakDragging = false
    end
end)

local function GetFrameRectInParent(frame)
    if not (frame and UIParent and frame.GetLeft and frame.GetRight and frame.GetTop and frame.GetBottom) then
        return nil
    end

    local left = frame:GetLeft()
    local right = frame:GetRight()
    local top = frame:GetTop()
    local bottom = frame:GetBottom()
    if not (left and right and top and bottom) then
        return nil
    end

    return {
        left = left,
        right = right,
        top = top,
        bottom = bottom,
    }
end

local function SaveFrameBottomLeftPosition()
    local rect = GetFrameRectInParent(OAK_LFG)
    if not (OakLFGSorterDB and rect) then
        return
    end

    OakLFGSorterDB.framePos = { "BOTTOMLEFT", "BOTTOMLEFT", rect.left, rect.bottom }
end

NormalizeFrameAnchorForMovement = function(frame)
    local rect = GetFrameRectInParent(frame)
    if not rect then
        return
    end

    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", rect.left, rect.bottom)
end

-- The modern navigation rail sits outside the main frame's left edge.
local function GetMinLeft(frame)
    return frame == OAK_LFG and addonTable.LeftInset or 0
end

-- Keeps the window centered where it is, so it grows in place.
function addonTable.SetScalePreference(value)
    local scale = math.floor(math.max(0.5, math.min(1.5, value)) * 100 + 0.5) / 100
    -- A frame's position is measured in its own scale.
    local ratio = OAK_LFG:GetScale() / scale
    local centerX, centerY = OAK_LFG:GetCenter()
    OakLFGSorterDB.scale = scale
    OAK_LFG:SetScale(scale)
    if centerX then
        OAK_LFG:ClearAllPoints()
        OAK_LFG:SetPoint("CENTER", UIParent, "BOTTOMLEFT", centerX * ratio, centerY * ratio)
        SaveFrameBottomLeftPosition()
        addonTable.ClampFrameToScreen(OAK_LFG, OakLFGSorterDB, "framePos")
    end
end

function addonTable.ResetWindowPosition()
    OAK_LFG:SetScale(1)
    OAK_LFG:ClearAllPoints()
    OakLFGSorterDB.scale = 1
    OakLFGSorterDB.framePos = nil
    OakLFGSorterDB.frameUserPlaced = false
    addonTable.AutoPosition()
    addonTable.RefreshOptionsPanel()
end

function addonTable.AutoPosition()
    if not addonTable.OAK_LFG then return end
    if OakLFGSorterDB and OakLFGSorterDB.framePos then
        addonTable.OAK_LFG:ClearAllPoints()
        local p = OakLFGSorterDB.framePos
        if #p == 4 then
            addonTable.OAK_LFG:SetPoint(p[1], UIParent, p[2], p[3], p[4])
        end
        return
    end 

    if PVEFrame and PVEFrame:IsShown() then
        addonTable.OAK_LFG:ClearAllPoints()
        addonTable.OAK_LFG:SetPoint("TOPLEFT", PVEFrame, "TOPRIGHT", 2, 0)
    elseif not addonTable.OAK_LFG:GetPoint() then
        addonTable.OAK_LFG:ClearAllPoints()
        addonTable.OAK_LFG:SetPoint("CENTER")
    end
end

function addonTable.ClampFrameToScreen(frame, dbTable, positionKey)
    if not (frame and frame.GetLeft and frame.GetBottom and frame.GetRight and frame.GetTop and UIParent) then
        return
    end

    local left = frame:GetLeft()
    local right = frame:GetRight()
    local bottom = frame:GetBottom()
    local top = frame:GetTop()
    local parentWidth = (UIParent:GetWidth() or 0) / frame:GetScale()
    local parentHeight = (UIParent:GetHeight() or 0) / frame:GetScale()

    if not (left and right and bottom and top and parentWidth > 0 and parentHeight > 0) then
        return
    end

    local offsetX = 0
    local offsetY = 0

    local minLeft = GetMinLeft(frame)
    if left < minLeft then
        offsetX = minLeft - left
    elseif right > parentWidth then
        offsetX = parentWidth - right
    end

    if bottom < 0 then
        offsetY = -bottom
    elseif top > parentHeight then
        offsetY = parentHeight - top
    end

    if offsetX == 0 and offsetY == 0 then
        return
    end

    local newLeft = left + offsetX
    local newBottom = bottom + offsetY
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", newLeft, newBottom)

    if dbTable and positionKey then
        dbTable[positionKey] = { "BOTTOMLEFT", "BOTTOMLEFT", newLeft, newBottom }
    end
end

function addonTable.TryShowRaiderIOProfileTooltip(tooltip, name, realm)
    if not (tooltip and RaiderIO and RaiderIO.ShowProfile and IsShiftKeyDown and IsShiftKeyDown()) then
        return false
    end

    local fullName = tostring(name or "")
    local charName = fullName
    local charRealm = realm

    if fullName ~= "" and (not charRealm or charRealm == "") then
        local splitName, splitRealm = strsplit("-", fullName, 2)
        if splitName and splitName ~= "" then
            charName = splitName
            charRealm = splitRealm
        end
    end

    if not charName or charName == "" then
        return false
    end

    local RIO_PROFILE_PRESET = 16056
    local ok, shown = pcall(RaiderIO.ShowProfile, tooltip, charName, charRealm, RIO_PROFILE_PRESET)
    if ok and shown then
        return true
    end
    ok, shown = pcall(RaiderIO.ShowProfile, charName, charRealm)
    if ok and shown then
        return true
    end

    return false
end

OAK_LFG:HookScript("OnShow", function()
    OAK_LFG:SetToplevel(true)
    OAK_LFG:Raise()
    if RaiderIO_ProfileTooltip then
        RaiderIO_ProfileTooltip._oakPinned = false
        RaiderIO_ProfileTooltip._oakPinnedName = nil
        RaiderIO_ProfileTooltip._oakPinnedRealm = nil
        RaiderIO_ProfileTooltip._oakPinnedPreset = nil
    end
end)

OAK_LFG:HookScript("OnHide", function()
    if RaiderIO_ProfileTooltip then
        RaiderIO_ProfileTooltip._oakPinned = false
        RaiderIO_ProfileTooltip._oakPinnedName = nil
        RaiderIO_ProfileTooltip._oakPinnedRealm = nil
        RaiderIO_ProfileTooltip._oakPinnedPreset = nil
    end
end)

OAK_LFG:HookScript("OnSizeChanged", function(self)
    if self:IsShown() and not self.isOakDragging and not self.isOakResizing and addonTable.ClampFrameToScreen then
        addonTable.ClampFrameToScreen(self, OakLFGSorterDB, "framePos")
    end
    if OakLFGSorterDB then
        if addonTable.PersistFrameWidth then
            addonTable.PersistFrameWidth(self:GetWidth())
        else
            OakLFGSorterDB.windowWidth = math.floor((self:GetWidth() or 0) + 0.5)
        end
        OakLFGSorterDB.windowHeight = math.floor((self:GetHeight() or 0) + 0.5)
    end
end)

local VersionText = titleHeader:CreateFontString(nil, "OVERLAY", "SorterClassic_FontSmall")
addonTable.VersionText = VersionText
VersionText:SetPoint("RIGHT", titleHeader, "RIGHT", -8, 0)
VersionText:SetText("|cff888888v4.0.34|r")

addonTable.RegisterThemeRefresh("ui_header_theme", function()
    local isModern = addonTable.IsModernTheme()
    modernShell:SetShown(isModern)
    titleHeader:SetShown(not isModern)
    titleBar:SetShown(not isModern)
    OAK_LFG.Bg:SetShown(not isModern)
    OAK_LFG.NineSlice:SetShown(not isModern)
    OAK_LFG.PortraitContainer:SetShown(not isModern)
    OAK_LFG.TitleContainer:SetShown(not isModern)
    OAK_LFG.CloseButton:SetShown(not isModern)
    if isModern then
        addonTable.ApplyBackdropStyle(modernShell, "panel")
        modernShell:SetBackdropBorderColor(unpack(addonTable.OAK_COLOR_BORDER))
    end
end)

local resizeGrip = CreateFrame("Button", nil, OAK_LFG, "PanelResizeButtonTemplate")
addonTable.ResizeGrip = resizeGrip
resizeGrip:SetPoint("BOTTOMRIGHT", OAK_LFG, "BOTTOMRIGHT", -2, 2)
resizeGrip:SetScript("OnUpdate", function(self)
    if not self._oakResizePending then
        return
    end

    local cursorX, cursorY = GetCursorPosition()
    local startX = self._oakResizeStartX or cursorX
    local startY = self._oakResizeStartY or cursorY
    if math.abs(cursorX - startX) < 4 and math.abs(cursorY - startY) < 4 then
        return
    end

    self._oakResizePending = false
    self._oakResizeStarted = true
    OAK_LFG.isOakResizing = true
    NormalizeFrameAnchorForMovement(OAK_LFG)
    OAK_LFG:StartSizing("BOTTOMRIGHT")
end)
resizeGrip:SetScript("OnMouseDown", function(self, button)
    if button == "LeftButton" then
        self._oakResizeStartX, self._oakResizeStartY = GetCursorPosition()
        self._oakResizePending = true
        self._oakResizeStarted = false
    end
end)
resizeGrip:SetScript("OnMouseUp", function(self, button)
    if button == "LeftButton" then
        self._oakResizePending = false
        self._oakResizeStarted = false
        OAK_LFG:StopMovingOrSizing()
        OAK_LFG.isOakResizing = false
        if addonTable.RefreshBrowserResponsiveLayout and addonTable.GetCurrentViewMode and addonTable.GetCurrentViewMode() == "browser" then
            addonTable.RefreshBrowserResponsiveLayout()
        end
    end
end)

StaticPopupDialogs["OAK_LFG_URL_COPY"] = {
    text = L["Press Ctrl+C to copy the link"],
    hasEditBox = 1,
    button1 = OKAY,
    OnShow = function(self, data)
        local editBox = _G[self:GetName().."EditBox"] or self.editBox
        if editBox then
            editBox:SetText(data or self.data or "")
            editBox:HighlightText()
            editBox:SetFocus()
        end
    end,
    EditBoxOnEscapePressed = function(self)
        self:GetParent():Hide()
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

OAK_LFG:HookScript("OnHide", function()
    GameTooltip:Hide()
    -- If the browser wasn't hidden by a system call (SearchPanel:OnShow),
    -- the user closed it intentionally (X button or Escape).
    if not addonTable.systemHidingBrowser then
        addonTable.userExplicitlyClosed = true
    end
end)
