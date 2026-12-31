--------------------------------------------------------------------------------------------------------
--
-- Services/Broker.lua
-- Offers inspection and Settings shortcuts through WoW options and addon launchers.
--
----------------------

local _, ns = ...
if ns.blocked then return end
local ex = ns.ex
local texturePath = "Interface\\AddOns\\" .. ns.addonName .. "\\Textures\\ExaminerLogo"
local B = {icon = texturePath .. "16.tga", minimapIcon = texturePath .. "32.tga",
    fallbackIcon = texturePath .. "24.tga"}
ns.Broker = B

-- Open a preferences page without toggling it off when already selected.
local function OpenPreferences(token)
    if not ex.info.name then ex:DoInspect("player") end
    local page = ex:GetModuleFromToken(token)
    if page and ex.cfg.activePage ~= page.index then ex:ShowModulePage(page.index) end
    ex:Display(true)
end

-- Register a launch page in WoW's AddOns settings.
local function RegisterOptions()
    if not Settings or not Settings.RegisterCanvasLayoutCategory or not Settings.RegisterAddOnCategory then return end

    local panel = CreateFrame("Frame")
    panel:Hide()
    local function RestoreLayer()
        if not ex.optionsStrata then return end
        ex:SetFrameStrata(ex.optionsStrata)
        ex.optionsStrata = nil
    end
    SettingsPanel:HookScript("OnHide", RestoreLayer)
    ex:HookScript("OnHide", RestoreLayer)
    local function OpenOverOptions(action)
        return function()
            ex.optionsStrata = ex.optionsStrata or ex:GetFrameStrata()
            ex:SetFrameStrata("DIALOG")
            action()
            if not ex:IsShown() then RestoreLayer() end
        end
    end
    local icon = panel:CreateTexture(nil, "ARTWORK")
    icon:SetSize(28, 28)
    icon:SetPoint("TOPLEFT", panel, "TOPLEFT", 20, -20)
    icon:SetTexture(B.minimapIcon)

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetText("Examiner")

    local previous = icon
    local function AddLine(text, gap, font)
        local line = panel:CreateFontString(nil, "ARTWORK", font or "GameFontHighlight")
        line:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -gap)
        line:SetPoint("RIGHT", panel, "RIGHT", -20, 0)
        line:SetJustifyH("LEFT")
        line:SetWordWrap(true)
        line:SetText(text)
        previous = line
    end
    local function AddButton(label, action)
        local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        button:SetSize(200, 24)
        button:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -8)
        button:SetText(label)
        button:SetScript("OnClick", action)
        previous = button
    end
    local metadata = ns.Compat.GetAddOnMetadata
    AddLine(ns.L["With Examiner, you can inspect other players' gear, stats, item level/GearScore, talents, PvP details, achievements, guild information, professions, glyphs and runes in one convenient window."], 8)
    AddLine("Examiner: " .. (metadata(ns.addonName, "Version") or ""), 12)
    AddLine("WoW: " .. GetBuildInfo(), 3)
    AddButton(ns.L["Settings"], OpenOverOptions(function() OpenPreferences("Config") end))
    AddButton(ns.L["Appearance"], OpenOverOptions(function() OpenPreferences("Appearance") end))
    AddButton(ns.L["Open Examiner"], OpenOverOptions(function()
        ex:DoInspect(ns.Compat.IsTrue(UnitExists("target")) and "target" or "player")
    end))
    AddLine(ns.L["Commands"], 16, "GameFontNormal")
    AddLine("/ex, /examiner — " .. ns.L["List available commands."], 5)
    AddLine("/ins [unit] — " .. ns.L["Inspect a player. Defaults to your target or yourself."], 5)
    AddLine(SETTINGS_KEYBINDINGS_LABEL, 16, "GameFontNormal")
    AddLine(table.concat({BINDING_NAME_EXAMINER_TARGET, BINDING_NAME_EXAMINER_SELF,
        BINDING_NAME_EXAMINER_MOUSEOVER, BINDING_NAME_EXAMINER_OPEN}, " · "), 5)
    AddButton(SETTINGS_KEYBINDINGS_LABEL, function()
        Settings.OpenToCategory(Settings.KEYBINDINGS_CATEGORY_ID)
    end)
    local category = Settings.RegisterCanvasLayoutCategory(panel, "Examiner")
    Settings.RegisterAddOnCategory(category)
end

RegisterOptions()

-- Share the same explicit shortcut with the optional minimap button.
function B.OnClick(_, button)
    if button == "LeftButton" then
        AzDropDown:HideMenu()
        if ex:IsVisible() then ex:Display(false)
        else ex:DoInspect(ns.Compat.IsTrue(UnitExists("target")) and "target" or "player") end
    elseif button == "RightButton" then
        AzDropDown:HideMenu()
        OpenPreferences("Config")
    end
end

function B.OnTooltipShow(tooltip)
    tooltip:AddLine("Examiner")
    tooltip:AddLine(ns.L["Left-click: inspect target or yourself; click again to close."], 1, 1, 1, true)
    tooltip:AddLine(ns.L["Right-click: open Settings."], 1, 1, 1, true)
end

--------------------------------------------------------------------------------------------------------
--                                           Inspect Launcher                                         --
--------------------------------------------------------------------------------------------------------

-- Register once, including when a display loads its broker library after Examiner.
local function Register()
    if B.object then return true end
    local broker = LibStub("LibDataBroker-1.1", true)
    if not broker then return false end
    B.object = broker:NewDataObject(ns.addonName, {
        type = "launcher",
        label = "Examiner",
        text = BINDING_NAME_EXAMINER_TARGET,
        icon = B.icon,
        OnClick = B.OnClick,
        OnTooltipShow = B.OnTooltipShow,
    })
    if B.object and B.listener then B.listener:UnregisterEvent("ADDON_LOADED") end
    return B.object ~= nil
end
B.Register = Register

-- Register independently of the optional minimap button, including on /reload updates.
function B.RegisterCompartment()
    if B.compartment then return true end
    local frame = AddonCompartmentFrame
    if not frame or type(frame.RegisterAddon) ~= "function" then return false end
    local entry = {
        text = "Examiner", icon = B.icon,
        func = function(_, input)
            local button = type(input) == "table" and input.buttonName or input
            B.OnClick(nil, type(button) == "string" and button or "LeftButton")
        end,
        funcOnEnter = function(button)
            GameTooltip:SetOwner(button, "ANCHOR_LEFT")
            GameTooltip:ClearLines()
            B.OnTooltipShow(GameTooltip)
            GameTooltip:Show()
        end,
        funcOnLeave = function() GameTooltip:Hide() end,
    }
    frame:RegisterAddon(entry)
    B.compartment = entry
    return true
end

if not B.RegisterCompartment() then
    local listener = CreateFrame("Frame")
    listener:RegisterEvent("ADDON_LOADED")
    listener:RegisterEvent("PLAYER_LOGIN")
    listener:SetScript("OnEvent", function(self, event)
        if B.RegisterCompartment() or event == "PLAYER_LOGIN" then self:UnregisterAllEvents() end
    end)
end

if not Register() then
    B.listener = CreateFrame("Frame")
    B.listener:RegisterEvent("ADDON_LOADED")
    B.listener:SetScript("OnEvent", function(self)
        if Register() then self:UnregisterEvent("ADDON_LOADED") end
    end)
end
