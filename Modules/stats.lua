--------------------------------------------------------------------------------------------------------
--
-- Modules/stats.lua
-- Displays equipped gear statistics, item levels and comparison differences.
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
local GetItemInfo = ExaminerNS.Compat.GetItemInfo
local GetDetailedItemLevelInfo = ExaminerNS.Compat.GetDetailedItemLevelInfo
local cfg, cache
local gtt = GameTooltip

-- MODULE

local mod = ex:CreateModule("Stats", ExaminerNS.L["Gear Stats"])
mod.buttonLabel = ExaminerNS.L["Stats"]
mod.help =
    ExaminerNS.L["Shows gear statistics, item levels, bonuses and more.\nShift-click: mark this player for comparison.\nShift-right-click: clear comparison."]
mod.toggleHelp =
    ExaminerNS.L["Enable/disable the Gear Stats module, which shows gear statistics, item levels, bonuses and more."]
mod:CreatePage(false)
mod:HasButton(true)
mod.details = ex:CreateDetailObject()

-- LIBS

local LibFroznFunctions = LibStub("LibFroznFunctions-1.0", true)
if not LibFroznFunctions then
    print("Warning: LibFroznFunctions not available.")
    return
end

-- VARIABLES

local ITEM_HEIGHT = 12
local TOP_INSET = ExaminerNS.Compat.isRetail and 12 or 46
-- Keep the final row and scroll arrow clear of the panel's bottom border on every client.
local ROW_COUNT = math.floor((mod.page:GetHeight() - TOP_INSET - 12) / ITEM_HEIGHT)
local displayList = {}
mod.displayList = displayList
local resists = {}
mod.resistanceIcons = resists
local entries = {}
mod.statRows = entries
local measure = ExaminerNS.Fonts.Create(mod.page, nil, "ARTWORK", "GameFontHighlightSmall")
measure:Hide()


--------------------------------------------------------------------------------------------------------
--                                            Text Layout                                             --
--------------------------------------------------------------------------------------------------------

-- Measure a label using the current Examiner font.
local function TextWidth(text)
    measure:SetText(text)
    return ExaminerNS.Compat.Number(measure:GetStringWidth(), 0)
end

