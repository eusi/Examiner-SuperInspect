--------------------------------------------------------------------------------------------------------
--
-- Modules/pvp.lua
-- Displays legacy honor data and supported arena records on older clients.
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
local L, P = ExaminerNS.L, ExaminerNS.PvP
if not ExaminerNS.Compat.hasLegacyHonor then
    return
end

-- MODULE

local mod = ex:CreateModule("PvP", PLAYER_V_PLAYER)
if C.isTBC then
    mod.help = L["Shows PvP details, such as honorable kills and ratings."]
else
    mod.help = L["Shows PvP details, such as honor ranks and honorable kills."]
end
if C.isTBC then
    mod.toggleHelp =
        L["Enable/disable the PvP module, which shows details such as honorable kills and ratings."]
    mod.cacheHelp = L["Saves honor and PvP ratings for later viewing. Requires Core Caching."]
else
    mod.toggleHelp =
        L["Enable/disable the PvP module, which shows details such as honor ranks and honorable kills."]
    mod.cacheHelp = L["Saves honor ranks and honorable kills. Requires Core Caching."]
end
mod:CreatePage(true, PLAYER_V_PLAYER)
mod:HasButton(true)
mod.canCache = true
local content = P.CreateScroll(mod, 16)

-- VARIABLES

local labels = {}
mod.labels = labels
local sideHeaders = {}
mod.sideHeaders = sideHeaders
local arena = {}
mod.arenaRows = arena
local extraHonor = ExaminerNS.Fonts.Create(content, nil, "ARTWORK", "GameFontHighlightSmall")
mod.extraHonor = extraHonor
extraHonor:SetJustifyH("LEFT")
extraHonor:SetNonSpaceWrap(true)
extraHonor:SetSpacing(6)
local progress
if C.isEra then
    progress = ExaminerNS.ProgressBars.Create(content, true)
    mod.rankProgressBar = progress
    progress:Hide()
end

-- DATA VARIABLES

local hd = {}
-- Format the current rank and available progress details.
local function RankText(value, saved)
    if not C.IsNumber(value) or value < 5 or value > 18 or value % 1 ~= 0 then
        return
    end
    local name
    if not ex.isCacheEntry and ex.unit then
        name = C.Text(C.Try(GetPVPRankInfo, value, ex.unit))
    else
        name = C.Text(saved)
        local faction = ex.info.factionGroup
        if not name and (faction == "Alliance" or faction == "Horde") then
            name = C.Text(
                C.Try(GetText, "PVP_RANK_" .. value .. (faction == "Alliance" and "_1" or "_0"), ex.info.sex)
            )
        end
    end
    return name and name ~= "" and format("%s (%s %d)", name, L.Rank, value - 4)
        or (L.Rank .. " " .. (value - 4)),
        name
end


--------------------------------------------------------------------------------------------------------
--                                        Inspection And Cache                                        --
--------------------------------------------------------------------------------------------------------

-- Prepare honor data for a new inspected player.
function mod:OnInspect(unit)
    self:ScrollTo(0)
    if ex.isSelf then
        self:LoadHonorNormal()
    end
end

-- Read honor data after the inspection reply.
function mod:OnInspectReady()
    if ex.isSelf then
        self:LoadHonorNormal()
    else
        self.waiting = true
        ex.pvpData = { state = "loading" }
        self:HasData(nil)
        ex:RequestHonorData()
    end
    if not ex.isSelf and C.IsTrue(C.Try(HasInspectHonorData)) then
        self:LoadHonorNormal()
    end
end

-- Refresh honor data after the honor reply.
function mod:OnHonorReady()
    self:LoadHonorNormal()
end

-- Restore honor details from the saved player snapshot.
function mod:OnCacheLoaded(entry, unit)
    self:ScrollTo(0)
    self:OnClearInspect()
    if entry.Honor then
        self:HasData(true)
        -- HONOR

        wipe(hd)
        for name, value in next, entry.Honor do
            hd[name] = value
        end
        self:UpdateHonor()
    end
