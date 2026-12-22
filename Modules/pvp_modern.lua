--------------------------------------------------------------------------------------------------------
--
-- Modules/pvp_modern.lua
-- Displays honor, rank progress and rated records on Retail and Forever.
--
----------------------


--------------------------------------------------------------------------------------------------------
--                                            Module Setup                                            --
--------------------------------------------------------------------------------------------------------

local _, ns = ...
if ns.blocked or ns.Compat.hasLegacyHonor then
    return
end
local ex, C = ns.ex, ns.Compat
local L, P = ns.L, ns.PvP
local ratedPvP = P.Allows("arena2")
local foreverRowPadding = 4


--------------------------------------------------------------------------------------------------------
--                                          Widget Creation                                           --
--------------------------------------------------------------------------------------------------------

local mod = ex:CreateModule("PvP", PLAYER_V_PLAYER)
mod.help = ns.L["Shows PvP details, such as honorable kills and ratings."]
mod.canCache = true
mod.toggleHelp = L["Enable/disable the PvP module, which shows details such as honorable kills and ratings."]
mod.cacheHelp = L["Saves honor and PvP ratings for later viewing. Requires Core Caching."]
mod:CreatePage(true, PLAYER_V_PLAYER)
mod:HasButton(true)
local content = P.CreateScroll(mod, C.isRetail and 8 or 36)
local scroll, scrollbar = mod.scroll, mod.scrollbar
function mod:OnLayoutChanged()
    if self.displayData then
        self:Draw(self.displayData)
    else
        self:LayoutScroll()
    end
end

function mod:OnConfigChanged(option)
    if option == "font" then ns.Fonts.Refresh(self.page) end
    if option == "font" or option == "style" then self:OnLayoutChanged() end
end

mod.page:SetScript("OnSizeChanged", function() mod:OnLayoutChanged() end)
local rankIcon = CreateFrame("Frame", nil, mod.page)
mod.rankIcon = rankIcon
rankIcon:SetPoint("TOPLEFT", C.isForever and 4 or 12, -12)
rankIcon:SetSize(22, 22)
rankIcon:EnableMouse(true)
rankIcon.texture = rankIcon:CreateTexture(nil, "ARTWORK")
rankIcon.texture:SetAllPoints()
-- Show the control description or unavailable-data explanation.
rankIcon:SetScript("OnEnter", function(self)
    if self.tip then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.tip)
        GameTooltip:Show()
    end
end)
rankIcon:SetScript("OnLeave", ex.HideGTT)
rankIcon:Hide()
local fields = {
    { "honorLevel", "Honor level" },
    { "lifetimeHK", "Lifetime honorable kills" },
    { "arena2", "2v2 rating" },
    { "arena3", "3v3 rating" },
    { "rbg", "Rated battleground rating" },
    { "shuffle", "Solo shuffle rating" },
    { "blitz", "Battleground Blitz rating" },
    { "arena5", "5v5 rating" },
    { "rankProgress", "Rank progress (%)" },
    { "honorCurrent", "Rank points" },
    { "todayHK", "Today" },
    { "totalRankPoints", "Total rank progress" },
}
local fieldOrder = { 1, 2, 3, 4, 8, 5, 6, 7 }
local rows = {}
mod.rows = rows
for i = 1, #fields do
    local row = CreateFrame("Frame", nil, content)
    row:SetHeight(20)
    row.label = ns.Fonts.Create(row, nil, "ARTWORK", "GameFontHighlightSmall")
    row.label:SetPoint("TOPLEFT")
    row.label:SetPoint("TOPRIGHT", -64, 0)
    row.label:SetJustifyH("LEFT")
    row.label:SetNonSpaceWrap(true)
    row.label:SetTextColor(0.65, 0.8, 1)
    row.value = ns.Fonts.Create(row, nil, "ARTWORK", "GameFontHighlightSmall")
    row.value:SetPoint("TOPRIGHT")
    row.value:SetWidth(60)
    row.value:SetJustifyH("RIGHT")
    row.value:SetNonSpaceWrap(true)
    row.record = ns.Fonts.Create(row, nil, "ARTWORK", "GameFontHighlightSmall")
    row.record:SetPoint("TOPLEFT", 4, -16)
    row.record:SetPoint("TOPRIGHT", 0, -16)
    row.record:SetJustifyH("LEFT")
    row.record:SetNonSpaceWrap(true)
    if C.isMists then row.record:SetSpacing(4) end
    row.record:SetTextColor(0.8, 0.8, 0.8)
    row:Hide()
    rows[i] = row
