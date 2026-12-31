--------------------------------------------------------------------------------------------------------
--
-- Modules/cache.lua
-- Filters, sorts and opens saved players in the Cached Players menu.
--
----------------------


--------------------------------------------------------------------------------------------------------
--                                            Module Setup                                            --
--------------------------------------------------------------------------------------------------------

local addonName, ExaminerNS = ...
if ExaminerNS.blocked then
    return
end
local ex = Examiner
local C = ExaminerNS.Compat
local GetQuestDifficultyColor = C.GetQuestDifficultyColor
local cfg, cache

-- MODULE

local mod = ex:CreateModule("Cache", ExaminerNS.L["Cached Players"])
mod.help = ExaminerNS.L["Shows saved players with their gear and cached details."]
mod:CreatePage(false, ExaminerNS.L["Cached Players"])

-- VARIABLES

local cacheSortMethods = { "name", "time", "realm", "level", "guild", "class" }
local NUM_BUTTONS = 10
local BUTTON_HEIGHT = (240 / NUM_BUTTONS)
local activeCacheList = {}
local buttons = {}
local UpdateShownItems
local ToggleSearch
local searchLabels = { name = "Search by name", guild = "Search by guild" }
mod.searchText = ""
mod.menuAppearance = {fillColor={0, 0, 0, 1}, padding=13}

-- EXPOSE THESE TABLES

mod.cacheSortMethods = cacheSortMethods
mod.activeCacheList = activeCacheList

-- FILTERING

local levelPattern = "%s(%d*)(%-)(%d*)%s"
local numberPattern = "%s%d+%s"
local listPattern = "([^%s]+):([^%s]+)"
local filterList = {}

-- CUSTOM COLORS

local CLASS_COLORS = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS

-- RaceCoords. For females, add 0.5 to "top" and "bottom".
-- http://i.imgur.com/VR5Xy.png -- Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Races
local RACE_COORD = {
    Human = { left = 0 / 8, right = 1 / 8, top = 0 / 4, bottom = 1 / 4 },
    Dwarf = { left = 1 / 8, right = 2 / 8, top = 0 / 4, bottom = 1 / 4 },
    Gnome = { left = 2 / 8, right = 3 / 8, top = 0 / 4, bottom = 1 / 4 },
    NightElf = { left = 3 / 8, right = 4 / 8, top = 0 / 4, bottom = 1 / 4 },
    Draenei = { left = 4 / 8, right = 5 / 8, top = 0 / 4, bottom = 1 / 4 },
    Worgen = { left = 5 / 8, right = 6 / 8, top = 0 / 4, bottom = 1 / 4 },

    Tauren = { left = 0 / 8, right = 1 / 8, top = 1 / 4, bottom = 2 / 4 },
    Scourge = { left = 1 / 8, right = 2 / 8, top = 1 / 4, bottom = 2 / 4 },
    Troll = { left = 2 / 8, right = 3 / 8, top = 1 / 4, bottom = 2 / 4 },
    Orc = { left = 3 / 8, right = 4 / 8, top = 1 / 4, bottom = 2 / 4 },
    BloodElf = { left = 4 / 8, right = 5 / 8, top = 1 / 4, bottom = 2 / 4 },
    Goblin = { left = 5 / 8, right = 6 / 8, top = 1 / 4, bottom = 2 / 4 },

    Pandaren = { left = 6 / 8, right = 7 / 8, top = 0 / 4, bottom = 1 / 4 }, -- This uses the alliance images; the horde ones are just mirrored.
}

-- Save the entered filter and rebuild the cached-player list.
local function SetLevelFilter(text)
    local low, high = text:match("^%s*(%d+)%s*%-%s*(%d+)%s*$")
    low, high = tonumber(low or text:match("^%s*(%d+)%s*$")), tonumber(high)
    if low and low > 0 then
        cfg.cacheLevelMin, cfg.cacheLevelMax = math.min(low, high or low), math.max(low, high or low)
    elseif text:match("^%s*$") then
        cfg.cacheLevelMin, cfg.cacheLevelMax = nil, nil
    end
    mod:BuildCacheList()
end

local function ClearFilters()
    cfg.cacheFilter, cfg.cacheShowAlts = "", false
    cfg.cacheClass, cfg.cacheLevelMin, cfg.cacheLevelMax = nil, nil, nil
    ToggleSearch(false)
