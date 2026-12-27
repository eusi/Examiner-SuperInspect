--------------------------------------------------------------------------------------------------------
--
-- Services/Inspector.lua
-- Owns inspection requests, asynchronous replies, retries and target changes.
--
----------------------


--------------------------------------------------------------------------------------------------------
--                                      Variables And Constants                                       --
--------------------------------------------------------------------------------------------------------

local _, ns = ...
if ns.blocked then
    return
end
local ex, C = ns.ex, ns.Compat
local I = { generation = 0, lastRequest = -100, ownsRequest = false }
ns.Inspector = I
local timer = CreateFrame("Frame")
I.frame = timer
timer:Hide()
local RETRY_AFTER, TIMEOUT, MAX_REQUESTS, TARGET_DELAY = 2, 12, 2, 0.2


--------------------------------------------------------------------------------------------------------
--                                         Session Lifecycle                                          --
--------------------------------------------------------------------------------------------------------

-- Verify that a reply still belongs to the active player and generation.
function I:Valid(session)
    if self.active ~= session or session.generation ~= self.generation then
        return false
    end
    if session.cached then
        return true
    end
    if not C.IsTrue(UnitExists(session.unit)) then
        return false
    end
    local guid = UnitGUID(session.unit)
    return C.IsString(guid) and guid == session.guid
end

-- Stop pending inspection work without clearing the displayed snapshot.
function I:Cancel(keepVisualPending)
    self.pendingTarget = nil
    self.generation = self.generation + 1
    self.active = nil
    if ns.UITransitions and not keepVisualPending then ns.UITransitions.ResolveAll(true) end
    timer:Hide()
    if self.ownsRequest then
        self.ownsRequest = false
        C.Try(ClearInspectPlayer)
    end
    ex:UnregisterEvent("INSPECT_READY")
    ex:UnregisterEvent("UPDATE_MOUSEOVER_UNIT")
    ex:UnregisterEvent("INSPECT_HONOR_UPDATE")
    ex:SetScript("OnUpdate", nil)
    self:FinishNavigation()
end

-- End a pending icon state on timeout/cancellation without exposing a stale preview.
function I:FinishNavigation()
    local pending=ex.navigationPending
    ex.navigationPending=nil
    if not pending then return end
    if not ex.isCacheEntry then
        if pending.Talents then ns.ClassIcon.ClearSpecialization() end
    end
    if ex.cfg then ex:RefreshNavigationIcons() end
end

-- Cancel the session and clear all inspected player data.
function I:Clear(forSelection, keepNPCFade)
    local slots = ex:GetModuleFromToken("ItemSlots")
    if slots and not keepNPCFade then slots:CancelNPCFade() end
    if ns.UITransitions then ns.UITransitions.Begin(forSelection) end
    self:Cancel(forSelection)
    if ns.CachedModel then ns.CachedModel.Clear() end
    ns.ClassIcon.ClearSpecialization()
    ex.unit, ex.guid, ex.isSelf, ex.unitType, ex.canInspect = nil, nil, nil, nil, nil
    ex.itemsLoaded, ex.isCacheEntry, ex.gear = nil, nil, nil
    ex.averageItemLevel, ex.gs, ex.gsQualityColor = nil, nil, nil
    ex.requestedHonorData = nil
    wipe(ex.unitStats)
    wipe(ex.info)
    ex.info.Items, ex.info.Sets, ex.info.Runes = {}, {}, {}
    ex:SetBackgroundVertex(1, 1, 1)
    ex:SendModuleEvent("OnClearInspect")
    ex:RefreshModuleButtons()
end

-- Check player identity and client inspection permissions.
function I:CanInspect(unit)
    if C.IsTrue(UnitIsUnit(unit, "player")) then
        return true
    end
    return C.IsTrue(C.Try(CanInspect, unit))
end