end
local progress
if C.isForever then
    progress = ns.ProgressBars.Create(rows[9], true)
    mod.rankProgressBar = progress
    progress:Hide()
end
local honor = ns.Fonts.Create(content, nil, "ARTWORK", "GameFontNormalSmall")
honor:SetText(L["Honor"])
local ratings = ns.Fonts.Create(content, nil, "ARTWORK", "GameFontNormalSmall")
ratings:SetText(L["Season ratings"])
local status = ns.Fonts.Create(mod.page, nil, "ARTWORK", "GameFontHighlightSmall")
mod.status = status
status:SetPoint("BOTTOMLEFT", 16, 20)
status:SetPoint("BOTTOMRIGHT", -16, 20)
status:SetJustifyH("LEFT")
status:SetTextColor(0.65, 0.65, 0.65)
local rankTitle = ns.Fonts.Create(mod.page, nil, "ARTWORK", "GameFontNormalSmall")
mod.rankTitle = rankTitle
rankTitle:SetPoint("TOPLEFT", 40, -16)
rankTitle:SetPoint("TOPRIGHT", -12, -16)
rankTitle:SetJustifyH("LEFT")
local rankNumber = ns.Fonts.Create(mod.page, nil, "ARTWORK", "GameFontHighlightSmall")
mod.rankNumber = rankNumber
rankNumber:SetPoint("TOPLEFT", 80, -42)
rankNumber:SetPoint("TOPRIGHT", -12, -42)
rankNumber:SetJustifyH("LEFT")
rankTitle:SetWordWrap(false)
rankNumber:SetWordWrap(false)
local season, rankPoints, nextRank, goal
if C.isForever then
    rankIcon:SetSize(56, 56)
    rankTitle:ClearAllPoints()
    rankTitle:SetPoint("TOPLEFT", 80, -20)
    rankTitle:SetPoint("TOPRIGHT", -12, -20)
    rankTitle:SetFontObject(GameFontNormal)
    rankTitle:SetTextColor(1, 0.82, 0)
    rankTitle:SetWordWrap(true)
    rankTitle:SetNonSpaceWrap(true)
    rankNumber:SetTextColor(1, 0.87, 0.56)
    honor:SetText(L["Honorable kills"])
    honor:SetTextColor(1, 0.87, 0.56)
    season = ns.Fonts.Create(mod.page, nil, "ARTWORK", "GameFontHighlightSmall")
    mod.seasonLabel = season
    season:SetJustifyH("RIGHT")
    season:SetWordWrap(true)
    season:SetNonSpaceWrap(true)
    season:SetTextColor(1, 1, 1)
    season:Hide()
    rankPoints = ns.Fonts.Create(content, nil, "ARTWORK", "GameFontNormalSmall")
    rankPoints:SetText(L["Rank points"])
    rankPoints:SetTextColor(1, 0.87, 0.56)
    nextRank = ns.Fonts.Create(rows[9], nil, "ARTWORK", "GameFontHighlightSmall")
    mod.nextRankLabel = nextRank
    nextRank:SetJustifyH("RIGHT")
    nextRank:SetNonSpaceWrap(true)
    nextRank:SetTextColor(1, 0.87, 0.56)
    goal = progress:CreateTexture(nil, "OVERLAY")
    mod.rankGoal = goal
    goal:SetPoint("TOPRIGHT")
    goal:SetPoint("BOTTOMRIGHT")
    goal:SetWidth(4)
    goal:SetColorTexture(1, 0.87, 0.56, 1)
end

-- DATA ADAPTERS

local Record = P.Record


--------------------------------------------------------------------------------------------------------
--                                           Rated Records                                            --
--------------------------------------------------------------------------------------------------------