end

-- Refresh this view when its controls become visible.
mod.page:SetScript("OnShow", function(self)
    if #activeCacheList == 0 then
        mod:BuildCacheList()
    end
end)

-- HOOK: Slash Command "clearcache"
local oldClearCacheFunc = ex.slashCommands.clearcache
-- Delete cached players and refresh the browser.
ex.slashCommands.clearcache = function(cmd)
    oldClearCacheFunc(cmd)
    if mod:IsEnabled() then
        mod:BuildCacheList()
    else
        wipe(activeCacheList)
    end
end

-- Stop pending cached-player work when inspection closes.
function mod:OnInspectHidden()
    wipe(activeCacheList)
    self.selectedEntry = nil
end


--------------------------------------------------------------------------------------------------------
--                                           Module Scripts                                           --
--------------------------------------------------------------------------------------------------------

-- Initialize cached-player controls and saved preferences.
function mod:OnInitialize()
    cfg = ex.cfg
    cache = ex.cache
    self:UpdateSearchArt()
    -- DEFAULTS

    local validSort
    for _, method in ipairs(cacheSortMethods) do
        if cfg.cacheSort == method then validSort = true; break end
    end
    if not validSort then cfg.cacheSort = "name" end
    cfg.cacheFilter = type(cfg.cacheFilter) == "string" and cfg.cacheFilter or ""
end

-- Handle cached-player navigation and its modifier shortcuts.
function mod:OnButtonClick(frame, button)

    if button == "LeftButton" then
        if IsShiftKeyDown() then
            ToggleSearch(true, "name")
        end

    elseif IsShiftKeyDown() then
        ClearFilters()
    end
end

-- Save available cached-player details into the player snapshot.
function mod:OnCache(entry)
    if self:IsShown() then
        self:BuildCacheList()
    else
        wipe(activeCacheList)
    end
end


--------------------------------------------------------------------------------------------------------
--                                       Delete Cache Functions                                       --
--------------------------------------------------------------------------------------------------------

-- Count stored entries in a table.
local function GetTableEntries(t)
    local count = 0
    for _ in next, t do
        count = (count + 1)
    end
    return count
end

-- Delete every saved player after confirmation.
local function DeleteAllCache()
    wipe(cache)
    mod:BuildCacheList()
end

