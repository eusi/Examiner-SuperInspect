--------------------------------------------------------------------------------------------------------
--
-- Modules/talents.lua
-- Displays and caches legacy talent trees on Era, SoD and TBC clients.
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
local C = ExaminerNS.Compat
if ExaminerNS.Compat.talentKind ~= "classic" then
    return
end

-- MODULE

local mod = ex:CreateModule("Talents", TALENTS)
mod.help = ExaminerNS.L["Shows talent trees."]
    .. "\n" .. ExaminerNS.L["Right-click: choose which talents/specialization to view."]
mod.toggleHelp = ExaminerNS.L["Enable/disable the Talents module, which shows talent trees."]
mod.cacheHelp = ExaminerNS.L["Saves talent builds for later viewing. Requires Core Caching."]
mod.page = CreateFrame("Frame", nil, ex)
mod:HasButton(true)
mod.canCache = true
mod.details = ex:CreateDetailObject()

-- VARIABLES

local cfg, cache
local activeTab = 1
mod.treeTabs = {}
local activeSpec
local isInspect
local points = {}
local cached
local expanded
-- Read the number of available talent groups.
local function GroupCount()
    local count = C.Number(C.Try(GetNumTalentGroups, isInspect))
    return (count == 1 or count == 2) and count or C.ActiveTalentGroup(isInspect)
end

-- Choose the talent group currently being displayed.
local function SelectedGroup()
    if cached then
        return cached.group
    end
    local selected = cfg.shownSpec
    if (selected == 1 or selected == 2) and selected <= GroupCount() then
        return selected
    end
    return C.ActiveTalentGroup(isInspect)
end

-- Read the available legacy talent trees.
local function TabCount()
    return cached and #cached.trees or math.min(3, C.Number(C.Try(GetNumTalentTabs, isInspect, false), 0))
end

-- Read one legacy talent tree through compatibility helpers.
local function ReadTab(index)
    if cached then
        local tree = cached.trees[index]
        if tree then
            return tree.name, tree.icon, tree.points, tree.background
        end
        return
    end
    return C.LegacyTalentTab(index, isInspect, activeSpec)
end

-- Read the number of talents in a legacy tree.
local function TalentCount(tab)
    if cached then
        return cached.trees[tab] and #cached.trees[tab].nodes or 0
    end
    return math.min(40, C.Number(C.Try(GetNumTalents, tab, isInspect, false), 0))
end

-- Read a legacy talent and its inspected rank.
local function ReadTalent(tab, index)
    if cached then
        local node = cached.trees[tab] and cached.trees[tab].nodes[index]
        if node then
            return unpack(node.values, 1, 12)
        end
        return
    end
    return C.LegacyTalentInfo(tab, index, isInspect, activeSpec)
end

-- Read prerequisite positions for a legacy talent.
local function ReadPrereqs(tab, index)
    if cached then
        return unpack(cached.trees[tab].nodes[index].prereqs or {})
    end
    local values = { C.Try(GetTalentPrereqs, tab, index, isInspect, false, activeSpec) }
    if C.IsNumber(values[1]) and C.IsNumber(values[2]) then
        return unpack(values)
    end
end


--------------------------------------------------------------------------------------------------------
--                                           Module Events                                            --
--------------------------------------------------------------------------------------------------------

-- Initialize legacy talent controls and saved preferences.
function mod:OnInitialize()
    cfg = ex.cfg
    cache = ex.cache
end

-- Prepare legacy talent data for a new inspected player.
function mod:OnInspect(unit)
    cached = nil
    if ex.isSelf then
        isInspect = nil
        self:HasData(TabCount() > 0)
        self:InitTalents()
    end
end

-- Read legacy talent data after the inspection reply.
function mod:OnInspectReady(unit)
    cached = nil
    isInspect = not ex.isSelf
    self:HasData(TabCount() > 0)
    self:InitTalents()
end