end

-- Finish the honor display with the data currently available.
function mod:OnDataTimeout()
    self.waiting = nil
    if not next(hd) then ex.pvpData = {state = "unavailable"} end
    self:UpdateHonor()
    ex.pvpData = { state = self.transitionPending and "loading" or self.visibleData and "ready" or "unavailable" }
end

-- Save available honor details into the player snapshot.
function mod:OnCache(entry)
    if (self:CanCache()) and (next(hd)) then
        local session = ExaminerNS.Inspector.active
        local capture = session and session.capture
        local previous = entry.Honor
        local stored = capture and C.IsTable(previous) and previous.capture == capture and CopyTable(previous)
            or {}
        if hd.currentRank ~= nil and hd.currentRank ~= stored.currentRank then
            stored.currentRankName = nil
        end
        if hd.lifetimeRank ~= nil and hd.lifetimeRank ~= stored.lifetimeRank then
            stored.lifetimeRankName = nil
        end
        for key, value in pairs(hd) do
            stored[key] = ExaminerNS.Cache.Copy(value)
        end
        stored.capture = capture
        entry.Honor = stored
    end
end

-- Clear honor data and hide stale controls.
function mod:OnClearInspect()
    self.waiting, self.visibleData, ex.pvpData = nil, nil, nil
    wipe(hd)
    self:HasData(nil)
    if self.transitionPending then return end
    self:ScrollTo(0)
    if progress then
        progress:Hide()
        progress:SetValue(0)
    end
    self.rankIcon:Hide()
    self.rankIcon.tip = nil
    self.rankTitle:SetText("")
    self.highestRank:SetText("")
    self.highestRank:Hide()

    extraHonor:SetText("")
    for _, row in ipairs(arena) do
        row:Hide()
    end
    for i = 1, 9 do
        labels[i]:Hide()
    end
    for _, header in ipairs(sideHeaders) do
        header:Hide()
    end
    labels[9]:SetTextColor(1, 1, 0)
    content:SetHeight(1)
    self:RefreshScroll()
end


--------------------------------------------------------------------------------------------------------
--                                           Honor Display                                            --
--------------------------------------------------------------------------------------------------------

-- Populate the legacy honor fields from the current snapshot.
function mod:LoadHonorNormal()
    wipe(hd)
    for key, value in pairs(ExaminerNS.PvP.Honor(ex.unit, ex.isSelf)) do
        hd[key] = value
    end
    local _, currentName = RankText(hd.currentRank)
    local _, highestName = RankText(hd.lifetimeRank)
    hd.currentRankName, hd.lifetimeRankName = currentName, highestName
    self.waiting = nil
    if C.isTBC then
        hd.arenas = {}
        for index = 1, 3 do
            hd.arenas[index] = ExaminerNS.PvP.Arena(index, ex.isSelf)
        end
    end

    self:UpdateHonor()
    ex.pvpData = { state = self.transitionPending and "loading" or self.visibleData and "ready" or "unavailable" }
end

