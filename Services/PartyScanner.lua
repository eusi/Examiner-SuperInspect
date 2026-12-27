--------------------------------------------------------------------------------------------------------
--
-- Services/PartyScanner.lua
-- Serializes idle party gear requests without changing the displayed inspection.
--
----------------------

local _, ns = ...
if ns.blocked then return end
local ex, C = ns.ex, ns.Compat
local B = {members={}, failed={}, nextAt=0}
ns.PartyScanner = B
local frame = CreateFrame("Frame")
B.frame = frame
frame:Hide()
local FRESH_FOR, JOIN_DELAY, GAP, TIMEOUT = 1800, 5, 3, 10

-- Honor both caching switches and keep raids out of this background queue.
function B:Enabled()
    local browser = ex:GetModuleFromToken("Cache")
    return ex.cfg and ex.cfg.partyScan and ex.cfg.caching.Core
        and browser and browser:IsEnabled() and not C.IsTrue(C.Try(IsInRaid))
        and type(NotifyInspect) == "function"
end

local function Identity(unit)
    local name, realm = UnitName(unit)
    if not C.IsString(name) or name == "" then return end
    realm = C.Text(realm)
    return name, realm ~= "" and realm or nil
end

-- A fresh snapshot from this client already covers this group member.
function B:Fresh(unit)
    local name, realm = Identity(unit)
    if not name then return false end
    local entry = ex.cache[realm and name .. "-" .. realm or name]
    local stamp = C.IsTable(entry) and C.Number(entry.gearTime, C.Number(entry.time, 0)) or 0
    return ns.Cache.Valid(entry) and entry.clientKey == C.clientKey
        and C.IsTable(entry.gear) and entry.gear.state == "ready"
        and time() >= stamp and time() - stamp < FRESH_FOR
end

-- Release only our own shared request, leaving another addon's request intact.
function B:Pause(release)
    local session = self.active
    self.active = nil
    if session then
        session.member.due = GetTime() + JOIN_DELAY
        if release and ns.Inspector.notificationGUID == session.guid then
            self.clearing = true
            C.Try(ClearInspectPlayer)
            self.clearing = nil
        end
    end
    self.nextAt = GetTime() + GAP
end

-- Preserve queued members across roster churn and discard departed players.
function B:Rebuild()
    local members, failed = {}, {}
    if self:Enabled() then
        for index = 1, 4 do
            local unit = "party" .. index
            local guid = C.IsTrue(UnitExists(unit)) and C.Safe(UnitGUID(unit))
            if C.IsString(guid) and not self:Fresh(unit) then
                local member = self.members[guid] or {guid=guid,
                    due=math.max(GetTime() + JOIN_DELAY, self.failed[guid] or 0)}
                member.unit = unit
                members[guid], failed[guid] = member, self.failed[guid]
            end
        end
    end
    self.members, self.failed = members, failed
    if self.active and not members[self.active.guid] then self:Pause(true) end
    frame:SetShown(next(members) ~= nil)
end

local function ReadIdentity(unit, guid)
    local name, realm = Identity(unit)
    local class, fixed, id = UnitClass(unit)
    local race, raceFixed = UnitRace(unit)
    if not name or not C.IsString(raceFixed) then return end
    local guild, rank, rankIndex = GetGuildInfo(unit)
    return {name=name, realm=realm, guid=guid, pvpName=C.Text(C.Try(C.UnitPVPName, unit), name),
        level=C.Number(UnitLevel(unit), 0), sex=C.Number(UnitSex(unit), 1),
        class=C.Text(class), classFixed=C.Text(fixed), classID=C.Number(id),
        race=C.Text(race), raceFixed=raceFixed, factionGroup=C.Text(C.Try(UnitFactionGroup, unit)),
        guild=C.Text(guild), guildRank=C.Text(rank), guildIndex=C.Number(rankIndex),
        time=time(), zone=C.Text(GetRealZoneText(), "")}
end

-- Bound each attempt and leave a gap before advancing to the next member.
function B:Finish(success)
    local session = self.active
    if not session then return end
    if not success then self.failed[session.guid] = GetTime() + 60 end
    self.members[session.guid] = nil
    self:Pause(true)
    if not next(self.members) then frame:Hide() end