-- Resolve a stable unit token before starting inspection.
local function StaticUnit(unit)
    if unit ~= "target" and unit ~= "mouseover" then
        return unit
    end
    local count = C.Number(GetNumGroupMembers(), 0)
    local raid = C.IsTrue(IsInRaid and IsInRaid())
    for index = 1, count do
        local candidate = (raid and "raid" or "party") .. index
        if C.IsTrue(UnitIsUnit(candidate, unit)) then
            return candidate
        end
    end
    return unit
end


--------------------------------------------------------------------------------------------------------
--                                          Start Inspection                                          --
--------------------------------------------------------------------------------------------------------

-- Create an inspection session and request the available player data.
function I:Start(unit, open)
    if ns.PartyScanner then ns.PartyScanner:Pause(true) end
    unit = C.IsString(unit) and unit or "target"
    if not C.IsTrue(UnitExists(unit)) then
        unit = "player"
    end
    unit = StaticUnit(unit)
    if C.Safe(C.Try(UnitIsPlayer,unit)) == false then
        return self:ShowNPC(unit,open)
    end
    local guid = UnitGUID(unit)
    if not C.IsString(guid) then
        ns.Record("inspect", "unit identity restricted")
        return false
    end
    if self.active and self.active.guid == guid and GetTime() - self.active.started < 1 then
        if open ~= false then
            ex:Display(true)
        end
        return true
    end
    self:Clear(true)
    local selfUnit = C.IsTrue(UnitIsUnit(unit, "player"))
    if not selfUnit then ex.navigationPending={Talents=true,Guild=true} end
    local session = {
        generation = self.generation,
        unit = unit,
        guid = guid,
        started = GetTime(),
        requests = 0,
        requested = {},
        setLinkMaxCache = {},
        verifyInitialGear = true,
        serverReady = selfUnit,
    }
    session.capture = guid .. ":" .. time() .. ":" .. session.started .. ":" .. self.generation
    self.active = session
    -- A recent matching request may already be finished; it must not delay this session.
    session.immediateRequest = not selfUnit or nil
    ex.unit, ex.guid, ex.isSelf = unit, guid, selfUnit
    ex.unitType = not C.IsTrue(UnitIsPlayer(unit)) and 1
        or C.IsTrue(UnitCanCooperate("player", unit)) and 3
        or 2
    ex:RefreshModuleButtons()
    ex.canInspect = self:CanInspect(unit)
    local info = ex.info
    local name, realm = UnitName(unit)
    info.name = C.Text(name, UNKNOWN or "Unknown")
    info.realm = C.Text(realm)
    if info.realm == "" then
        info.realm = nil
    end
    info.pvpName = C.Text(C.Try(C.UnitPVPName, unit), info.name)
    info.isSelf, info.guid = selfUnit, guid
    info.level, info.sex = C.Number(UnitLevel(unit), 0), C.Number(UnitSex(unit), 1)
    info.factionGroup = C.Text(C.Try(UnitFactionGroup, unit))
    local class, fixed, id = UnitClass(unit)
    info.class = C.Text(class)
    info.classFixed = C.Text(fixed)
    info.classID = C.Number(id)
    local race, raceFixed = UnitRace(unit)
    info.race = C.Text(race)
    info.raceFixed = C.Text(raceFixed)
    local guild, rank, rankIndex = GetGuildInfo(unit)
    info.guild = C.Text(guild)
    info.guildRank = C.Text(rank)
    info.guildIndex = C.Number(rankIndex)
    if ex.unitType == 1 then
        info.raceFixed, info.class, info.classFixed, info.classID = nil, nil, nil, nil
        info.guild, info.guildRank, info.guildIndex, info.realm = nil, nil, nil, nil
        info.race = C.Text(C.Try(UnitCreatureFamily, unit)) or C.Text(C.Try(UnitCreatureType, unit))
    end
    info.time, info.zone = time(), C.Text(GetRealZoneText(), "")
    if ex.unitType ~= 1 then
        ex.gear = ns.Gear.Calculate({}, nil, false)
        ex.averageItemLevel, ex.gs = "—", "—"
    end
    ex:UpdateObjects()
    if ex.unitType ~= 1 then
        ex:SendModuleEvent("OnInspect", unit, guid)
    end
    if ex.unitType == 1 then
        self.active = nil
        local mod = ex.modules[ex.cfg.activePage]
        if mod and mod.page then
            mod.page:Hide()
        end
    elseif selfUnit then
        self:Refresh(session)
    else
        ex:SetBackgroundVertex(0.5, 1, 0.5)
        if not ex.canInspect then
            ns.Cache.Load(ex, ex:GetEntryName(), true)
        end
        timer:Show()
        self:Tick()
    end
    if open ~= false then
        ex:Display(true)
    end
    return true
