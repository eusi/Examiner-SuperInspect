--------------------------------------------------------------------------------------------------------
--
-- Modules/talents_expanded.lua
-- Positions and animates the additional talent panels without moving Examiner.
--
----------------------

local _, ns = ...
if ns.blocked then return end
local legacy = ns.Compat.talentKind == "classic"

local HEADER, COMPACT_HEADER, SIDE_PADDING, DURATION = 24, 48, 8, 0.17
local SIDE_CANVAS_WIDTH = 220
local COMPACT_HEADER_RISE = 10
local HEADING_LEFT, HEADER_TOP_PADDING = 12, 10
local HEADING_Y = -4 - HEADER_TOP_PADDING + (ns.Compat.isRetail and 6 or 0)
local COMPACT_ICON = 14
local FRAME_TOP, FRAME_BOTTOM = 16, 8
local LEGACY_DOCK_X = -2
local TILE_CORNERS = { "TopLeft", "TopRight", "BottomLeft", "BottomRight" }
local Expanded = {}
Expanded.__index = Expanded

--------------------------------------------------------------------------------------------------------
--                                          Panel Placement                                           --
--------------------------------------------------------------------------------------------------------

local function CreateBank(parent, side, level)
    local clip = CreateFrame("Frame", nil, parent)
    clip:SetFrameLevel(level)
    clip:SetClipsChildren(true)
    clip:EnableMouse(false)
    clip:Hide()
    return { clip = clip, track = CreateFrame("Frame", nil, clip), side = side }
end

local function CreatePanel(parent, header, compact)
    local panel = CreateFrame("Frame", nil, parent)
    panel:EnableMouse(not compact)
    local content = panel
    if not compact then
        panel.artwork = CreateFrame("Frame", nil, panel)
        panel.artwork:EnableMouse(false)
        panel.fill = panel:CreateTexture(nil, "ARTWORK", nil, -2)
        panel.fill:SetAllPoints(panel.artwork)
        content = CreateFrame("Frame", nil, panel)
        content:SetAllPoints(panel)
        panel.content = content
    end
    panel.title = ns.Fonts.Create(content, nil, "OVERLAY", "GameFontNormalSmall")
    panel.title:SetPoint("TOPLEFT", 6, -2)
    panel.title:SetPoint("TOPRIGHT", -6, -2)
    panel.title:SetHeight(compact and header - 16 or header - 8)
    panel.title:SetWordWrap(true)
    panel.title:SetJustifyH("LEFT")
    panel.specIcon = content:CreateTexture(nil, "ARTWORK")
    panel.specIcon:SetSize(compact and COMPACT_ICON or 16, compact and COMPACT_ICON or 16)
    if compact then
        panel.title:SetTextColor(1, 1, 1)
        panel.title:SetWordWrap(false)
        panel.title:SetJustifyH("CENTER")
        panel.title:SetJustifyV("TOP")
        panel.pointLabel = ns.Fonts.Create(panel, nil, "OVERLAY", "GameFontHighlightSmall")
    else
        panel.title:SetJustifyV("MIDDLE")
    end
    panel.body = CreateFrame("Frame", nil, content)
    panel.body:SetPoint("TOPLEFT", 1, -header)
    if compact then panel.body:SetPoint("BOTTOMRIGHT", -1, 2)
    else panel.body:SetPoint("BOTTOMRIGHT", -SIDE_PADDING, SIDE_PADDING) end
    panel.body:SetClipsChildren(true)
    return panel
end

local function SetTreeIcon(texture, icon)
    texture:SetTexture(ns.Compat.Icon(icon) or "Interface\\Icons\\INV_Misc_Book_11")
    texture:Show()
end

function ns.SetExpandedTalentHeading(label, texture, name, icon, points)
    SetTreeIcon(texture, icon)
    local face, size, flags = label:GetFont()
    local _, baseSize = GameFontHighlightSmall:GetFont()
    if size ~= baseSize + 1 or flags ~= "OUTLINE" then label:SetFont(face, baseSize + 1, "OUTLINE") end
    label:SetTextColor(1, 1, 1)
    if points ~= nil then
        label:SetText(name .. " |cff00ff00" .. ns.Compat.FormatNumber(points) .. "|r")
    else
        label:SetText(name)
    end
