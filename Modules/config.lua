--------------------------------------------------------------------------------------------------------
--
-- Modules/config.lua
-- Creates Settings and shares preference controls with Appearance.
--
----------------------

--------------------------------------------------------------------------------------------------------
--                                            Module Setup                                            --
--------------------------------------------------------------------------------------------------------

local _, ExaminerNS = ...
if ExaminerNS.blocked then
    return
end
local ex = Examiner
local GetAddOnMetadata = ExaminerNS.Compat.GetAddOnMetadata
local cfg

-- MODULE

local mod = ex:CreateModule("Config", ExaminerNS.L["Settings"])
mod.help = ExaminerNS.L["Various settings can be adjusted here."]
mod:CreatePage(false, ExaminerNS.L["Settings"])

-- CREATE VERSION STRING

local modName = ex:GetName()
local vers = ExaminerNS.Fonts.Create(mod.page, nil, "ARTWORK", "GameFontHighlightSmall")
vers:SetText("Examiner |cffffff80" .. (GetAddOnMetadata(modName, "Version") or "") .. "|r by sAks")
vers:SetPoint("BOTTOM", 0, 14)
mod.versionText = vers

-- VARIABLES

local Widgets = {}
ExaminerNS.SettingsWidgets = Widgets
local CONTENT_LEFT = 10
local SCROLLBAR_MARGIN, SCROLLBAR_WIDTH, CONTENT_GAP = 10, 16, 6
local CONTENT_RIGHT = SCROLLBAR_MARGIN + SCROLLBAR_WIDTH + CONTENT_GAP
local SETTINGS_GOLD = {1, 0.82, 0}

function Widgets.ContentWidth(self)
    return self.settingsContent:GetWidth() - CONTENT_LEFT - CONTENT_RIGHT
end

--------------------------------------------------------------------------------------------------------
--                                           Config Scripts                                           --
--------------------------------------------------------------------------------------------------------

-- Save a checkbox and notify modules of the changed option.
local function ConfigCheckBox_OnClick(self, button)
    local var = ex.options[self.id].var
    cfg[var] = (self:GetChecked() and true or false)
    -- Special "makeMovable" handling -- Must not invoke the OnHide event!
    if var == "makeMovable" then
        local onHide = ex:GetScript("OnHide")
        ex:SetScript("OnHide", nil)
        ex:SetMovable(cfg.makeMovable)
        if cfg.makeMovable then
            HideUIPanel(ex)
            ex:Show()
        else
            ex:Hide()
            ShowUIPanel(ex)
        end
        ex:SetScript("OnHide", onHide)
    end
    -- POST CHANGE TO MODULES

    ex:SendModuleEvent("OnConfigChanged", var, cfg[var])
    if var == "partyScan" and ExaminerNS.PartyScanner then ExaminerNS.PartyScanner:Rebuild() end
end

-- Explain the selected setting in a wrapped tooltip.
local function ConfigCheckBox_OnEnter(self)
    local option = ex.options[self.id]
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(option.label, 1, 1, 1)
    GameTooltip:AddLine(option.tip, 1, 1, 1, true)
    GameTooltip:Show()
end

--------------------------------------------------------------------------------------------------------
--                                          Settings Choices                                          --
--------------------------------------------------------------------------------------------------------