-- Restore legacy talent details from the saved player snapshot.
function mod:OnCacheLoaded(entry, unit)
    cached = ExaminerNS.Cache.Copy(entry.ClassicTalents)
    if C.IsTable(cached) and C.IsTable(cached.trees) and #cached.trees > 0 then
        isInspect = true
        activeSpec = cached.group
        self:HasData(true)
        self:InitTalents()
        return
    end
    cached = nil
    self:HasData(nil)
    if (entry.talentPoints or entry.talents) and entry.talentSpec then
        self.details:Clear()
        self.details:Add(ExaminerNS.L["Talents"])
        self.details:Add(ExaminerNS.L["Specialization"], entry.talentSpec or UNKNOWN)
        self.details:Add(ExaminerNS.L["Points"], entry.talentPoints or entry.talents)
        self.details:Update()
    end
end

-- Save available legacy talent details into the player snapshot.
function mod:OnCache(entry, unit)
    if (self:CanCache()) and self.hasData then
        entry.talentSpec = self.talentSpec
        entry.talentPoints = self.talentPoints
        entry.level = ex.info.level
        if not ex.isCacheEntry then
            local snapshot = { group = activeSpec or C.ActiveTalentGroup(isInspect), trees = {} }
            local complete = TabCount() > 0
            for tab = 1, TabCount() do
                local name, icon, spent, background = ReadTab(tab)
                local tree = { name = name, icon = icon, points = spent, background = background, nodes = {} }
                if not name or name == "?" then
                    complete = false
                end
                if spent and spent > 0 and TalentCount(tab) == 0 then
                    complete = false
                end
                for index = 1, TalentCount(tab) do
                    local values = { ReadTalent(tab, index) }
                    if not values[1] then
                        complete = false
                    end
                    tree.nodes[index] = {
                        values = values,
                        prereqs = { ReadPrereqs(tab, index) },
                        link = C.Text(C.Try(GetTalentLink, tab, index, isInspect, false, snapshot.group)),
                    }
                end
                snapshot.trees[tab] = tree
            end
            if complete then
                entry.ClassicTalents = ExaminerNS.Cache.Copy(snapshot)
            end
        end
    end
end

-- Clear legacy talent data and hide stale controls.
function mod:OnClearInspect()
    cached = nil
    self:HasData(nil)
    if expanded then
        expanded:ClearContent(self.transitionPending)
    end
    self.talentSpec, self.talentPoints = nil, nil
    if not self.transitionPending then self.details:Clear() end
end


--------------------------------------------------------------------------------------------------------
--                                         Talent Group Menu                                          --
--------------------------------------------------------------------------------------------------------

-- Build the legacy talent context menu.
function mod.MenuInit(parent, list)
    local group = cached and cached.group or C.ActiveTalentGroup(isInspect)
    if cached then
        list[1].text = ExaminerNS.L["Shown Spec"]
        list[1].header = 1
        list[2].text = "|cff80ff80" .. ExaminerNS.L["Active"] .. "|r"
        list[2].checked = true
        return
    end
    local groups = GroupCount()
    list[1].text = ExaminerNS.L["Shown Spec"]
    list[1].header = 1
    local selected = (cfg.shownSpec == 1 or cfg.shownSpec == 2) and cfg.shownSpec <= groups and cfg.shownSpec
        or nil
    list[2].text = "|cff80ff80" .. ExaminerNS.L["Active"] .. "|r"
    list[2].value = nil
    list[2].checked = (selected == nil)
    list[3].text = group == 1 and ExaminerNS.F("%s (active)", ExaminerNS.L["Primary"])
        or ExaminerNS.L["Primary"]
    list[3].value = 1
    list[3].checked = (selected == 1)
    if groups > 1 then
        list[4].text = group == 2 and ExaminerNS.F("%s (active)", ExaminerNS.L["Secondary"])
            or ExaminerNS.L["Secondary"]
        list[4].value = 2
        list[4].checked = (selected == 2)
    end
end

-- Apply the selected legacy talent menu action.
function mod.MenuSelect(parent, entry)
    local inspector = ExaminerNS.Inspector
    local session = inspector.active
    if
        cached
        or ex.isCacheEntry
        or not session
        or session.cached
        or not session.serverReady
        or not inspector:Valid(session)
        or (not ex.isSelf and inspector.notificationGUID ~= session.guid)
    then
        return
    end
    if entry.value ~= nil and ((entry.value ~= 1 and entry.value ~= 2) or entry.value > GroupCount()) then
        return
    end
    cfg.shownSpec = entry.value
    mod:InitTalents()
    if not ex.isCacheEntry then
        ex:CachePlayer()
    end