-- Refresh the visible honor values and rank display.
function mod:UpdateHonor()
    if ExaminerNS.UITransitions.DeferPage(self, next(hd) ~= nil, not next(hd) and ex.pvpData and ex.pvpData.state == "unavailable") then return end
    if progress then
        local value = C.Number(hd.rankProgress)
        local valid = value and value >= 0 and value <= 100
        hd.rankProgress = valid and value or nil
        ExaminerNS.ProgressBars.Set(progress, valid and value or 0, 100,
            valid and string.format("%.1f%%", value):gsub("%.0%%", "%%") or "")
        progress:SetShown(valid and true or false)
    end
    -- SHOW RANK

    local rankValue = hd.currentRank or hd.lifetimeRank
    if C.IsNumber(rankValue) and rankValue >= 5 and rankValue <= 18 and rankValue % 1 == 0 then
        self.rankIcon.texture:SetTexture("Interface\\PvPRankBadges\\PvPRank" .. format("%.2d", rankValue - 4))
        self.rankIcon.texture:SetTexCoord(0, 1, 0, 1)
        self.rankIcon.tip =
            RankText(rankValue, hd.currentRank ~= nil and hd.currentRankName or hd.lifetimeRankName)
        self.rankTitle:SetText(self.rankIcon.tip)
        self.rankIcon:Show()
    else
        self.rankIcon:Hide()
        self.rankTitle:SetText("")
    end
    if self.page.header then
        self.page.header:SetShown(not self.rankIcon:IsShown())
    end
    local highest = C.isEra and RankText(hd.lifetimeRank, hd.lifetimeRankName)
    self.highestRank:SetText(highest and (L["Highest PvP rank"] .. ": " .. highest) or "")
    self.highestRank:SetShown(highest ~= nil and highest ~= false)
    local headingHeight = self.rankIcon:IsShown() and self.rankTitle:GetStringHeight() or 0
    self.contentTop = math.max(44, 24 + headingHeight + (highest and self.highestRank:GetStringHeight() + 4 or 0))
    self:LayoutScroll()
    -- SHOW KILLS/HONOR

    local values = { hd.todayHK, hd.yesterdayHK, hd.lifetimeHK, hd.todayHonor, hd.yesterdayHonor }
    for i = 4, 9 do
        local value = values[i - 3]
        labels[i]:SetText(C.IsNumber(value) and C.FormatNumber(value) or "")
        labels[i]:SetShown(C.IsNumber(value))
    end
    for i = 1, 3 do
        labels[i]:SetShown(C.IsNumber(values[i]) or C.IsNumber(values[i + 3]))
    end
    sideHeaders[1]:SetShown(C.IsNumber(hd.todayHK) or C.IsNumber(hd.yesterdayHK) or C.IsNumber(hd.lifetimeHK))
    sideHeaders[2]:SetShown(C.IsNumber(hd.todayHonor) or C.IsNumber(hd.yesterdayHonor))
    local headerWidth = content:GetWidth() * 0.30
    local columnWidth = (content:GetWidth() - headerWidth) / 3
    local y = 0
    for rowIndex = 0, 2 do
        local height = 0
        local header = sideHeaders[rowIndex]
        if header and header:IsShown() then
            header:SetWidth(math.max(1, headerWidth - 4))
            header:ClearAllPoints()
            header:SetPoint("TOPLEFT", 0, -y)
            height = header:GetStringHeight()
        end
        for column = 1, 3 do
            local label = labels[rowIndex * 3 + column]
            label:SetWidth(math.max(1, columnWidth - 4))
            label:ClearAllPoints()
            label:SetPoint("TOPLEFT", headerWidth + (column - 1) * columnWidth + 2, -y)
            if label:IsShown() then height = math.max(height, label:GetStringHeight()) end
        end
        if height > 0 then y = y + math.max(24, height + 4) end
    end
    local detail = {}
    if C.isEra then
        for _, field in ipairs({
            { "todayDK", "Today's dishonorable kills" },
            { "lifetimeDK", "Lifetime dishonorable kills" },
            { "thisWeekHK", "This week's honorable kills" },
            { "thisWeekHonor", "This week's honor" },
            { "lastWeekHK", "Last week's honorable kills" },
            { "lastWeekHonor", "Last week's honor" },
            { "lastWeekStanding", "Last week's standing" },
            { "rankProgress", "Rank progress (%)" },
        }) do
            if C.IsNumber(hd[field[1]]) then
                detail[#detail + 1] = "|cff99bfff"
                    .. L[field[2]]
                    .. ":|r |cffffd100"
                    .. C.FormatNumber(hd[field[1]])
                    .. "|r"
            end
        end
    end
    extraHonor:SetText(table.concat(detail, "\n"))
    if #detail > 0 then
        extraHonor:ClearAllPoints()
        extraHonor:SetPoint("TOPLEFT", 0, -y - 6)
        extraHonor:SetPoint("TOPRIGHT", 0, -y - 6)
        y = y + 6 + extraHonor:GetStringHeight()
    end
    if progress and progress:IsShown() then
        ExaminerNS.ProgressBars.ApplyPvPStyle(progress)
        progress:ClearAllPoints()
        progress:SetPoint("TOPLEFT", 1, -y - 4)
        progress:SetPoint("TOPRIGHT", -1, -y - 4)
        y = y + progress:GetHeight() + 6
    end
    for index, row in ipairs(arena) do
        local data = hd.arenas and hd.arenas[index]
        row:SetShown(C.IsTable(data))
        if C.IsTable(data) then
            row.title:SetText(data.size .. "v" .. data.size .. (data.name and (" — " .. data.name) or ""))
            row.rating:SetText(C.IsNumber(data.rating) and C.FormatNumber(data.rating) or "")
            local record = data.record
            row.record:SetText(record and P.FormatRecord(record) or "")
            row.personal:SetText(
                C.IsNumber(data.personal) and (L["Personal rating"] .. ": " .. C.FormatNumber(data.personal))
                    or ""
            )
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -y - 6)
            row:SetPoint("TOPRIGHT", 0, -y - 6)
            local height = math.max(row.title:GetStringHeight(), row.rating:GetStringHeight())
            for _, line in ipairs({row.record, row.personal}) do
                line:ClearAllPoints()
                line:SetPoint("TOPLEFT", 0, -height - 3)
                line:SetPoint("TOPRIGHT", 0, -height - 3)
                if line:GetText() ~= "" then height = height + 3 + line:GetStringHeight() end
            end
            row:SetHeight(height)
            y = y + height + 6
        end
    end
    content:SetHeight(math.max(1, y))
    self:RefreshScroll()
    local visible = self.rankIcon:IsShown() or self.highestRank:IsShown() or #detail > 0
    for i = 4, 9 do
        if labels[i]:IsShown() then
            visible = true
        end
    end
    for _, row in ipairs(arena) do
        if row:IsShown() then
            visible = true
        end
    end
    self.visibleData = visible and true or nil
    ex.pvpData = {state = self.visibleData and "ready" or "unavailable"}
    self:HasData(self.visibleData)
