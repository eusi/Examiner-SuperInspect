--------------------------------------------------------------------------------------------------------
--
-- Services/InspectionNotice.lua
-- Explains unavailable inspection data without replacing readable module contents.
--
----------------------

local _, ns = ...
if ns.blocked then return end
local ex, C = ns.ex, ns.Compat
local N = {}
ns.InspectionNotice = N
local supported = {Stats=true, Equipment=true, Talents=true, PvP=true, Guild=true,
    Glyphs=true, Professions=true, Achievements=true, Runes=true}
local scrim = CreateFrame("Frame", nil, ex)
scrim:SetAllPoints(ex.model)
scrim:SetFrameLevel(ex:GetFrameLevel() + 59)
local shade = scrim:CreateTexture(nil, "BACKGROUND")
shade:SetAllPoints(scrim)
shade:SetColorTexture(0, 0, 0, 0.65)
scrim:Hide()
local frame = CreateFrame("Frame", nil, ex)
frame:Hide()
frame:SetFrameLevel(ex:GetFrameLevel() + 60)
frame:HookScript("OnHide", function() scrim:Hide() end)
N.frame, N.scrim = frame, scrim
local icon = frame:CreateTexture(nil, "ARTWORK")
icon:SetTexture(ns.assetPath .. "Textures\\InspectionUnavailable.tga")
local text = ns.Fonts.Create(frame, nil, "OVERLAY", "GameFontHighlight")
text:SetPoint("TOP", icon, "BOTTOM", 0, -12)
text:SetJustifyH("CENTER")
text:SetWordWrap(true)
local cacheButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
cacheButton:SetPoint("TOP", text, "BOTTOM", 0, -12)
cacheButton:SetHeight(26)
cacheButton:SetText(ns.L["Show cached data"])
local cacheLabel = cacheButton:GetFontString()
ns.Fonts.Apply(cacheLabel)
cacheLabel:SetWordWrap(true)
ns.Appearance.RegisterButton(cacheButton)
local badgeFrame = CreateFrame("Frame", nil, ex)
badgeFrame:SetAllPoints(ex)
badgeFrame:SetFrameLevel(ex:GetFrameLevel() + 60)
local badge = ns.Fonts.Create(badgeFrame, nil, "OVERLAY", "GameFontHighlightSmall")
badge:SetTextColor(1, 0.82, 0)
badge:SetWordWrap(false)
badge:Hide()

-- Offer only a matching snapshot while the live core request is unresolved.
function N.CacheEntry()
    local inspector = ns.Inspector
    local session = inspector.active
    if not session or session.cached or session.serverReady or session.cachePreview
        or not inspector:Valid(session) then return end
    local key = ex:GetEntryName()
    local entry = ex.cache[key]
    if ns.Cache.Valid(entry) and (not entry.clientKey or entry.clientKey == "legacy"
        or entry.clientKey == C.clientKey) then return entry, key end
end

function N.ShowCache()
    local entry, key = N.CacheEntry()
    if not entry then return end
    local session = ns.Inspector.active
    local liveInfo = ns.Cache.Copy(ex.info)
    if not ns.Cache.Load(ex, key, true) then return end
    session.cachePreview = {info=liveInfo}
    session.done = false
    session.started = GetTime()
    session.immediateRequest = true
    ns.Inspector.frame:Show()
    local selected = ex.cfg.activePage and ex.modules[ex.cfg.activePage]
    if not selected or not selected.hasData then
        for _, module in ipairs(ex.modules) do
            if supported[module.token] and module.page and module.hasData and module:IsEnabled() then
                ex:ShowModulePage(module.index)
                break
            end
        end
    end
    frame:Hide()
end
cacheButton:SetScript("OnClick", N.ShowCache)

-- Retire preview modules before applying the first matching live reply.
function N.RestoreLive(session)
    local preview = session.cachePreview
    if not preview then return end
    session.cachePreview = nil
    ex:SendModuleEvent("OnClearInspect")
    wipe(ex.info)
    for key, value in pairs(preview.info) do ex.info[key] = value end
    ex.isCacheEntry = nil
    if ns.CachedModel then ns.CachedModel.Clear() end
    badge:Hide()
    ex:UpdateObjects()