end


--------------------------------------------------------------------------------------------------------
--                                          Control Handlers                                          --
--------------------------------------------------------------------------------------------------------

-- Switch the displayed legacy talent tree.
local function TalentsTab_OnClick(self, button)
    activeTab = self.id
    PanelTemplates_SetTab(ex, activeTab)
    mod:UpdateTalents()
end

-- Handle supported talent-link shortcuts.
local function TalentButton_OnClick(self, button)
    local editBox = ChatEdit_GetActiveWindow()
    if (IsModifiedClick("CHATLINK")) and editBox and (editBox:IsVisible()) then
        local tab = self.treeIndex
        local node = cached and cached.trees[tab] and cached.trees[tab].nodes[self.id]
        local link = node and node.link
            or (not cached and C.Try(GetTalentLink, tab, self.id, isInspect, false, activeSpec))
        if C.IsString(link) then
            C.InsertChatText(editBox, link)
        end
    end
end

-- Show the inspected talent rank and spell tooltip.
local function TalentButton_OnEnter(self, motion)
    local tab = self.treeIndex
    if not tab then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local node = cached and cached.trees[tab] and cached.trees[tab].nodes[self.id]
    if cached then
        if node and node.link then
            GameTooltip:SetHyperlink(node.link)
        elseif self.talentName then
            GameTooltip:SetText(self.talentName)
        end
    elseif
        self.talentID
        and C_SpecializationInfo
        and type(C_SpecializationInfo.GetTalentInfo) == "function"
    then
        GameTooltip:SetTalent(self.talentID, isInspect or false, false, activeSpec)
    else
        GameTooltip:SetTalent(tab, self.id, isInspect, false, activeSpec)
    end
    GameTooltip:Show()
end

-- Create a legacy talent button with a rank overlay.
local function SizeTalentButton(btn, scale)
    if btn.talentScale == scale then return end
    btn.talentScale = scale
    btn:SetSize(37 * scale, 37 * scale)
    btn.rankBorder:SetSize(32 * scale, 32 * scale)
end

local function CreateTalentButton(parent, index, compact)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetScript("OnClick", TalentButton_OnClick)
    btn:SetScript("OnEnter", TalentButton_OnEnter)
    btn:SetScript("OnLeave", ex.HideGTT)
    btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    btn.id = index

    btn.icon = btn:CreateTexture(nil, "BORDER")

    btn.rankBorder = btn:CreateTexture(nil, "OVERLAY")
    btn.rankBorder:SetTexture("Interface\\TalentFrame\\TalentFrame-RankBorder")
    btn.rankBorder:SetPoint("CENTER", btn, "BOTTOMRIGHT")

    btn.rank = ExaminerNS.Fonts.Create(btn, nil, "OVERLAY", "GameFontNormalSmall")
    btn.rank:SetPoint("CENTER", btn.rankBorder, 0, 1)
    if compact then btn.rank:SetFont(GameFontNormalSmall:GetFont(), 8, "OUTLINE") end
    SizeTalentButton(btn, 1)

    return btn
end


--------------------------------------------------------------------------------------------------------
--                                          Widget Creation                                           --
--------------------------------------------------------------------------------------------------------

-- Show the talent tree in place of the character model.
local function OnShow(self)
    expanded:Begin()
    mod:UpdateTalents()
    ex.model:Hide()
    ex.details:Hide()
    ExaminerNS.Roles.Update()
    ex.guild:Hide()
end

-- Restore the model and player labels after leaving the talent tree.
local function OnHide(self)
    if ex.legacyTalentBackdrop then ex.legacyTalentBackdrop:Hide() end
    ex.model:Show()
    ex.details:Show()
    ExaminerNS.Roles.Update()
    ex.guild:Show()
    ex:ShowBackground()
    ex:SetBackgroundTexture()
end

-- TALENT PAGE

