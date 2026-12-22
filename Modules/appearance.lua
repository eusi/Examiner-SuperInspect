--------------------------------------------------------------------------------------------------------
--
-- Modules/appearance.lua
-- Creates the Appearance page for window scale, style, navigation and font preferences.
--
----------------------

--------------------------------------------------------------------------------------------------------
--                                            Module Setup                                            --
--------------------------------------------------------------------------------------------------------

local _, ExaminerNS = ...
if ExaminerNS.blocked then
    return
end
local ex = ExaminerNS.ex
local Widgets = ExaminerNS.SettingsWidgets
local cfg

local mod = ex:CreateModule("Appearance", ExaminerNS.L["Appearance"])
mod.help = ExaminerNS.L["Changes the appearance of the Examiner window."]
mod:CreatePage(false, ExaminerNS.L["Appearance"])
mod.OnLayoutChanged = Widgets.OnLayoutChanged

local function SetSelectorValue(dropdown, format, value)
    dropdown:SetText(ExaminerNS.F(format, "|cffc2a052" .. value .. "|r"))
end

--------------------------------------------------------------------------------------------------------
--                                          Appearance Choices                                        --
--------------------------------------------------------------------------------------------------------

-- List fonts compatible with the current client language.
local function FontMenuInit(parent, list)
    for index, choice in ipairs(ExaminerNS.Fonts.GetChoices()) do
        local row = list[index]
        row.text, row.value = choice[2], choice[1]
        row.checked = ExaminerNS.Fonts.IsSelected(choice[1], cfg.font)
        row.header = choice[4]
        row.tip = choice[4] and ExaminerNS.L["Not available"] or nil
        row.font = choice[3] or select(1, GameFontHighlightSmall:GetFont())
    end
end

-- Save and apply the font to Examiner-owned text.
local function FontMenuSelect(parent, entry)
    if entry.header then
        return
    end
    cfg.font = entry.value
    ex:SendModuleEvent("OnConfigChanged", "font", entry.value)
    mod:LayoutSettings()
    ex:GetModuleFromToken("Config"):LayoutSettings()
    ex:RefreshModuleButtons()
    local stats = ex:GetModuleFromToken("Stats")
    if stats and stats:IsEnabled() then
        stats:BuildShownList()
    end
end

-- Offer independent style and navigation choices with Classic selected by default.
local appearanceChoices = {
    style = {{"classic", "Classic"}, {"modern", "Flat"}, {"forever", "Forever"}, {"dark", "Dark"}},
    menuStyle = {{"classic", "Classic"}, {"iconsRight", "Icons on the right"}, {"iconsBottom", "Icons at the bottom"}},
}

local function AppearanceMenuInit(parent, list)
    for index, choice in ipairs(appearanceChoices[parent.appearanceSetting]) do
        local row = list[index]
        row.text, row.value = ExaminerNS.L[choice[2]], choice[1]
        row.checked = cfg[parent.appearanceSetting] == choice[1]
    end
end

-- Apply one appearance choice without changing the other dropdown's setting.
local function AppearanceMenuSelect(parent, entry)
    if not entry.header then ExaminerNS.Appearance.Select(parent.appearanceSetting, entry.value) end
end

local function TalentViewMenuInit(_, list)
    for index, mode in ipairs(ExaminerNS.talentViewModes) do
        local row = list[index]
        row.text, row.value = ExaminerNS.talentViewLabels[mode], mode
        row.checked = cfg.talentView == mode
    end
end

local function TalentViewMenuSelect(dropdown, entry)
    if not ExaminerNS.talentViewLabels[entry.value] then return end
    cfg.talentView = entry.value
    SetSelectorValue(dropdown, "Talent view: %s", ExaminerNS.talentViewLabels[entry.value])
end

--------------------------------------------------------------------------------------------------------
--                                          Widget Creation                                           --
--------------------------------------------------------------------------------------------------------

