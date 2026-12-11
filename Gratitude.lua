local _, ns = ...

local recentThanks = {}
local recentEventDedup = {}
local sessionThanked = {}
local knownAuraExpirations = {}
local lastPhraseUsed = ""
ns.lastHelper = nil

-- Synchronous engine-block detection so protected-action blocks don't fake-succeed
local checkingActionBlock = false
local wasActionBlocked = false

ns.GratitudeConfig = {
    defaultMode = "DEFAULT_NO_WHISPER",
    modes = { "DEFAULT_NO_WHISPER", "DO_EMOTE", "MANUAL", "OFF" },
    modeLabels = {
        DEFAULT_NO_WHISPER = "Smart Auto (/thank Auto, Custom /e Pool on Quick-Thank)",
        DO_EMOTE           = "Blizzard Voice Emote (/thank Only)",
        MANUAL             = "Manual Only (Custom /e Pool via Quick-Thank Bind)",
        OFF                = "Disabled (Off)",
    },
    pools = {
        { key = "IC",      label = "1. In-Character: Buffs & Heals (IC)",       field = "icPhrases" },
        { key = "OOC",     label = "2. Out-of-Character: Buffs & Heals (OOC)",  field = "oocPhrases" },
        { key = "RES",     label = "3. Resurrections (Combat & Spirit Res)",    field = "resPhrases" },
        { key = "SUMMON",  label = "4. Warlock Summons & Soulstones",           field = "summonPhrases" },
        { key = "SPECIAL", label = "5. Portals, Healthstones & Major Cooldowns", field = "specialPhrases" },
    },
}

local MODES = ns.GratitudeConfig.modes
local MODE_LABELS = ns.GratitudeConfig.modeLabels

local function DebugLog(...)
    if _G.PadRP_GratDebug then
        print("|cfffdd663[PadRP Grat]|r", ...)
    end
end

local function IsSafeValue(v)
    if v == nil then return false end
    if type(issecretvalue) == "function" and issecretvalue(v) then
        return false
    end
    return true
end

local function SafeString(v)
    if not IsSafeValue(v) or type(v) ~= "string" then return nil end
    return v
end

local function SafeNumber(v)
    if not IsSafeValue(v) or type(v) ~= "number" then return nil end
    return v
end

local function SafeBool(v)
    if not IsSafeValue(v) then return false end
    return v == true
end

function ns:NormalizeGratitudeMode(rawMode)
    local fallback = ns.GratitudeConfig.defaultMode or "DEFAULT_NO_WHISPER"
    local m = tostring(rawMode or fallback)
    if m == "SMART" or m == "AUTO_EMOTE" or m == "WHISPER" or m == "AUTO_WHISPER" then
        return fallback
    end
    return MODE_LABELS[m] and m or fallback
end

local function NormalizeGratitudeMode(rawMode)
    return ns:NormalizeGratitudeMode(rawMode)
end

local function NormalizeUnitName(rawName)
    local cleanRaw = SafeString(rawName)
    if not cleanRaw or cleanRaw == "" then return nil end
    local localRealm = GetNormalizedRealmName and GetNormalizedRealmName()
    if not localRealm or localRealm == "" then
        localRealm = string.gsub(GetRealmName() or "Realm", "%s+", "")
    end
    local shortName, realmPart = strsplit("-", cleanRaw)
    if realmPart and realmPart ~= "" then
        local cleanRealm = string.gsub(realmPart, "%s+", "")
        if string.lower(cleanRealm) ~= string.lower(localRealm) then
            return shortName .. "-" .. cleanRealm
        end
    end
    return shortName
end

local function IsInMyGroup(cleanTarget, sourceUnit)
    if sourceUnit then
        if string.match(sourceUnit, "^party%d+$") or string.match(sourceUnit, "^raid%d+$") then
            return true
        end
        if UnitInParty then
            local ok, inP = pcall(UnitInParty, sourceUnit)
            if ok and SafeBool(inP) then return true end
        end
        if UnitInRaid then
            local ok, inR = pcall(UnitInRaid, sourceUnit)
            if ok and SafeBool(inR) then return true end
        end
    end
    if not cleanTarget or cleanTarget == "" then return false end
    local shortName = strsplit("-", cleanTarget)
    if UnitInParty then
        local ok1, inP1 = pcall(UnitInParty, cleanTarget)
        if ok1 and SafeBool(inP1) then return true end
    end
    if UnitInRaid then
        local ok1, inR1 = pcall(UnitInRaid, cleanTarget)
        if ok1 and SafeBool(inR1) then return true end
    end
    if shortName and shortName ~= cleanTarget then
        if UnitInParty then
            local ok2, inP2 = pcall(UnitInParty, shortName)
            if ok2 and SafeBool(inP2) then return true end
        end
        if UnitInRaid then
            local ok2, inR2 = pcall(UnitInRaid, shortName)
            if ok2 and SafeBool(inR2) then return true end
        end
    end
    return false