-- Format the personal rated-PvP record for this row.
local function Personal(data, key, fn, bracket)
    if type(fn) ~= "function" then
        return
    end
    -- Returns 12/13 contain round totals.
    local ok, rating, _, _, played, won, weeklyPlayed, weeklyWon, _, _, _, _, roundsPlayed, roundsWon =
        pcall(fn, bracket)
    if not ok then
        ns.Record("api-error", tostring(rating))
        return
    end
    data[key] = C.Number(rating)
    if key == "shuffle" then
        data.records[key] = Record(roundsPlayed, roundsWon, true)
    else
        data.records[key] = Record(played, won)
    end
    data.weekly[key] = Record(weeklyPlayed, weeklyWon)
end


--------------------------------------------------------------------------------------------------------
--                                            PvP Display                                             --
--------------------------------------------------------------------------------------------------------

-- Resolve a Forever rank name with the inspected player's faction and gender.
local function ForeverRankName(rank, faction, sex)
    if rank == 0 then return C.Text(PVP_RANK_0_NAME) end
    local first = Enum and Enum.PvPRanks and C.Number(Enum.PvPRanks.Rank_1)
    if not first or (faction ~= "Alliance" and faction ~= "Horde") then return end
    local key = string.format("PVP_RANK_%d_%d", first + rank - 1, faction == "Alliance" and 1 or 0)
    local name = C.Text(C.Try(GetText, key, sex))
    if not name or name == "" or name == key then
        name = C.Text(_G[key])
    end
    if name and name ~= "" then return name end
end

-- Lay out a wrapped label, optionally with a right-aligned value.
local function ForeverRow(row, y, label, value, valueWidth)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, y)
    row:SetPoint("TOPRIGHT", 0, y)
    row.label:ClearAllPoints()
    row.label:SetPoint("TOPLEFT")
    row.label:SetPoint("TOPRIGHT", valueWidth and -valueWidth - 8 or 0, 0)
    row.label:SetText(label)
    row.label:SetTextColor(1, 1, 1)
    row.label:SetShown(label ~= "")
    row.value:SetText(value or "")
    row.value:SetTextColor(1, 1, 1)
    row.value:SetShown(value ~= nil)
    if valueWidth then row.value:SetWidth(valueWidth) end
    row:SetHeight(math.max(row.label:GetStringHeight(), row.value:GetStringHeight()) + foreverRowPadding)
    row:Show()
end

local function ForeverHeading(heading, y)
    heading:ClearAllPoints()
    heading:SetPoint("TOPLEFT", 0, y)
    heading:SetPoint("TOPRIGHT", 0, y)
    heading:SetJustifyH("LEFT")
    heading:Show()
    return y - heading:GetStringHeight() - 6
end

-- Show Forever progression only where the inspection has data for it.
function mod:DrawForever(data)
    progress:SetValue(0)
    rankIcon:Hide()
    rankIcon.tip = nil
    rankIcon.texture:SetTexture(nil)

    local rank = data.foreverRank
    local faction, sex = C.Text(ex.info.factionGroup), C.Number(ex.info.sex)
    if rank and not ex.isCacheEntry and ex.unit then
        faction = C.Text(C.Try(UnitFactionGroup, ex.unit), faction)
        sex = C.Number(C.Try(UnitSex, ex.unit), sex)
    end
    rankTitle:SetText(rank and (ForeverRankName(rank, faction, sex) or L[rank == 0 and "Unranked" or "Rank"]) or "")
    rankNumber:SetText(rank and L.Rank .. " " .. rank or "")
    if rank then
        local icon = rank > 0 and tostring(rank) or faction
        if rank > 0 or faction == "Alliance" or faction == "Horde" then
            local atlas = "UI-Character-Info-Honor-Icon-" .. icon
            if C.IsTable(C.Try(C_Texture and C_Texture.GetAtlasInfo, atlas)) then
                rankIcon.texture:SetAtlas(atlas)
            elseif rank > 0 then
                rankIcon.texture:SetTexture("Interface\\PvPRankBadges\\PvPRank" .. string.format("%02d", rank))
            else
                rankIcon.texture:SetTexture("Interface\\TargetingFrame\\UI-PVP-" .. faction)
            end
            rankIcon.tip = rankTitle:GetText()
            rankIcon:Show()
        end
    end
    if self.page.header then self.page.header:SetShown(not rank) end

    local seasonNumber = P.Count(data.season)
    local showSeason = seasonNumber and seasonNumber > 0
    season:ClearAllPoints()
    season:SetPoint("TOPRIGHT", -P.scrollInset, rank and -20 or -36)
    season:SetWidth(self.page:GetWidth() * 0.30)
    season:SetText(showSeason and string.format(L["Season %d"], seasonNumber) or "")
    season:SetShown(not not showSeason)
    rankTitle:ClearAllPoints()
    rankTitle:SetPoint("TOPLEFT", 80, -20)
    rankTitle:SetPoint("TOPRIGHT", showSeason and -P.scrollInset - 8 - season:GetWidth() or -P.scrollInset, -20)
    rankNumber:ClearAllPoints()
    rankNumber:SetPoint("TOPLEFT", rankTitle, "BOTTOMLEFT", 0, -4)
    rankNumber:SetPoint("TOPRIGHT", rankTitle, "BOTTOMRIGHT", 0, -4)
    self.contentTop = rank and math.max(80, 32 + rankTitle:GetStringHeight() + rankNumber:GetStringHeight()) or 44
    if showSeason then
        self.contentTop = math.max(self.contentTop, (rank and 26 or 42) + season:GetStringHeight())
    end
    self:LayoutScroll(P.scrollInset)
    local height = self:LayoutForeverRows(data, rank, faction, sex)
    if height > scroll:GetHeight() then
        self:LayoutScroll()
        height = self:LayoutForeverRows(data, rank, faction, sex)
    end
    self.visibleFields = (rank or height > 0) and 1 or 0
    content:SetHeight(math.max(1, height))
    self:RefreshScroll()
    status:SetText(data.state == "loading" and (LOADING or "Loading...") or "")
