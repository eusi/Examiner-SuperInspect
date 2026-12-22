--------------------------------------------------------------------------------------------------------
--
-- Modules/talents_modern.lua
-- Displays modern talent builds, tree selectors and copy/export controls.
--
----------------------

--------------------------------------------------------------------------------------------------------
--                                            Module Setup                                            --
--------------------------------------------------------------------------------------------------------

local _, ns = ...
if ns.blocked or ns.Compat.talentKind == "classic" then
    return
end
local ex, C = ns.ex, ns.Compat
local mod = ex:CreateModule("Talents", TALENTS)
mod.help = ns.L["Shows talent trees."]
if C.isForever then
    mod.help = mod.help .. "\n" .. ns.L["Right-click: choose which talents/specialization to view."]
end
mod.toggleHelp = ns.L["Enable/disable the Talents module, which shows talent trees."]
mod.cacheHelp = ns.L["Saves talent builds for later viewing. Requires Core Caching."]
mod.canCache = true
mod:HasButton(true)
mod:CreatePage(true)
local page = mod.page
-- Do not forward talent-page wheel input to the character model.
page:EnableMouseWheel(true)
-- Scroll the current content within its available range.
page:SetScript("OnMouseWheel", function() end)

--------------------------------------------------------------------------------------------------------
--                                          Widget Creation                                           --
--------------------------------------------------------------------------------------------------------

-- Parent to Examiner: the PlayerModel is hidden while viewing talents.
page:SetParent(ex)
page:ClearAllPoints()
page:SetPoint("TOP", ex.model, "TOP")
page:SetFrameLevel(ex.model:GetFrameLevel() + 1)
page:SetBackdrop(nil)
-- Separate frame extends the artwork behind the footer.
local backdrop = CreateFrame("Frame", nil, ex)
backdrop:SetFrameLevel(ex.model:GetFrameLevel())
backdrop:SetSize(320, 354)
backdrop:SetPoint("TOPLEFT", ex.model, "TOPLEFT", 0, 0)
backdrop:SetPoint("BOTTOMRIGHT", ex.model, "BOTTOMRIGHT", 0, 0)
backdrop:EnableMouse(false)
backdrop:Hide()
mod.backgroundFrame = backdrop
local background = backdrop:CreateTexture(nil, "BACKGROUND")
background:SetPoint("TOPRIGHT")
background:SetSize(320, 354)
background:SetAlpha(1)
background:Hide()
local backgroundFill = backdrop:CreateTexture(nil, "BACKGROUND", nil, -1)
backgroundFill:SetAllPoints(backdrop)
backgroundFill:SetColorTexture(0.03, 0.03, 0.03, 1)
mod.backgroundTexture = background
local backdropPortraitMask, backdropPortraitMasked
local headerShade = backdrop:CreateTexture(nil, "BORDER")
headerShade:SetPoint("TOPLEFT", backdrop, "TOPLEFT")
headerShade:SetPoint("TOPRIGHT", backdrop, "TOPRIGHT")
headerShade:SetHeight(34)
headerShade:SetColorTexture(1, 1, 1, 1)
if headerShade.SetGradient and CreateColor then
    headerShade:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0), CreateColor(0, 0, 0, 0.82))
else
    headerShade:SetGradientAlpha("VERTICAL", 0, 0, 0, 0, 0, 0, 0, 0.82)
end
headerShade:Hide()
local specIcon = page:CreateTexture(nil, "ARTWORK")
local SPEC_ICON_SIZE, SPEC_ICON_INSET = 20, 10
local SPEC_HEADING_RISE = C.isRetail and 6 or 0
specIcon:SetSize(SPEC_ICON_SIZE, SPEC_ICON_SIZE)
specIcon:SetPoint("TOPLEFT", 12, -SPEC_ICON_INSET)
specIcon:Hide()
local subtitle = ns.Fonts.Create(page, nil, "ARTWORK", "GameFontHighlightSmall")
subtitle:SetPoint("TOPLEFT", 38, -14)
subtitle:SetPoint("TOPRIGHT", C.isRetail and -138 or -82, -14)
subtitle:SetJustifyH("LEFT")
mod.specLabel = subtitle
local status = ns.Fonts.Create(page, nil, "ARTWORK", "GameFontHighlightSmall")
status:SetPoint("TOPLEFT", 12, -38)
status:SetPoint("TOPRIGHT", -12, -38)
status:SetJustifyH("LEFT")
status:SetHeight(24)
local scroll = CreateFrame("ScrollFrame", nil, page)
scroll:SetPoint("TOPLEFT", 16, -108)
scroll:SetPoint("BOTTOMRIGHT", -16, 52)
local canvas = CreateFrame("Frame", nil, scroll)
canvas:SetSize(300, 300)
scroll:SetScrollChild(canvas)
local tabs, buttons, lines = {}, {}, {}
mod.treeTabs = tabs
local selected, selectedKey = 1, nil
local expanded
mod.navigation = {}

-- Show only the active build, including snapshots saved before group selection was disabled.
function mod:GetSelectedData()
    local data = ex.talentData
    if C.isForever and data and data.groups then
        return data.groups[data.activeGroup] or { state = "unavailable", trees = {} }
    end
    return data
end

if C.isForever then
-- Keep unverified group choices visible while allowing only the active build.
function mod.MenuInit(parent, list)
    if not ex.talentData then return end
    list[1].text, list[1].header = ns.L["Shown Spec"], 1
    list[2].text, list[2].value, list[2].checked = "|cff00ff00" .. ns.L["Active"] .. "|r", "active", true
    for group = 1, 2 do
        local entry = list[group + 2]
        entry.text = "|cff808080" .. ns.L[group == 1 and "Primary" or "Secondary"] .. "|r"
        entry.value, entry.checked, entry.disabled = group, false, true
        entry.header, entry.tip = 1, ns.L["Not available"]
    end
