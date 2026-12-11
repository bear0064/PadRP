local _, ns = ...

local lastRequested = {}
local pendingScans = {}
local announcedRPUsers = {}
local dirtyReceivers = {}
local flushScheduled = false

local passiveQueue = {}
local passiveQueuedSet = {}
local passiveTickerActive = false

ns.netLogs = ns.netLogs or {}
ns.mspStats = ns.mspStats or { sent = 0, received = 0, liveReplies = 0, lastReplyFrom = "None" }
ns.mspEchoChat = false

local FULL_PROFILE_FIELDS = {
    "TT", "DE", "HI", "CO", "IC", "PX", "NI", "NH",
    "AG", "AH", "AW", "AE", "HB", "HH", "MO", "RS", "FR", "PE", "WU",
}

local function IsSafeVal(v)
    if v == nil then return false end
    if type(issecretvalue) == "function" and issecretvalue(v) then
        return false
    end
    return true
end

local function SafeUnitBool(fn, ...)
    for i = 1, select("#", ...) do
        if not IsSafeVal(select(i, ...)) then
            return false
        end
    end
    local ok, res = pcall(fn, ...)
    return ok and IsSafeVal(res) and (res == true) or false
end

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok = pcall(fn, ...)
    return ok
end

local function SanitizeWirePreview(raw)
    if not IsSafeVal(raw) then return "<secret>" end
    local slice = string.sub(tostring(raw or ""), 1, 64)
    local out = {}
    for i = 1, #slice do
        local b = string.byte(slice, i)
        if not b or b < 32 or b == 127 then
            out[i] = "|"
        else
            out[i] = string.sub(slice, i, i)
        end
    end
    return table.concat(out)
end

local function ResolveSafePlayerTarget(unitOrName)
    if not IsSafeVal(unitOrName) or type(unitOrName) ~= "string" or unitOrName == "" then
        return nil, nil
    end

    if SafeUnitBool(UnitExists, unitOrName) then
        if not SafeUnitBool(UnitIsPlayer, unitOrName) then
            return nil, nil
        end
        local mspID = ns.GetMSPUnitID and ns:GetMSPUnitID(unitOrName) or nil
        local shortKey = ns.GetUnitKey and ns:GetUnitKey(unitOrName) or nil
        if not mspID or not shortKey then
            local ok, name, realm = pcall(UnitName, unitOrName)
            if not ok or not IsSafeVal(name) or type(name) ~= "string" or name == "" then
                return nil, nil
            end
            if IsSafeVal(realm) and type(realm) == "string" and realm ~= "" then
                shortKey = shortKey or (name .. "-" .. realm)
                mspID = mspID or (name .. "-" .. realm)
            else
                local localRealm = GetNormalizedRealmName and GetNormalizedRealmName()
                if not localRealm or localRealm == "" then
                    localRealm = string.gsub(GetRealmName() or "Realm", "%s+", "")
                end
                shortKey = shortKey or name
                mspID = mspID or (name .. "-" .. localRealm)
            end
        end
        return mspID, shortKey
    end

    local mspID = ns.GetMSPUnitID and ns:GetMSPUnitID(unitOrName) or unitOrName
    local shortKey = ns.GetUnitKey and ns:GetUnitKey(unitOrName) or unitOrName
    return mspID, shortKey
end

function ns:ResolveRemotePlayerTarget(input)
    local query = strtrim(tostring(input or ""))
    if query == "" then return nil, nil end

    local lowerQuery = string.lower(query)
    if ns.db and type(ns.db.mspCache) == "table" then
        for cachedKey, entry in pairs(ns.db.mspCache) do
            if type(entry) == "table" and entry.NA and entry.NA ~= "" then
                local cleanNA = string.lower(string.gsub(tostring(entry.NA), "|c%x%x%x%x%x%x%x%x", ""))
                cleanNA = strtrim(string.gsub(cleanNA, "|r", ""))
                if cleanNA == lowerQuery then
                    local mspID = ns.GetMSPUnitID and ns:GetMSPUnitID(cachedKey) or cachedKey
                    local shortKey = ns.GetUnitKey and ns:GetUnitKey(cachedKey) or cachedKey
                    return mspID, shortKey
                end
            end
        end
    end

    local mspID = ns.GetMSPUnitID and ns:GetMSPUnitID(query) or query
    local shortKey = ns.GetUnitKey and ns:GetUnitKey(query) or query
    return mspID, shortKey