end

-- Center the icon and the measured label as a single heading.
function ns.CenterLegacyTalentHeading(label, icon, anchor, x, y, width)
    local iconWidth = icon:GetWidth()
    local titleWidth = math.max(1, math.min(label:GetUnboundedStringWidth() or label:GetStringWidth(), width - iconWidth - 20))
    icon:ClearAllPoints()
    icon:SetPoint("TOPLEFT", anchor, "TOP", x - (iconWidth + 4 + titleWidth) / 2, y)
    label:ClearAllPoints()
    label:SetPoint("LEFT", icon, "RIGHT", 4, 0)
    label:SetSize(titleWidth, icon:GetHeight())
end

-- Pick a background only when all totals are known and one tree leads.
function ns.CompactTalentLeader(trees)
    local winner, highest = nil, 0
    for index, tree in ipairs(trees) do
        local points = tree.compactPoints or tree.points
        if points == nil then return end
        if points > highest then
            winner, highest = index, points
        elseif points == highest then
            winner = nil
        end
    end
    return winner
end

function ns.SetCompactTalentHeading(panel, title, icon, points)
    panel.fullTitle = title
    local function Measure(candidate)
        panel.title:SetText(candidate)
        return panel.title:GetUnboundedStringWidth() or panel.title:GetStringWidth()
    end
    panel.title:SetText(ns.Fonts.FitText(title, panel:GetWidth() - 12, Measure))
    panel.title:ClearAllPoints()
    local _, titleHeight = panel.title:GetFont()
    local _, pointHeight = panel.pointLabel:GetFont()
    local top = math.max(2, COMPACT_HEADER - COMPACT_ICON - titleHeight - pointHeight - 11)
    panel.specIcon:ClearAllPoints()
    panel.specIcon:SetPoint("TOP", panel, "TOP", 0, -top)
    SetTreeIcon(panel.specIcon, icon)
    local titleY = -top - COMPACT_ICON - 4
    panel.title:SetPoint("TOPLEFT", 6, titleY)
    panel.title:SetPoint("TOPRIGHT", -6, titleY)
    panel.title:SetHeight(titleHeight)
    panel.pointLabel:ClearAllPoints()
    panel.pointLabel:SetPoint("TOP", panel.title, "BOTTOM", 0, -3)
    panel.pointLabel:SetText(points and ns.Compat.FormatNumber(points) or "—")
    if points then panel.pointLabel:SetTextColor(0, 1, 0)
    else panel.pointLabel:SetTextColor(0.65, 0.65, 0.65) end
end

local function ColorPanelFill(texture, style, palette)
    local fill = palette and palette.background
    local textured = ns.Appearance.TexturedStyle()
    texture:SetHorizTile(textured)
    texture:SetVertTile(textured)
    if textured then
        texture:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock")
        local shade = style == "dark" and 0.45 or 1
        texture:SetDesaturated(style == "dark")
        texture:SetVertexColor(shade, shade, shade, 1)
    else
        texture:SetDesaturated(false)
        texture:SetVertexColor(1, 1, 1, 1)
        texture:SetColorTexture(fill and fill[1] or 0.04, fill and fill[2] or 0.04, fill and fill[3] or 0.04, 1)
    end
end

-- Keep a fill available for parts of the layer outside the tree artwork.
local function CreatePanelBackground(panel)
    local layer = CreateFrame("Frame", nil, panel)
    layer.artwork = panel.artwork
    layer:SetAllPoints(panel.artwork)
    layer:EnableMouse(false)
    layer.fill = layer:CreateTexture(nil, "BACKGROUND")
    return layer
end