end

local function UnitTokenMatchesName(unitToken, cleanTarget)
    if not unitToken or not cleanTarget then return false end
    local okEx, ex = pcall(UnitExists, unitToken)
    if not okEx or not SafeBool(ex) then return false end
    local okPl, isPl = pcall(UnitIsPlayer, unitToken)
    if not okPl or not SafeBool(isPl) then return false end
    local okMe, isMe = pcall(UnitIsUnit, unitToken, "player")
    if not okMe or SafeBool(isMe) then return false end

    local okFull, fullName = pcall(function()
        return (GetUnitName and GetUnitName(unitToken, true)) or UnitName(unitToken)
    end)
    local normFull = okFull and NormalizeUnitName(fullName) or nil
    if normFull and string.lower(normFull) == string.lower(cleanTarget) then
        return true
    end

    local okShort, shortName = pcall(UnitName, unitToken)
    local safeShort = okShort and SafeString(shortName) or nil
    local targetShort = strsplit("-", cleanTarget)
    if safeShort and targetShort and string.lower(safeShort) == string.lower(targetShort) then
        return true
    end
    return false
end

local function ResolveLiveUnitToken(cleanTarget)
    if not cleanTarget or cleanTarget == "" then return nil end
    if UnitTokenMatchesName("target", cleanTarget) then return "target" end
    if UnitTokenMatchesName("softfriend", cleanTarget) then return "softfriend" end
    if UnitTokenMatchesName("mouseover", cleanTarget) then return "mouseover" end
    if UnitTokenMatchesName("focus", cleanTarget) then return "focus" end

    for i = 1, 4 do
        local u = "party" .. i
        if UnitTokenMatchesName(u, cleanTarget) then return u end
    end
    if IsInRaid and IsInRaid() then
        for i = 1, 40 do
            local u = "raid" .. i
            if UnitTokenMatchesName(u, cleanTarget) then return u end
        end
    end
    for i = 1, 40 do
        local u = "nameplate" .. i
        if UnitTokenMatchesName(u, cleanTarget) then return u end
    end
    return nil
end

function ns:GetGratitudeModeLabel()
    local activeMode = NormalizeGratitudeMode(ns.db and ns.db.gratitude and ns.db.gratitude.mode)
    return MODE_LABELS[activeMode] or activeMode
end