end

-- Require stable, complete gear twice so cold item/set tooltips can populate.
function B:Read(session)
    local unit, links, unknown = session.member.unit, {}, false
    for _, slot in ipairs(LibGearExam.Slots) do
        local id = LibGearExam.SlotIDs[slot]
        local link = C.Safe(GetInventoryItemLink(unit, id))
        if C.IsString(link) then
            links[slot] = link
        elseif C.Safe(GetInventoryItemID(unit, id))
            or C.Safe(C.Try(GetInventoryItemTexture, unit, id)) then
            unknown = true
        end
    end
    if unknown then session.verified = nil; return end
    local info = ReadIdentity(unit, session.guid)
    if not info then return end
    local gear = ns.Gear.Calculate(links, unit, true, nil, session.setLinkMaxCache, info.class)
    ns.Inspector:RequestItems(session, gear)
    if gear.state ~= "ready" or gear.count == 0 then session.verified = nil; return end
    local stable = session.verified
    for _, slot in ipairs(LibGearExam.Slots) do
        if not session.links or links[slot] ~= session.links[slot] then stable = false; break end
    end
    session.links, session.verified = links, true
    if stable then self:Finish(ns.Cache.StoreParty(info, gear)) end
end

-- Advance at most one member while manual inspections and combat are idle.
function B:Tick()
    if not self:Enabled() then self:Rebuild(); return end
    local inspector, now = ns.Inspector, GetTime()
    local manual = ex:IsShown() or (InspectFrame and InspectFrame:IsShown()) or inspector.pendingTarget
        or (inspector.active and not inspector.active.done)
    if manual or C.IsTrue(C.Try(InCombatLockdown)) then
        if self.active then self:Pause(true) end
        return
    end
    local session = self.active
    if session then
        if not C.IsTrue(UnitExists(session.member.unit))
            or C.Safe(UnitGUID(session.member.unit)) ~= session.guid then self:Rebuild(); return end
        if now - session.started >= TIMEOUT then self:Finish(false); return end
        if session.ready and now >= session.readAt then
            session.readAt = now + 1
            self:Read(session)
        end
        return
    end
    if now < self.nextAt or now - inspector.lastRequest < GAP then return end
    for guid, member in pairs(self.members) do
        if now >= member.due then
            if not C.IsTrue(UnitExists(member.unit)) or C.Safe(UnitGUID(member.unit)) ~= guid then
                self:Rebuild(); return
            end
            if self:Fresh(member.unit) then
                self.members[guid] = nil
            elseif C.IsTrue(C.Try(CanInspect, member.unit)) and C.InInteractRange(member.unit, 1) then
                self.active = {member=member, guid=guid, started=now, requested={}, setLinkMaxCache={}}
                self.sending = true
                C.Try(NotifyInspect, member.unit)
                self.sending = nil
                return
            else
                member.due = now + JOIN_DELAY
            end
        end
    end
    if not next(self.members) then frame:Hide() end
end

local elapsed = 0
frame:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < 0.5 then return end
    elapsed = 0
    B:Tick()
end)
frame:SetScript("OnEvent", function(_, event, guid)
    if event == "INSPECT_READY" then
        local session = B.active
        if session and C.IsString(guid) and session.guid == guid
            and ns.Inspector.notificationGUID == guid then
            session.ready, session.readAt = true, GetTime() + 0.2
        end
    else
        B:Rebuild()
        if event == "PLAYER_REGEN_DISABLED" then B:Pause(true) end
    end
end)
for _, event in ipairs({"GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED", "INSPECT_READY"}) do frame:RegisterEvent(event) end
if type(NotifyInspect) == "function" then
    hooksecurefunc("NotifyInspect", function()
        if not B.sending then B:Pause(false) end
    end)
end
if type(ClearInspectPlayer) == "function" then
    hooksecurefunc("ClearInspectPlayer", function()
        if not B.clearing then B:Pause(false) end
    end)
end