end

-- Show available NPC details without requiring a GUID or requesting player inspection data.
function I:ShowNPC(unit, open)
    local slots = ex:GetModuleFromToken("ItemSlots")
    if slots then slots:FadeOutForNPC() end
    self:Clear(false, true)
    ex.unit, ex.unitType, ex.canInspect = unit, 1, false
    local info = ex.info
    info.name = C.Text(C.Try(UnitName,unit),UNKNOWN or "Unknown")
    info.pvpName = info.name
    info.level = C.Number(C.Try(UnitLevel,unit),-1)
    info.sex = C.Number(C.Try(UnitSex,unit),1)
    info.race = C.Text(C.Try(UnitCreatureFamily,unit)) or C.Text(C.Try(UnitCreatureType,unit))
    info.time, info.zone = time(), C.Text(C.Try(GetRealZoneText),"")
    ex:RefreshModuleButtons()
    ex:UpdateObjects()
    local mod = ex.modules[ex.cfg.activePage]
    if mod and mod.page then mod.page:Hide() end
    if open ~= false then ex:Display(true) end
    return true
end


--------------------------------------------------------------------------------------------------------
--                                           Item Requests                                            --
--------------------------------------------------------------------------------------------------------

-- Request unresolved item data once per item and session.
function I:RequestItems(session, result)
    for _, list in ipairs({ result.pending, result.gems and result.gems.pending or {} }) do
        for _, value in ipairs(list) do
            local id = C.IsString(value) and tonumber(value:match("item:(%d+)"))
            if id and not session.requested[id] then
                session.requested[id] = true
                C.Try(C_Item and C_Item.RequestLoadItemDataByID, id)
            end
        end
    end
end


--------------------------------------------------------------------------------------------------------
--                                         Refresh Inspection                                         --
--------------------------------------------------------------------------------------------------------