end

function ns:ResetWireThrottles()
    wipe(lastRequested)
    wipe(pendingScans)
    wipe(announcedRPUsers)
    wipe(dirtyReceivers)
    wipe(passiveQueue)
    wipe(passiveQueuedSet)
    flushScheduled = false
    passiveTickerActive = false
end

function ns:LogNet(tag, colorHex, msg)
    ns.netLogs = ns.netLogs or {}
    local stamp = date("%H:%M:%S")
    local line = string.format("|cff9aa0a6[%s]|r |c%s[%s]|r %s", stamp, colorHex or "ff8ab4f8", tag or "INFO", tostring(msg))
    table.insert(ns.netLogs, line)
    if #ns.netLogs > 250 then
        table.remove(ns.netLogs, 1)
    end
    if _G.PadRP_NetInspector and _G.PadRP_NetInspector:IsShown() and ns.RefreshNetInspector then
        SafeCall(ns.RefreshNetInspector, ns, line)
    end
    if ns.mspEchoChat then
        print("|cff8ab4f8[PadRP]|r " .. line)
    end
end

function ns:DebugMSP(msg)
    if ns.mspDebug then
        ns:LogNet("DEBUG", "ff8ab4f8", msg)
    end
end

function ns:IsScanPending(key)
    if not key or not pendingScans[key] then return false end
    return (GetTime() - pendingScans[key]) < 4.0
end

local function RefreshAllProfileViews()
    if ns.RefreshAllNameplates then SafeCall(ns.RefreshAllNameplates, ns) end
    if ns.RefreshTargetHUD then SafeCall(ns.RefreshTargetHUD, ns) end
    if ns.RefreshDossierWindow then SafeCall(ns.RefreshDossierWindow, ns) end
    if ns.mainFrame and ns.mainFrame:IsShown() and ns.RefreshControllerUI then
        SafeCall(ns.RefreshControllerUI, ns)
    elseif _G.PadRP_NetInspector and _G.PadRP_NetInspector:IsShown() and ns.RefreshNetInspector then
        SafeCall(ns.RefreshNetInspector, ns)
    end
    if ns.RefreshUnitTooltipNow then SafeCall(ns.RefreshUnitTooltipNow, ns) end
end

local function FlushDirtyReceivers()
    flushScheduled = false
    local anyUpdated = false
    local myKey = ns.GetUnitKey and ns:GetUnitKey("player") or UnitName("player")

    for senderUnitID in pairs(dirtyReceivers) do
        dirtyReceivers[senderUnitID] = nil
        local pulled, shortKey = nil, nil
        if ns.PullFromLibMSPChar then
            local okP, dP, kP = pcall(ns.PullFromLibMSPChar, ns, senderUnitID)
            if okP then
                pulled, shortKey = dP, kP
            end
        end
        if pulled and shortKey then
            anyUpdated = true
            pendingScans[shortKey] = nil
            ns.mspStats.received = (ns.mspStats.received or 0) + 1
            ns.mspStats.liveReplies = (ns.mspStats.liveReplies or 0) + 1
            ns.mspStats.lastReplyFrom = shortKey

            if shortKey ~= myKey and not announcedRPUsers[shortKey] then
                announcedRPUsers[shortKey] = true
                ns:LogNet("LIVE REPLY", "ff81c995", string.format("Pulled profile via LibMSP: %s (%s)", pulled.NA or shortKey, senderUnitID))
            elseif ns.mspDebug then
                ns:LogNet("MSP UPDATE", "ff8ab4f8", string.format("Updated %s (%s)", pulled.NA or shortKey, senderUnitID))
            end
        end
    end

    if anyUpdated then
        RefreshAllProfileViews()
    end