end

-- Measure the rows at the current width, reserving scrollbar space only when needed.
function mod:LayoutForeverRows(data, rank, faction, sex)
    for _, row in ipairs(rows) do row:Hide() end
    rankPoints:Hide()
    honor:Hide()
    progress:Hide()
    goal:Hide()
    nextRank:Hide()
    local total, points, threshold, percent = data.totalRankPoints, data.honorCurrent, data.honorNextLevel, data.rankProgress
    local valueWidth = math.max(1, content:GetWidth() * 0.53)
    local y = 0
    if total or points or percent then
        y = ForeverHeading(rankPoints, y)
    end
    if total then
        local totalText = C.FormatNumber(total)
        if data.weeklyRankCap and data.weeklyRankCap > 0 then
            totalText = totalText .. " / " .. C.FormatNumber(data.weeklyRankCap)
            if data.weeklyMaxRank then
                totalText = totalText .. " |cffa7a7ab(" .. L.Rank .. " " .. data.weeklyMaxRank .. ")|r"
            end
        end
        ForeverRow(rows[12], y, L["Total rank progress"], totalText, valueWidth)
        y = y - rows[12]:GetHeight()
    end
    if points then
        local current = rank and string.format(L["Current rank %d"], rank) .. ns.textSeparator or ""
        local pointsText = C.FormatNumber(points)
        if threshold and threshold > 0 then pointsText = pointsText .. " / " .. C.FormatNumber(threshold) end
        ForeverRow(rows[10], y, current .. ns.ProgressBars.colorCode .. pointsText .. "|r")
        y = y - rows[10]:GetHeight()
    end
    if percent then
        local row = rows[9]
        ns.ProgressBars.ApplyPvPStyle(progress)
        ForeverRow(row, y, points and "" or L["Rank progress (%)"])
        local barTop = points and 1 or row:GetHeight()
        progress:ClearAllPoints()
        progress:SetPoint("TOPLEFT", 1, -barTop)
        progress:SetPoint("TOPRIGHT", -1, -barTop)
        ns.ProgressBars.Set(progress, percent, 100, string.format("%.1f%%", percent):gsub("%.0%%", "%%"))
        progress:Show()
        local height = barTop + progress:GetHeight() + foreverRowPadding + 1
        if rank and rank < 14 and points and threshold and threshold > 0 then
            local name = ForeverRankName(rank + 1, faction, sex)
            nextRank:ClearAllPoints()
            nextRank:SetPoint("TOPLEFT", 0, -height)
            nextRank:SetPoint("TOPRIGHT", 0, -height)
            nextRank:SetText("|cffa7a7ab" .. L["Next rank:"] .. "|r " .. (rank + 1) .. (name and ns.textSeparator .. name or ""))
            nextRank:Show()
            goal:Show()
            height = height + nextRank:GetStringHeight()
        end
        row:SetHeight(height)
        y = y - height
    end
    if data.todayHK or data.lifetimeHK then
        y = ForeverHeading(honor, y - (y < 0 and 8 or 0))
        if data.todayHK then
            ForeverRow(rows[11], y, L["Today"], C.FormatNumber(data.todayHK), valueWidth)
            y = y - rows[11]:GetHeight()
        end
        if data.lifetimeHK then
            ForeverRow(rows[2], y, L["Lifetime"], C.FormatNumber(data.lifetimeHK), valueWidth)
            y = y - rows[2]:GetHeight()
        end
    end
    return -y