-- Use the painted 300 by 331 area of Blizzard's four Classic talent tiles.
function ns.DrawLegacyTalentArtwork(layer, image, width, height, mask)
    layer.tiles = layer.tiles or {}
    local scaleX, scaleY = width / 300, height / 331
    for index, suffix in ipairs(TILE_CORNERS) do
        local tile = layer.tiles[index]
        if not tile then
            tile = layer:CreateTexture(nil, "ARTWORK")
            if mask then tile:AddMaskTexture(mask) end
            layer.tiles[index] = tile
        end
        local right, bottom = index % 2 == 0, index > 2
        tile:SetSize((right and 44 or 256) * scaleX, (bottom and 75 or 256) * scaleY)
        tile:SetTexCoord(0, right and 44 / 64 or 1, 0, bottom and 75 / 128 or 1)
        tile:ClearAllPoints()
        tile:SetPoint("TOPLEFT", layer.artwork or layer, "TOPLEFT", right and 256 * scaleX or 0, bottom and -256 * scaleY or 0)
        tile:SetTexture("Interface\\TalentFrame\\" .. image .. "-" .. suffix)
        tile:Show()
    end
end

local function DrawPanelBackground(panel, layer)
    local uncovered = panel.artworkWidth
    if layer.kind == "tiles" then
        if layer.image then
            ns.DrawLegacyTalentArtwork(layer, layer.image, panel.artworkWidth, panel.artworkHeight)
            uncovered = 0
        else
            for _, tile in ipairs(layer.tiles or {}) do tile:Hide() end
        end
    else
        if not layer.art then layer.art = layer:CreateTexture(nil, "ARTWORK") end
        local crop
        if layer.image then
            crop = ns.ApplyTalentBackground(layer.art, layer.image, layer.kind, panel.artworkWidth, panel.artworkHeight, layer.section)
            layer.art:ClearAllPoints()
            layer.art:SetPoint("TOPRIGHT", panel.artwork, "TOPRIGHT")
        end
        layer.art:SetShown(crop ~= nil)
        if crop then uncovered = uncovered - crop.width end
    end
    -- Blend the fill only where there is no artwork, so it cannot darken the picture mid-fade.
    layer.fill:SetShown(uncovered > 0)
    if uncovered > 0 then
        layer.fill:SetPoint("TOPLEFT", layer, "TOPLEFT")
        layer.fill:SetPoint("BOTTOMLEFT", layer, "BOTTOMLEFT")
        layer.fill:SetWidth(uncovered)
        ColorPanelFill(layer.fill, ns.ex.cfg.style, ns.Appearance.Palette())
    end
end

-- Fade the incoming artwork over the old background, which stays opaque until the swap finishes.
function ns.SetExpandedTalentBackground(panel, image, kind, section)
    local current = panel.background
    local fade = panel.fadeBackground
    panel.fadeBackground = nil
    if current and current.image == image and current.kind == kind and current.section == section then
        DrawPanelBackground(panel, current)
        local underlay = panel.previousBackground
        if underlay and underlay:IsShown() then DrawPanelBackground(panel, underlay) end
        return
    end

    local U = ns.UITransitions
    local level = panel:GetFrameLevel()
    if fade and current then
        local incoming = panel.previousBackground or CreatePanelBackground(panel)
        U.Reset(current)
        U.Reset(incoming)
        current:SetFrameLevel(level + 1)
        incoming:SetFrameLevel(level + 2)
        incoming.image, incoming.kind, incoming.section = image, kind, section
        panel.background, panel.previousBackground = incoming, current
        DrawPanelBackground(panel, current)
        DrawPanelBackground(panel, incoming)
        U.Fade(incoming, current, 1, function()
            if panel.background == incoming and incoming:GetAlpha() == 1 then current:Hide() end
        end)
        incoming:Show()
    else
        if not current then
            current = CreatePanelBackground(panel)
            current:SetFrameLevel(level + 2)
            panel.background = current
        end
        U.Reset(current)
        if panel.previousBackground then
            U.Reset(panel.previousBackground)
            panel.previousBackground:Hide()
        end
        current.image, current.kind, current.section = image, kind, section
        DrawPanelBackground(panel, current)
        current:Show()
    end
end

local function HideTalentTooltip(panels)
    local owner = GameTooltip:GetOwner()
    for _, panel in ipairs(panels) do
        for _, button in ipairs(panel.buttons or {}) do
            if owner == button then
                GameTooltip:Hide()
                return
            end
        end
    end
end