end

local function OnLibMSPReceived(senderUnitID)
    if not IsSafeVal(senderUnitID) or type(senderUnitID) ~= "string" or senderUnitID == "" then return end
    dirtyReceivers[senderUnitID] = true
    if not flushScheduled then
        flushScheduled = true
        if C_Timer and C_Timer.After then
            C_Timer.After(0.15, FlushDirtyReceivers)
        else
            FlushDirtyReceivers()
        end
    end
end

function ns:RequestUnitMSP(unitOrName, includeFullBio, forceBypassThrottle, isPassive)
    local mspID, shortKey = ResolveSafePlayerTarget(unitOrName)
    if not mspID or not shortKey then return false end

    local myKey = ns.GetUnitKey and ns:GetUnitKey("player") or UnitName("player")
    if not isPassive and shortKey ~= myKey then
        ns.lastInspectedKey = shortKey
        ns.lastInspectedTime = GetTime()
    end

    if type(_G.msp) ~= "table" or type(_G.msp.Request) ~= "function" then
        if ns.mspDebug then
            ns:LogNet("ERROR", "fff28b82", "LibMSP is not loaded! Copy ChatThrottleLib, Chomp, and LibMSP into PadRP\\Libs\\.")
        end
        return false
    end

    local throttleKey = shortKey .. (includeFullBio and "_FULL" or "_TT")
    local throttleWindow = includeFullBio and 15 or 90
    local now = GetTime()
    if not forceBypassThrottle and lastRequested[throttleKey] and (now - lastRequested[throttleKey]) < throttleWindow then
        return true
    end
    lastRequested[throttleKey] = now

    local existing = ns.GetCachedMSP and ns:GetCachedMSP(shortKey) or nil
    local wasUncached = (not existing or not existing.NA or existing.NA == "")
    if wasUncached and not isPassive then
        pendingScans[shortKey] = now
    elseif not wasUncached then
        pendingScans[shortKey] = nil
    end

    local fields = includeFullBio and FULL_PROFILE_FIELDS or { "TT" }
    local ok, err = pcall(_G.msp.Request, _G.msp, mspID, fields)
    ns.mspStats.sent = (ns.mspStats.sent or 0) + 1

    if ns.mspDebug or ns.mspSniff then
        ns:LogNet(
            isPassive and "RADAR REQ" or "MSP REQ",
            "ff8ab4f8",
            string.format("msp:Request(%s, %s) -> %s", tostring(mspID), includeFullBio and "FULL" or "TT", ok and "SENT" or tostring(err))
        )
    end

    if wasUncached and not isPassive and C_Timer and C_Timer.After then
        C_Timer.After(4.1, function()
            if pendingScans[shortKey] then
                pendingScans[shortKey] = nil
                if ns.RefreshTargetHUD then SafeCall(ns.RefreshTargetHUD, ns) end
                if ns.RefreshDossierWindow then SafeCall(ns.RefreshDossierWindow, ns) end
            end
        end)
    end
    return true
end

local function FlushStaleUnitTokensFromQueue()
    for i = #passiveQueue, 1, -1 do
        local item = passiveQueue[i]
        local tgt = item and tostring(item.target or "")
        if tgt == "" or tgt:match("^party%d+$") or tgt:match("^raid%d+$") or tgt:match("^nameplate%d+$") then
            if item and item.key then
                passiveQueuedSet[item.key] = nil
            end
            table.remove(passiveQueue, i)
        end
    end
end