-- Truncate a UTF-8 label to fit beside its value.
local function FitLabel(text, width)
    if TextWidth(text) <= width then
        return text, false
    end
    if TextWidth("...") > width then
        return "", true
    end
    local chars = {}
    for char in text:gmatch("[^\128-\191][\128-\191]*") do
        chars[#chars + 1] = char
    end
    local low, high = 0, #chars
    while low < high do
        local middle = math.floor((low + high + 1) / 2)
        if TextWidth(table.concat(chars, "", 1, middle) .. "...") <= width then
            low = middle
        else
            high = middle - 1
        end
    end
    return table.concat(chars, "", 1, low) .. "...", true
end
mod.FitLabel = FitLabel


--------------------------------------------------------------------------------------------------------
--                                          Stat Categories                                           --
--------------------------------------------------------------------------------------------------------

-- STAT ORDER

local StatEntryOrder = {
    { [0] = PLAYERSTAT_BASE_STATS, "STR", "AGI", "STA", "INT", "SPI", "MASTERY" },
    {
        [0] = STAT_CATEGORY_GENERAL,
        "CRIT",
        "HIT",
        "HASTE",
        "EXPERTISE",
        "SPELLHASTE",
        "HP",
        "MP",
        "HP5",
        "MP5",
        "SANCTIFIED",
    },
    {
        [0] = PLAYERSTAT_SPELL_COMBAT .. " " .. STATS_LABEL:gsub(":", ""),
        "SPELLDMG",
        "HEAL",
        "ARCANEDMG",
        "FIREDMG",
        "NATUREDMG",
        "FROSTDMG",
        "SHADOWDMG",
        "HOLYDMG",
        "SPELLPENETRATION",
    },
    {
        [0] = MELEE .. " & " .. RANGED,
        "AP",
        "RAP",
        "ARMORPENETRATION",
        "EXPERTISE",
        "WPNDMG",
        "RANGEDDMG",
        "DAGGERSKILL",
        "ONEAXESKILL",
        "TWOAXESKILL",
        "ONESWORDSKILL",
        "TWOSWORDSKILL",
        "ONEMACESKILL",
        "TWOMACESKILL",
        "BOWSKILL",
        "GUNSSKILL",
        "CROSSBOWSKILL",
    },
    {
        [0] = PLAYERSTAT_DEFENSES,
        "ARMOR",
        "DEFENSE",
        "DODGE",
        "DODGERATING",
        "PARRY",
        "BLOCK",
        "BLOCKVALUE",
        "RESILIENCE",
        "PVPPOWER",
    },
}


--------------------------------------------------------------------------------------------------------
--                                           Module Scripts                                           --
--------------------------------------------------------------------------------------------------------

-- Initialize gear statistics controls and saved preferences.
function mod:OnInitialize()
    cfg = ex.cfg
    cache = ex.cache
    -- DEFAULTS

    cfg.statsViewType = 1
    -- CACHE SORTING

    local cacheMod = ex:GetModuleFromToken("Cache")
    if cacheMod and cacheMod.cacheSortMethods then
        cacheMod.cacheSortMethods[#cacheMod.cacheSortMethods + 1] = "iLvlAverage"
    end
end

-- Apply changed preferences to the gear statistics display.
function mod:OnConfigChanged(var, value)
    if var == "itemLevelSource" then
        self:InitDetails()
        self:BuildShownList()
    elseif (cfg.statsViewType == 1) and (var == "combineAdditiveStats" or var == "percentRatings") then
        self:BuildShownList()
    end
end

-- Handle gear statistics navigation and its modifier shortcuts.
function mod:OnButtonClick(frame, button)

    if button == "LeftButton" then
        if (IsShiftKeyDown()) and ex.itemsLoaded then
            ex:CacheStatsForCompare()
        end

    elseif IsShiftKeyDown() then
        ex:CacheStatsForCompare(1)
    end
end

-- Read gear statistics data after the inspection reply.
function mod:OnInspectReady(unit, guid)
    self.blizzardItemLevel = ex.isCacheEntry and ExaminerNS.Compat.Number(ex.info.blizzardItemLevel) or nil
    local C, I = ExaminerNS.Compat, ExaminerNS.Inspector
    local session = I.active
    if
        (C.isRetail or C.isForever)
        and not ex.isCacheEntry
        and session
        and session.serverReady
        and I:Valid(session)
        and unit == session.unit
        and (ex.isSelf or I.notificationGUID == session.guid)
    then
        local value = C.Try(C_PaperDollInfo and C_PaperDollInfo.GetInspectItemLevel, unit)
        if C.IsNumber(value) and value >= 0 and value < math.huge then
            self.blizzardItemLevel = value
        end
    end
    if not ex.isCacheEntry then
        ex.info.blizzardItemLevel = self.blizzardItemLevel
    end
    self:HasData(ex.itemsLoaded)
    if ex.itemsLoaded then
        self:InitDetails()
        self:BuildShownList()
    end
end
mod.OnInspect = mod.OnInspectReady

-- Restore gear statistics details from the saved player snapshot.
function mod:OnCacheLoaded(entry, unit)
    self.blizzardItemLevel = ExaminerNS.Compat.Number(entry.blizzardItemLevel)
    self:HasData(ex.itemsLoaded)
    self:InitDetails()
    self:BuildShownList()
end
mod.OnGearUpdated = mod.OnInspectReady
-- Finish the gear statistics display with the data currently available.
function mod:OnDataTimeout()
    self:HasData(ex.itemsLoaded)
    self:InitDetails()
    self:BuildShownList()
end

-- Clear gear statistics data and hide stale controls.
function mod:OnClearInspect()
    self.blizzardItemLevel = nil
    self:HasData(nil)
    self.details:Clear()
end

-- Refresh gear statistics against the selected reference player.
function mod:OnCompare(isCompare, compareEntry)
    self:BuildShownList()
end

-- Refresh the gear-statistics detail view.
function mod:OnDetailsUpdate()
    if cfg.statsViewType == 2 then
        self:BuildShownList()
    end
end


--------------------------------------------------------------------------------------------------------
--                                                Menu                                                --
--------------------------------------------------------------------------------------------------------

-- Build the gear statistics context menu.
function mod.MenuInit(parent, list)
    -- STATS

    local tbl = list[#list + 1]
    tbl.text = ExaminerNS.L["Gear Stats"]
    tbl.header = 1
    tbl = list[#list + 1]
    tbl.text = ExaminerNS.L["Cache Player"]
    tbl.value = 1
    tbl.checked = (cache[ex:GetEntryName()] ~= nil)
    -- COMPARE

    tbl = list[#list + 1]
    tbl.header = 1
    tbl = list[#list + 1]
    tbl.text = ExaminerNS.L["Compare"]
    tbl.header = 1
    tbl = list[#list + 1]
    tbl.text = ExaminerNS.L["Mark for Compare"]
    tbl.value = 2
    tbl.checked = (ex.isComparing and ex.compareStats.entry == ex:GetEntryName())
    if ex.isComparing then
        tbl = list[#list + 1]
        tbl.text = ExaminerNS.L["Clear Compare"]
        tbl.value = 3
    end
end

-- Apply the selected gear statistics menu action.
function mod.MenuSelect(parent, entry)
    -- CACHE

    if entry.value == 1 then
        ex:CachePlayer(1)
    -- COMPARISON

    elseif entry.value == 2 or entry.value == 3 then
        ex:CacheStatsForCompare(entry.value == 3)
    end
end


--------------------------------------------------------------------------------------------------------
--                                              Details                                               --
--------------------------------------------------------------------------------------------------------

-- Read the combined, minimum and maximum gear item levels.
local function GetItemLevelInfo()
    local gear = ex.gear or {}
    return gear.total or 0, gear.min, gear.max
end

-- Return the selected source without substituting a different source.
function mod:GetAverageItemLevel()
    if cfg.itemLevelSource == "blizzard" then
        local value = self.blizzardItemLevel
        if ExaminerNS.Compat.IsNumber(value) and value >= 0 and value < math.huge then
            return ExaminerNS.GearColors.Average(value)
        end
        return "—"
    end
    return ExaminerNS.GearColors.Average(ex.info.iLvlAverage or ex.averageItemLevel)
end

-- Build item-level details and cached-snapshot timestamps.
function mod:InitDetails()
    local details = self.details
    details:Clear()
    -- ITEM LEVEL

    local iLvlTotal, iLvlMin, iLvlMax = GetItemLevelInfo()
    details:Add(ExaminerNS.L["Item Levels"])
    details:Add("Combined Item Levels", iLvlTotal)
    details:Add(ExaminerNS.L["Average Item Level"], self:GetAverageItemLevel())
    if iLvlMin and iLvlMax then
        details:Add(ExaminerNS.L["Min / Max Item Levels"],
            ExaminerNS.GearColors.ItemLevelText(iLvlMin, ex.info.level) .. " / "
                .. ExaminerNS.GearColors.ItemLevelText(iLvlMax, ex.info.level))
    end
    -- CACHE

    if ex.isCacheEntry then
        details:Add("Cached Entry")
        details:Add("Zone", ex.info.zone)
        details:Add("Date", date("%a, %b %d, %Y", ex.info.time))
        details:Add("Time", date("%H:%M:%S", ex.info.time))
        details:Add("Time Ago", ex:FormatTime(time() - ex.info.time))
        if ex.gear and ex.gear.time then
            details:Add("Gear snapshot age", ex:FormatTime(time() - ex.gear.time))
        end
    end
end


--------------------------------------------------------------------------------------------------------
--                                         Update Stat Lists                                          --
--------------------------------------------------------------------------------------------------------

-- Update resistance values against the optional reference player.
local function UpdateResistances(unitStats, compareStats)
    for i = 1, 5 do
        local statToken = (LibGearExam.MagicSchools[i] .. "RESIST")
        if unitStats[statToken] or (ex.isComparing and compareStats[statToken]) then
            local statText = LibGearExam:GetStatValue(
                statToken,
                unitStats,
                ex.isComparing and compareStats,
                ex.info.level,
                cfg.combineAdditiveStats,
                cfg.percentRatings
            )
            resists[i].value:SetText(statText)
        else
            resists[i].value:SetText("")
        end
    end
end

-- Update the visible gear statistics rows for the current scroll offset.
local function UpdateShownItems(self)
    FauxScrollFrame_Update(self, displayList.count, #entries, ITEM_HEIGHT)
    local rowWidth = displayList.count > #entries and 196 or 212
    entries[1]:SetWidth(rowWidth)
    local index = self.offset
    for i = 1, #entries do
        index = (index + 1)
        local entry = entries[i]
        if index <= displayList.count then
            if displayList[index].value then
                entry.left:SetTextColor(1, 1, 1)
                entry.left:SetFormattedText("  %s", displayList[index].name)
                if displayList[index].metric == "gearScore" then
                    entry.right:SetTextColor(ExaminerNS.GearColors.Score(displayList[index].rawValue, ex.info.level))
                elseif displayList[index].metric == "itemLevel" then
                    entry.right:SetTextColor(ExaminerNS.GearColors.ItemLevel(displayList[index].rawValue, ex.info.level))
                else
                    entry.right:SetTextColor(1.0, 1.0, 0.0)
                end
                entry.right:SetText(displayList[index].value)
            elseif displayList[index].name then
                entry.left:SetTextColor(0.5, 0.75, 1.0)
                entry.left:SetFormattedText("%s:", displayList[index].name)
                entry.right:SetText("")
            else
                entry.left:SetText("")
                entry.right:SetText("")
            end

            local row = displayList[index]
            local valueWidth = TextWidth(tostring(row.value or ""))
            local rightWidth = math.min(rowWidth, math.max(rowWidth * 0.2, valueWidth))
            local leftWidth = math.max(0, math.min(rowWidth * 0.8, rowWidth - rightWidth - 6))
            local fullLabel = row.name and (row.value ~= nil and ("  " .. row.name) or (row.name .. ":"))
                or ""
            local label, truncated = FitLabel(fullLabel, leftWidth)
            entry.left:SetWidth(leftWidth)
            entry.left:SetText(label)
            entry.right:SetWidth(rightWidth)
            entry.tip.tip = truncated and not row.link and (row.name .. (row.tip and ("\n\n" .. row.tip) or ""))
                or row.tip
            entry.tip.link = row.link
            if entry.tip.tip or entry.tip.link then
                entry.tip:Show()
            else
                entry.tip:Hide()
            end

            entry:Show()
        else
            entry:Hide()
        end
    end
end

-- Append a formatted statistics row and optional tooltip.
local function AddListEntry(name, value, tip, link, metric, rawValue)
    if name and value == nil and displayList.count > 0 and displayList[displayList.count].name then
        AddListEntry()
    end
    displayList.count = (displayList.count + 1)
    local tbl = displayList[displayList.count] or {}
    displayList[displayList.count] = tbl
    tbl.name = name
    tbl.metric, tbl.rawValue = metric, rawValue
    tbl.value = ExaminerNS.Compat.IsNumber(value) and ExaminerNS.Compat.FormatNumber(value) or value
    tbl.tip = tip
    tbl.link = link
end

-- Build item-level, gear-stat and set-summary rows.
local function BuildStatList()
    local unitStats = ExaminerNS.Gear.CanonicalStats(ex.unitStats)
    local compareStats = ExaminerNS.Gear.CanonicalStats(ex.compareStats)
    displayList.count = 0
    AddListEntry(ExaminerNS.L["Item Levels"])
    local averageMetric = ex.info.iLvlAverage
    if cfg.itemLevelSource == "blizzard" then averageMetric = mod.blizzardItemLevel end
    AddListEntry(ExaminerNS.L["Average Item Level"], mod:GetAverageItemLevel(), nil, nil, "itemLevel", averageMetric)
    if ex.gear and ex.gear.min then
        AddListEntry(
            ExaminerNS.L["Min / Max Item Levels"],
            ExaminerNS.GearColors.ItemLevelText(ex.gear.min, ex.info.level)
                .. " / "
                .. ExaminerNS.GearColors.ItemLevelText(ex.gear.max, ex.info.level)
        )
    end
    if type(ex.gs) == "number" then
        AddListEntry("GearScore", ex.gs, nil, nil, "gearScore", ex.gs)
    end
    if ex.gear then
        if ex.gear.state == "loading" then
            AddListEntry(ExaminerNS.L["Equipment"], ExaminerNS.L["Loading…"])
        elseif ex.gear.state == "unavailable" then
            AddListEntry(ExaminerNS.L["Equipment"], ExaminerNS.L["Not available"])
        end
    end
    local needHeader
    local shown = {}
    local available = {}
    for token in pairs(unitStats) do available[token] = true end
    if ex.isComparing then
        for token in pairs(compareStats) do available[token] = true end
    end
    -- The five resistance icons already display these values and comparisons.
    if not ExaminerNS.Compat.isRetail then
        for index = 1, 5 do shown[LibGearExam.MagicSchools[index] .. "RESIST"] = true end
    end
    local extraCategories = {
        HITRATING = 2, CRITRATING = 2, HASTERATING = 2,
        SPELLCRIT = 3, SPELLHIT = 3, SPELLCRITRATING = 3, SPELLHITRATING = 3,
        SPELLHASTERATING = 3, APFERAL = 4, HOLYRESIST = 5,
    }
    -- BUILD DISPLAY TABLE

    for category, statCat in ipairs(StatEntryOrder) do
        local tokens, included, extra = {}, {}, {}
        for _, token in ipairs(statCat) do
            tokens[#tokens + 1], included[token] = token, true
        end
        for token in pairs(available) do
            local assigned = extraCategories[token]
            if token:match("^ITEM_MOD_ATTACK_POWER_VS_.+_SHORT$") then assigned = 4 end
            if not included[token] and assigned == category then extra[#extra + 1] = token end
        end
        table.sort(extra)
        for _, token in ipairs(extra) do tokens[#tokens + 1] = token end
        needHeader = 1
        for _, statToken in ipairs(tokens) do
            if
                not shown[statToken]
                and (unitStats[statToken] or (ex.isComparing and compareStats[statToken]))
            then
                shown[statToken] = true
                if needHeader then
                    AddListEntry(statCat[0])
                    needHeader = nil
                end
                local value, tip = LibGearExam:GetStatValue(
                    statToken,
                    unitStats,
                    ex.isComparing and compareStats,
                    ex.info.level,
                    cfg.combineAdditiveStats,
                    cfg.percentRatings
                )
                AddListEntry(ExaminerNS.Gear.labels[statToken]
                    or LibGearExam.StatNames[statToken] or statToken, value, tip)
            end
        end
    end
    local ratingTokens = {}
    for token in pairs(available) do
        if not shown[token] and token ~= "SANCTIFIED-SET" and token ~= "DPS" then
            ratingTokens[#ratingTokens + 1] = token
        end
    end
    table.sort(ratingTokens)
    if #ratingTokens > 0 then
        AddListEntry(ExaminerNS.L["Additional Stats"])
    end
    for _, token in ipairs(ratingTokens) do
        local value, tip = LibGearExam:GetStatValue(
            token,
            unitStats,
            ex.isComparing and compareStats,
            ex.info.level,
            cfg.combineAdditiveStats
        )
        AddListEntry(ExaminerNS.Gear.labels[token] or LibGearExam.StatNames[token] or token, value, tip)
    end
    -- ADD SETS

    if next(ex.info.Sets) then
        AddListEntry(ExaminerNS.L["Sets"])
    end
    for setName, setEntry in next, ex.info.Sets do
        AddListEntry(setName, setEntry.count .. "/" .. setEntry.max)
    end
    -- REFRESH DISPLAY

    AddListEntry()
    UpdateResistances(unitStats, compareStats)
    UpdateShownItems(mod.scroll)
end

-- Refresh the statistics list from current gear data.
function mod:BuildShownList()
    BuildStatList()
end


--------------------------------------------------------------------------------------------------------
--                                          Widget Creation                                           --
--------------------------------------------------------------------------------------------------------

-- RESISTANCE BOXES

for i = 1, 5 do
    local t = CreateFrame("Frame", nil, mod.page)
    t:SetSize(32, 29)

    t.texture = t:CreateTexture(nil, "BACKGROUND")
    t.texture:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-ResistanceIcons")
    local normHeight, offset = 0.11328125, 0.00
    t.texture:SetTexCoord(offset, 1 - offset, (i - 1 + offset) * normHeight, (i - offset) * normHeight)
    t.texture:SetAllPoints()

    t.value = ExaminerNS.Fonts.Create(t, nil, "ARTWORK", "GameFontNormal")
    t.value:SetFont(GameFontNormal:GetFont(), 12, "OUTLINE")
    t.value:SetPoint("BOTTOM", 1, 3)
    t.value:SetTextColor(1, 1, 0)

    if i == 1 then
        t:SetPoint("TOPLEFT", 36, -9)
    else
        t:SetPoint("LEFT", resists[i - 1], "RIGHT")
    end

    resists[i] = t
    t:SetShown(not ExaminerNS.Compat.isRetail)
end

-- Show the full stat description or linked item tooltip.
local StatEntry_OnEnter = function(self, motion)
    if self.tip or self.link then
        gtt:SetOwner(self, "ANCHOR_RIGHT")
        if self.link then
            gtt:SetHyperlink(self.link)
            if self.tip then
                gtt:AddLine(self.tip, 0.8, 0.8, 0.8, true)
            end
        else
            gtt:SetText(self.tip)
        end
        gtt:Show()
    end
end
-- Create a statistics row that can be reused as the content viewport grows.
local function CreateStatRow(i)
    local t = CreateFrame("Frame", nil, mod.page)
    t:SetSize(200, ITEM_HEIGHT)
    t.id = i

    if i == 1 then
        t:SetPoint("TOPLEFT", 10, -TOP_INSET)
    else
        t:SetPoint("TOPLEFT", entries[i - 1], "BOTTOMLEFT")
        t:SetPoint("TOPRIGHT", entries[i - 1], "BOTTOMRIGHT")
    end

    t.left = ExaminerNS.Fonts.Create(t, nil, "ARTWORK", "GameFontHighlightSmall")
    t.left.examinerOwnTextColor = true -- UpdateShownItems colors headings and stat labels as rows are reused.
    t.left:SetPoint("LEFT")
    t.left:SetJustifyH("LEFT")
    t.left:SetWordWrap(false)
    t.left:SetMaxLines(1)

    t.right = ExaminerNS.Fonts.Create(t, nil, "ARTWORK", "GameFontHighlightSmall")
    t.right:SetPoint("RIGHT")
    t.right:SetWordWrap(false)
    t.right:SetMaxLines(1)
    t.right:SetTextColor(1, 1, 0)
    t.right:SetJustifyH("RIGHT")

    t.tip = CreateFrame("Frame", nil, t)
    t.tip:SetAllPoints(t)
    t.tip:Hide()
    t.tip:SetScript("OnEnter", StatEntry_OnEnter)
    t.tip:SetScript("OnLeave", ex.HideGTT)
    t.tip:EnableMouse(true)

    entries[i] = t
end
for i = 1, ROW_COUNT do CreateStatRow(i) end

-- SCROLL

mod.scroll =
    CreateFrame("ScrollFrame", "Examiner" .. mod.token .. "Scroll", mod.page, "FauxScrollFrameTemplate")
mod.scroll:SetPoint("TOPLEFT", entries[1])
mod.scroll:SetPoint("BOTTOMRIGHT", entries[#entries], -3, -1)
local scrollbar = mod.scroll.ScrollBar or _G[mod.scroll:GetName() .. "ScrollBar"]
local up = scrollbar.ScrollUpButton or _G[scrollbar:GetName() .. "ScrollUpButton"]
local down = scrollbar.ScrollDownButton or _G[scrollbar:GetName() .. "ScrollDownButton"]
-- Include the full native arrow heights inside the stats viewport.
scrollbar:ClearAllPoints()
scrollbar:SetPoint("TOPLEFT", mod.scroll, "TOPRIGHT", 6, -(up and up:GetHeight() or 16))
scrollbar:SetPoint("BOTTOMLEFT", mod.scroll, "BOTTOMRIGHT", 6, down and down:GetHeight() or 16)
-- Update visible rows for the new scroll position.
mod.scroll:SetScript("OnVerticalScroll", function(self, offset)
    FauxScrollFrame_OnVerticalScroll(self, offset, ITEM_HEIGHT, UpdateShownItems)
end)

local spareRows = {}
-- Add real statistics rows when icon navigation releases the old footer area.
function mod:OnLayoutChanged()
    local count = math.floor((self.page:GetHeight() - TOP_INSET - 12) / ITEM_HEIGHT)
    for index = #entries + 1, count do
        if spareRows[index] then entries[index] = spareRows[index] else CreateStatRow(index) end
    end
    for index = #entries, count + 1, -1 do
        entries[index]:Hide()
        entries[index].tip:Hide()
        spareRows[index], entries[index] = entries[index], nil
    end
    self.scroll:ClearAllPoints()
    self.scroll:SetPoint("TOPLEFT", entries[1])
    self.scroll:SetPoint("BOTTOMRIGHT", entries[#entries], -3, -1)
    displayList.count = displayList.count or 0
    self.scroll.offset = math.max(0, math.min(self.scroll.offset or 0, displayList.count - count))
    UpdateShownItems(self.scroll)
end