-- Freeze the selection while confirmation is open, including during background updates.
local function ConfirmFilteredDeletion(shown)
    local visible, selected = {}, {}
    for _, key in ipairs(activeCacheList) do visible[key] = true end
    for key in pairs(cache) do
        if (visible[key] == true) == shown then selected[#selected + 1] = key end
    end
    local prompt = shown and "Delete %d shown entries?" or "Delete %d hidden entries?"
    AzDialog:Show(ExaminerNS.F(prompt, #selected), nil, function()
        for _, key in ipairs(selected) do cache[key] = nil end
        mod:BuildCacheList()
    end)
end


--------------------------------------------------------------------------------------------------------
--                                                Menu                                                --
--------------------------------------------------------------------------------------------------------

-- Build the cached-player context menu.
local function OptionsMenuInit(parent, list)
    if mod:IsShown() then
        mod:BuildCacheList()
    end
    local tbl = list[#list + 1]
    tbl.text = ExaminerNS.L["Search"]
    tbl.header = 1
    for _, field in ipairs({ "name", "guild" }) do
        tbl = list[#list + 1]
        tbl.text = ExaminerNS.L[searchLabels[field]]
        tbl.searchField = field
        tbl.checked = mod.searchField == field and mod.searchText:find("%S") ~= nil
    end
    tbl = list[#list + 1]
    tbl.header = 1
    tbl = list[#list + 1]
    tbl.text = ExaminerNS.L["Filter"]
    tbl.header = 1
    tbl = list[#list + 1]
    local className = (LOCALIZED_CLASS_NAMES_MALE or {})[cfg.cacheClass]
    tbl.text = ExaminerNS.L["Class"] .. (className and (": " .. className) or "…")
    tbl.value = 11
    tbl.checked = cfg.cacheClass ~= nil
    tbl = list[#list + 1]
    tbl.text = ExaminerNS.L["Level range"] .. (cfg.cacheLevelMin and (": " .. cfg.cacheLevelMin .. "–" .. cfg.cacheLevelMax) or "…")
    tbl.value = 12
    tbl.checked = cfg.cacheLevelMin ~= nil
    tbl = list[#list + 1]
    tbl.text = ExaminerNS.L["Show Alts"]
    tbl.value = 10
    tbl.checked = cfg.cacheShowAlts
    tbl = list[#list + 1]
    tbl.text = ExaminerNS.L["Clear filters"]
    tbl.value = 13
    -- SORT

    tbl = list[#list + 1]
    tbl.header = 1
    tbl = list[#list + 1]
    tbl.text = ExaminerNS.L["Sort Method"]
    tbl.header = 1
    for _, method in ipairs(cacheSortMethods) do
        local tbl = list[#list + 1]
        tbl.text = ExaminerNS.L[method == "time" and "Last saved" or method]
        tbl.value = method
        tbl.checked = (cfg.cacheSort == method)
    end
    -- CACHE

    tbl = list[#list + 1]
    tbl.header = 1
    tbl = list[#list + 1]
    tbl.text = ExaminerNS.L["Cache"]
    tbl.header = 1
    tbl = list[#list + 1]
    tbl.text = ExaminerNS.L["Delete All Entries"]
    tbl.value = 2
    if #activeCacheList ~= GetTableEntries(cache) then
        tbl = list[#list + 1]
        tbl.text = ExaminerNS.L["Delete Shown Entries"]
        tbl.value = 3
        tbl = list[#list + 1]
        tbl.text = ExaminerNS.L["Delete Hidden Entries"]
        tbl.value = 4
    end
end

local function ClassMenu(parent, list)
    local item = list[1]
    item.text, item.value = ExaminerNS.L["All classes"], false
    item.checked = not cfg.cacheClass
    local tokens = {}
    for token in pairs(LOCALIZED_CLASS_NAMES_MALE or {}) do tokens[#tokens + 1] = token end
    table.sort(tokens, function(a, b) return LOCALIZED_CLASS_NAMES_MALE[a] < LOCALIZED_CLASS_NAMES_MALE[b] end)
    for _, token in ipairs(tokens) do
        item = list[#list + 1]
        item.text, item.value = LOCALIZED_CLASS_NAMES_MALE[token], token
        item.checked = cfg.cacheClass == token
    end
end

local function SelectClass(_, entry)
    cfg.cacheClass = entry.value or nil
    mod:BuildCacheList()
end

-- Apply the selected cached-player menu action.
local function OptionsMenuSelect(parent, entry)
    if entry.searchField then
        ToggleSearch(not mod.searchBox:IsShown() or mod.searchField ~= entry.searchField, entry.searchField)
        return
    end
    -- SORT

    if type(entry.value) == "string" then
        cfg.cacheSort = entry.value
    -- CACHE FILTER

    elseif entry.value == 11 then
        C_Timer.After(0, function()
            if not mod:IsShown() then return end
            local anchor = mod.classMenuAnchor
            AzDropDown:ToggleMenu(anchor, "TOPLEFT", "BOTTOMLEFT", mod.menuAppearance)
        end)
    elseif entry.value == 12 then
        local current = cfg.cacheLevelMin and (cfg.cacheLevelMin .. "-" .. cfg.cacheLevelMax) or ""
        AzDialog:Show(ExaminerNS.L["Level or range (e.g. 50-60)\nLeave blank for all levels."], current, SetLevelFilter)
    elseif entry.value == 13 then
        ClearFilters()
    elseif entry.value == 10 then
        cfg.cacheShowAlts = not cfg.cacheShowAlts
    -- DELETE CACHE

    elseif entry.value == 2 then
        AzDialog:Show(ExaminerNS.F("Delete %d cached entries?", GetTableEntries(cache)), nil, DeleteAllCache)
    elseif entry.value == 3 or entry.value == 4 then
        ConfirmFilteredDeletion(entry.value == 3)
    end
    -- REBUILD CACHE LIST

    mod:BuildCacheList()
end


--------------------------------------------------------------------------------------------------------
--                                        Cache Code Functions                                        --
--------------------------------------------------------------------------------------------------------

-- Load the selected cached player or handle its shortcuts.
local function CacheEntry_OnClick(self, button)
    if button == "LeftButton" then
        local editBox = ChatEdit_GetActiveWindow()
        if editBox and (IsModifiedClick("CHATLINK")) and (editBox:IsVisible()) then
            local entry = cache[self.entryName]
            ExaminerNS.Compat.InsertChatText(editBox,
                format(
                    "%s, %d %s%s",
                    self.entryName,
                    entry.level,
                    entry.class,
                    (entry.guild and ExaminerNS.L[" of "] .. "<" .. entry.guild .. ">" or "")
                )
            )
        else
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) -- "igMainMenuOptionCheckBoxOn"
            local entryName = self.entryName
            if ex:LoadPlayerFromCache(entryName) then
                mod.selectedEntry = entryName
                UpdateShownItems(mod.scroll)
            end
        end
    elseif (button == "RightButton") and (IsShiftKeyDown()) then
        cache[self.entryName] = nil
        mod:BuildCacheList()
    end
end

-- Show the saved player summary and available actions.
local function CacheEntry_OnEnter(self, motion)
    local entry = cache[self.entryName]
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    -- INIT TEXT & COLORS

    local color = CLASS_COLORS[entry.classFixed] or { r = 1, g = 1, b = 1 }
    local classText = ("|cff%.2x%.2x%.2x%s|r"):format(
        color.r * 255,
        color.g * 255,
        color.b * 255,
        entry.class
    )
    color = GetQuestDifficultyColor(entry.level ~= -1 and entry.level or 500)
    local level = ("|cff%.2x%.2x%.2x%s|r"):format(
        color.r * 255,
        color.g * 255,
        color.b * 255,
        entry.level ~= -1 and entry.level or "??"
    )
    -- ADD LINES & SHOW

    GameTooltip:AddLine(entry.pvpName .. (entry.realm and " - " .. entry.realm or ""), 0.5, 0.75, 1.0)
    if entry.guild then
        GameTooltip:AddLine("<" .. entry.guild .. "> |cffc0c0c0" .. (entry.guildRank or ""), 0.0, 0.5, 0.8)
    end
    GameTooltip:AddLine(level .. "  " .. entry.race .. " " .. classText, 1, 1, 1)
    GameTooltip:AddLine(entry.zone, 1, 1, 1)
    GameTooltip:AddLine(ex:FormatTime(time() - entry.time) .. ExaminerNS.L[" ago"])
    GameTooltip:AddLine(date("%a, %b %d, %Y - %H:%M:%S", entry.time))
    GameTooltip:AddLine(ExaminerNS.L["<Shift + Right-Click to Delete>"], 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

-- Compare cached players using the selected sort method.
local function CacheListSortFunc(a, b)
    local aValue = cache[a][cfg.cacheSort]
    local bValue = cache[b][cfg.cacheSort]
    if aValue == bValue then
        local aName, bName = cache[a].name, cache[b].name
        if aName == bName then return a < b end
        return aName < bName
    elseif not aValue or not bValue then
        return aValue and true
    elseif type(aValue) ~= type(bValue) then
        return tostring(aValue) < tostring(bValue)
    elseif type(aValue) == "number" then
        return aValue > bValue
    else
        return aValue < bValue
    end
end

-- Update the visible cached-player rows for the current scroll offset.
UpdateShownItems = function(self)
    buttons[1]:SetWidth(#activeCacheList > #buttons and 200 or 216)
    FauxScrollFrame_Update(self, #activeCacheList, #buttons, BUTTON_HEIGHT)
    local gttOwner = GameTooltip:GetOwner()
    local index = self.offset
    for i = 1, #buttons do
        index = (index + 1)
        local button = buttons[i]
        if activeCacheList[index] then
            local entryName = activeCacheList[index]
            local entry = cache[entryName]
            local color = CLASS_COLORS[entry.classFixed] or { r = 1, g = 1, b = 1 }

            button.entryName = entryName
            button.selection:SetShown(entryName == mod.selectedEntry)
            button.name:SetFormattedText(
                "|cffffffff%s|r %s",
                (entry.level ~= -1 and entry.level or "??"),
                entry.name
            )
            button.name:SetTextColor(color.r, color.g, color.b)

            local valueText
            if cfg.cacheSort == "name" then
                valueText = ""
            elseif cfg.cacheSort == "time" then
                valueText = ex:FormatTime(time() - entry.time, true)
            else
                valueText = entry[cfg.cacheSort]
            end
            button.value:SetText(valueText)

            local coords = RACE_COORD[entry.raceFixed] or RACE_COORD.Human -- Default to Human to avoid error in case of new race in the future
            local iconOffset = (entry.sex == 3 and 0.5 or 0)
            button.race:SetTexCoord(
                coords.left + 0.01,
                coords.right - 0.006,
                coords.top + iconOffset + 0.014,
                coords.bottom + iconOffset - 0.013
            )

            -- UPDATE TOOLTIP

            if button == gttOwner then
                CacheEntry_OnEnter(button)
            end

            button:Show()
        else
            button:Hide()
        end
    end
end

-- Check name, level and field filters for a cached player.
local function IncludeFilteredEntry(entry, filter, lvlMin, lvlHyphen, lvlMax)
    if not ExaminerNS.Cache.Valid(entry) then
        return false
    end
    local include = true
    -- SHOW ALTS

    include = include and (not cfg.cacheShowAlts or cfg.cacheShowAlts and entry.isSelf)
    -- LIST PATTERN

    for type, string in next, filterList do
        include = include
            and entry[type]
            and (tostring(entry[type]):lower():gsub(" ", ""):find(string, 1, true))
    end
    -- LEVEL MATCH

    if lvlMin and lvlMax then
        include = include and (entry.level >= lvlMin and entry.level <= lvlMax)
    elseif lvlHyphen == "-" then
        include = include and (lvlMin and entry.level >= lvlMin or lvlMax and entry.level <= lvlMax)
    elseif lvlMin then
        include = include and (entry.level == lvlMin)
    end
    -- NAME MATCH & RETURN

    return include and (entry.name:lower():find(filter, 1, true))
end

-- Filter and sort saved players before refreshing visible rows.
function mod:BuildCacheList()
    -- We're padding the filter with spaces to fix some pattern matching
    local filter = (" " .. cfg.cacheFilter .. " ")
    -- FILTER LIST

    for type, string in filter:gmatch(listPattern) do
        filterList[type] = string:lower()
    end
    -- FILTER LEVEL

    local lvlMin, lvlHyphen, lvlMax = filter:match(levelPattern)
    if not lvlMin then
        lvlMin = filter:match(numberPattern)
    end
    lvlMin, lvlMax = tonumber(lvlMin), tonumber(lvlMax)
    -- FILTER FIN

    filter = filter:gsub(levelPattern, ""):gsub(numberPattern, ""):gsub(listPattern, ""):trim():lower()
    local notFiltered = (
        filter == ""
        and not cfg.cacheShowAlts
        and not lvlMin
        and not lvlMax
        and not next(filterList)
    )
    -- CREATE DISPLAY TABLE

    wipe(activeCacheList)
    local search = self.searchText:match("^%s*(.-)%s*$"):lower()
    local searchField = self.searchField or "name"
    for entryName, entry in next, cache do
        local candidate = C.IsTable(entry) and C.Text(entry[searchField], "") or ""
        local matchesSearch = search == "" or candidate:lower():find(search, 1, true)
        local level = C.IsTable(entry) and C.Number(entry.level)
        local matchesLevel = not cfg.cacheLevelMin or level and level >= cfg.cacheLevelMin and level <= cfg.cacheLevelMax
        local matchesClass = not cfg.cacheClass or C.IsTable(entry) and entry.classFixed == cfg.cacheClass
        if ExaminerNS.Cache.Valid(entry) and matchesSearch and matchesLevel and matchesClass
            and (notFiltered or IncludeFilteredEntry(entry, filter, lvlMin, lvlHyphen, lvlMax)) then
            activeCacheList[#activeCacheList + 1] = entryName
        end
    end
    -- SORT

    sort(activeCacheList, CacheListSortFunc)

    self.page.header:SetFormattedText(
        ExaminerNS.L["Cached Players (%d)%s"],
        #activeCacheList,
        (notFiltered and not cfg.cacheClass and not cfg.cacheLevelMin and search == "" and "" or " |cffffff00*")
    )
    -- Keep translated titles beside the search icon within the page bounds.
    local header = self.page.header
    local face, _, flags = header:GetFont()
    for size = 16, 10, -1 do
        header:SetFont(face, size, flags)
        if header:GetStringWidth() <= self.page:GetWidth() - 42 then break end
    end
    UpdateShownItems(self.scroll)
    wipe(filterList)
end

--------------------------------------------------------------------------------------------------------
--                                            Name Search                                             --
--------------------------------------------------------------------------------------------------------

local searchButton = CreateFrame("Button", nil, mod.page)
mod.searchButton = searchButton
searchButton:SetSize(20, 20)
local searchIcon = CreateFrame("Frame", nil, searchButton)
local searchCircle = searchButton:CreateTexture(nil, "BACKGROUND")
searchCircle:SetAllPoints(searchButton)
searchCircle:SetTexture("Interface\\AddOns\\" .. addonName .. "\\Textures\\SearchCircle")
searchCircle:SetTexCoord(0, 48 / 64, 0, 48 / 64)
mod.searchIcon, mod.searchCircle = searchIcon, searchCircle
mod.classMenuAnchor = CreateFrame("Frame", nil, searchButton)
mod.classMenuAnchor:SetAllPoints(searchButton)
mod.classMenuAnchor.initFunc, mod.classMenuAnchor.selectValueFunc = ClassMenu, SelectClass
searchButton.initFunc, searchButton.selectValueFunc = OptionsMenuInit, OptionsMenuSelect
-- A small funnel stays legible at the header's icon size.
for index, width in ipairs({12, 10, 8, 6, 4, 3, 3, 3}) do
    local strip = searchIcon:CreateTexture(nil, "ARTWORK")
    strip:SetColorTexture(0.9, 0.9, 0.9, 1)
    strip:SetSize(width, 1)
    strip:SetPoint("CENTER", searchIcon, "CENTER", 0, 4.5 - index)
end

-- Keep the selected circled search motif consistent across window styles.
function mod:UpdateSearchArt()
    searchButton:ClearAllPoints()
    searchButton:SetPoint("TOPLEFT", 11, -12)
    searchCircle:Show()
    searchIcon:ClearAllPoints()
    searchIcon:SetPoint("CENTER", searchButton, "CENTER", 0, 0)
    searchIcon:SetSize(10.8, 10.8)
end

-- Refresh immediately when switching the window style without a reload.
function mod:OnConfigChanged(setting)
    if setting == "style" then self:UpdateSearchArt() end
end

mod:UpdateSearchArt()
local searchBox = CreateFrame("EditBox", nil, mod.page, "InputBoxTemplate")
mod.searchBox = searchBox
-- The native input border extends 5 px left; leave 12 px clear of the circle.
searchBox:SetPoint("TOPLEFT", 48, -10)
searchBox:SetPoint("TOPRIGHT", -32, -10)
searchBox:SetHeight(22)
searchBox:SetAutoFocus(false)
searchBox:SetFontObject("ChatFontNormal")
searchBox:SetMaxLetters(80)
ExaminerNS.Fonts.Apply(searchBox)
local searchHint = ExaminerNS.Fonts.Create(searchBox, nil, "ARTWORK", "GameFontDisableSmall")
searchHint:SetPoint("LEFT", 5, 0)
searchHint:SetPoint("RIGHT", -5, 0)
searchHint:SetJustifyH("LEFT")
searchHint:SetMaxLines(1)
searchBox:Hide()
local searchClose = CreateFrame("Button", nil, mod.page, "UIPanelCloseButton")
mod.searchClose = searchClose
searchClose:SetSize(20, 20)
searchClose:SetPoint("LEFT", searchBox, "RIGHT", 2, 0)
searchClose:SetScript("OnClick", function() ToggleSearch(false) end)
searchClose:Hide()
mod.page.header:ClearAllPoints()
mod.page.header:SetPoint("TOPLEFT", 34, -14)
mod.page.header:SetPoint("TOPRIGHT", -8, -14)
mod.page.header:SetMaxLines(1)

-- Switch fields in the same input without carrying the previous field's query.
ToggleSearch = function(show, field)
    if not show or field ~= mod.searchField then
        mod.searchField = show and field or nil
        mod.searchText = ""
        searchBox:SetText("")
        if cfg then mod:BuildCacheList() end
    end
    searchBox:SetShown(show)
    searchClose:SetShown(show)
    mod.page.header:SetShown(not show)
    if show then
        searchHint:SetText(ExaminerNS.L[searchLabels[field]])
        searchHint:SetShown(mod.searchText == "")
        searchBox:SetFocus()
    else
        searchBox:ClearFocus()
    end
end
searchButton:SetScript("OnClick", function(self)
    AzDropDown:ToggleMenu(self, "TOPLEFT", "BOTTOMLEFT", mod.menuAppearance)
end)
searchButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(ExaminerNS.L["Cached Players options"], 1, 0.82, 0)
    GameTooltip:Show()
end)
searchButton:SetScript("OnLeave", ex.HideGTT)
searchBox:SetScript("OnTextChanged", function(self)
    mod.searchText = self:GetText() or ""
    searchHint:SetShown(mod.searchText == "")
    if cfg then
        FauxScrollFrame_OnVerticalScroll(mod.scroll, 0, BUTTON_HEIGHT, function() end)
        mod:BuildCacheList()
    end
end)
searchBox:SetScript("OnEscapePressed", function() ToggleSearch(false) end)
searchBox:SetScript("OnEnterPressed", function(self)
    if mod.searchText:find("%S") then self:ClearFocus() else ToggleSearch(false) end
end)
mod.page:HookScript("OnHide", function() searchBox:ClearFocus() end)


--------------------------------------------------------------------------------------------------------
--                                        Cache Frame Creation                                        --
--------------------------------------------------------------------------------------------------------

-- CACHE ENTRIES

for i = 1, NUM_BUTTONS do
    local btn = CreateFrame("Button", nil, mod.page)
    btn:SetSize(200, BUTTON_HEIGHT)
    btn:RegisterForClicks("LeftButtonDown", "RightButtonDown")
    btn:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    btn.selection = btn:CreateTexture(nil, "BACKGROUND")
    btn.selection:SetAllPoints(btn)
    btn.selection:SetColorTexture(1, 0.82, 0, 0.18)
    btn.selection:Hide()
    btn.id = i

    if i == 1 then
        btn:SetPoint("TOPLEFT", 8, -40)
    else
        btn:SetPoint("TOPLEFT", buttons[i - 1], "BOTTOMLEFT")
        btn:SetPoint("TOPRIGHT", buttons[i - 1], "BOTTOMRIGHT")
    end

    btn:SetScript("OnClick", CacheEntry_OnClick)
    btn:SetScript("OnEnter", CacheEntry_OnEnter)
    btn:SetScript("OnLeave", ex.HideGTT)

    btn.race = btn:CreateTexture(nil, "ARTWORK")
    btn.race:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Races")
    btn.race:SetPoint("LEFT", 3, 0)
    btn.race:SetSize(BUTTON_HEIGHT - 2, BUTTON_HEIGHT - 2)

    btn.name = ExaminerNS.Fonts.Create(btn, nil, "ARTWORK", "GameFontHighlight")
    btn.name:SetPoint("LEFT", btn.race, "RIGHT", 3, 0)
    btn.name:SetJustifyH("LEFT")

    btn.value = ExaminerNS.Fonts.Create(btn, nil, "ARTWORK", "GameFontHighlightExtraSmall")
    btn.value:SetPoint("LEFT", btn.name, "RIGHT", 2, 0)
    btn.value:SetPoint("RIGHT", -2)
    btn.value:SetJustifyH("RIGHT")

    buttons[i] = btn
end

-- CACHE SCROLL

mod.scroll =
    CreateFrame("ScrollFrame", "Examiner" .. mod.token .. "Scroll", mod.page, "FauxScrollFrameTemplate")
mod.scroll:SetPoint("TOPLEFT", buttons[1])
mod.scroll:SetPoint("BOTTOMRIGHT", buttons[#buttons], -3, -1)
-- Update visible rows for the new scroll position.
mod.scroll:SetScript("OnVerticalScroll", function(self, offset)
    FauxScrollFrame_OnVerticalScroll(self, offset, BUTTON_HEIGHT, UpdateShownItems)
end)

-- Let cached-player rows use the footer area reclaimed by either icon menu.
function mod:OnLayoutChanged(extra)
    BUTTON_HEIGHT = (240 + extra) / NUM_BUTTONS
    for _, button in ipairs(buttons) do button:SetHeight(BUTTON_HEIGHT) end
    UpdateShownItems(self.scroll)
end