local function DrainPassiveQueue()
    if #passiveQueue == 0 then
        passiveTickerActive = false
        return
    end

    if InCombatLockdown and InCombatLockdown() then
        if C_Timer and C_Timer.After then
            C_Timer.After(1.5, DrainPassiveQueue)
        else
            passiveTickerActive = false
        end
        return
    end

    local item = table.remove(passiveQueue, 1)
    if item then
        passiveQueuedSet[item.key] = nil
        SafeCall(ns.RequestUnitMSP, ns, item.target, false, item.force, true)
    end

    if #passiveQueue > 0 and C_Timer and C_Timer.After then
        C_Timer.After(0.25, DrainPassiveQueue)
    else
        passiveTickerActive = false
    end
end

local function EnqueuePassiveScan(unitOrName, forceBypassThrottle)
    if InCombatLockdown and InCombatLockdown() then return false end
    if SafeUnitBool(UnitExists, unitOrName) then
        if not SafeUnitBool(UnitIsPlayer, unitOrName)
            or not SafeUnitBool(UnitIsFriend, "player", unitOrName)
            or SafeUnitBool(UnitIsUnit, unitOrName, "player") then
            return false
        end
    end

    -- Resolve unit tokens to Name-Realm strings immediately so leaving a party never leaves stale tokens queued
    local mspID, shortKey = ResolveSafePlayerTarget(unitOrName)
    if not mspID or not shortKey then return false end

    local myKey = ns.GetUnitKey and ns:GetUnitKey("player") or UnitName("player")
    if shortKey == myKey then return false end

    local throttleKey = shortKey .. "_TT"
    if not forceBypassThrottle and lastRequested[throttleKey] and (GetTime() - lastRequested[throttleKey]) < 90 then
        return false
    end

    if passiveQueuedSet[shortKey] then return true end
    if #passiveQueue >= 40 then return false end

    passiveQueuedSet[shortKey] = true
    table.insert(passiveQueue, { target = mspID, key = shortKey, force = forceBypassThrottle })

    if not passiveTickerActive then
        passiveTickerActive = true
        if C_Timer and C_Timer.After then
            C_Timer.After(0.10, DrainPassiveQueue)
        else
            DrainPassiveQueue()
        end
    end
    return true
end

function ns:BackgroundSweepNearby(forceAll)
    if InCombatLockdown and InCombatLockdown() then return 0 end
    local units = { "target", "mouseover" }
    if IsInGroup and IsInGroup() then
        for i = 1, 4 do table.insert(units, "party" .. i) end
        for i = 1, 40 do table.insert(units, "raid" .. i) end
    end

    if C_NamePlate and C_NamePlate.GetNamePlates then
        local okP, plates = pcall(C_NamePlate.GetNamePlates)
        if okP and type(plates) == "table" then
            for _, plate in ipairs(plates) do
                local unitToken = plate and (plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit))
                if SafeUnitBool(UnitExists, unitToken) then
                    table.insert(units, unitToken)
                end
            end
        end
    end

    local scanned = {}
    local count = 0
    local myKey = ns.GetUnitKey and ns:GetUnitKey("player") or UnitName("player")

    for _, u in ipairs(units) do
        if SafeUnitBool(UnitExists, u)
            and SafeUnitBool(UnitIsPlayer, u)
            and SafeUnitBool(UnitIsFriend, "player", u)
            and not SafeUnitBool(UnitIsUnit, u, "player") then
            local _, k = ResolveSafePlayerTarget(u)
            if k and k ~= myKey and not scanned[k] then
                scanned[k] = true
                if EnqueuePassiveScan(u, forceAll) then
                    count = count + 1
                end
            end
        end
    end
    return count
end