-- Fit an equal-width column for each tree inside the existing talent page.
function Expanded:ArrangeCompact(anchor, x, y, width, height, count)
    local headerHeight = COMPACT_HEADER + COMPACT_HEADER_RISE
    y, height = y + COMPACT_HEADER_RISE, height + COMPACT_HEADER_RISE
    if not self.compactHost then
        self.compactHost = CreateFrame("Frame", nil, self.page)
        self.compactPanels = {}
        for index = 1, 3 do
            local panel = CreatePanel(self.compactHost, headerHeight, true)
            panel.treeIndex, panel.interactive = index, true
            self.compactPanels[index] = panel
            panel:Show()
            local header = CreateFrame("Frame", nil, panel)
            header:SetPoint("TOPLEFT")
            header:SetPoint("TOPRIGHT")
            header:SetHeight(headerHeight)
            header:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:ClearLines()
                GameTooltip:AddLine(panel.fullTitle or panel.title:GetText(), 1, 1, 1, true)
                GameTooltip:AddLine(panel.pointLabel:GetText(), panel.pointLabel:GetTextColor())
                GameTooltip:Show()
            end)
            header:SetScript("OnLeave", ns.ex.HideGTT)
            header:SetScript("OnHide", function(self)
                if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
            end)
        end
    end
    local host = self.compactHost
    -- Keep talent nodes above the view switcher's entire click area.
    local anchorTop, buttonTop = anchor:GetTop(), self.button:GetTop()
    if anchorTop and buttonTop then
        local available = anchorTop + y - buttonTop - 2
        if available > headerHeight + 2 then height = math.min(height, available) end
    end
    host:ClearAllPoints()
    host:SetPoint("TOPLEFT", anchor, "TOPLEFT", x, y)
    host:SetSize(width, height)
    local gap = 3
    count = count or 3
    local columnWidth = (width - gap * (count - 1)) / count
    for index, panel in ipairs(self.compactPanels) do
        panel:SetShown(index <= count)
        if index <= count then
            panel:ClearAllPoints()
            panel:SetPoint("TOPLEFT", host, "TOPLEFT", (index - 1) * (columnWidth + gap), 0)
            panel:SetSize(columnWidth, height)
        end
    end
    host:Show()
    return self.compactPanels, columnWidth - 2, height - headerHeight - 2
end

function Expanded:HideCompact()
    self.compact = nil
    if self.compactHost and self.compactHost:IsShown() then
        HideTalentTooltip(self.compactPanels)
        self.compactHost:Hide()
    end
end