end

-- Reset the view only for the active entry; reject disabled group actions.
function mod.MenuSelect(parent, entry)
    if not mod:IsEnabled() or not ex.talentData or not entry
        or entry.disabled or entry.value ~= "active" then return end
    mod.selectedGroup = nil
    selected, selectedKey = 1, nil
    scroll:SetVerticalScroll(0)
    scroll:SetHorizontalScroll(0)
    mod:Draw()
end
end

--------------------------------------------------------------------------------------------------------
--                                       View State And Export                                        --
--------------------------------------------------------------------------------------------------------

-- Clear modern talent controls before showing another build.
local function ResetView()
    scroll:SetVerticalScroll(0)
    scroll:SetHorizontalScroll(0)
end

-- Check whether the current talent snapshot can be displayed.
local function Showable(data)
    if C.isMists then
        local glyphs = ex:GetModuleFromToken("Glyphs")
        if glyphs and glyphs:IsEnabled() and glyphs.hasData then
            return true
        end
    end
    if not data or data.state == "locked" then
        return false
    end
    if C.IsString(data.loadout) and data.loadout ~= "" then
        return true
    end
    for _, list in ipairs({ data.trees or {}, data.extraTrees or {} }) do
        for _, tree in ipairs(list) do
            if #(tree.nodes or {}) > 0 or (data.state == "ready" and C.Number(tree.points) ~= nil) then
                return true
            end
        end
    end
    return false
end
local copy = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
mod.copyButton = copy
copy:Hide()
copy:SetSize(66, 18)
copy:SetPoint("TOPRIGHT", C.isRetail and -70 or -10, -11)
copy:SetText(ns.L["Copy build"])
local copyFont = GameFontNormalSmall:GetFont()
copy:SetNormalFontObject(GameFontNormalSmall)
copy:SetHighlightFontObject(GameFontHighlightSmall)
copy:SetDisabledFontObject(GameFontDisableSmall)
copy:GetFontString():SetFont(copyFont, 9)
local function ShowCopyPopup(prompt, text)
    if not C.IsString(text) or text == "" then return end
    local library = LibStub and LibStub("LibFroznFunctions-1.0", true)
    if not library or type(library.ShowPopupWithTextAndEditBox) ~= "function" then return end
    library:ShowPopupWithTextAndEditBox({
        prompt = ns.L[prompt],
        lockedText = text,
        iconFile = "Interface\\Icons\\INV_Misc_Book_11",
        acceptButtonText = CLOSE,
    })
end

-- Show the build in a selectable popup.
copy:SetScript("OnClick", function()
    local data = mod:GetSelectedData()
    ShowCopyPopup("Copy the talent build with Ctrl+C.", data and C.Text(data.loadout))
end)

-- Show the control description or unavailable-data explanation.
copy:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(ns.L["Shows the import code for this talent build. Copy it with Ctrl+C."])
    GameTooltip:Show()
end)
copy:SetScript("OnLeave", ex.HideGTT)
local copyLink = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
mod.copyLinkButton = copyLink
copyLink:SetSize(56, 18)
copyLink:SetPoint("TOPRIGHT", -10, -11)
copyLink:SetText(ns.L["Copy link"])
copyLink:SetNormalFontObject(GameFontNormalSmall)
copyLink:SetHighlightFontObject(GameFontHighlightSmall)
copyLink:SetDisabledFontObject(GameFontDisableSmall)
copyLink:GetFontString():SetFont(copyFont, 9)
copyLink:Hide()

-- Reserve the space occupied by the translated copy buttons in the active font.
local function SizeCopyButton(button, minimum)
    local label = button:GetFontString()
    local textWidth = label:GetUnboundedStringWidth() or label:GetStringWidth()
    button:SetWidth(math.max(minimum, math.ceil(textWidth) + 16))
end
-- Show the talent link in a selectable popup.
copyLink:SetScript("OnClick", function()
    local data = mod:GetSelectedData()
    local text = data and C.Text(data.loadout)
    ShowCopyPopup("Copy the talent link with Ctrl+C.", text and ns.TalentBuildLink(text, data, ex.info.classFixed))
end)

-- Show the control description or unavailable-data explanation.
copyLink:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(ns.L["Shows the Wowhead link for this talent build. Copy it with Ctrl+C to open it in your browser."])
    GameTooltip:Show()
end)
copyLink:SetScript("OnLeave", ex.HideGTT)

--------------------------------------------------------------------------------------------------------
--                                          Talent Tooltips                                           --
--------------------------------------------------------------------------------------------------------