end

-- Render the available PvP snapshot.
ns.UITransitions.RegisterPage(mod, {scroll, scrollbar, rankIcon, rankTitle, rankNumber, status, season}, function()
    mod:Draw(ex.pvpData or {state = "unavailable"})
    mod:HasData(mod.visibleFields > 0)
end)
function mod:Draw(data)
    P.Filter(data)
    if ns.UITransitions.DeferPage(self, data.state == "ready", data.state == "unavailable") then return end
    self.displayData = data
    if C.isForever then
        self:DrawForever(data)
        return
    end
    self.visibleFields = 0
    local y = 0
    local group
    honor:Hide()
    ratings:Hide()
    for _, index in ipairs(fieldOrder) do
        local field = fields[index]
        local key, label = field[1], field[2]
        local row = rows[index]
        local value = data[key]
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, y)
        row:SetPoint("TOPRIGHT", 0, y)
        row.unavailable = not C.IsNumber(value)
        row.label:SetText(L[label])
        row.value:SetText(row.unavailable and "" or C.FormatNumber(value))
        row.value:SetTextColor(1, 0.82, 0)
        local record = data.records and data.records[key]
        local valid = C.IsTable(record) and Record(record.played, record.won, record.rounds)
        -- Records may be available without a rating.
        local wins = P.Count(data.wins and data.wins[key])
        local supported = not row.unavailable or (valid and true or false) or wins ~= nil
        local recordText = ""
        if valid then
            recordText = P.FormatRecord(valid)
        elseif wins ~= nil then
            recordText = P.FormatWins(wins)
        end
        local weekly = data.weekly and data.weekly[key]
        weekly = C.IsTable(weekly) and Record(weekly.played, weekly.won, weekly.rounds)
        if weekly then
            supported = true
        end
        if weekly then
            recordText = recordText
                .. (recordText ~= "" and "\n" or "")
                .. L["This week"]
                .. ": "
                .. P.FormatRecord(weekly)
        end
        row.record:SetText(recordText)
        row.record:SetShown(recordText ~= "")
        local labelHeight = math.max(row.label:GetStringHeight(), row.value:GetStringHeight())
        local recordTop = math.max(C.isMists and 20 or 16, labelHeight + 2)
        row.record:ClearAllPoints()
        row.record:SetPoint("TOPLEFT", 4, -recordTop)
        row.record:SetPoint("TOPRIGHT", 0, -recordTop)
        local height = recordText ~= "" and (valid or wins ~= nil) and weekly and 46
            or recordText ~= "" and 32
            or 20
        height = math.max(
            height,
            C.isMists and 24 or 20,
            labelHeight + 4,
            recordText ~= "" and (recordTop + C.Number(row.record:GetStringHeight(), 0) + 4) or 0
        )
        row:SetHeight(height)
        row:SetShown(supported)
        if supported then
            self.visibleFields = self.visibleFields + 1
            local section = index <= 2 and "honor" or "ratings"
            if section ~= group then
                if group then
                    y = y - 6
                end
                local header = section == "honor" and honor or ratings
                header:ClearAllPoints()
                header:SetPoint("TOPLEFT", 0, y)
                header:SetPoint("TOPRIGHT", 0, y)
                header:SetJustifyH("LEFT")
                header:Show()
                y = y - math.max(C.isMists and 24 or 18, header:GetStringHeight() + 4)
                group = section
            end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, y)
            row:SetPoint("TOPRIGHT", 0, y)
            y = y - row:GetHeight()
        end
    end
    local loading = data.state == "loading"
    -- Retail only needs the footer space while the loading message is visible.
    self.contentBottom = C.isRetail and (loading and 36 or 8) or 36
    content:SetHeight(math.max(1, -y))
    self:LayoutScroll()
    status:SetText(loading and (LOADING or "Loading...") or "")
    if C.isRetail then
        status:SetShown(loading)
    end