function ns:ScanNearbyPlayers()
    local harvested, totalCached = 0, 0
    if ns.ImportAllKnownFromTRP3AndMSP then
        local okI, h, tc = pcall(ns.ImportAllKnownFromTRP3AndMSP, ns)
        if okI then
            harvested, totalCached = h or 0, tc or 0
        end
    end
    local count = 0
    local okS, c = pcall(ns.BackgroundSweepNearby, ns, true)
    if okS then count = c or 0 end
    ns:LogNet("RADAR", "ff81c995", string.format("Synced %d profile(s) (%d total cached); queued %d nearby/nameplate player(s).", harvested or 0, totalCached or 0, count))
    if C_Timer and C_Timer.After then
        C_Timer.After(2.0, function()
            if ns.ImportAllKnownFromTRP3AndMSP then
                SafeCall(ns.ImportAllKnownFromTRP3AndMSP, ns)
            end
            RefreshAllProfileViews()
        end)
    end
end

function ns:RunMSPSelfTest()
    ns.mspDebug = true
    ns.mspSniff = true
    local hasMSP = (type(_G.msp) == "table" and type(_G.msp.Request) == "function")
    local hasChomp = (type(_G.AddOn_Chomp) == "table")
    local myMspID = (ns.GetMSPUnitID and ns:GetMSPUnitID("player")) or UnitName("player") or "nil"

    ns:LogNet(
        "SELF-TEST",
        hasMSP and "ff81c995" or "fff28b82",
        string.format(
            "LibMSP=%s | Chomp=%s | TRP3=%s | PlayerID=%s",
            hasMSP and "LOADED" or "MISSING",
            hasChomp and "LOADED" or "MISSING",
            _G.TRP3_API and "ON" or "OFF",
            tostring(myMspID)
        )
    )

    if hasMSP then
        if ns.SyncMSP then SafeCall(ns.SyncMSP, ns) end
        ns:RequestUnitMSP("player", true, true)
    else
        print("|cfff28b82[PadRP]|r LibMSP is missing! Copy ChatThrottleLib, Chomp, and LibMSP into Interface\\AddOns\\PadRP\\Libs\\ and /reload.")
    end
    if ns.mainFrame and ns.mainFrame:IsShown() and ns.RefreshControllerUI then
        SafeCall(ns.RefreshControllerUI, ns)
    end
end