-- Show talent details for the hovered entry.
local function Tooltip(button)
    local node = button.node
    local entry = node and node.entry
    if not entry then
        if node and node.pvp then
            GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
            GameTooltip:SetText(ns.L["PvP talent information not available"])
            GameTooltip:Show()
        end
        return
    end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    local native = false
    local data, session = ex.talentData, ns.Inspector.active
    if
        C.isMists
        and data
        and not data.cached
        and not ex.isCacheEntry
        and session
        and not session.cached
        and session.serverReady
        and ns.Inspector:Valid(session)
        and (ex.isSelf or ns.Inspector.notificationGUID == session.guid)
    then
        if node.glyphSlot and type(GameTooltip.SetGlyph) == "function" then
            native =
                pcall(GameTooltip.SetGlyph, GameTooltip, node.glyphSlot, data.group, not ex.isSelf, ex.unit)
        elseif type(GameTooltip.SetTalent) == "function" then
            native = pcall(
                GameTooltip.SetTalent,
                GameTooltip,
                node.id,
                not ex.isSelf,
                data.group,
                ex.unit,
                ex.info.classID
            )
        end
    end
    if not native then
        if entry.spell then
            GameTooltip:SetSpellByID(entry.spell)
        else
            GameTooltip:SetText(entry.name or "")
        end
    end
    if node.unlockLevel then
        GameTooltip:AddLine(ns.F("Unlocks at level %d", node.unlockLevel), 0.7, 0.7, 0.7)
    end
    if node.glyphType == 1 or node.glyphType == 2 then
        GameTooltip:AddLine(ns.L[node.glyphType == 1 and "Major glyph" or "Minor glyph"], 0.5, 0.75, 1)
    end
    if not node.pvp and not node.glyph then
        local rank = string.format("%d / %d", node.rank, node.max)
        if button.compact and node.rank == 0 then GameTooltip:AddLine(rank, 0.65, 0.65, 0.65)
        else GameTooltip:AddLine(rank, 1, 0.82, 0) end
    end
    for _, choice in ipairs(node.choices or {}) do
        if choice ~= entry then
            GameTooltip:AddLine(choice.name, 0.7, 0.7, 0.7)
        end
    end
    GameTooltip:Show()
end

--------------------------------------------------------------------------------------------------------
--                                           Node Creation                                            --
--------------------------------------------------------------------------------------------------------

-- Create a modern talent button and rank label.
local function TalentButton(parent, pool, index, compact)
    if pool[index] then
        return pool[index]
    end
    local button = CreateFrame("Button", nil, parent)
    button.compact = compact
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    button.border = button:CreateTexture(nil, "OVERLAY")
    button.border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    button.border:SetPoint("CENTER")
    button.rank = ns.Fonts.Create(button, nil, "OVERLAY", "GameFontNormalSmall")
    button.rank:SetPoint("BOTTOMRIGHT", 3, -3)
    button:SetScript("OnEnter", Tooltip)
    button:SetScript("OnLeave", ex.HideGTT)
    pool[index] = button
    return button
end

local function Button(index)
    return TalentButton(canvas, buttons, index)
end

local pvpButtons = {}
mod.pvpButtons = pvpButtons