mod.page:SetWidth(320)
mod.page:SetHeight(354)
mod.page:SetPoint("BOTTOM", -11, 10)
mod.page:Hide()
mod.page:SetScript("OnShow", OnShow)
mod.page:SetScript("OnHide", OnHide)

-- SCROLL

local sc = CreateFrame("ScrollFrame", "ExaminerTalentsScrollChild", mod.page, "UIPanelScrollFrameTemplate")
sc:SetPoint("TOPLEFT", ex.model, 0, -2)
sc:SetPoint("BOTTOMRIGHT", ex.model, -25, 25)

-- Extend the legacy talent viewport into the old footer area for either icon menu.
function mod:OnLayoutChanged(extra)
    sc:ClearAllPoints()
    sc:SetPoint("TOPLEFT", ex.model, 0, -2)
    sc:SetPoint("BOTTOMRIGHT", ex.model, -25, 25 - extra)
    if self.page:IsShown() then self:UpdateTalents() end
end

-- SCROLL CHILD FRAME

local scf = CreateFrame("Frame", "ExaminerScrollChildFrame")
scf:SetWidth(320)
scf:SetHeight(1)
sc:SetScrollChild(scf)

local expandedCanvas = CreateFrame("Frame", nil, mod.page)
expandedCanvas:SetPoint("TOPLEFT", sc, "TOPLEFT")
expandedCanvas:SetPoint("BOTTOMRIGHT", ex.model, "BOTTOMRIGHT", -4, 25)
expandedCanvas:Hide()
local expandedButtons = {}

expanded = ExaminerNS.CreateExpandedTalents(mod.page, function() mod:UpdateTalents() end, 0)
local treeIcon = mod.page:CreateTexture(nil, "ARTWORK")
local TREE_ICON_SIZE, TREE_ICON_GAP = 16, 3
treeIcon:SetSize(TREE_ICON_SIZE, TREE_ICON_SIZE)
treeIcon:SetPoint("BOTTOMLEFT", sc, "TOPLEFT", 8, TREE_ICON_GAP)
treeIcon:Hide()
local treeTitle = ExaminerNS.Fonts.Create(mod.page, nil, "OVERLAY", "GameFontNormalSmall")
treeTitle:SetPoint("BOTTOMLEFT", treeIcon, "BOTTOMRIGHT", 4, 0)
treeTitle:SetPoint("BOTTOMRIGHT", sc, "TOPRIGHT", 0, 3)
treeTitle:SetJustifyH("LEFT")
treeTitle:SetHeight(TREE_ICON_SIZE)
treeTitle:SetJustifyV("MIDDLE")
treeTitle:Hide()

-- TALENT TABS

for i = 1, 3 do
    local tab = CreateFrame("Button", "ExaminerTab" .. i, mod.page, "TabButtonTemplate")
    tab.id = i
    if i == 1 then tab.talentAnchorX, tab.talentLegacy = 45, true end
    mod.treeTabs[i] = tab
    tab:SetScript("OnClick", TalentsTab_OnClick)
    if i == 1 then
        tab:SetPoint("TOPLEFT", 45, 36)
    else
        tab:SetPoint("LEFT", "ExaminerTab" .. (i - 1), "RIGHT")
    end
end

ex.selectedTab = 1
PanelTemplates_SetNumTabs(ex, 3)
PanelTemplates_UpdateTabs(ex)

local talentBtns = {}
mod.talentButtons = talentBtns
for i = 1, 40 do
    talentBtns[i] = CreateTalentButton(scf, i)
end

--------------------------------------------------------------------------------------------------------
--                                     Tree Connections And Data                                      --
--------------------------------------------------------------------------------------------------------

-- Place a segment behind the talent buttons, reusing lines when the tree changes.
local function PlacePrereqLine(canvas, index, active, width, x1, y1, x2, y2)
    if x1 == x2 and y1 == y2 then return index end
    local lines = canvas.prereqLines
    local line = lines[index]
    if not line then
        line = canvas:CreateLine(nil, "BACKGROUND")
        lines[index] = line
    end
    if active then line:SetColorTexture(0.94, 0.73, 0.32, 0.9)
    else line:SetColorTexture(0.63, 0.61, 0.57, 0.72) end
    line:SetThickness(width)
    line:SetStartPoint("TOPLEFT", canvas, x1, y1)
    line:SetEndPoint("TOPLEFT", canvas, x2, y2)
    line:Show()
    return index + 1