end


--------------------------------------------------------------------------------------------------------
--                                          Widget Creation                                           --
--------------------------------------------------------------------------------------------------------

-- RANK ICON

mod.rankIcon = CreateFrame("Frame", nil, mod.page)
mod.rankIcon:SetPoint("TOPLEFT", 12, -12)
mod.rankIcon:SetWidth(18)
mod.rankIcon:SetHeight(18)
mod.rankIcon:EnableMouse(1)
-- Show the control description or unavailable-data explanation.
mod.rankIcon:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
    GameTooltip:SetText(self.tip)
end)
mod.rankIcon:SetScript("OnLeave", ex.HideGTT)
mod.rankIcon.texture = mod.rankIcon:CreateTexture(nil, "ARTWORK")
mod.rankIcon.texture:SetAllPoints()
mod.rankTitle = ExaminerNS.Fonts.Create(mod.page, nil, "ARTWORK", "GameFontNormalSmall")
mod.rankTitle:SetPoint("TOPLEFT", 40, -14)
mod.rankTitle:SetPoint("TOPRIGHT", -12, -14)
mod.rankTitle:SetJustifyH("LEFT")
mod.rankTitle:SetNonSpaceWrap(true)
mod.highestRank = ExaminerNS.Fonts.Create(mod.page, nil, "ARTWORK", "GameFontHighlightSmall")
mod.highestRank:SetPoint("TOPLEFT", mod.rankTitle, "BOTTOMLEFT", 0, -4)
mod.highestRank:SetPoint("TOPRIGHT", mod.rankTitle, "BOTTOMRIGHT", 0, -4)
mod.highestRank:SetJustifyH("LEFT")
mod.highestRank:SetNonSpaceWrap(true)
mod.highestRank:Hide()