-- Dock tree 1 and tree 3 to the actual frame edges, below the navigation tabs.
function Expanded:Arrange()
    local ex = ns.ex
    local bounds = ex.styleSkin and ex.styleSkin.bounds or ex
    local foreverClassic = ns.Compat.isForever and ex.cfg.style == "classic"
    -- Align the classic side rims with the visible chrome inside the frame bounds.
    local dockX = legacy and ex.cfg.style ~= "modern" and LEGACY_DOCK_X or 0
    local rightDockX = ns.Compat.isRetail and ex.cfg.style == "classic" and -5
        or foreverClassic and LEGACY_DOCK_X or dockX
    local top = (ex:GetTop() or 0) - (bounds:GetTop() or ex:GetTop() or 0) + self.top
    local rightInset = 0
    if ex.cfg.menuStyle == "iconsRight" then
        local edge = bounds:GetRight()
        for _, button in ipairs(ex.buttons) do
            local right = button:IsShown() and button:GetRight()
            if edge and right then rightInset = math.max(rightInset, right - (edge + rightDockX)) end
        end
    end
    local palette = ns.Appearance.Palette()
    local frameInset = ex.cfg.style == "modern" and 1 or 3
    local artworkInset = ns.Compat.isRetail and math.max(0, frameInset - 2) or frameInset
    local artworkTopInset = ex.cfg.style == "modern" and artworkInset or frameInset
    local compactMetal = legacy or foreverClassic
    local metal = compactMetal and ex.cfg.style ~= "modern" or ns.Appearance.TexturedStyle() and not ns.ClassicArt
    local topBleed, bottomBleed = metal and FRAME_TOP or 0, metal and FRAME_BOTTOM or 0
    for index, bank in ipairs(self.banks) do
        local side = bank.side
        local inset = side > 0 and rightInset or 0
        local panel = self.panels[index]
        bank.width = panel.treeIndex and self.width or 0
        local anchor = side < 0 and "TOPRIGHT" or "TOPLEFT"
        bank.clip:ClearAllPoints()
        bank.clip:SetPoint(anchor, bounds, side < 0 and "TOPLEFT" or "TOPRIGHT", side < 0 and dockX or rightDockX, top + topBleed)
        local clipHeight = self.height + topBleed + bottomBleed
        if bank.width > 0 then
            bank.clip:SetSize(bank.width, clipHeight)
            bank.track:SetSize(bank.width, clipHeight)
            panel:ClearAllPoints()
            panel:SetPoint("TOPLEFT", bank.track, "TOPLEFT", 0, -topBleed)
            panel:SetSize(bank.width, self.height)
            panel.artwork:ClearAllPoints()
            panel.artwork:SetPoint("TOPLEFT", artworkInset, -artworkTopInset)
            panel.artwork:SetPoint("BOTTOMRIGHT", -artworkInset, artworkInset)
            panel.artworkWidth = bank.width - 2 * artworkInset
            panel.artworkHeight = self.height - artworkTopInset - artworkInset
            panel.canvasWidth = math.max(100, SIDE_CANVAS_WIDTH - inset)
            panel.body:SetPoint("TOPLEFT", SIDE_PADDING + inset, -self.bodyOffset)
            if legacy then
                panel.headingInset, panel.headingY = inset, HEADING_Y
            else
                panel.specIcon:ClearAllPoints()
                panel.specIcon:SetPoint("TOPLEFT", frameInset + HEADING_LEFT + inset, HEADING_Y)
                panel.title:SetPoint("TOPLEFT", panel.specIcon, "TOPRIGHT", 4, 0)
                panel.title:SetPoint("TOPRIGHT", -SIDE_PADDING, HEADING_Y)
            end
            ColorPanelFill(panel.fill, ex.cfg.style, palette)
            -- Native top pieces include a title band. Keep it behind the tree artwork.
            ns.FrameArt.DockedPanel(panel.rim, ex.cfg.style, palette, compactMetal, panel)
        end
    end
end

--------------------------------------------------------------------------------------------------------
--                                         Animation and State                                        --
--------------------------------------------------------------------------------------------------------

function Expanded:Paint()
    local progress = self.progress
    local eased = progress * progress * (3 - 2 * progress)
    for _, bank in ipairs(self.banks) do
        local shown = progress > 0 and bank.width > 0
        bank.clip:SetShown(shown)
        if shown then
            bank.track:ClearAllPoints()
            bank.track:SetPoint("TOPLEFT", bank.clip, "TOPLEFT", bank.side * (eased - 1) * bank.width, 0)
        end
    end
    for index, panel in ipairs(self.panels) do
        panel:SetShown(progress > 0 and self.banks[index].width > 0)
        panel:SetAlpha(eased)
        local interactive = progress == 1 and self.center ~= nil and not self.holding
        if panel.interactive ~= interactive then
            panel.interactive = interactive
            panel:EnableMouse(interactive)
            for _, button in ipairs(panel.buttons or {}) do button:EnableMouse(interactive) end
        end
    end
end

function Expanded:Close(immediate)
    if self.center then HideTalentTooltip(self.panels) end
    self.center, self.holding = nil, nil
    if immediate then
        self.progress = 0
    end
    self:Paint()
    self.driver:SetShown(self.progress > 0)
end

-- Keep fully open docks in place while the page transition fades their contents.
function Expanded:ClearContent(pending)
    self:HideCompact()
    if pending and self.progress == 1 and self.center then
        self.holding = true
        HideTalentTooltip(self.panels)
        self:Paint()
    else
        self:Close(true)
    end
end