end

local function DrawPrerequisite(canvas, index, source, target, prerequisiteMet, grid)
    local x1, y1, x2, y2 = source.talentX, source.talentY, target.talentX, target.talentY
    local active = prerequisiteMet or source.talentRank >= source.talentMax
    local half = grid.size / 2
    local thickness = grid.compact and 1 or 2
    local arrow = grid.compact and 2 or 4
    if y1 == y2 then
        local direction = x1 < x2 and 1 or -1
        local start, tip = x1 + half * direction, x2 - half * direction
        if math.abs(tip - start) < 1 then return index end
        arrow = math.min(arrow, math.abs(tip - start) / 2)
        index = PlacePrereqLine(canvas, index, active, thickness, start, y1, tip, y2)
        index = PlacePrereqLine(canvas, index, active, thickness, tip - arrow * direction, y2 + arrow / 2, tip, y2)
        return PlacePrereqLine(canvas, index, active, thickness, tip - arrow * direction, y2 - arrow / 2, tip, y2)
    end
    if y1 < y2 then return index end
    local start, tip = y1 - half, y2 + half
    local gap = grid.stepY - grid.size
    if gap < 1 then return index end
    arrow = math.min(arrow, gap / 2)
    if x1 ~= x2 then
        local upper, lower = start - gap / 2, tip + gap / 2
        local lane = x2 + (x1 < x2 and -1 or 1) * grid.stepX / 2
        index = PlacePrereqLine(canvas, index, active, thickness, x1, start, x1, upper)
        index = PlacePrereqLine(canvas, index, active, thickness, x1, upper, lane, upper)
        index = PlacePrereqLine(canvas, index, active, thickness, lane, upper, lane, lower)
        index = PlacePrereqLine(canvas, index, active, thickness, lane, lower, x2, lower)
        start = lower
    end
    index = PlacePrereqLine(canvas, index, active, thickness, x2, start, x2, tip)
    index = PlacePrereqLine(canvas, index, active, thickness, x2 - arrow / 2, tip + arrow, x2, tip)
    return PlacePrereqLine(canvas, index, active, thickness, x2 + arrow / 2, tip + arrow, x2, tip)
end

local function DrawPrerequisites(canvas, treeIndex, nodes, buttons, numTalents, grid)
    if not canvas.CreateLine then return end
    canvas.prereqLines = canvas.prereqLines or {}
    local lineIndex = 1
    for i = 1, numTalents do
        local button = buttons[i]
        if button:IsShown() then
            local prereqs = { ReadPrereqs(treeIndex, i) }
            for j = 1, #prereqs, 4 do
                local tier, column = prereqs[j], prereqs[j + 1]
                local source = C.IsNumber(tier) and C.IsNumber(column) and nodes[(tier - 1) * NUM_TALENT_COLUMNS + column]
                if source and source ~= button then
                    lineIndex = DrawPrerequisite(canvas, lineIndex, source, button, C.IsTrue(prereqs[j + 2]), grid)
                end
            end
        end
    end
    for i = lineIndex, #canvas.prereqLines do canvas.prereqLines[i]:Hide() end
end

-- Populate legacy talent buttons and dependency lines.
ExaminerNS.UITransitions.RegisterPage(mod, expanded.transitionRegions, function() mod:InitTalents() end,
    {ex.bgTopLeft, ex.bgTopRight, ex.bgBottomLeft, ex.bgBottomRight})