end

local function EmptyModule(module)
    if not module or not supported[module.token] or not module:IsEnabled() or module.hasData
        or not ex.guid or ex.isCacheEntry then return end
    if module.token == "Guild" and (not ex.info.guild or ex.info.guild == "") then return end
    return true
end

-- Fast replies never show a loading scrim.
function N.IsLoading(module)
    if not EmptyModule(module) then return false end
    local inspector = ns.Inspector
    local session = inspector and inspector.active
    return session and not session.cached and not session.done and not session.inspectUnavailable and not session.combatDeferred
        and C.IsNumber(session.started) and GetTime() - session.started >= 1
        and inspector:Valid(session) or false
end

-- Only classify a combat restriction when the current request was deferred.
function N.Reason(module)
    if not EmptyModule(module) then return end
    local session = ns.Inspector and ns.Inspector.active
    if session and session.combatDeferred == "denied" then
        return "No inspect data right now. Will retry after combat."
    end
    if session and not session.done and not session.inspectUnavailable then return end
    if not (session and session.inspectUnavailable)
        and (module.state == "waiting" or module.state == "building" or module.state == "queued") then return end
    return "No data! Too far or out of sight? Move closer and inspect again!"
end

function N.Update()
    local module = ex.cfg and ex.modules[ex.cfg.activePage]
    badge:Hide()
    if ex:IsShown() and ex.isCacheEntry and module and supported[module.token] and module.page:IsShown() then
        badge:ClearAllPoints()
        badge:SetPoint("TOP", module.page, "TOP", 0, -1)
        local timestamp = C.IsNumber(ex.info.time) and date("%Y-%m-%d %H:%M", ex.info.time) or ns.L["Not available"]
        badge:SetText(ns.F("Cached data — %s", timestamp))
        badge:SetWidth(0)
        badge:SetScale(math.min(1, math.max(1, module.page:GetWidth() - 32) / math.max(1, badge:GetStringWidth())))
        badge:Show()
    end
    local reason = ex:IsShown() and N.Reason(module)
    if not reason or not module.page then
        frame:Hide()
        scrim:SetShown(ex:IsShown() and module and module.page
            and N.IsLoading(module) or false)
        return
    end
    if frame.owner ~= module.page then
        frame:ClearAllPoints()
        frame:SetAllPoints(module.page)
        frame.owner = module.page
    end
    text:SetText(ns.L[reason])
    local hasCache = N.CacheEntry() ~= nil
    cacheButton:SetShown(hasCache)
    local width, height = frame:GetWidth(), frame:GetHeight()
    -- Keep artwork and wrapping identical to the narrow page in both layouts.
    local contentWidth = math.max(1, math.min(235, width) - 32)
    text:SetWidth(contentWidth)
    text:SetHeight(0)
    cacheButton:SetWidth(contentWidth)
    cacheLabel:SetWidth(math.max(1, contentWidth - 16))
    local cacheHeight = math.max(26, cacheLabel:GetStringHeight() + 12)
    cacheButton:SetHeight(cacheHeight)
    local buttonHeight = hasCache and (cacheHeight + 12) or 0
    local textHeight = text:GetStringHeight()
    local size = math.max(1, math.min(contentWidth, math.min(288, height) - textHeight - buttonHeight - 44))
    if frame.noticeSize ~= size or frame.noticeTextHeight ~= textHeight or frame.noticeButtonHeight ~= buttonHeight then
        icon:SetSize(size, size)
        icon:ClearAllPoints()
        icon:SetPoint("TOP", frame, "CENTER", 0, (size + textHeight + buttonHeight + 12) / 2)
        frame.noticeSize, frame.noticeTextHeight = size, textHeight
        frame.noticeButtonHeight = buttonHeight
    end
    scrim:Show()
    frame:Show()
end

-- A separate observer refreshes only the visible notice, without requesting data.
local observer = CreateFrame("Frame", nil, ex)
local elapsed = 0
observer:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < 0.25 then return end
    elapsed = 0
    N.Update()
    for _, module in ipairs(ex.modules) do
        if (N.Reason(module) or N.IsLoading(module)) and module.button then module.button:Enable() end
    end
end)