end

-- Refresh this view when its controls become visible.
mod.page:SetScript("OnShow", function()
    if ex.pvpData then
        mod:Draw(ex.pvpData)
    end
end)


--------------------------------------------------------------------------------------------------------
--                                          Inspection Logic                                          --
--------------------------------------------------------------------------------------------------------

-- Read client PvP data for the current inspected player.
function mod:Read(unit)
    local session = ns.Inspector.active
    local current = not ex.isCacheEntry
        and session
        and not session.cached
        and ns.Inspector:Valid(session)
        and session.serverReady
        and ns.Inspector.notificationGUID == session.guid
        and C.IsTrue(UnitIsUnit(unit, session.unit))
    -- Blizzard can already have a current response without a new honor event.
    if
        not ex.isSelf
        and ex.requestedHonorData
        and session
        and ns.Inspector:Valid(session)
        and session.serverReady
        and ns.Inspector.notificationGUID == session.guid
        and C.IsTrue(C.Try(HasInspectHonorData))
    then
        session.honorReady = true
    end
    local waiting = not ex.isSelf and current and ex.requestedHonorData and not session.honorReady
    local data = {
        time = time(),
        capture = current and session.capture or nil,
        season = (ratedPvP or C.isForever) and P.Count(C.Try(GetCurrentArenaSeason)) or nil,
        state = waiting and "loading" or "unavailable",
        records = {},
        weekly = {},
        wins = {},
    }
    if C.isRetail then
        data.honorLevel = C.Number(C.Try(UnitHonorLevel, unit))
    end
    local honorData
    if ex.isSelf then
        honorData = P.Honor(unit, true)
    elseif current and session.honorReady then
        honorData = P.Honor(unit, false)
    end
    if ratedPvP and ex.isSelf then
        local api = C_PvP or {}
        local personal = api.GetPersonalRatedInfo or GetPersonalRatedInfo
        Personal(data, "arena2", personal, 1)
        Personal(data, "arena3", personal, 2)
        Personal(data, "rbg", personal, 4)
        if C.isMists then
            Personal(data, "arena5", personal, 3)
        end
        if C.isRetail then
            Personal(data, "shuffle", personal, 7)
            Personal(data, "blitz", personal, 9)
        end
    elseif ratedPvP and current and session.honorReady then
        for index, size in ipairs(C.profile.arenaBrackets) do
            local arena = ns.PvP.Arena(index, false)
            local key = "arena" .. size
            if arena then
                data[key] = arena.rating
                data.records[key] = arena.record
                data.weekly[key] = arena.weekly
            end
        end
        local paper = C_PaperDollInfo or {}
        for key, fn in pairs({
            rbg = paper.GetInspectRatedBGData,
            shuffle = paper.GetInspectRatedSoloShuffleData,
            blitz = paper.GetInspectRatedBGBlitzData,
        }) do
            local info = (key == "rbg" or C.profile.soloRated) and C.Try(fn)
            if C.IsTable(info) then
                data[key] = C.Number(info.rating)
                if key == "shuffle" then
                    data.records[key] = Record(info.roundsPlayed, info.roundsWon, true)
                elseif key == "rbg" then
                    data.records[key] = Record(info.played, info.won)
                else
                    data.records[key] = Record(info.gamesPlayed, info.gamesWon)
                end
                if key == "rbg" and info.played == nil then
                    data.wins[key] = ns.PvP.Count(info.won)
                end
            end
        end
    end
    if honorData then
        data.lifetimeHK = honorData.lifetimeHK
        data.honorLevel = C.Number(honorData.honorLevel, data.honorLevel)
        if C.isForever then
            for _, key in ipairs({ "foreverRank", "rankProgress", "honorCurrent", "honorNextLevel", "totalRankPoints", "todayHK", "weeklyRankCap", "weeklyMaxRank" }) do
                data[key] = honorData[key]
            end
            data.honorLevel = nil
        end
    end
    P.Filter(data)
    if not waiting then
        if data.foreverRank ~= nil then
            data.state = "ready"
        end
        for _, field in ipairs(fields) do
            local key = field[1]
            if
                C.IsNumber(data[key])
                or data.records[key]
                or data.weekly[key]
                or ns.PvP.Count(data.wins[key])
            then
                data.state = "ready"
                break
            end
        end
    end
    if waiting then
        data.message = "Waiting for PvP inspection data."
    elseif data.state ~= "ready" then
        data.message = "No readable PvP data is available for this inspection."
    end
    ex.pvpData = data
    self:Draw(data)
    self:HasData(self.visibleFields > 0)