function mod:InitTalents()
    activeSpec = SelectedGroup()
    self.details:Clear()
    wipe(points)
    self.talentSpec, self.talentPoints = nil, nil
    -- GATHER TALENT INFO

    local maxTree = 1
    local combined = 0
    local complete = TabCount() == 3
    for i = 1, TabCount() do
        local name, _, pointsSpent = ReadTab(i)
        if
            not name
            or name == ""
            or name == "?"
            or not C.IsNumber(pointsSpent)
            or not (pointsSpent >= 0 and pointsSpent < math.huge and pointsSpent % 1 == 0)
        then
            complete = false
        else
            points[i] = pointsSpent
            combined = (combined + pointsSpent)
            if pointsSpent > (points[maxTree] or -1) then
                maxTree = i
            end
        end
    end
    if not complete and self.transitionPending then ExaminerNS.UITransitions.ResetPage(self) end
    self:HasData(complete)
    if self:IsShown() then
        self:UpdateTalents()
    end
    if not complete then
        self.details:Update()
        return
    end
    local talentPoints = (points[1] or 0) .. "/" .. (points[2] or 0) .. "/" .. (points[3] or 0)
    -- DETAILS

    local talentSpec = ReadTab(maxTree)
    self.details:Add(ExaminerNS.L["Talents"])
    self.details:Add(
        ExaminerNS.L["Specialization"],
        combined > 0 and talentSpec or ExaminerNS.L["No Talents"]
    )
    self.details:Add(ExaminerNS.L["Points"], talentPoints)
    self.details:Update()
    -- CACHE SNAPSHOT

    self.talentSpec = talentSpec
    self.talentPoints = talentPoints
end

-- Render the same button grid for the primary and additional talent trees.
local standardGrid = {size = 37, left = 35, top = 20, stepX = 63, stepY = 63}
local function DrawTree(treeIndex, viewport, canvas, buttons, grid)
    local positions = grid or standardGrid
    local nodes = {}
    local numTalents = TalentCount(treeIndex)
    local contentHeight = viewport:GetHeight()
    for i = 1, numTalents do
        local name, iconTexture, tier, column, rank, maxRank, _, _, _, _, _, talentID =
            ReadTalent(treeIndex, i)
        local btn = buttons[i]
        if not btn then
            btn = CreateTalentButton(canvas, i, grid and grid.compact)
            buttons[i] = btn
        end
        SizeTalentButton(btn, positions.size / 37)
        btn.talentID, btn.talentName, btn.treeIndex = talentID, name, treeIndex
        if
            not name
            or not C.IsNumber(tier) or tier < 1 or tier > MAX_NUM_TALENT_TIERS
            or not C.IsNumber(column) or column < 1 or column > NUM_TALENT_COLUMNS
            or not C.IsNumber(rank)
            or not C.IsNumber(maxRank)
        then
            btn:Hide()
        else
            contentHeight = math.max(contentHeight, (tier - 1) * 63 + 70)
            local x = (column - 1) * positions.stepX + positions.left
            local y = (tier - 1) * -positions.stepY - positions.top
            local half = positions.size / 2
            btn.talentX, btn.talentY = x + half, y - half
            btn.talentRank, btn.talentMax = rank, maxRank
            nodes[(tier - 1) * NUM_TALENT_COLUMNS + column] = btn
            btn:Show()
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", x, y)
            btn.icon:SetTexture(iconTexture)
            btn.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

            ExaminerNS.SetTalentRank(btn, rank, maxRank, btn:GetWidth())
            btn.rankBorder:SetShown(rank > 0)
        end
    end

    for i = numTalents + 1, #buttons do
        buttons[i]:Hide()
    end
    DrawPrerequisites(canvas, treeIndex, nodes, buttons, numTalents, positions)
    if not grid then
        canvas:SetHeight(math.max(1, contentHeight))
        if viewport:GetVerticalScroll() > viewport:GetVerticalScrollRange() then
            viewport:SetVerticalScroll(viewport:GetVerticalScrollRange())
        end
    end
end

-- Fit all occupied talent tiers without changing their order or requiring a scrollbar.
local function FitTalentGrid(width, height, occupiedTiers, compact)
    local columns = math.max(1, NUM_TALENT_COLUMNS - 1)
    local rows = math.max(1, occupiedTiers - 1)
    local top = compact and 17 or 11
    local vertical = height - top - 8
    local horizontal = width - (compact and 4 or 18)
    local size = math.max(1, math.min(compact and 16 or 30,
        horizontal / (columns * 1.25 + 1.4), vertical / (rows * 1.35 + 1.55)))
    local stepX = math.min(compact and 28 or 52, (horizontal - size * 1.4) / columns)
    local stepY = math.min(compact and 39 or 54, (vertical - size * 1.55) / rows)
    return {
        compact = compact, top = top, size = size, stepX = stepX, stepY = stepY,
        left = (width - columns * stepX - size) / 2,
    }