function ns:CycleGratitudeMode()
    ns.db.gratitude = ns.db.gratitude or {}
    local cur = NormalizeGratitudeMode(ns.db.gratitude.mode)
    local idx = 1
    for i, m in ipairs(MODES) do
        if m == cur then
            idx = (i % #MODES) + 1
            break
        end
    end
    ns.db.gratitude.mode = MODES[idx]
    if ns.SnapshotActiveProfile then ns:SnapshotActiveProfile() end
    print("|cff8ab4f8[PadRP]|r Gratitude Mode: |cfffdd663" .. ns:GetGratitudeModeLabel() .. "|r")
    if ns.RefreshControllerUI then ns:RefreshControllerUI() end
end

local function ClassifySpellCategory(subEvent, spellName)
    local s = string.lower(SafeString(spellName) or "")
    if subEvent == "SPELL_RESURRECT"
        or string.find(s, "resurrection", 1, true)
        or string.find(s, "redemption", 1, true)
        or string.find(s, "rebirth", 1, true)
        or string.find(s, "ancestral spirit", 1, true)
        or string.find(s, "revive", 1, true)
        or string.find(s, "reincarnation", 1, true) then
        return "RES"
    end
    if string.find(s, "summon", 1, true)
        or string.find(s, "ritual of", 1, true)
        or string.find(s, "soulstone", 1, true) then
        return "SUMMON"
    end
    if string.find(s, "portal:", 1, true)
        or string.find(s, "innervate", 1, true)
        or string.find(s, "power infusion", 1, true)
        or string.find(s, "fear ward", 1, true)
        or string.find(s, "divine intervention", 1, true)
        or string.find(s, "blessing of protection", 1, true)
        or string.find(s, "healthstone", 1, true)
        or string.find(s, "refreshment", 1, true) then
        return "SPECIAL"
    end
    return "STANDARD"
end

local function PickRandomPhrase(category)
    local g = (ns.db and ns.db.gratitude) or {}
    local pool

    if category == "RES" then
        pool = g.resPhrases
    elseif category == "SUMMON" then
        pool = g.summonPhrases
    elseif category == "SPECIAL" then
        pool = g.specialPhrases
    else
        local isIC = (ns.profile and ns.profile.isIC) and true or false
        pool = isIC and g.icPhrases or g.oocPhrases
    end

    if not pool or type(pool) ~= "table" or #pool == 0 then
        pool = { "nods respectfully to %name in gratitude for the %spell." }
    end

    local idx = math.random(1, #pool)
    if #pool > 1 and pool[idx] == lastPhraseUsed then
        idx = (idx % #pool) + 1
    end
    local chosen = pool[idx]
    lastPhraseUsed = chosen
    return chosen
end

local function SafeExecuteProtected(fn, ...)
    checkingActionBlock = true
    wasActionBlocked = false
    local ok = pcall(fn, ...)
    checkingActionBlock = false
    if not ok or wasActionBlocked then
        DebugLog("Protected call blocked/failed. ok=", tostring(ok), "blocked=", tostring(wasActionBlocked))
        return false
    end
    return true
end

function ns:PerformThank(targetRawName, spellLabel, isManualHardwarePress, category)
    local cleanTarget = NormalizeUnitName(targetRawName)
    if not cleanTarget then return false end

    ns.db.gratitude = ns.db.gratitude or {}
    local mode = NormalizeGratitudeMode(ns.db.gratitude.mode)
    ns.db.gratitude.mode = mode

    if mode == "OFF" then return false end
    if mode == "MANUAL" and not isManualHardwarePress then
        return false
    end

    local unitToken = ResolveLiveUnitToken(cleanTarget)
    local emoteTarget = unitToken or cleanTarget
    local sentOk = false

    -- Custom /e pool messages require a hardware keypress on modern clients; automatic timers always use DoEmote("THANK")
    if (mode == "DEFAULT_NO_WHISPER" or mode == "MANUAL") and isManualHardwarePress then
        local template = PickRandomPhrase(category or "STANDARD")
        local formatted = (ns.FormatTokens and ns:FormatTokens(template, cleanTarget, spellLabel or "aid"))
            or string.format("thanks %s for the %s.", cleanTarget, spellLabel or "aid")
        sentOk = SafeExecuteProtected(SendChatMessage, formatted, "EMOTE")
        if not sentOk then
            sentOk = SafeExecuteProtected(DoEmote, "THANK", emoteTarget)
        end
    else
        sentOk = SafeExecuteProtected(DoEmote, "THANK", emoteTarget)
    end

    if not sentOk then
        DebugLog("PerformThank failed for", cleanTarget, "mode=", mode, "targetArg=", tostring(emoteTarget))
    end
    return sentOk
end

function ns:QuickThankAction()
    local mode = NormalizeGratitudeMode(ns.db and ns.db.gratitude and ns.db.gratitude.mode)
    if mode == "OFF" then return end

    local now = GetTime()
    if ns.lastHelper and (now - ns.lastHelper.time) < 20 then
        ns:PerformThank(ns.lastHelper.name, ns.lastHelper.spellName, true, ns.lastHelper.category)
        return
    end

    if UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player") then
        local targetName = (GetUnitName and GetUnitName("target", true)) or UnitName("target")
        ns:PerformThank(targetName, "assistance", true, "STANDARD")
    elseif ns.lastHelper and (now - ns.lastHelper.time) < 180 then
        ns:PerformThank(ns.lastHelper.name, ns.lastHelper.spellName, true, ns.lastHelper.category)
    else
        SafeExecuteProtected(DoEmote, "THANK")
    end
end

local function QueueGratitudeForHelper(sourceKey, sourceName, matchedAction, category, sourceUnit)
    local g = ns.db and ns.db.gratitude
    if not g then return end
    local mode = NormalizeGratitudeMode(g.mode)
    g.mode = mode
    if mode == "OFF" then
        DebugLog("Skipped (mode=OFF)")
        return
    end

    local cleanTarget = NormalizeUnitName(sourceName)
    if not cleanTarget then
        DebugLog("Skipped (empty/secret sourceName)")
        return
    end

    if g.ignoreParty and IsInMyGroup(cleanTarget, sourceUnit) then
        DebugLog("Skipped (ignoreParty):", cleanTarget, matchedAction)
        return
    end

    local safeKey = SafeString(sourceKey)
    local cooldownKey = safeKey or string.lower(cleanTarget)
    local now = GetTime()

    local dedupKey = string.lower(cleanTarget) .. ":" .. tostring(category or "STANDARD")
    if recentEventDedup[dedupKey] and (now - recentEventDedup[dedupKey]) < 3.0 then
        DebugLog("Skipped (3s dedup):", cleanTarget, matchedAction)
        return
    end
    recentEventDedup[dedupKey] = now

    ns.lastHelper = {
        name = cleanTarget,
        spellName = matchedAction,
        category = category,
        time = now,
    }
    if ns.RefreshTargetHUD then pcall(ns.RefreshTargetHUD, ns) end

    if mode == "MANUAL" then
        local displayName = (ns.GetUnitRPName and ns:GetUnitRPName(cleanTarget, true)) or cleanTarget
        print(string.format("|cff8ab4f8[PadRP]|r %s cast |cfffdd663%s|r on you. Press Quick-Thank to respond!", displayName, matchedAction))
        return
    end

    if g.oncePerSession and sessionThanked[cooldownKey] and category == "STANDARD" then
        DebugLog("Skipped (1x/Sess already thanked):", cleanTarget)
        return
    end

    local lastTime = recentThanks[cooldownKey] or 0
    local cd = g.cooldown or 60
    if category ~= "RES" and (now - lastTime) < cd then
        DebugLog(string.format("Skipped (cooldown %.0fs left):", cd - (now - lastTime)), cleanTarget)
        return
    end

    DebugLog("Queued auto-thank in 1.2s for:", cleanTarget, matchedAction, "mode=", mode)

    local function ExecuteAutoThank()
        local ok = ns:PerformThank(cleanTarget, matchedAction, false, category)
        if ok then
            recentThanks[cooldownKey] = GetTime()
            sessionThanked[cooldownKey] = true
        end
    end

    if C_Timer and C_Timer.After then
        C_Timer.After(1.2, ExecuteAutoThank)
    else
        ExecuteAutoThank()
    end
end

local function HandleCombatLogEventInternal()
    local g = ns.db and ns.db.gratitude
    if not g or NormalizeGratitudeMode(g.mode) == "OFF" or not CombatLogGetCurrentEventInfo then
        return
    end

    local ok, _, rawSubEvent, _, rawSourceGUID, rawSourceName, rawSourceFlags, _, rawDestGUID, _, _, _, _, rawSpellName, _, rawArg15, rawArg16 = pcall(CombatLogGetCurrentEventInfo)
    if not ok then return end

    local subEvent = SafeString(rawSubEvent)
    local sourceGUID = SafeString(rawSourceGUID)
    local sourceName = SafeString(rawSourceName)
    local sourceFlags = SafeNumber(rawSourceFlags)
    local destGUID = SafeString(rawDestGUID)
    local spellName = SafeString(rawSpellName)
    local playerGUID = SafeString(UnitGUID("player"))

    if not subEvent or not playerGUID or destGUID ~= playerGUID or sourceGUID == playerGUID or not sourceName then
        return
    end
    if sourceFlags then
        if bit.band(sourceFlags, COMBATLOG_OBJECT_TYPE_PLAYER) == 0 then return end
        if bit.band(sourceFlags, COMBATLOG_OBJECT_REACTION_FRIENDLY) == 0 then return end
    end

    local category = ClassifySpellCategory(subEvent, spellName)
    local matchedAction = nil

    if subEvent == "SPELL_RESURRECT" and g.thankRes then
        matchedAction = spellName or "resurrection"
        category = "RES"
    elseif (subEvent == "SPELL_AURA_APPLIED" or subEvent == "SPELL_AURA_REFRESH") and SafeString(rawArg15) == "BUFF" then
        if (category == "SUMMON" or category == "SPECIAL") and g.thankSpecial then
            matchedAction = spellName or "aid"
        elseif g.thankBuffs then
            matchedAction = spellName or "buff"
        end
    elseif subEvent == "SPELL_HEAL" and g.thankHeals and not (InCombatLockdown and InCombatLockdown()) then
        local healAmount = SafeNumber(rawArg15)
        local overhealAmount = SafeNumber(rawArg16) or 0
        local maxHP = SafeNumber(UnitHealthMax("player"))
        if healAmount and maxHP and maxHP > 0 then
            local effectiveHeal = math.max(0, healAmount - overhealAmount)
            local healPct = (effectiveHeal / maxHP) * 100
            if healPct >= (g.minHealPercent or 15) then
                matchedAction = spellName or "heal"
            end
        end
    end

    if matchedAction then
        DebugLog("CLEU matched:", sourceName, matchedAction, category)
        QueueGratitudeForHelper(sourceGUID, sourceName, matchedAction, category, nil)
    end
end

local function IsFriendlyOtherPlayerUnit(unitToken)
    if not unitToken or unitToken == "" then return false end
    local okEx, ex = pcall(UnitExists, unitToken)
    if not okEx or not SafeBool(ex) then return false end

    local okPl, isPl = pcall(UnitIsPlayer, unitToken)
    if not okPl or not SafeBool(isPl) then return false end

    local okMe, isMe = pcall(UnitIsUnit, unitToken, "player")
    if not okMe or SafeBool(isMe) then return false end

    local okFr, isFr = pcall(UnitIsFriend, "player", unitToken)
    if not okFr or not SafeBool(isFr) then return false end

    return true
end

local function SeedExistingPlayerAuras()
    if type(wipe) == "function" then
        wipe(knownAuraExpirations)
    else
        knownAuraExpirations = {}
    end
    if not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then return end
    for i = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not ok or not IsSafeValue(aura) or type(aura) ~= "table" then break end
        local id = SafeNumber(aura.auraInstanceID)
        local exp = SafeNumber(aura.expirationTime)
        if id and exp then
            knownAuraExpirations[id] = exp
        end
    end
end

local function HandlePlayerAuraUpdateInternal(updateInfo)
    if not updateInfo or not C_UnitAuras then return end

    if SafeBool(updateInfo.isFullUpdate) then
        SeedExistingPlayerAuras()
        return
    end

    if IsSafeValue(updateInfo.removedAuraInstanceIDs) and type(updateInfo.removedAuraInstanceIDs) == "table" then
        for _, removedID in ipairs(updateInfo.removedAuraInstanceIDs) do
            local id = SafeNumber(removedID)
            if id then knownAuraExpirations[id] = nil end
        end
    end

    local g = ns.db and ns.db.gratitude
    if not g or NormalizeGratitudeMode(g.mode) == "OFF" then return end
    if InCombatLockdown and InCombatLockdown() then
        DebugLog("Skipped UNIT_AURA: in combat")
        return
    end

    local aurasToCheck = {}

    if IsSafeValue(updateInfo.addedAuras) and type(updateInfo.addedAuras) == "table" then
        for _, aura in ipairs(updateInfo.addedAuras) do
            if IsSafeValue(aura) and type(aura) == "table" then
                local id = SafeNumber(aura.auraInstanceID)
                local exp = SafeNumber(aura.expirationTime)
                if id and exp then knownAuraExpirations[id] = exp end
                table.insert(aurasToCheck, aura)
            end
        end
    end

    if IsSafeValue(updateInfo.updatedAuraInstanceIDs) and type(updateInfo.updatedAuraInstanceIDs) == "table"
        and C_UnitAuras.GetAuraDataByAuraInstanceID then
        for _, instanceID in ipairs(updateInfo.updatedAuraInstanceIDs) do
            local id = SafeNumber(instanceID)
            if id then
                local okAura, aura = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, "player", id)
                if okAura and IsSafeValue(aura) and type(aura) == "table" then
                    local newExp = SafeNumber(aura.expirationTime)
                    local oldExp = knownAuraExpirations[id]
                    if newExp then
                        knownAuraExpirations[id] = newExp
                        if (not oldExp) or (newExp > (oldExp + 1.5)) then
                            table.insert(aurasToCheck, aura)
                        end
                    else
                        table.insert(aurasToCheck, aura)
                    end
                end
            end
        end
    end

    for _, aura in ipairs(aurasToCheck) do
        local spellName = SafeString(aura.name) or "buff"
        local isExplicitDebuff = IsSafeValue(aura.isHelpful) and (aura.isHelpful == false)
        local sourceUnit = SafeString(aura.sourceUnit)
        local duration = SafeNumber(aura.duration)

        if isExplicitDebuff then
            DebugLog("UNIT_AURA ignored (debuff isHelpful=false):", spellName)
        elseif not sourceUnit then
            DebugLog("UNIT_AURA ignored (sourceUnit nil/secret):", spellName)
        elseif duration and duration == 0 then
            DebugLog("UNIT_AURA ignored (passive duration=0):", spellName, sourceUnit)
        elseif not IsFriendlyOtherPlayerUnit(sourceUnit) then
            DebugLog("UNIT_AURA ignored (sourceUnit not friendly other player):", spellName, sourceUnit)
        else
            local okName, rawCasterName = pcall(function()
                return (GetUnitName and GetUnitName(sourceUnit, true)) or UnitName(sourceUnit)
            end)
            local okGuid, rawCasterGUID = pcall(UnitGUID, sourceUnit)
            local casterName = okName and SafeString(rawCasterName) or nil
            local casterGUID = okGuid and SafeString(rawCasterGUID) or nil

            if casterName then
                local category = ClassifySpellCategory("SPELL_AURA_APPLIED", spellName)
                if (category == "SUMMON" or category == "SPECIAL") and g.thankSpecial then
                    QueueGratitudeForHelper(casterGUID, casterName, spellName, category, sourceUnit)
                elseif g.thankBuffs then
                    QueueGratitudeForHelper(casterGUID, casterName, spellName, category, sourceUnit)
                else
                    DebugLog("UNIT_AURA ignored (thankBuffs=false):", casterName, spellName)
                end
            else
                DebugLog("UNIT_AURA ignored (casterName unreadable/secret for unit):", sourceUnit, spellName)
            end
        end
    end
end

function ns:InitGratitude()
    ns.db.gratitude = ns.db.gratitude or {}
    ns.db.gratitude.mode = NormalizeGratitudeMode(ns.db.gratitude.mode)
    if ns.CreateBindButton then
        pcall(ns.CreateBindButton, ns, "PadRP_QuickThankButton", function() ns:QuickThankAction() end)
    end

    pcall(SeedExistingPlayerAuras)

    local frame = CreateFrame("Frame")
    local events = {
        "PLAYER_ENTERING_WORLD",
        "COMBAT_LOG_EVENT_UNFILTERED",
        "UNIT_AURA",
        "RESURRECT_REQUEST",
        "CONFIRM_SUMMON",
        "ADDON_ACTION_BLOCKED",
    }
    for _, ev in ipairs(events) do
        local okReg, errReg = pcall(frame.RegisterEvent, frame, ev)
        if not okReg then
            DebugLog("RegisterEvent blocked/failed for", ev, tostring(errReg))
        end
    end

    frame:SetScript("OnEvent", function(_, event, arg1, arg2)
        if event == "ADDON_ACTION_BLOCKED" then
            if checkingActionBlock and arg1 == ns.AddonName then
                wasActionBlocked = true
            end
            return
        elseif event == "PLAYER_ENTERING_WORLD" then
            pcall(SeedExistingPlayerAuras)
        elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
            pcall(HandleCombatLogEventInternal)
        elseif event == "UNIT_AURA" and SafeString(arg1) == "player" then
            pcall(HandlePlayerAuraUpdateInternal, arg2)
        elseif event == "RESURRECT_REQUEST" then
            local g = ns.db and ns.db.gratitude
            local caster = SafeString(arg1)
            if g and g.thankRes and caster and caster ~= "" then
                pcall(QueueGratitudeForHelper, nil, caster, "resurrection", "RES", nil)
            end
        elseif event == "CONFIRM_SUMMON" then
            local g = ns.db and ns.db.gratitude
            if g and g.thankSpecial then
                local okS, summoner = pcall(function()
                    if C_SummonInfo and C_SummonInfo.GetSummonConfirmSummoner then
                        return C_SummonInfo.GetSummonConfirmSummoner()
                    elseif GetSummonConfirmSummoner then
                        return GetSummonConfirmSummoner()
                    end
                    return nil
                end)
                local safeSummoner = okS and SafeString(summoner) or nil
                if safeSummoner and safeSummoner ~= "" then
                    pcall(QueueGratitudeForHelper, nil, safeSummoner, "summon", "SUMMON", nil)
                end
            end
        end
    end)
end