-- Keep selected PvP talents in the header alongside the regular talent trees.
local function DrawPvPTalents(tree, right, y)
    local nodes = tree and tree.nodes or {}
    for index, node in ipairs(nodes) do
        local button = TalentButton(page, pvpButtons, index, true)
        button.node = node
        button:SetSize(18, 18)
        button:ClearAllPoints()
        button:SetPoint("TOPRIGHT", -right - (#nodes - index) * 22, y)
        ns.SetTalentIcon(button.icon, node.entry)
        button.icon:SetDesaturated(false)
        button.border:SetSize(22, 22)
        button.border:SetVertexColor(1, 0.82, 0)
        button.border:Show()
        button.rank:Hide()
        button:Show()
    end
    for index = #nodes + 1, #pvpButtons do
        if GameTooltip:GetOwner() == pvpButtons[index] then GameTooltip:Hide() end
        pvpButtons[index].node = nil
        pvpButtons[index]:Hide()
    end
    return #nodes > 0 and #nodes * 22 + 4 or 0
end

local function TreeIcon(tree, data)
    local first = tree and tree.nodes and tree.nodes[1]
    return (tree and C.Icon(tree.icon))
        or (tree and tree.role == "spec" and C.Icon(data.specIcon))
        or (first and first.entry and C.Icon(first.entry.icon))
        or C.Icon(data.specIcon)
end

-- Draw an additional tree with the same viewport and artwork as the primary tree.
local function DrawExtraTree(panel, tree, data, width, height, compact)
    if not panel.canvas then
        panel.canvas = CreateFrame("Frame", nil, panel.body)
        panel.canvas:SetPoint("TOPLEFT")
        panel.buttons, panel.lines = {}, {}
        panel.nodeButton = function(index) return TalentButton(panel.canvas, panel.buttons, index, compact) end
    end
    if compact then
        local name = tree.labelName or (tree.role == "spec" and data.specName) or tree.name
        ns.SetCompactTalentHeading(panel, name, TreeIcon(tree, data), tree.compactPoints or tree.points)
    else
        ns.SetExpandedTalentHeading(panel.title, panel.specIcon, tree.labelName or tree.name,
            TreeIcon(tree, data), tree.compactPoints or tree.points)
        local image, kind, _, section = ns.TalentBackground(data.specID, ex.info.classFixed, tree.backgroundSpecID)
        ns.SetExpandedTalentBackground(panel, image, kind, section)
    end
    for _, button in ipairs(panel.buttons) do button:Hide() end
    for _, line in ipairs(panel.lines) do line:Hide() end
    ns.DrawTalentTree(panel, tree, panel.canvas, width, height, panel.nodeButton, panel.lines, 1, compact)
    for _, button in ipairs(panel.buttons) do button:EnableMouse(panel.interactive) end
end

local function HasThreeTrees(trees)
    for index = 1, 3 do
        local tree = trees[index]
        if not tree or tree.disabled or #(tree.nodes or {}) == 0 then return false end
    end
    return #trees == 3
end

-- Keep available Retail sections in class, specialization and hero order.
local function RetailLayout(trees)
    local roles = {}
    for index, tree in ipairs(trees) do
        local role = tree.role or "other"
        if role ~= "pvp" and not tree.disabled and #(tree.nodes or {}) > 0 then
            roles[role] = roles[role] or index
        end
    end
    local center = roles.spec or roles.other or roles.class or roles.hero
    if not center then return end
    local left = roles.class or roles.other
    if left == center then left = nil end
    local right = roles.hero ~= center and roles.hero or nil
    local order = {}
    if left then order[#order + 1] = left end
    order[#order + 1] = center
    if right then order[#order + 1] = right end
    return { left = left, center = center, right = right, order = order }
end

--------------------------------------------------------------------------------------------------------
--                                           Tree Selectors                                           --
--------------------------------------------------------------------------------------------------------

-- Measure outside the constrained visible label, which may already report an ellipsized width.
local tabMeasure = ns.Fonts.Create(page, nil, "OVERLAY", "GameFontNormalSmall")
tabMeasure:Hide()
local function TabTextWidth(text, source)
    if source then tabMeasure:SetFont(source:GetFont()) end
    tabMeasure:SetText(text)
    return C.Number(tabMeasure:GetStringWidth(), 0)
end

-- Create a selector for one available talent tree.
local function CreateTreeTab(index)
    local tab = CreateFrame("Button", nil, page)
    tab.index = index
    tab.pieces = {}
    for part = 1, 3 do
        local texture = tab:CreateTexture(nil, "BORDER")
        tab.pieces[part] = texture
        texture:SetSize(part == 2 and 32 or 16, 32)
        if part == 1 then
            texture:SetTexCoord(0, 0.25, 0, 1)
        elseif part == 3 then
            texture:SetTexCoord(0.75, 1, 0, 1)
        else
            texture:SetTexCoord(0.25, 0.75, 0, 1)
        end
    end
    local label = ns.Fonts.Create(tab, nil, "OVERLAY", "GameFontNormalSmall")
    label:SetJustifyH("CENTER")
    label:SetJustifyV("MIDDLE")
    tab:SetFontString(label)
    tab.label = label
    label:SetWordWrap(false)
    tab.pointLabel = ns.Fonts.Create(tab, nil, "OVERLAY", "GameFontNormalSmall")
    tab.pointLabel:SetWordWrap(false)
    tab.pointLabel:SetJustifyH("LEFT")
    tab.pointLabel:SetJustifyV("MIDDLE")
    tab.pointLabel:SetTextColor(0, 1, 0)
    tab:SetNormalFontObject(GameFontNormalSmall)
    tab:SetHighlightFontObject(GameFontHighlightSmall)
    tab:SetHighlightTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight", "ADD")
    local highlight = tab:GetHighlightTexture()
    highlight:ClearAllPoints()
    highlight:SetAllPoints(tab)
    tab.highlight = highlight
    -- Apply the selected control action.
    tab:SetScript("OnClick", function(self)
        if self.unavailable then
            return
        end
        selected = self.index
        selectedKey = self.key
        if expanded then expanded.mode = "standard" end
        ResetView()
        mod:Draw()
    end)
    -- Show the control description or unavailable-data explanation.
    tab:SetScript("OnEnter", function(self)
        if self.reason then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.reason)
            GameTooltip:Show()
        end
    end)
    tab:SetScript("OnLeave", ex.HideGTT)
    -- Register native tab art before generic style discovery can apply flat button surfaces.
    ns.Appearance.TalentTab(tab, false)
    return tab
end

--------------------------------------------------------------------------------------------------------
--                                            Tree Display                                            --
--------------------------------------------------------------------------------------------------------

-- Render the available talent snapshot.
function mod:Draw()
    local data = self:GetSelectedData() or { trees = {}, state = "loading", message = "Waiting for talent data." }
    local waitingForTrees = expanded and expanded.holding and data.state == "loading" and not data.cached
    if ns.UITransitions.DeferPage(self, Showable(data) and not waitingForTrees,
        data.state == "unavailable" or data.state == "locked") then
        if expanded then expanded:ClearContent(true) end
        return
    end
    local trees = ns.TalentTabs(data, ex.info.classFixed)
    local pvpTree
    if C.isRetail and trees[#trees] and trees[#trees].role == "pvp" then
        pvpTree = table.remove(trees)
    end
    self.displayTrees = trees
    if selectedKey then
        local found = false
        for index, tree in ipairs(trees) do
            if tree.key == selectedKey then
                selected = index
                found = true
                break
            end
        end
        if not found then
            selected = 1
        end
    end
    selected = math.min(selected, math.max(1, #trees))
    if trees[selected] and trees[selected].disabled then
        for index, tree in ipairs(trees) do
            if not tree.disabled then
                selected = index
                break
            end
        end
    end
    selectedKey = trees[selected] and trees[selected].key
    local buildText = C.Text(data.loadout) or ""
    local link = ns.TalentBuildLink(buildText, data, ex.info.classFixed)
    local layout
    if C.isRetail then layout = RetailLayout(trees) end
    local center
    if expanded then
        local showLoading = data.state == "loading" and not C.isForever
        local top = showLoading and 70 or 40
        local height = math.max(100, page:GetHeight() - top - 8)
        local pageTop = (page:GetTop() or 0) - (ex:GetTop() or 0)
        local headingCenter = pageTop - SPEC_ICON_INSET - SPEC_ICON_SIZE / 2
        local ready = page:IsShown() and (layout ~= nil or (not C.isRetail and HasThreeTrees(trees)))
        center = expanded:Update(ready, height, pageTop - top, headingCenter, layout)
        if center then
            for _, panel in ipairs(expanded.panels) do
                if panel.treeIndex then DrawExtraTree(panel, trees[panel.treeIndex], data, panel.canvasWidth, height) end
            end
        end
    end
    local compact = expanded and expanded.compact
    local actionsInTabs = center ~= nil or compact
    backgroundFill:SetShown(not compact)
    local compactTrees, winner
    if compact then
        compactTrees = {}
        for _, index in ipairs(layout and layout.order or {1, 2, 3}) do
            compactTrees[#compactTrees + 1] = trees[index]
        end
        winner = ns.CompactTalentLeader(compactTrees)
    end
    local displayed = center or selected
    local tree = trees[displayed]
    local backdropTree = (winner and compactTrees[winner]) or tree
    local heading = (backdropTree and (C.isForever or (center and tree.role ~= "spec"))
        and (backdropTree.fullName or backdropTree.name))
        or data.specName
        or (tree and (center or #trees == 1) and tree.name)
        or ""
    if C.isMists and data.specRole then
        local role = _G[data.specRole] or data.specRole
        heading = heading ~= "" and (heading .. ns.textSeparator .. role) or role
    end
    if C.isMists and C.IsString(ex.info.class) and ex.info.class ~= "" then
        local spec = C.Text(data.specName)
        if spec == "" then
            spec = nil
        end
        heading = ex.info.class .. "\n" .. (spec or _G[data.specRole or ""] or data.specRole or ns.L.Talents)
    end
    subtitle:SetText(heading)
    subtitle:SetShown(not compact)
    local icon = (C.isForever and backdropTree and backdropTree.icon) or data.specIcon
    specIcon:ClearAllPoints()
    specIcon:SetPoint("TOPLEFT", 12, -SPEC_ICON_INSET + (center and SPEC_HEADING_RISE or 0))
    if compact then
        specIcon:Hide()
    elseif center then
        ns.SetExpandedTalentHeading(subtitle, specIcon, heading, TreeIcon(tree, data), tree.compactPoints or tree.points)
    elseif icon then
        specIcon:SetTexture(icon)
        specIcon:Show()
    else
        specIcon:Hide()
    end
    local image, kind, source, section
    if compact and not winner then
        image, kind = ns.TalentClassArtwork(data.specID, ex.info.classFixed)
        source = image and "class"
    else
        image, kind, source, section =
            ns.TalentBackground(data.specID, ex.info.classFixed, backdropTree and backdropTree.backgroundSpecID)
    end
    mod.backgroundKind = kind
    mod.backgroundSource = source or kind
    local headerExtension = 0
    if actionsInTabs then
        local bandBottom = ex.styleSkin and ex.styleSkin.band:GetBottom()
        local modelTop = ex.model:GetTop()
        headerExtension = bandBottom and modelTop and math.max(0, bandBottom - modelTop) or 38
    end
    backdrop:ClearAllPoints()
    backdrop:SetPoint("TOPLEFT", ex.model, "TOPLEFT", 0, headerExtension)
    backdrop:SetPoint("BOTTOMRIGHT", ex.model, "BOTTOMRIGHT")
    headerShade:SetShown(headerExtension > 0)
    if headerExtension > 0 then
        if not backdropPortraitMask then
            backdropPortraitMask = backdrop:CreateMaskTexture(nil, "ARTWORK")
            backdropPortraitMask:SetTexture(ns.assetPath .. "Textures\\TalentHeaderPortraitMask.tga", "CLAMP", "CLAMP")
            backdropPortraitMask:SetPoint("CENTER", ex.portrait, "CENTER")
        end
        local portraitClearance = ex.portrait:GetWidth() + 24
        backdropPortraitMask:SetSize(portraitClearance, portraitClearance)
        if not backdropPortraitMasked then
            background:AddMaskTexture(backdropPortraitMask)
            backgroundFill:AddMaskTexture(backdropPortraitMask)
            headerShade:AddMaskTexture(backdropPortraitMask)
            backdropPortraitMasked = true
        end
    elseif backdropPortraitMasked then
        background:RemoveMaskTexture(backdropPortraitMask)
        backgroundFill:RemoveMaskTexture(backdropPortraitMask)
        headerShade:RemoveMaskTexture(backdropPortraitMask)
        backdropPortraitMasked = nil
    end
    if image then
        mod.backgroundCrop = ns.ApplyTalentBackground(background, image, kind,
            ex.model:GetWidth(), ex.model:GetHeight() + headerExtension, section)
        background:Show()
    else
        mod.backgroundCrop = nil
        background:Hide()
    end
    local hasCopy, hasLink = buildText ~= "", link ~= nil
    copy:SetShown(hasCopy)
    copyLink:SetShown(hasLink)
    if hasCopy then SizeCopyButton(copy, 66) end
    if hasLink then SizeCopyButton(copyLink, 56) end
    local actionsWidth = (hasCopy and copy:GetWidth() or 0) + (hasLink and copyLink:GetWidth() or 0)
    if hasCopy and hasLink then actionsWidth = actionsWidth + 4 end
    local buttonY = actionsInTabs and 26 or -11
    local buttonRight = 10
    if actionsInTabs then
        local pageRight, closeLeft = page:GetRight(), ex.close:GetLeft()
        if pageRight and closeLeft then buttonRight = math.max(13, pageRight - closeLeft + 2)
        else buttonRight = 13 end
    end
    copyLink:ClearAllPoints()
    copyLink:SetPoint("TOPRIGHT", -buttonRight, buttonY)
    copy:ClearAllPoints()
    copy:SetPoint("TOPRIGHT", hasLink and (-buttonRight - 4 - copyLink:GetWidth()) or -buttonRight, buttonY)

    local pvpRight = actionsInTabs and buttonRight + actionsWidth + 6 or 8
    local pvpBelow = actionsInTabs and pvpTree and page:GetWidth() - pvpRight - #pvpTree.nodes * 22 < 64
    local pvpWidth = DrawPvPTalents(pvpTree, pvpBelow and 12 or pvpRight, pvpBelow and -4 or 26)
    local visibleTabs, widths, totalWidth = {}, {}, 0
    for index, tree in ipairs(trees) do
        local tab = tabs[index]
        if not tab then
            tab = CreateTreeTab(index)
            tabs[index] = tab
        end
        tab:SetDisabledFontObject(tree.disabled and GameFontDisableSmall or GameFontHighlightSmall)
        if (not compact and index == displayed) or tree.disabled then tab:Disable() else tab:Enable() end
        local face, _, flags = tab.label:GetFont()
        local _, normalSize = GameFontNormalSmall:GetFont()
        tab.label:SetFont(face, math.max(1, normalSize - 1), flags)
        tab.label:SetJustifyH(tree.points ~= nil and "LEFT" or "CENTER")
        tab:SetText(tree.labelName or tree.name)
        local pointText = tree.points ~= nil and C.FormatNumber(tree.points) or ""
        tab.pointLabel:SetText(pointText)
        tab.pointLabel:SetShown(tree.points ~= nil)
        tab.counterWidth = tree.points ~= nil and (math.ceil(TabTextWidth(pointText, tab.pointLabel)) + 2) or 0
        tab.pointsGap = tree.points ~= nil and 3 or 0
        tab.pointsWidth = tab.counterWidth + tab.pointsGap
        widths[index] = math.max(56, TabTextWidth(tree.labelName or tree.name or "", tab.label)
            + tab.pointsWidth + (tree.points ~= nil and 16 or 28))
        local grouped
        if layout then grouped = index == layout.left or index == layout.center or index == layout.right
        else grouped = index <= 3 end
        local visible = #trees > 1 and (not actionsInTabs or (not grouped and not tree.disabled))
        tab:SetShown(visible)
        if visible then
            visibleTabs[#visibleTabs + 1] = index
            totalWidth = totalWidth + widths[index]
        end
    end
    local tabRight = (actionsInTabs and actionsWidth > 0 and buttonRight + 6 + actionsWidth or 8) + (pvpBelow and 0 or pvpWidth)
    local available = C.isMists and math.min(page:GetWidth() - 100, math.max(110, page:GetWidth() * 0.45))
        or math.max(1, page:GetWidth() - (actionsInTabs and tabRight + 8 or 58 + pvpWidth))
    local tabCount = #visibleTabs
    local minimum = math.min(56, available / math.max(1, tabCount))
    local shrink = totalWidth > available
            and math.max(0, (available - minimum * tabCount) / (totalWidth - minimum * tabCount))
        or 1
    local usedWidth = minimum * tabCount + (totalWidth - minimum * tabCount) * shrink
    local tabX = page:GetWidth() - tabRight - usedWidth
    for _, index in ipairs(visibleTabs) do
        local tree = trees[index]
        local tab = tabs[index]
        tab.key = tree.key
        tab.unavailable = tree.disabled
        tab.reason = tree.reason or tree.fullName or tree.name
        local width = minimum + (widths[index] - minimum) * shrink
        -- The tab artwork has 12px of transparent padding above its 20px face.
        tab:ClearAllPoints()
        if C.isMists then
            tab:SetPoint("BOTTOMLEFT", page, "TOPLEFT", tabX, 0)
        else
            tab:SetPoint("TOPLEFT", tabX, 24)
        end
        tab:SetSize(width, 20)
        tabX = tabX + width
        tab.selected = not compact and index == displayed
        local offset = 0
        tab.talentAnchorX = tabX - width
        for part, texture in ipairs(tab.pieces) do
            texture:SetTexture(
                "Interface\\HelpFrame\\HelpFrameTab-" .. (tab.selected and "Active" or "Inactive")
            )
            texture:ClearAllPoints()
            if part == 1 then
                texture:SetPoint("BOTTOMLEFT", 0, offset)
            elseif part == 3 then
                texture:SetPoint("BOTTOMRIGHT", 0, offset)
            else
                texture:SetPoint("BOTTOMLEFT", 16, offset)
                texture:SetPoint("BOTTOMRIGHT", -16, offset)
            end
        end
        tab.label:ClearAllPoints()
        tab.label:SetPoint("TOPLEFT", 8, 0)
        local name = tree.labelName or tree.name or ""
        local space = math.max(0, width - 16 - tab.counterWidth)
        TabTextWidth("", tab.label)
        local fitted = ns.Fonts.FitText(name, space, TabTextWidth)
        -- Use part of the right padding to keep the gap when the full name just fits.
        if fitted:sub(-2) == ".." then tab.pointsGap = 0 end
        tab.pointsWidth = tab.counterWidth + tab.pointsGap
        tab.fittedNameWidth = tree.points ~= nil and math.min(space, math.ceil(TabTextWidth(fitted))) or nil
        tab.label:SetSize(tab.fittedNameWidth or space, 20)
        tab.label:SetText(fitted)
        tab.pointLabel:ClearAllPoints()
        tab.pointLabel:SetPoint("LEFT", tab.label, "RIGHT", tab.pointsGap, 0)
        tab.pointLabel:SetSize(math.max(1, tab.counterWidth), 20)
        if tree.disabled then
            tab.label:SetTextColor(0.5, 0.5, 0.5)
        elseif tab.selected then
            tab.label:SetTextColor(1, 1, 1)
        else
            tab.label:SetTextColor(1, 0.82, 0)
        end
        ns.Appearance.TalentTab(tab, tab.selected)
    end
    for index = #trees + 1, #tabs do
        tabs[index]:Hide()
    end
    for _, button in ipairs(buttons) do
        button:Hide()
    end
    for _, line in ipairs(lines) do
        line:Hide()
    end
    for _, label in pairs(mod.tierLabels or {}) do
        label:Hide()
    end
    for _, row in pairs(mod.mistsRows or {}) do
        row:Hide()
    end
    if C.isMists then
        subtitle:ClearAllPoints()
        subtitle:SetPoint("TOPLEFT", 38, -8)
        subtitle:SetPoint("TOPRIGHT", -(usedWidth + 18), -8)
        subtitle:SetHeight(28)
        subtitle:SetWordWrap(true)
    else
        local right = not actionsInTabs and actionsWidth > 0 and 16 + actionsWidth or 12
        if pvpBelow then right = right + pvpWidth end
        subtitle:ClearAllPoints()
        if center then
            subtitle:SetPoint("LEFT", specIcon, "RIGHT", 6, 0)
            subtitle:SetPoint("RIGHT", page, "TOPRIGHT", -right, -SPEC_ICON_INSET - SPEC_ICON_SIZE / 2 + SPEC_HEADING_RISE)
            subtitle:SetHeight(SPEC_ICON_SIZE)
            subtitle:SetJustifyV("MIDDLE")
        else
            if subtitle.expanded then subtitle:SetFontObject(GameFontHighlightSmall) end
            subtitle:SetPoint("TOPLEFT", 38, -14)
            subtitle:SetPoint("TOPRIGHT", -right, -14)
            subtitle:SetHeight(24)
            subtitle:SetJustifyV("TOP")
        end
        subtitle.expanded = center ~= nil
        subtitle:SetWordWrap(true)
        subtitle:SetNonSpaceWrap(true)
    end
    if C.isMists then
        local glyphs = ex:GetModuleFromToken("Glyphs")
        local showGlyphs = tree and tree.role == "glyphs" and glyphs and glyphs:IsEnabled()
        if glyphs then
            glyphs.page:SetShown(not not showGlyphs)
        end
        scroll:SetShown(not showGlyphs)
        if showGlyphs then
            status:Hide()
            glyphs:Draw()
            self.renderedTreeKey = "glyphs"
            self.renderedNodeIDs = {}
            return
        end
    end
    local message = data.state == "loading" and (LOADING or "Loading...") or ""
    if C.isMists and tree and tree.role == "mists" and #tree.nodes == 0 and data.state ~= "loading" then
        message = ns.L["Not available"]
    end
    if C.isForever and tree and #tree.nodes > 0 then
        message = ""
    end
    status:SetText(message)
    status:SetShown(message ~= "")
    local top = message ~= "" and 70 or 40
    scroll:ClearAllPoints()
    scroll:SetPoint("TOPLEFT", 10, -top)
    scroll:SetPoint("BOTTOMRIGHT", -10, 8)
    if not C.isMists then scroll:SetShown(not compact) end
    if compact then
        local width, height = page:GetWidth() - 20, page:GetHeight() - top - 8
        local panels, columnWidth, bodyHeight = expanded:ArrangeCompact(page, 10, -top, width, height, #compactTrees)
        for index, tree in ipairs(compactTrees) do DrawExtraTree(panels[index], tree, data, columnWidth, bodyHeight, true) end
        self.renderedTreeKey = nil
        self.renderedNodeIDs = {}
        return
    end
    if not tree or #tree.nodes == 0 then
        canvas:SetSize(1, 1)
        ResetView()
        return
    end
    local width = math.max(100, page:GetWidth() - 20)
    local height = math.max(100, page:GetHeight() - top - 8)
    self.treeWidth = width
    self.treeHeight = height
    ns.DrawTalentTree(self, tree, canvas, width, height, Button, lines, 1)
end

-- Refit the selected talent tree when navigation releases or restores the footer area.
function mod:OnLayoutChanged()
    if self.page:IsShown() then self:Draw() end
end

-- Select a child view without adding another main tab.
function mod:SelectSubview(key)
    selectedKey = key
    self:Draw()
end

-- Always enter the Mists talent page through the talent view.
function mod:OnPageOpen()
    if C.isMists then
        selected, selectedKey = 1, "tree:1"
    end
end
local detailsShown, guildShown, modelShown
-- Refresh this view when its controls become visible.
page:SetScript("OnShow", function()
    if expanded then expanded:Begin() end
    detailsShown, guildShown, modelShown = ex.details:IsShown(), ex.guild:IsShown(), ex.model:IsShown()
    ex.details:Hide()
    ns.Roles.Update()
    ex.guild:Hide()
    ex.model:Hide()
    backdrop:Show()
    mod:Draw()
end)

-- Release transient view state when its controls are hidden.
page:SetScript("OnHide", function()
    backdrop:Hide()
    ex.details:SetShown(detailsShown)
    ns.Roles.Update()
    ex.guild:SetShown(guildShown)
    ex.model:SetShown(modelShown)
end)
if not C.isMists then
    expanded = ns.CreateExpandedTalents(page, function() mod:Draw() end, 2)
end
ns.UITransitions.RegisterPage(mod, expanded and expanded.transitionRegions or {page}, function() mod:Draw() end, {background})
if C.isMists then
    mod.transitionPrepare = function()
        local glyphs = ex:GetModuleFromToken("Glyphs")
        if glyphs and glyphs.page:IsShown() then
            local regions = {}
            for _, tab in ipairs(tabs) do regions[#regions + 1] = tab end
            mod.transitionRegions, mod.transitionBackgrounds = regions, {}
        else mod.transitionRegions, mod.transitionBackgrounds = {page}, {background} end
    end
end

--------------------------------------------------------------------------------------------------------
--                                           Module Events                                            --
--------------------------------------------------------------------------------------------------------

-- Prepare talent data for a new inspected player.
function mod:OnInspect(unit)
    self.selectedGroup = nil
    wipe(ns.Talents.requested)
    if not (C.isMists and selectedKey == "glyphs" and page:IsShown()) then
        selected, selectedKey = 1, nil
    end
    ex.talentData = ns.Talents.LowLevelData(unit)
        or { state = "loading", trees = {}, message = "Waiting for talent data." }
    if C.isMists then
        local glyphs = ex:GetModuleFromToken("Glyphs")
        if glyphs and glyphs:IsEnabled() then
            glyphs:OnInspect()
        end
    end
    ResetView()
    self:HasData(Showable(ex.talentData))
    if page:IsShown() then
        self:Draw()
    end
end

-- Read talent data after the inspection reply.
function mod:OnInspectReady(unit)
    ex.talentData = ns.Talents.Read(unit, ex.isSelf)
    self:HasData(Showable(ex.talentData))
    if C.isMists then
        local glyphs = ex:GetModuleFromToken("Glyphs")
        if glyphs and glyphs:IsEnabled() then
            glyphs:OnInspectReady()
            self:HasData(Showable(ex.talentData))
        end
    end
    if page:IsShown() then
        self:Draw()
    end
end

-- Clear talent data and hide stale controls.
function mod:OnClearInspect()
    self.selectedGroup = nil
    ex.talentData = nil
    if C.isMists then
        local glyphs = ex:GetModuleFromToken("Glyphs")
        if glyphs then
            glyphs:OnClearInspect()
        end
    end
    self:HasData(nil)
    if page:IsShown() then
        self:Draw()
    end
end

-- Stop pending talent work when inspection closes.
function mod:OnInspectHidden()
    page:Hide()
    if C.isMists then
        selected, selectedKey = 1, "tree:1"
        local glyphs = ex:GetModuleFromToken("Glyphs")
        if glyphs then
            glyphs:Stop()
        end
    end
end

-- Refresh the combined Mists page when its glyph view changes availability.
function mod:OnDataChanged(module)
    if C.isMists and module.token == "Glyphs" then
        self:HasData(Showable(ex.talentData) or (module:IsEnabled() and module.hasData))
        if page:IsShown() then
            self:Draw()
        end
    end
end

-- Finish the talent display with the data currently available.
function mod:OnDataTimeout()
    self:HasData(Showable(ex.talentData))
    if page:IsShown() then
        self:Draw()
    end
end

-- Save available talent details into the player snapshot.
function mod:OnCache(entry)
    local data = ex.talentData
    if not self:CanCache() or not data then
        return
    end
    local previous = entry.Talents
    if C.isForever and C.IsTable(previous) and previous.groupingVersion ~= 2 then
        previous = nil
    end
    local useful = C.IsString(data.loadout) and data.loadout ~= ""
    for _, list in ipairs({ data.trees or {}, data.extraTrees or {} }) do
        for _, tree in ipairs(list) do
            if #(tree.nodes or {}) > 0 then
                useful = true
            end
        end
    end
    useful = useful and (data.state == "partial" or data.state == "loading")
    if
        data.state == "ready"
        or (C.isForever and data.groups and data.groups[data.activeGroup]
            and data.groups[data.activeGroup].state == "ready")
        or (
            useful
            and (
                not C.IsTable(previous)
                or previous.state ~= "ready"
                or (data.specID and previous.specID ~= data.specID)
            )
        )
    then
        local stored = ns.Cache.Copy(data)
        if stored.state == "loading" then
            stored.state = "partial"
        end
        stored.cached = nil
        -- Preserve previously complete groups only inside this same player's saved snapshot.
        if C.isForever and stored.groups and C.IsTable(previous) and previous.groups
            and stored.guid and stored.guid == previous.guid and stored.specID == previous.specID
            and stored.build == previous.build then
            for group = 1, stored.numGroups or 1 do
                local current, old = stored.groups[group], previous.groups[group]
                if (not current or current.state ~= "ready") and old and old.state == "ready" then
                    stored.groups[group] = ns.Cache.Copy(old)
                    stored.groups[group].cached = true
                end
            end
        end
        if C.isMists then
            stored.extraTrees = nil
        end
        entry.Talents = stored
    end
end

-- Restore talent details from the saved player snapshot.
function mod:OnCacheLoaded(entry)
    self.selectedGroup = nil
    if not (C.isMists and selectedKey == "glyphs" and page:IsShown()) then
        selected, selectedKey = 1, nil
    end
    local snapshot = entry.Talents
    if C.isForever and C.IsTable(snapshot) and snapshot.groupingVersion ~= 2 then
        snapshot = nil
    end
    ex.talentData = ns.Talents.LowLevelData(nil, ex.info.level)
        or ns.Cache.Copy(snapshot)
        or { state = "unavailable", trees = {}, message = "This cache has no complete talent snapshot." }
    if C.isForever then
        for index, tree in ipairs(ex.talentData.trees or {}) do
            ns.Talents.RemoveDetachedDuplicates(tree, ex.talentData.specID, index)
        end
    end
    ex.talentData.cached = true
    if C.isMists then
        local glyphs = ex:GetModuleFromToken("Glyphs")
        if glyphs and glyphs:IsEnabled() then
            glyphs:OnCacheLoaded(entry)
        end
    end
    ResetView()
    self:HasData(Showable(ex.talentData))
    if page:IsShown() then
        self:Draw()
    end
end