end

-- Keep talent artwork in color on a surface shared by all three legacy views.
local function DrawTalentBackdrop(image, raised, classArtwork)
    local backdrop = ex.legacyTalentBackdrop
    if not backdrop then
        backdrop = CreateFrame("Frame", nil, ex)
        backdrop:SetFrameLevel(math.max(0, mod.page:GetFrameLevel() - 1))
        backdrop:EnableMouse(false)
        local mask = backdrop:CreateMaskTexture(nil, "ARTWORK")
        mask:SetTexture(ExaminerNS.assetPath .. "Textures\\TalentHeaderPortraitMask.tga", "CLAMP", "CLAMP")
        mask:SetPoint("CENTER", ex.portrait, "CENTER")
        backdrop.portraitMask = mask
        ex.legacyTalentBackdrop = backdrop
    end
    local bounds = ex.styleSkin and ex.styleSkin.bounds or ex
    local inset = cfg.style == "modern" and 1 or 5
    local top = cfg.style == "modern" and 27 or 21
    backdrop:ClearAllPoints()
    if raised then backdrop:SetPoint("TOPLEFT", bounds, "TOPLEFT", inset, -top)
    else backdrop:SetPoint("TOPLEFT", ex.model, "TOPLEFT") end
    backdrop:SetPoint("BOTTOMRIGHT", bounds, "BOTTOMRIGHT", -inset, inset)
    local clearance = ex.portrait:GetWidth() + 24
    backdrop.portraitMask:SetSize(clearance, clearance)
    local width, height = backdrop:GetWidth(), backdrop:GetHeight()
    if width <= 0 then width = ex.model:GetWidth() end
    if height <= 0 then height = ex.model:GetHeight() + (raised and 38 or 0) end
    local crop
    if classArtwork then
        if not backdrop.classArt then
            backdrop.classArt = backdrop:CreateTexture(nil, "ARTWORK")
            backdrop.classArt:AddMaskTexture(backdrop.portraitMask)
        end
        crop = ExaminerNS.ApplyTalentBackground(backdrop.classArt, classArtwork, "atlas", width, height)
    end
    local showClass = crop ~= nil and crop.width == width
    if backdrop.classArt then backdrop.classArt:SetShown(showClass) end
    if showClass then
        for _, tile in ipairs(backdrop.tiles or {}) do tile:Hide() end
    else
        ExaminerNS.DrawLegacyTalentArtwork(backdrop, image, width, height, backdrop.portraitMask)
    end
    backdrop:Show()
    ex:ShowBackground(false)
end

local function DrawExtraTree(panel, info, grid)
    if not panel.canvas then
        panel.canvas = CreateFrame("Frame", nil, panel.body)
        panel.canvas:SetAllPoints()
        panel.buttons = {}
    end
    if grid.compact then
        ExaminerNS.SetCompactTalentHeading(panel, info.name, info.icon, info.points)
    else
        ExaminerNS.SetExpandedTalentHeading(panel.title, panel.specIcon, info.name, info.icon, info.points)
        ExaminerNS.CenterLegacyTalentHeading(panel.title, panel.specIcon, panel, panel.headingInset / 2,
            panel.headingY, panel:GetWidth() - panel.headingInset)
        ExaminerNS.SetExpandedTalentBackground(panel, info.background, "tiles")
    end
    DrawTree(panel.treeIndex, panel.body, panel.canvas, panel.buttons, grid)
    for _, button in ipairs(panel.buttons) do button:EnableMouse(panel.interactive) end
end