-- Rebuild gear and module snapshots for the current session.
function I:Refresh(session)
    if not self:Valid(session) or (not session.cached and not session.serverReady) then
        return
    end
    local links, unknown = {}, {}
    if session.cachePreview and ns.InspectionNotice then
        ns.InspectionNotice.RestoreLive(session)
    end
    if session.cached then
        links = ex.info.Items
    else
        for _, slot in ipairs(LibGearExam.Slots) do
            local id = LibGearExam.SlotIDs[slot]
            local link = GetInventoryItemLink(session.unit, id)
            if C.IsString(link) then
                links[slot] = link
            else
                local itemID = C.Safe(GetInventoryItemID(session.unit, id))
                local texture = GetInventoryItemTexture and C.Safe(GetInventoryItemTexture(session.unit, id))
                if itemID or texture then
                    unknown[#unknown + 1] = C.IsNumber(itemID) and ("item:" .. itemID) or slot
                end
            end
        end
    end
    local result = session.gearResult
    local reuse = result and not session.gearDirty and result.state == "ready"
        and result.statsState == "ready" and (not result.gems or result.gems.state == "ready")
        and #unknown == 0 and ex.gear == result
    if reuse then
        for _, slot in ipairs(LibGearExam.Slots) do
            if links[slot] ~= result.links[slot] then reuse = false; break end
        end
    end
    if not reuse then
        result = ns.Gear.Calculate(
            links,
            session.cached and nil or session.unit,
            true,
            session.cached and ex.info.Sets,
            session.setLinkMaxCache
        )
        session.gearResult, session.gearDirty = result, nil
        if session.verifyInitialGear and result.state == "ready" then
            -- A cold item cache can expose gear before its set-tooltip data.
            -- Let one more refresh read the now-populated item tooltips.
            session.verifyInitialGear = nil
            session.gearDirty = true
            result.setsIncomplete = true
            result.state = "loading"
            result.statsState = "loading"
        end
        session.inventoryIDs = {}
        for _, link in pairs(result.links) do
            local id = C.IsString(link) and tonumber(link:match("item:(%d+)"))
            if id then session.inventoryIDs[id] = true end
        end
    end
    if session.cached and ex.info.legacy then
        result.statsState = "partial"
        result.legacy = true
    end
    for _, slot in ipairs(unknown) do
        result.pending[#result.pending + 1] = slot
    end
    if #result.pending > 0 then
        result.state = "loading"
    end
    if not reuse then ns.Gear.Apply(ex, result) end
    ex.isCacheEntry = session.cached or nil
    self:RequestItems(session, result)
    session.refreshing = true
    if session.cached then
        ex:SendModuleEvent("OnGearUpdated", nil, nil)
    else
        ex.info.time = time()
        ex:SendModuleEvent("OnInspectReady", session.unit, session.guid)
        ns.ClassIcon.CaptureSpecialization(session.unit)
        if ex.navigationPending then
            ex.navigationPending.Guild=nil
            ex.navigationPending.Talents=not ns.ClassIcon.specIcon
                and C.IsTable(ex.talentData) and ex.talentData.state=="loading" or nil
            if not ex.navigationPending.Talents then ex.navigationPending=nil end
            ex:RefreshNavigationIcons()
        end
        ex:CachePlayer()
    end
    session.refreshing = nil
    if ns.UITransitions then ns.UITransitions.ResolveAll() end
    ex:ShowModulePage()
    session.refreshed = GetTime()
    local talent = ex.talentData
    session.done = result.state == "ready"
        and (not result.gems or result.gems.state ~= "loading")
        and (not talent or talent.state ~= "loading")
        and (not ex.pvpData or ex.pvpData.state ~= "loading")
    if not session.done and not session.cached and not ex.isSelf and C.IsTrue(C.Try(InCombatLockdown)) then
        session.refreshAfterCombat = true
    elseif session.done then
        session.refreshAfterCombat = nil
    end
    if session.done then
        timer:Hide()
        ex:SetBackgroundVertex(session.cached and 1 or 1, 1, session.cached and 0.4 or 1)
    else
        timer:Show()
    end
end

-- Accept an inspect-ready reply only for the owned session.
function I:Ready(guid)
    local session = self.active
    if
        not session
        or (session.done and (not session.serverReady or not ex:IsShown()))
        or session.cached
        or (not ex.isSelf and session.requests == 0 and not session.observedRequest)
        or not C.IsString(guid)
        or guid ~= session.guid
        or not self:Valid(session)
    then
        return
    end
    if not ex.isSelf and self.notificationGUID ~= guid then
        return
    end
    session.serverReady = true
    session.combatDeferred, session.inspectUnavailable = nil, nil
    session.gearDirty = true
    ns.Record("inspect-ready", guid)
    self:Refresh(session)
end

-- Reinspect only the displayed player after a supported specialization-change event.
function I:SpecializationChanged(unit)
    local session = self.active
    if not ex:IsShown() or not session or session.cached or not self:Valid(session)
        or not C.IsString(unit) or not C.IsTrue(UnitIsUnit(unit,session.unit)) then return end
    if not ex.isSelf then
        ex.navigationPending=ex.navigationPending or {}
        ex.navigationPending.Talents=true
    end
    ns.ClassIcon.ClearSpecialization()
    ns.ClassIcon.Update()
    if session.done or session.serverReady or ex.isSelf then self:InventoryChanged(unit) end
end


--------------------------------------------------------------------------------------------------------
--                                        Retries And Timeouts                                        --
--------------------------------------------------------------------------------------------------------

-- Retry pending requests and finish or time out the session.
function I:Tick()
    local pending = self.pendingTarget
    if pending then
        if not ex:IsShown() or not ex.cfg.autoInspect or not C.IsTrue(UnitExists("target"))
            or UnitGUID("target") ~= pending.guid then
            self:Clear()
            return
        end
        if GetTime() >= pending.at then
            self.pendingTarget = nil
            self:Start("target")
        end
        return
    end
    local session = self.active
    if not session then
        self:Cancel()
        return
    end
    if not self:Valid(session) then
        if ex.gear and ex.gear.state == "loading" then
            ex.gear.state = "unavailable"
            ex.gear.statsState = "unavailable"
        end
        if ex.talentData and ex.talentData.state == "loading" then
            ex.talentData.state = "unavailable"
            ex.talentData.message = "The inspected unit changed or disappeared."
        end
        ex.unit = nil
        ex:SendModuleEvent("OnDataTimeout")
        if ns.UITransitions then ns.UITransitions.ResolveAll() end
        self:Cancel()
        return
    end
    local now = GetTime()
    local remotePending = not ex.isSelf and not session.cached and not session.serverReady
    local inCombat = remotePending and C.IsTrue(C.Try(InCombatLockdown))
    local canInspect = remotePending and self:CanInspect(session.unit)
    local waitingForReply = remotePending and session.requests > 0
        and now - (session.sentAt or self.lastRequest) < RETRY_AFTER
    if session.combatDeferred and (not inCombat or (canInspect and session.requests < MAX_REQUESTS)) then
        session.combatDeferred = nil
        session.started = now
        session.requests = 0
        session.immediateRequest = true
        waitingForReply = false
    end
    session.inspectUnavailable = remotePending and not waitingForReply
        and (not canInspect or session.requests >= MAX_REQUESTS) or nil
    if inCombat and session.inspectUnavailable then
        session.combatDeferred = canInspect and "unanswered" or "denied"
        return
    end
    session.combatDeferred = nil
    if now - session.started >= TIMEOUT then
        session.done = true
        timer:Hide()
        if ex.gear and ex.gear.state == "loading" then
            ex.gear.state = ex.gear.count > 0 and "partial" or "unavailable"
            ex.gear.statsState = ex.gear.state
        end
        if ex.talentData and ex.talentData.state == "loading" then
            local data = ex.talentData
            data.state = (#(data.trees or {}) > 0 or #(data.extraTrees or {}) > 0) and "partial"
                or "unavailable"
            data.message = data.state == "partial"
                    and "Some talent details could not be loaded. The available tree is shown."
                or "Talent data could not be loaded before the timeout."
        end
        if ex.gear and ex.gear.gems and ex.gear.gems.state == "loading" then
            ex.gear.gems.state = ex.gear.gems.count > 0 and "partial" or "unavailable"
        end
        ex:SendModuleEvent("OnDataTimeout")
        if
            session.serverReady
            and not session.cached
            and (ex.isSelf or self.notificationGUID == session.guid)
        then
            ex:CachePlayer()
        end
        if ns.UITransitions then ns.UITransitions.ResolveAll() end
        ex:SetBackgroundVertex(1, 1, 1)
        self:FinishNavigation()
        ns.Record("inspect-timeout", "partial data retained")
        return
    end
    if session.serverReady or session.cached then
        if not session.refreshed or now - session.refreshed >= 0.5 then
            self:Refresh(session)
        end
    elseif
        session.requests < MAX_REQUESTS
        and (session.immediateRequest or now - self.lastRequest >= RETRY_AFTER)
        and canInspect
    then
        session.requests = session.requests + 1
        session.immediateRequest = nil
        session.observedRequest = nil
        self.lastRequest = now
        session.sentAt = now
        self.notificationGUID = session.guid
        self.ownsRequest = true
        ns.Record("inspect-request", session.guid)
        self.sending = true
        C.Try(NotifyInspect, session.unit)
        self.sending = false
    end
end

-- Give partially loaded modules one refresh after combat for the same inspect target.
function I:RefreshAfterCombat()
    local session = self.active
    if not session or not session.refreshAfterCombat then return end
    session.refreshAfterCombat = nil
    if not ex:IsShown() or not session.serverReady or self.notificationGUID ~= session.guid
        or not self:Valid(session) then return end
    if ex.pvpData and ex.pvpData.state ~= "ready" and not session.honorReady then
        ex.requestedHonorData = nil
    end
    session.started = GetTime()
    session.done = false
    self:Refresh(session)
end

-- Inspect only the last target after a brief pause in automatic target changes.
function I:QueueTarget()
    if C.Safe(C.Try(UnitIsPlayer, "target")) == false then return self:ShowNPC("target") end
    if self.active or ex.guid then self:Clear(true) else self:Cancel(true) end
    local guid = C.Safe(C.Try(UnitGUID, "target"))
    if not C.IsString(guid) then return end
    self.pendingTarget = { guid = guid, at = GetTime() + TARGET_DELAY }
    timer:Show()
end

-- Retry talent details after a spell finishes loading.
function I:SpellLoaded(spellID, success)
    local session = self.active
    local request = C.IsNumber(spellID) and ns.Talents.requested[spellID]
    if
        (C.talentKind ~= "traits" and not C.isMists)
        or not success
        or not request
        or request.delivered
        or not session
        or not session.done
        or session.cached
        or not session.serverReady
        or not self:Valid(session)
        or (not ex.isSelf and self.notificationGUID ~= session.guid)
    then
        return
    end
    local mod = ex:GetModuleFromToken("Talents")
    if not mod or not mod:IsEnabled() then
        return
    end
    request.delivered = true
    mod:OnInspectReady(session.unit)
    local data = ex.talentData
    if data and data.state == "loading" then
        data.state = (#(data.trees or {}) > 0 or #(data.extraTrees or {}) > 0) and "partial" or "unavailable"
        mod:OnDataTimeout()
    end
    ex:CachePlayer()
end


--------------------------------------------------------------------------------------------------------
--                                            Cached Items                                            --
--------------------------------------------------------------------------------------------------------

-- Resolve missing item details for a cached player.
function I:LoadCachedItems(entry)
    self.generation = self.generation + 1
    self.active = {
        generation = self.generation,
        cached = true,
        started = GetTime(),
        requested = {},
        setLinkMaxCache = {},
        verifyInitialGear = true,
    }
    self:RequestItems(self.active, ex.gear)
    timer:Show()
end

-- Refresh inspected equipment after an inventory change.
function I:InventoryChanged(unit)
    local session = self.active
    if
        not session
        or session.cached
        or not self:Valid(session)
        or not C.IsTrue(UnitIsUnit(unit, session.unit))
    then
        return
    end
    session.started = GetTime()
    session.done = false
    session.gearDirty = true
    session.inspectUnavailable, session.combatDeferred, session.refreshAfterCombat = nil, nil, nil
    session.immediateRequest = nil
    session.observedRequest = nil
    if ex.isSelf then
        self:Refresh(session)
    else
        session.serverReady = false
        session.honorReady = nil
        session.requests = 0
        ex.requestedHonorData = nil
        session.capture = session.guid .. ":" .. time() .. ":" .. GetTime() .. ":" .. self.generation
        timer:Show()
    end
end

local elapsedTotal = 0


--------------------------------------------------------------------------------------------------------
--                                            Event Wiring                                            --
--------------------------------------------------------------------------------------------------------

-- Advance pending work at the configured update interval.
timer:SetScript("OnUpdate", function(_, elapsed)
    elapsedTotal = elapsedTotal + elapsed
    if I.pendingTarget or elapsedTotal >= 0.15 then
        elapsedTotal = 0
        I:Tick()
    end
end)

-- Dispatch the relevant client event to its inspection handler.
timer:SetScript("OnEvent", function(_, event, ...)
    if event == "INSPECT_READY" then
        I:Ready(...)
    elseif event == "PLAYER_REGEN_ENABLED" then
        I:RefreshAfterCombat()
    elseif event == "PLAYER_SPECIALIZATION_CHANGED" then
        I:SpecializationChanged(...)
    elseif event == "ACTIVE_TALENT_GROUP_CHANGED" then
        I:SpecializationChanged("player")
    elseif event == "UNIT_INVENTORY_CHANGED" then
        I:InventoryChanged(...)
    elseif
        event == "PLAYER_EQUIPMENT_CHANGED"
        or event == "PLAYER_TALENT_UPDATE"
        or event == "TRAIT_CONFIG_UPDATED"
    then
        I:InventoryChanged("player")
    elseif event == "SPELL_DATA_LOAD_RESULT" and I.active and I.active.done then
        I:SpellLoaded(...)
    else
        local session = I.active
        if session and not session.done and I:Valid(session) and (session.serverReady or session.cached) then
            if event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED" then
                local id = ...
                if C.IsNumber(id) and not session.requested[id]
                    and not (session.inventoryIDs and session.inventoryIDs[id]) then return end
                session.gearDirty = true
            end
            session.refreshed = nil
            timer:Show()
        end
    end
end)
for _, event in ipairs({
    "INSPECT_READY",
    "PLAYER_REGEN_ENABLED",
    "ITEM_DATA_LOAD_RESULT",
    "GET_ITEM_INFO_RECEIVED",
    "PLAYER_EQUIPMENT_CHANGED",
    "PLAYER_TALENT_UPDATE",
}) do
    timer:RegisterEvent(event)
end
for _, event in ipairs({"PLAYER_SPECIALIZATION_CHANGED","ACTIVE_TALENT_GROUP_CHANGED"}) do
    C.Try(timer.RegisterEvent,timer,event)
end
if C_Traits then
    C.Try(timer.RegisterEvent, timer, "TRAIT_CONFIG_UPDATED")
end
if C_Spell and C_Spell.RequestLoadSpellData then
    C.Try(timer.RegisterEvent, timer, "SPELL_DATA_LOAD_RESULT")
end
if type(NotifyInspect) == "function" then
    -- Track shared inspect ownership and the spacing of automatic retries.
    hooksecurefunc("NotifyInspect", function(unit)
        I.lastRequest = GetTime()
        I.notificationGUID = C.IsString(unit) and C.Safe(UnitGUID(unit)) or nil
        if not I.sending then
            I.ownsRequest = false
            local session = I.active
            if session and not session.cached and not ex.isSelf then
                session.observedRequest = I.notificationGUID == session.guid or nil
                session.gearDirty = true
                session.serverReady = false
                session.honorReady = nil
                ex.requestedHonorData = nil
                if not session.done then
                    timer:Show()
                end
            end
        end
    end)
end
if type(ClearInspectPlayer) == "function" then
    -- A cleared shared inspect must not validate a late reply or a borrowed request.
    hooksecurefunc("ClearInspectPlayer", function()
        I.notificationGUID, I.ownsRequest = nil, false
        local session = I.active
        if session and not session.cached and not ex.isSelf then
            session.observedRequest, session.serverReady, session.honorReady = nil, false, nil
            session.gearDirty = true
            if not session.done then timer:Show() end
        end
    end)
end