-- HONOR LABELS

for i = 1, 9 do
    local l = ExaminerNS.Fonts.Create(content, nil, "ARTWORK", "GameFontHighlightSmall")
    l:SetNonSpaceWrap(true)

    if i <= 3 then
        l:SetText(
            L[i == 1 and ExaminerNS.L["Today"] or i == 2 and ExaminerNS.L["Yesterday"] or ExaminerNS.L["Lifetime"]]
        )
        l:SetTextColor(0.5, 0.75, 1)
    else
        l:SetTextColor(1, 1, 0)
    end

    labels[i] = l
    l:Hide()
end

-- HONOR LABEL SIDE HEADERS

local t = ExaminerNS.Fonts.Create(content, nil, "ARTWORK", "GameFontHighlightSmall")
t:SetJustifyH("LEFT")
t:SetNonSpaceWrap(true)
t:SetText(L["Honor Kills"])
t:SetTextColor(0.5, 0.75, 1)
sideHeaders[1] = t
t:Hide()

t = ExaminerNS.Fonts.Create(content, nil, "ARTWORK", "GameFontHighlightSmall")
t:SetJustifyH("LEFT")
t:SetNonSpaceWrap(true)
t:SetText(L["Honor Points"])
t:SetTextColor(0.5, 0.75, 1)
sideHeaders[2] = t
t:Hide()
if C.isTBC then
    for index = 1, 3 do
        local row = CreateFrame("Frame", nil, content)
        row.title = ExaminerNS.Fonts.Create(row, nil, "ARTWORK", "GameFontHighlightSmall")
        row.title:SetPoint("TOPLEFT")
        row.title:SetPoint("TOPRIGHT", -58, 0)
        row.title:SetJustifyH("LEFT")
        row.title:SetNonSpaceWrap(true)
        row.title:SetTextColor(0.65, 0.8, 1)
        row.rating = ExaminerNS.Fonts.Create(row, nil, "ARTWORK", "GameFontNormalSmall")
        row.rating:SetPoint("TOPRIGHT")
        row.rating:SetWidth(54)
        row.rating:SetJustifyH("RIGHT")
        row.record = ExaminerNS.Fonts.Create(row, nil, "ARTWORK", "GameFontHighlightSmall")
        row.record:SetNonSpaceWrap(true)
        row.personal = ExaminerNS.Fonts.Create(row, nil, "ARTWORK", "GameFontHighlightSmall")
        row.personal:SetNonSpaceWrap(true)
        row:Hide()
        arena[index] = row
    end
end
local fadeContents = {mod.rankIcon, mod.rankTitle, mod.highestRank, mod.scroll, mod.scrollbar}
ExaminerNS.UITransitions.RegisterPage(mod, fadeContents, function() mod:UpdateHonor() end)
mod.page:SetScript("OnSizeChanged", function()
    if next(hd) then mod:UpdateHonor() else mod:LayoutScroll() end
end)
function mod:OnConfigChanged(option)
    if option == "font" then ExaminerNS.Fonts.Refresh(self.page) end
    if (option == "font" or option == "style") and next(hd) then self:UpdateHonor() end
end
if C.isEra then
    local updates = CreateFrame("Frame")
    mod.selfUpdateFrame = updates
    updates:RegisterEvent("PLAYER_PVP_KILLS_CHANGED")
    updates:RegisterEvent("PLAYER_PVP_RANK_CHANGED")
    -- Dispatch the relevant client event to its inspection handler.
    updates:SetScript("OnEvent", function()
        local session = ExaminerNS.Inspector.active
        if
            mod:IsEnabled()
            and ex.isSelf
            and not ex.isCacheEntry
            and session
            and not session.cached
            and ExaminerNS.Inspector:Valid(session)
        then
            mod:LoadHonorNormal()
            ex:CachePlayer()
        end
    end)
end