-- Refresh the inspected group without changing the remembered single-tree tab.
function mod:UpdateTalents()
    if ExaminerNS.UITransitions.DeferPage(self, self.hasData) then
        expanded:ClearContent(true)
        return
    end
    activeSpec = SelectedGroup()
    local count = TabCount()
    activeTab = math.min(activeTab, math.max(1, count))
    local top = (sc:GetTop() or 0) - (ex:GetTop() or 0)
    local ready = self.hasData and count == 3 and TalentCount(1) > 0 and TalentCount(2) > 0 and TalentCount(3) > 0
    local headingCenter = top + TREE_ICON_GAP + TREE_ICON_SIZE / 2
    local fullWidth, fullHeight = expandedCanvas:GetWidth(), expandedCanvas:GetHeight()
    local center = expanded:Update(ready, fullHeight, top, headingCenter)
    treeTitle:SetShown(center ~= nil)
    treeIcon:SetShown(center ~= nil)
    sc:SetShown(self.hasData and not (expanded.compact or center))
    expandedCanvas:SetShown(center ~= nil)
    local current = center or activeTab
    for _, tab in ipairs(self.treeTabs) do tab:SetShown(self.hasData and not (center or expanded.compact) and tab.id <= count) end
    if not self.hasData then
        if ex.legacyTalentBackdrop then ex.legacyTalentBackdrop:Hide() end
        ex:ShowBackground()
        for _, button in ipairs(talentBtns) do button:Hide() end
        return
    end

    local trees = {}
    for i = 1, count do
        local name, icon, spent, background = ReadTab(i)
        background = C.Text(background)
        trees[i] = {name = name or "", icon = icon, points = spent, background = background ~= "" and background or nil}
        local tab = self.treeTabs[i]
        tab:SetFormattedText("%s |cff00ff00%d", trees[i].name, trees[i].points or 0)
        PanelTemplates_TabResize(tab, -18)
        ExaminerNS.Appearance.TalentTab(tab, i == current)
    end
    local tree = trees[current]
    local image, classArtwork = tree and tree.background
    if expanded.compact then
        local winner = ExaminerNS.CompactTalentLeader(trees)
        image = winner and trees[winner].background
        if not image then
            classArtwork = ExaminerNS.TalentClassArtwork(nil, ex.info.classFixed)
            for _, candidate in ipairs(trees) do
                if candidate.background then image = candidate.background; break end
            end
        end
    end
    DrawTalentBackdrop(image or "MageFire", center ~= nil or expanded.compact, classArtwork)
    local rows = 1
    if center or expanded.compact then
        for index = 1, count do
            for talent = 1, TalentCount(index) do
                local tier = select(3, ReadTalent(index, talent))
                if C.IsNumber(tier) and tier >= 1 and tier <= MAX_NUM_TALENT_TIERS then rows = math.max(rows, tier) end
            end
        end
    end
    if center then
        ExaminerNS.SetExpandedTalentHeading(treeTitle, treeIcon, tree.name, tree.icon, tree.points)
        local bounds = ex.styleSkin and ex.styleSkin.bounds or ex
        local headingY = headingCenter + (ex:GetTop() or 0) - (bounds:GetTop() or ex:GetTop() or 0) + TREE_ICON_SIZE / 2
        ExaminerNS.CenterLegacyTalentHeading(treeTitle, treeIcon, bounds, 0, headingY, fullWidth - 60)
        local grid = FitTalentGrid(fullWidth, fullHeight, rows, false)
        DrawTree(center, expandedCanvas, expandedCanvas, expandedButtons, grid)
        for _, panel in ipairs(expanded.panels) do
            DrawExtraTree(panel, trees[panel.treeIndex], FitTalentGrid(panel.canvasWidth, fullHeight, rows, false))
        end
        return
    end
    if expanded.compact then
        local fullWidth, fullHeight = sc:GetWidth() + 25, sc:GetHeight()
        local panels, width, height = expanded:ArrangeCompact(sc, 0, 0, fullWidth, fullHeight)
        local grid = FitTalentGrid(width, height, rows, true)
        for index, panel in ipairs(panels) do DrawExtraTree(panel, trees[index], grid) end
        return
    end
    if self.primaryTree ~= current then
        self.primaryTree = current
        sc:SetVerticalScroll(0)
    end
    DrawTree(current, sc, scf, talentBtns)
end