-- Build the per-module caching choices.
local function MenuInit(parent, list)
    list[1].text = "|cff00c0ff" .. ExaminerNS.L["Examiner Core Caching"]
    list[1].value = "Core"
    list[1].checked = cfg.caching.Core
    list[1].tip = ExaminerNS.L["Automatically saves inspected players' gear and basic details."]
    for index, mod in ipairs(ex.modules) do
        if mod.canCache then
            local tbl = list[#list + 1]
            tbl.text = mod.title
            tbl.value = mod.token
            tbl.checked = cfg.caching[mod.token]
            tbl.tip = mod.cacheHelp
                or ExaminerNS.L["Save this module's data with player profiles. Requires Core Caching."]
        end
    end
end

-- Toggle the selected module cache preference.
local function MenuSelect(parent, entry)
    cfg.caching[entry.value] = not cfg.caching[entry.value]
    if ExaminerNS.PartyScanner then ExaminerNS.PartyScanner:Rebuild() end
end

-- Offer the calculated source and the available Blizzard source.
local function SourceMenuInit(parent, list)
    local C, L = ExaminerNS.Compat, ExaminerNS.L
    local available = (C.isRetail or C.isForever)
        and type(C_PaperDollInfo and C_PaperDollInfo.GetInspectItemLevel) == "function"
    for index, value in ipairs({ "calculated", "blizzard" }) do
        local row = list[index]
        row.text = L[value == "calculated" and "Calculated" or "Blizzard"]
        row.value = value
        row.checked = cfg.itemLevelSource == value
        row.header = value == "blizzard" and not available
        row.tip = row.header and L["Not available in this WoW version."]
            or L[value == "calculated" and "Uses Examiner's equipped item-level calculation." or "Uses Blizzard's equipped item level. Missing values are shown as a dash."]
    end
end

-- Save the item-level source and refresh the current statistics.
local function SourceMenuSelect(parent, entry)
    if entry.header then
        return
    end
    cfg.itemLevelSource = entry.value
    ex:SendModuleEvent("OnConfigChanged", "itemLevelSource", entry.value)
end

-- Fill the closed selector behind its label and arrow.
local function AddSelectorBackground(dropdown)
    local background = dropdown:CreateTexture(nil, "BACKGROUND")
    background:SetColorTexture(0, 0, 0, 0.5)
    background:SetAllPoints(dropdown)
    dropdown.background = background
end

-- Explain the setting over either the label or the dropdown arrow.
local function AddSelectorTooltip(dropdown, description)
    local function Show(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:ClearLines()
        GameTooltip:AddLine(dropdown.label:GetText(), 1, 0.82, 0, true)
        GameTooltip:AddLine(description, 1, 1, 1, true)
        GameTooltip:Show()
    end
    local function Hide(self)
        if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
    end
    dropdown:EnableMouse(true)
    dropdown:SetScript("OnEnter", Show)
    dropdown:SetScript("OnLeave", Hide)
    dropdown.button:SetScript("OnEnter", Show)
    dropdown.button:SetScript("OnLeave", Hide)
    dropdown:HookScript("OnHide", function(self)
        Hide(self)
        Hide(self.button)
    end)
end

-- Create a single-line selector with a right-aligned dropdown arrow.
function Widgets.CreateSelector(self, title, initialize, selectValue, description, multiple)
    local page = self.settingsContent
    local dropdown = AzDropDown:CreateDropDown(page, -190, initialize, selectValue, false, not multiple)
    dropdown:SetWidth(Widgets.ContentWidth(self))
    dropdown.label:SetJustifyH("LEFT")
    dropdown.label:SetTextColor(unpack(SETTINGS_GOLD))
    dropdown:SetBackdrop(nil)
    AddSelectorBackground(dropdown)
    dropdown.menuFillColor = { 0, 0, 0, 1 }
    dropdown.menuAutoFlip = true
    dropdown.menuBounds = self.settingsScroll
    dropdown.menuRoot = ex
    dropdown.menuInset = 6
    dropdown.button:SetHitRectInsets(0, 0, 0, 0)
    -- Open the options from the arrow at the right edge.
    dropdown.button:SetScript("OnClick", function(self)
        AzDropDown:ToggleMenu(self:GetParent(), "TOPRIGHT", "BOTTOMRIGHT")
    end)
    dropdown:SetText(title)
    AddSelectorTooltip(dropdown, description)
    return dropdown
end

--------------------------------------------------------------------------------------------------------
--                                          Widget Creation                                           --
--------------------------------------------------------------------------------------------------------

-- Create a scrollable preference page with the native scrollbar.
function Widgets.CreateScroll(self, name)
    local scroll =
        CreateFrame("ScrollFrame", name, self.page, "UIPanelScrollFrameTemplate")
    self.settingsScroll = scroll
    scroll:SetSize(self.page:GetWidth(), self.page:GetHeight() - 44)
    scroll:SetPoint("TOPLEFT", 0, -34)
    scroll:SetPoint("BOTTOMRIGHT", 0, 10)
    local content = CreateFrame("Frame", nil, scroll)
    self.settingsContent = content
    content:SetSize(self.page:GetWidth(), 310)
    scroll:SetScrollChild(content)
    local bar = scroll.ScrollBar or _G[scroll:GetName() .. "ScrollBar"]
    self.settingsScrollBar = bar
    local up = bar.ScrollUpButton or _G[bar:GetName() .. "ScrollUpButton"]
    local down = bar.ScrollDownButton or _G[bar:GetName() .. "ScrollDownButton"]
    bar.scrollStep = 24
    bar:ClearAllPoints()
    bar:SetWidth(SCROLLBAR_WIDTH)
    bar:SetPoint("TOPRIGHT", self.page, "TOPRIGHT", -SCROLLBAR_MARGIN, -50)
    bar:SetPoint("BOTTOMRIGHT", self.page, "BOTTOMRIGHT", -SCROLLBAR_MARGIN, 26)

    -- Clamp wheel and slider input to the available settings content.
    local function ScrollTo(value)
        AzDropDown:HideMenu()
        local maximum = math.max(0, content:GetHeight() - scroll:GetHeight())
        value = math.max(0, math.min(maximum, value or 0))
        if scroll:GetVerticalScroll() ~= value then
            scroll:SetVerticalScroll(value)
        end
        bar:SetMinMaxValues(0, maximum)
        if bar:GetValue() ~= value then
            bar:SetValue(value)
        end
        bar:SetShown(maximum > 0)
        if up then
            up:SetEnabled(value > 0)
        end
        if down then
            down:SetEnabled(value < maximum)
        end
    end

    -- Scroll settings when dragging the thumb.
    bar:SetScript("OnValueChanged", function(_, value)
        ScrollTo(value)
    end)
    scroll:EnableMouseWheel(true)
    -- Scroll settings and version credits while keeping the heading fixed.
    scroll:SetScript("OnMouseWheel", function(_, delta)
        ScrollTo(scroll:GetVerticalScroll() - delta * 24)
    end)
    -- Recalculate the scroll range when the settings viewport changes.
    scroll:SetScript("OnSizeChanged", function()
        ScrollTo(scroll:GetVerticalScroll())
    end)
    self.ScrollSettingsTo = ScrollTo
    self.page:HookScript("OnHide", function()
        AzDropDown:HideMenu()
    end)
    ScrollTo(0)
    return content

end

-- Refresh the settings viewport after the footer space becomes available or is restored.
function Widgets.OnLayoutChanged(self)
    if not self.settingsScroll then return end
    self.settingsScroll:SetHeight(self.page:GetHeight() - 44)
    local changed = self.settingsScroll:GetScript("OnSizeChanged")
    if changed then changed(self.settingsScroll) end
end

-- Create the checkboxes belonging to this page.
function Widgets.CreateCheckboxes(self, appearanceOptions)
    local content = self.settingsContent
    self.checkBtns = {}
    for index, option in ipairs(ex.options) do
        if (option.section == "appearance") == appearanceOptions then
            local chk = CreateFrame("CheckButton", nil, content)
            chk:SetSize(21, 21)
            chk:SetScript("OnClick", ConfigCheckBox_OnClick)
            chk:SetScript("OnEnter", ConfigCheckBox_OnEnter)
            chk:SetScript("OnLeave", ex.HideGTT)

            chk:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
            chk:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
            chk:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight")
            chk:SetDisabledCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check-Disabled")
            chk:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")

            chk:SetChecked(cfg[option.var])

            chk.text = ExaminerNS.Fonts.Create(chk, "ARTWORK", nil, "GameFontNormalSmall")
            chk.text:SetTextColor(unpack(SETTINGS_GOLD))
            chk.text:SetText(option.label)
            chk.text:SetJustifyH("LEFT")
            chk.text:SetWordWrap(true)
            local previewWidth = 0
            if option.var == "showMinimapButton" then
                chk.icon = chk:CreateTexture(nil, "ARTWORK")
                chk.icon:SetSize(16, 16)
                chk.icon:SetTexture(ExaminerNS.Broker.icon)
                previewWidth = 24
            end
            chk.previewWidth = previewWidth

            chk.id = index
            chk.var = option.var

            self.checkBtns[#self.checkBtns + 1] = chk
        end
    end
end

-- Lay out controls using the available width and preserve translated label wrapping.
function Widgets.Layout(self, placeControls)
    local content = self.settingsContent
    local y = 4
    local width = Widgets.ContentWidth(self)
    local function Place(frame, height, offset)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", CONTENT_LEFT, -y - (offset or 0))
        y = y + height
    end
    local function Section(index)
        if index > 1 then y = y + 10 end
        local section = self.sections[index]
        Place(section.heading, 19)
        section.line:ClearAllPoints()
        section.line:SetPoint("TOPLEFT", CONTENT_LEFT, -y)
        section.line:SetPoint("TOPRIGHT", -CONTENT_RIGHT, -y)
        y = y + 7
    end
    local function Checkbox(chk)
        local labelWidth = math.max(1, width - chk:GetWidth() - chk.previewWidth)
        chk.text:SetWidth(labelWidth)
        local height = math.max(chk:GetHeight(), chk.text:GetStringHeight() + 4)
        chk.text:ClearAllPoints()
        if height > chk:GetHeight() then
            chk.text:SetPoint("TOPLEFT", chk, "TOPRIGHT", 0, -2)
        else
            chk.text:SetPoint("LEFT", chk, "RIGHT", 0, 1)
        end
        local textWidth = math.min(labelWidth, math.ceil(chk.text:GetStringWidth()))
        if chk.icon then
            chk.icon:ClearAllPoints()
            chk.icon:SetPoint("LEFT", chk.text, "LEFT", textWidth + chk.previewWidth - chk.icon:GetWidth(), 0)
        end
        chk:SetHitRectInsets(0, -(textWidth + chk.previewWidth), 0, -(height - chk:GetHeight()))
        Place(chk, height + 5)
    end
    local function Checkboxes(section, paddingBefore, paddingAfter)
        y = y + (paddingBefore or 0)
        for _, chk in ipairs(self.checkBtns) do
            if (ex.options[chk.id].section or "inspection") == section then Checkbox(chk) end
        end
        y = y + (paddingAfter or 0)
    end
    placeControls(Place, Checkboxes, Section)
    if self.versionText then
        self.versionText:ClearAllPoints()
        self.versionText:SetPoint("TOP", content, "TOP", 0, -y - 10)
        content:SetHeight(y + 34)
    else
        content:SetHeight(y + 8)
    end
    self.ScrollSettingsTo(self.settingsScroll:GetVerticalScroll())
end

-- Synchronize a checkbox after its preference changes.
function Widgets.UpdateCheckbox(self, var, value)
    for _, chk in ipairs(self.checkBtns or {}) do
        if chk.var == var then chk:SetChecked(value) end
    end
end

mod.OnLayoutChanged = Widgets.OnLayoutChanged

-- Initialize the inspection, gear and caching controls.
function mod:OnInitialize()
    cfg = ex.cfg
    local content = Widgets.CreateScroll(self, "ExaminerSettingsScroll")
    vers:SetParent(content)
    Widgets.CreateCheckboxes(self, false)
    self.dropDown = Widgets.CreateSelector(self, ExaminerNS.L["Enabled Module Caching"], MenuInit, MenuSelect,
        ExaminerNS.L["Chooses which modules save data with inspected player profiles."], true)
    self.sourceDropDown = Widgets.CreateSelector(self, ExaminerNS.L["Average Item Level"], SourceMenuInit, SourceMenuSelect,
        ExaminerNS.L["Chooses how the average item level of equipped gear is determined."])
    self.sections = {}
    for index, title in ipairs({ExaminerNS.L["Inspection"], ExaminerNS.L["Gear & Tooltips"], ExaminerNS.L["Caching"]}) do
        local heading = ExaminerNS.Fonts.Create(content, nil, "ARTWORK", "GameFontHighlightSmall")
        heading:SetText(title)
        heading:SetTextColor(0.5, 0.75, 1)
        heading.examinerOwnTextColor = true
        local line = content:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(0.5, 0.75, 1, 0.22)
        line:SetHeight(1)
        self.sections[index] = {heading = heading, line = line}
    end
    self:LayoutSettings()
end

-- Arrange the remaining preference groups and version credit.
function mod:LayoutSettings()
    Widgets.Layout(self, function(Place, Checkboxes, Section)
        Section(1)
        Checkboxes("inspection")
        Section(2)
        Checkboxes("gear")
        Place(self.sourceDropDown, 32)
        Section(3)
        Place(self.dropDown, 30)
        Checkboxes("caching")
    end)
end

function mod:OnConfigChanged(var, value)
    Widgets.UpdateCheckbox(self, var, value)
end