function ns:InitMSPProtocol()
    ns.db = ns.db or PadRPDB or {}
    ns.db.mspCache = ns.db.mspCache or {}
    ns.mspCache = ns.db.mspCache
    ns.mspStats = ns.mspStats or { sent = 0, received = 0, liveReplies = 0, lastReplyFrom = "None" }

    local hasMSP = (type(_G.msp) == "table" and type(_G.msp.Request) == "function")
    local hasChomp = (type(_G.AddOn_Chomp) == "table")

    if hasMSP then
        if type(_G.msp.callback) == "table" and type(_G.msp.callback.received) == "table" then
            table.insert(_G.msp.callback.received, OnLibMSPReceived)
        end
        if ns.SyncMSP then SafeCall(ns.SyncMSP, ns) end
        local totalCached = 0
        if ns.ImportAllKnownFromTRP3AndMSP then
            local okI, _, tc = pcall(ns.ImportAllKnownFromTRP3AndMSP, ns)
            if okI then totalCached = tc or 0 end
        end
        ns:LogNet("INIT", "ff81c995", string.format("Native LibMSP + Chomp ready (Chomp=%s, Cached=%d).", hasChomp and "YES" or "NO", totalCached))
    else
        ns:LogNet("ERROR", "fff28b82", "LibMSP NOT FOUND! Copy ChatThrottleLib, Chomp, and LibMSP into PadRP\\Libs\\.")
        print("|cfff28b82[PadRP]|r LibMSP not found in PadRP\\Libs\\. Copy ChatThrottleLib, Chomp, and LibMSP from totalRP3\\Libs\\ and /reload.")
    end

    local commFrame = CreateFrame("Frame")
    local commEvents = {
        "PLAYER_ENTERING_WORLD",
        "NAME_PLATE_UNIT_ADDED",
        "PLAYER_TARGET_CHANGED",
        "UPDATE_MOUSEOVER_UNIT",
        "GROUP_ROSTER_UPDATE",
        "CHAT_MSG_SAY",
        "CHAT_MSG_EMOTE",
        "CHAT_MSG_TEXT_EMOTE",
        "CHAT_MSG_YELL",
        "CHAT_MSG_WHISPER",
        "CHAT_MSG_ADDON",
        "CHAT_MSG_ADDON_LOGGED",
    }
    for _, ev in ipairs(commEvents) do
        pcall(commFrame.RegisterEvent, commFrame, ev)
    end

    commFrame:SetScript("OnEvent", function(_, event, arg1, arg2, _, arg4)
        if event == "CHAT_MSG_ADDON" or event == "CHAT_MSG_ADDON_LOGGED" then
            if ns.mspSniff and IsSafeVal(arg1) and type(arg1) == "string" and (string.find(arg1, "^MSP", 1, false) or string.find(arg1, "^TRP", 1, false)) then
                local preview = SanitizeWirePreview(arg2)
                local senderLabel = IsSafeVal(arg4) and tostring(arg4) or "?"
                ns:LogNet(event == "CHAT_MSG_ADDON_LOGGED" and "WIRE LOG" or "WIRE STD", "fffdd663", string.format("[%s] %s: %s", arg1, senderLabel, preview))
            end
        elseif event == "PLAYER_ENTERING_WORLD" then
            if C_Timer and C_Timer.After then
                C_Timer.After(2.5, function()
                    SafeCall(ns.BackgroundSweepNearby, ns, false)
                end)
            end
        elseif event == "NAME_PLATE_UNIT_ADDED" then
            if IsSafeVal(arg1)
                and SafeUnitBool(UnitExists, arg1)
                and SafeUnitBool(UnitIsPlayer, arg1)
                and SafeUnitBool(UnitIsFriend, "player", arg1)
                and not SafeUnitBool(UnitIsUnit, arg1, "player") then
                EnqueuePassiveScan(arg1, false)
            end
        elseif event == "PLAYER_TARGET_CHANGED" then
            if SafeUnitBool(UnitExists, "target")
                and SafeUnitBool(UnitIsPlayer, "target")
                and not SafeUnitBool(UnitIsUnit, "target", "player") then
                SafeCall(ns.RequestUnitMSP, ns, "target", true, false)
            end
            if ns.RefreshTargetHUD then SafeCall(ns.RefreshTargetHUD, ns) end
            if ns.RefreshDossierWindow then SafeCall(ns.RefreshDossierWindow, ns) end
        elseif event == "UPDATE_MOUSEOVER_UNIT" then
            if not (InCombatLockdown and InCombatLockdown())
                and SafeUnitBool(UnitExists, "mouseover")
                and SafeUnitBool(UnitIsPlayer, "mouseover")
                and SafeUnitBool(UnitIsFriend, "player", "mouseover")
                and not SafeUnitBool(UnitIsUnit, "mouseover", "player") then
                SafeCall(ns.RequestUnitMSP, ns, "mouseover", false, false, true)
            end
        elseif event == "GROUP_ROSTER_UPDATE" then
            pcall(FlushStaleUnitTokensFromQueue)
            if IsInGroup and IsInGroup() then
                SafeCall(ns.BackgroundSweepNearby, ns, false)
            end
        elseif event == "CHAT_MSG_WHISPER" then
            if IsSafeVal(arg2) and type(arg2) == "string" and arg2 ~= "" and not (InCombatLockdown and InCombatLockdown()) then
                SafeCall(ns.RequestUnitMSP, ns, arg2, true, false, true)
            end
        elseif event == "CHAT_MSG_SAY" or event == "CHAT_MSG_EMOTE" or event == "CHAT_MSG_TEXT_EMOTE" or event == "CHAT_MSG_YELL" then
            if IsSafeVal(arg2) and type(arg2) == "string" and arg2 ~= "" and not (InCombatLockdown and InCombatLockdown()) then
                EnqueuePassiveScan(arg2, false)
            end
        end
    end)
end