function Expanded:Update(ready, bodyHeight, bodyTop, headingCenter, layout)
    local fadeBackground = self.holding
    self.holding = nil
    self.width = SIDE_CANVAS_WIDTH + SIDE_PADDING * 2
    self.top = headingCenter + HEADER / 2 + HEADER_TOP_PADDING
    self.bodyOffset = self.top - bodyTop
    self.height = bodyHeight + self.bodyOffset + SIDE_PADDING
    self.button:SetShown(ready)
    if ready then
        self.button:ClearAllPoints()
        local bottom = ns.ex.cfg.menuStyle == "classic" and 24 or 2
        self.button:SetPoint("BOTTOMLEFT", self.page, "BOTTOMLEFT", self.buttonX, bottom)
        if self.page:IsVisible() and ns.ex:IsVisible() then ns.ShowTalentViewNotice() end
    end
    if ready and self.mode == "compact" then self.compact = true else self:HideCompact() end
    for index, column in ipairs(self.button.columns) do
        if self.mode == ns.talentViewModes[index] then column:SetColorTexture(1, 0.82, 0, 1)
        else column:SetColorTexture(1, 1, 1, 0.65) end
    end
    if self.mode == "expanded" and ready and bodyHeight > 0 then
        self.center = layout and layout.center or 2
        for index, panel in ipairs(self.panels) do
            panel.fadeBackground = fadeBackground and self.banks[index].width > 0
            if layout then panel.treeIndex = index == 1 and layout.left or (index == 2 and layout.right or nil)
            else panel.treeIndex = index == 1 and 1 or 3 end
        end
        self:Arrange()
        self:Paint()
        self.driver:SetShown(self.banks[1].width > 0 or self.banks[2].width > 0)
    else
        self:Close(not ready)
    end
    return self.center
end

function Expanded:Begin()
    self.mode = ns.ex.cfg.talentView
end

-- Add the toggle and a driver that can finish closing after the talent page hides.
function ns.CreateExpandedTalents(page, redraw, buttonX)
    local ex = ns.ex
    local driver = CreateFrame("Frame", nil, ex)
    local level = ex:GetFrameLevel()
    driver:SetFrameLevel(level)
    driver:Hide()
    local view = setmetatable({
        page = page, driver = driver, progress = 0, buttonX = buttonX,
        banks = { CreateBank(driver, -1, level), CreateBank(driver, 1, level) },
        panels = {}, transitionRegions = {page},
    }, Expanded)
    for index, bank in ipairs(view.banks) do
        bank.width = 0
        local panel = CreatePanel(bank.track, HEADER)
        -- Leave the two background layers below the right-hand navigation buttons.
        panel:SetFrameLevel(level)
        panel.rim = CreateFrame("Frame", nil, panel)
        panel.rim:SetAllPoints(panel)
        panel.rim:SetFrameLevel(level + 3)
        panel.rim:EnableMouse(false)
        panel.content:SetFrameLevel(level + 4)
        panel:SetPoint("TOPLEFT")
        panel.treeIndex = index == 1 and 1 or 3
        view.panels[index] = panel
        view.transitionRegions[index + 1] = panel.content
    end
    local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    view.button = button
    button:SetSize(22, 20)
    button:Hide()
    button.columns = {}
    for index = 1, 3 do
        local column = button:CreateTexture(nil, "OVERLAY")
        column:SetSize(2, 9)
        column:SetPoint("CENTER", (index - 2) * 4, 0)
        button.columns[index] = column
    end
    local function ShowTip(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(ns.talentViewLabels[view.mode] or ns.talentViewLabels.standard)
        GameTooltip:AddLine(ns.F("Click to cycle views. Choose your default in %s > %s.", ns.L["More"], ns.L["Appearance"]), 1, 1, 1, true)
        GameTooltip:Show()
    end
    button:SetScript("OnEnter", ShowTip)
    button:SetScript("OnLeave", ex.HideGTT)
    button:SetScript("OnClick", function(self)
        local modes = ns.talentViewModes
        for index, mode in ipairs(modes) do
            if view.mode == mode then
                view.mode = modes[index % #modes + 1]
                break
            end
        end
        redraw()
        ShowTip(self)
    end)
    page:HookScript("OnHide", function()
        view:HideCompact()
        view:Close(not ex:IsVisible())
        local owner = GameTooltip:GetOwner()
        if owner == button then GameTooltip:Hide() end
    end)
    driver:SetScript("OnUpdate", function(self, elapsed)
        local delta = view.center and elapsed or -elapsed
        local previous = view.progress
        view.progress = math.max(0, math.min(1, previous + delta / DURATION))
        if previous ~= view.progress then view:Paint() end
        if view.progress == 0 and not view.center then self:Hide() end
    end)
    return view
end