-- Initialize the appearance controls.
function mod:OnInitialize()
    cfg = ex.cfg
    local content = Widgets.CreateScroll(self, "ExaminerAppearanceScroll")
    Widgets.CreateCheckboxes(self, true)

    local slider = CreateFrame("Slider", nil, content)
    self.scaleSlider = slider
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(Widgets.ContentWidth(self), 16)
    slider:SetMinMaxValues(0.75, 1.50)
    slider:SetValueStep(0.01)
    slider:SetObeyStepOnDrag(true)
    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    thumb:SetSize(24, 24)
    slider:SetThumbTexture(thumb)
    local track = slider:CreateTexture(nil, "BACKGROUND")
    track:SetTexture("Interface\\Buttons\\UI-SliderBar-Background")
    track:SetAllPoints(slider)
    local label = ExaminerNS.Fonts.Create(slider, nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("BOTTOMLEFT", slider, "TOPLEFT", 0, 6)
    label:SetText(ExaminerNS.L["Window scale"])
    slider.valueText = ExaminerNS.Fonts.Create(slider, nil, "OVERLAY", "GameFontHighlightSmall")
    slider.valueText:SetPoint("BOTTOMRIGHT", slider, "TOPRIGHT", 0, 6)
    for index, text in ipairs({ "75%", "150%" }) do
        local limit = ExaminerNS.Fonts.Create(slider, nil, "OVERLAY", "GameFontHighlightSmall")
        limit:SetPoint(
            index == 1 and "TOPLEFT" or "TOPRIGHT",
            slider,
            index == 1 and "BOTTOMLEFT" or "BOTTOMRIGHT",
            0,
            -2
        )
        limit:SetText(text)
        limit:SetTextColor(0.7, 0.7, 0.7)
    end
    -- Commit the scale preview when dragging ends.
    local function ApplyScale(self)
        local value = self.pendingScale
        self.pendingScale = nil
        self:SetScript("OnUpdate", nil)
        if value then
            ex:SetWindowScale(value * ex.defaultScale)
        end
    end
    -- Synchronize the displayed value with the control.
    slider:SetScript("OnValueChanged", function(self, value)
        if self.syncing then
            return
        end
        value = math.max(0.75, math.min(1.50, math.floor(value * 100 + 0.5) / 100))
        self.valueText:SetText(string.format("%d%%", math.floor(value * 100 + 0.5)))
        if IsMouseButtonDown("LeftButton") then
            self.pendingScale = value
            -- Refresh pending data or finish the current interaction.
            self:SetScript("OnUpdate", function(self)
                if not IsMouseButtonDown("LeftButton") then
                    ApplyScale(self)
                end
            end)
        else
            ex:SetWindowScale(value * ex.defaultScale)
        end
    end)
    -- Finish dragging and commit the pending interaction.
    slider:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" then
            ApplyScale(self)
        end
    end)
    -- Release transient view state when its controls are hidden.
    slider:SetScript("OnHide", function(self)
        mod:OnConfigChanged("scale", cfg.scale)
    end)
    -- Show the control description or unavailable-data explanation.
    slider:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(ExaminerNS.F("Adjusts the window scale. Default: %d%%.", 100), 1, 1, 1)
        GameTooltip:Show()
    end)
    slider:SetScript("OnLeave", ex.HideGTT)
    self:OnConfigChanged("scale", cfg.scale)
    self.styleDropDown = Widgets.CreateSelector(self, ExaminerNS.L["Style"],
        AppearanceMenuInit, AppearanceMenuSelect, ExaminerNS.L["Changes the appearance of the Examiner window."])
    self.styleDropDown.appearanceSetting = "style"
    self.menuDropDown = Widgets.CreateSelector(self, ExaminerNS.L["Menu"],
        AppearanceMenuInit, AppearanceMenuSelect, ExaminerNS.L["Chooses where and how navigation buttons appear."])
    self.menuDropDown.appearanceSetting = "menuStyle"
    if not ExaminerNS.Compat.isMists then
        self.talentViewDropDown = Widgets.CreateSelector(self,
            "", TalentViewMenuInit, TalentViewMenuSelect, ExaminerNS.L["Chooses the view shown when you open Talents."])
        SetSelectorValue(self.talentViewDropDown, "Talent view: %s", ExaminerNS.talentViewLabels[cfg.talentView])
    end
    self.fontDropDown = Widgets.CreateSelector(self, ExaminerNS.L["Font"],
        FontMenuInit, FontMenuSelect, ExaminerNS.L["Changes the font used in Examiner."])
    self:LayoutSettings()
    self:OnConfigChanged("font", cfg.font)
    self:OnConfigChanged("style", cfg.style)
    self:OnConfigChanged("menuStyle", cfg.menuStyle)
end

-- Arrange the scale first, followed by checkboxes and appearance selectors.
function mod:LayoutSettings()
    Widgets.Layout(self, function(Place, Checkboxes)
        Place(self.scaleSlider, 56, 24)
        Checkboxes("appearance", 6, 6)
        Place(self.styleDropDown, 32)
        Place(self.menuDropDown, 32)
        if self.talentViewDropDown then Place(self.talentViewDropDown, 32) end
        Place(self.fontDropDown, 32)
    end)
end

--------------------------------------------------------------------------------------------------------
--                                       Configuration Updates                                        --
--------------------------------------------------------------------------------------------------------

-- Apply changed preferences to the settings display.
function mod:OnConfigChanged(var, value)
    if var == "showMinimapButton" then ExaminerNS.Minimap.Update() end
    if var == "font" and self.fontDropDown then
        local label = ExaminerNS.L["Default"]
        for _, choice in ipairs(ExaminerNS.Fonts.GetChoices()) do
            if ExaminerNS.Fonts.IsSelected(choice[1], value) then
                label = choice[2]
                break
            end
        end
        SetSelectorValue(self.fontDropDown, "Font: %s", label)
    end
    if appearanceChoices[var] then
        local style = var == "style"
        local dropdown = style and self.styleDropDown or self.menuDropDown
        if dropdown then
            for _, choice in ipairs(appearanceChoices[var]) do
                if choice[1] == value then
                    SetSelectorValue(dropdown, style and "Style: %s" or "Menu: %s", ExaminerNS.L[choice[2]])
                    break
                end
            end
        end
    end
    if var == "scale" and self.scaleSlider then
        local slider = self.scaleSlider
        slider.pendingScale = nil
        slider:SetScript("OnUpdate", nil)
        slider.syncing = true
        local percent = math.floor(value / ex.defaultScale * 100 + 0.5)
        slider:SetValue(percent / 100)
        slider.valueText:SetText(string.format("%d%%", percent))
        slider.syncing = nil
    end
    Widgets.UpdateCheckbox(self, var, value)
end