end


--------------------------------------------------------------------------------------------------------
--                                           Module Events                                            --
--------------------------------------------------------------------------------------------------------

-- Prepare PvP data for a new inspected player.
function mod:OnInspect(unit)
    self:ScrollTo(0)
    self:HasData(nil)
    if ex.isSelf then
        if ratedPvP then
            C.Try(C_PvP and C_PvP.RequestRatedInfo or RequestRatedInfo)
        end
        self:Read(unit)
    else
        self:Draw({ state = "loading" })
    end
end

-- Read PvP data after the inspection reply.
function mod:OnInspectReady(unit)
    if not ex.isSelf then
        ex:RequestHonorData()
    end
    self:Read(unit)
end

-- Refresh PvP data after the honor reply.
function mod:OnHonorReady()
    self:Read(ex.unit)
end

-- Clear PvP data and hide stale controls.
function mod:OnClearInspect()
    ex.pvpData, self.visibleFields = nil, 0
    self:HasData(nil)
    if self.transitionPending then return end
    self.displayData = nil
    self:ScrollTo(0)
    if C.isForever then self:DrawForever({}) end
    self:HasData(nil)
end

-- Finish the PvP display with the data currently available.
function mod:OnDataTimeout()
    local data = ex.pvpData or {}
    if data.state == "loading" or not ex.pvpData then
        data.state = "unavailable"
        data.message = "PvP inspection data could not be loaded."
        ex.pvpData = data
        self:Draw(data)
        self:HasData(self.visibleFields > 0)
    end
end

-- Save available PvP details into the player snapshot.
function mod:OnCache(entry)
    local data = ex.pvpData
    if not self:CanCache() or not data or data.state ~= "ready" then
        return
    end
    local previous = entry.PvP
    local stored = ns.Cache.Copy(data)
    if
        data.capture
        and C.IsTable(previous)
        and previous.capture == data.capture
        and previous.season == data.season
    then
        stored = ns.Cache.Copy(previous)
        for key, value in pairs(data) do
            if key == "records" or key == "weekly" or key == "wins" then
                stored[key] = stored[key] or {}
                for field, record in pairs(value) do
                    stored[key][field] = ns.Cache.Copy(record)
                end
            else
                stored[key] = ns.Cache.Copy(value)
            end
        end
    end
    stored.cached = nil
    entry.PvP = P.Filter(stored)
end

-- Restore PvP details from the saved player snapshot.
function mod:OnCacheLoaded(entry)
    self:ScrollTo(0)
    local data = ns.Cache.Copy(entry.PvP) or { message = "This cache has no PvP snapshot." }
    data.cached = true
    ex.pvpData = data
    self:Draw(data)
    self:HasData(self.visibleFields > 0)
end
if ratedPvP or C.isForever then
    local updates = CreateFrame("Frame")
    mod.selfUpdateFrame = updates
    if ratedPvP then
        updates:RegisterEvent("PVP_RATED_STATS_UPDATE")
    end
    if C.isForever then
        updates:RegisterEvent("UPDATE_FACTION")
        updates:RegisterEvent("MAJOR_FACTION_RENOWN_LEVEL_CHANGED")
    end
    -- Dispatch the relevant client event to its inspection handler.
    updates:SetScript("OnEvent", function()
        local session = ns.Inspector.active
        if
            mod:IsEnabled()
            and ex.isSelf
            and not ex.isCacheEntry
            and session
            and not session.cached
            and ns.Inspector:Valid(session)
        then
            mod:Read(ex.unit)
            ex:CachePlayer()
        end
    end)
end
