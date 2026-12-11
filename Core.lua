local addonName, ns = ...
ns.AddonName = addonName

if type(_G.BINDING_HEADER_PADRP) ~= "string" then
    _G.BINDING_HEADER_PADRP = "PadRP (Controller)"
end

local BINDING_CLICK_LABELS = {
    BINDING_NAME_CLICK_PadRP_ToggleUIButton_LeftButton = "Open / Close PadRP Menu",
    BINDING_NAME_CLICK_PadRP_QuickThankButton_LeftButton = "Quick Thank Target / Last Helper",
    BINDING_NAME_CLICK_PadRP_InspectTargetButton_LeftButton = "Inspect Target RP & Action Deck",
    BINDING_NAME_CLICK_PadRP_ToggleICButton_LeftButton = "Toggle IC / OOC Status",
    BINDING_NAME_CLICK_PadRP_CycleWalkUpButton_LeftButton = "Cycle Walk-Up RP Flag (Open / Ask / Closed)",
    BINDING_NAME_CLICK_PadRP_ToggleWalkButton_LeftButton = "Toggle RP Walk / Run Speed",
}

for globalName, labelText in pairs(BINDING_CLICK_LABELS) do
    if type(_G[globalName]) ~= "string" then
        _G[globalName] = labelText
    end
end

local defaultSettings = {
    ui = {
        scale = 1.0,
        width = 680,
        height = 560,
        theme = "MODERN",
        highContrastFocus = false,
        showTargetHUD = true,
        toastHoldDuration = 0.0,
        toastFadeDuration = 0.5,
        rpTooltip = true,
        nameplateClassColors = true,
        nameplateStatusTags = true,
        nameplateStandingCircle = true,
        nameplateStandingStyle = "CIRCLE",
        nameplateStandingColorMode = "7COLOR",
        nameplateRPNames = true,
        devMode = false,
        hudOnlyRP = false,
        hideInCombat = true,
        soundEffects = true,
        showMinimap = true,
        chatRPNames = true,
        autoAFKOOC = true,
        minimapIcon = {
            hide = false,
            minimapPos = 215,
        },
    },
    gratitude = {
        mode = "DEFAULT_NO_WHISPER",
        cooldown = 60,
        oncePerSession = false,
        thankBuffs = true,
        thankHeals = true,
        minHealPercent = 15,
        thankRes = true,
        thankSpecial = true,
        ignoreParty = false,
        useRPNames = true,
        icPhrases = {
            "lingers a moment to offer %name a quiet, appreciative nod as the %spell settles.",
            "glances back toward %name with a brief, genuine smile for the %spell.",
            "steadies their posture as the %spell takes hold, nodding warmly to %name.",
            "pauses just long enough to give %name a respectful nod for the %spell.",
        },
        oocPhrases = {
            "Appreciate the follow-up on that %spell, %name!",
            "Thanks again for the %spell, %name—good looking out!",
            "Much obliged for the %spell, %name, catch you around!",
            "Cheers for the %spell, %name!",
        },
        resPhrases = {
            "draws a slow, steadying breath as %name's %spell brings them back, meeting %name's eyes in thanks.",
            "staggers upright from the %spell and gives %name a weary, grateful nod.",
            "takes a grounded breath as the %spell takes hold, nodding earnestly to %name.",
        },
        summonPhrases = {
            "steps through the rift from %name's %spell, nodding in thanks as they get their bearings.",
            "brushes off the lingering pull of %name's %spell and offers a grateful nod.",
            "finds their footing after the %spell and gives %name a quick nod of thanks.",
        },
        specialPhrases = {
            "pauses to give %name a clean, appreciative nod for the timely %spell.",
            "acknowledges %name with a brief nod as the %spell comes through.",
            "offers %name a quick nod of thanks for the %spell.",
        },
    },
    currentlyPresets = {
        "Available for walk-up RP.",
        "Traveling the road.",
        "Resting at the tavern.",
        "Deep in thought.",
        "Looking for work / contracts.",
        "Busy / In combat.",
    },
}

ns.defaultSettings = defaultSettings

local DEFAULT_GLANCE_ICONS = {
    "INV_Misc_Book_09",
    "INV_Sword_04",
    "INV_Jewelry_Ring_03",
    "INV_Scroll_02",
    "INV_Misc_Lantern_01",
}

local WALKUP_ORDER = { "WELCOME", "ASK", "CLOSED" }
local WALKUP_LABELS = {
    WELCOME = "Walk-Ups Welcome",
    ASK     = "Ask / Whisper First",
    CLOSED  = "No Walk-Ups (Closed)",
}

local RELATIONSHIP_ORDER = { "0", "1", "2", "3", "4", "5" }
local RELATIONSHIP_LABELS = {
    ["0"] = "Not Specified",
    ["1"] = "Single",
    ["2"] = "Taken",
    ["3"] = "Married",
    ["4"] = "Divorced",
    ["5"] = "Widowed",
}

local RPSTYLE_ORDER = { "1", "2", "3", "4" }
local RPSTYLE_LABELS = {
    ["0"] = "Not Specified",
    ["1"] = "Normal",
    ["2"] = "Casual",
    ["3"] = "Full-Time",
    ["4"] = "Newcomer / Beginner",
}

local function SanitizeFontText(str)
    if type(str) ~= "string" then return str end
    str = string.gsub(str, "\226\128\148", "-")
    str = string.gsub(str, "\226\128\147", "-")
    str = string.gsub(str, "\226\128\162", "*")
    return str
end

local function SanitizeList(list)
    if type(list) ~= "table" then return end
    for i, val in ipairs(list) do
        list[i] = SanitizeFontText(val)
    end
end

local function CopyTableDeep(src)
    if type(src) ~= "table" then return src end
    local copy = {}
    for k, v in pairs(src) do
        if type(v) == "table" then
            copy[k] = CopyTableDeep(v)
        else
            copy[k] = v
        end
    end
    return copy
end

local function CopyTableShallow(src)
    return CopyTableDeep(src)
end

function ns:GetPlayerCharKey()
    local name = UnitName("player")
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if not realm or realm == "" then
        realm = string.gsub(GetRealmName() or "Realm", "%s+", "")
    end
    if not name or name == "" or name == "Unknown" then
        return "DefaultPlayer-" .. realm
    end
    return name .. "-" .. realm
end

local function GetCharProfileBucket(charKey)
    ns.db = ns.db or {}
    ns.db.charProfiles = ns.db.charProfiles or {}
    local key = charKey or ns:GetPlayerCharKey()

    if type(ns.db.charProfiles[key]) ~= "table" then
        ns.db.charProfiles[key] = {
            profiles = {},
            activeProfileId = nil,
            profileBackups = {},
        }
    end

    local bucket = ns.db.charProfiles[key]
    bucket.profiles = bucket.profiles or {}
    bucket.profileBackups = bucket.profileBackups or {}
    return bucket
end

local function SyncProfileFields(p)
    if type(p) ~= "table" then return p end

    local function CleanText(val)
        local str = tostring(val or "")
        return SanitizeFontText(str)
    end

    if p.oocNotes == nil and p.oocInfo ~= nil then
        p.oocNotes = CleanText(p.oocInfo)
    elseif p.oocInfo == nil and p.oocNotes ~= nil then
        p.oocInfo = CleanText(p.oocNotes)
    else
        local baseOOC = p.oocNotes
        if baseOOC == nil then baseOOC = p.oocInfo end
        if baseOOC == nil then baseOOC = "" end
        local cleanOOC = CleanText(baseOOC)
        p.oocNotes = cleanOOC
        p.oocInfo = cleanOOC
    end

    p.gender         = tostring(p.gender or "")
    p.classColorHex  = tostring(p.classColorHex or "")
    p.nameColorHex   = tostring(p.nameColorHex or "")
    p.eyeColorHex    = tostring(p.eyeColorHex or "")
    p.facialFeatures = tostring(p.facialFeatures or "")
    p.tattoos        = tostring(p.tattoos or "")
    p.voiceReference = tostring(p.voiceReference or "")

    if p.lgbtqFriendly == nil then p.lgbtqFriendly = true end
    if p.erpFriendly   == nil then p.erpFriendly = false end
    if p.mdni          == nil then p.mdni = false end
    if type(p.rpStyleTopics) ~= "table" then
        p.rpStyleTopics = {}
    end

    if type(p.gratitude) ~= "table" then
        p.gratitude = CopyTableDeep(defaultSettings.gratitude)
    end
    SanitizeList(p.gratitude.icPhrases)
    SanitizeList(p.gratitude.oocPhrases)
    SanitizeList(p.gratitude.resPhrases)
    SanitizeList(p.gratitude.summonPhrases)
    SanitizeList(p.gratitude.specialPhrases)

    if type(p.flyout) ~= "table" then
        p.flyout = {}
    end

    return p
end

function ns:CreateBlankProfile(profileName)
    local p = {
        profileName = profileName or "New Profile",
        icon = "INV_Helmet_46",
        titlePrefix = "",
        firstName = "",
        lastName = "",
        title = "",
        nickname = "",
        houseName = "",
        motto = "",
        pronouns = "",
        race = "",
        class = "",
        gender = "",
        age = "",
        height = "",
        weight = "",
        eyeColor = "",
        eyeColorHex = "",
        classColorHex = "",
        nameColorHex = "",
        birthplace = "",
        residence = "",
        facialFeatures = "",
        tattoos = "",
        voiceReference = "",
        relationship = "0",
        rpStyle = "1",
        currently = "",
        oocNotes = "",
        oocInfo = "",
        description = "",
        history = "",
        rpStyleTopics = {},
        lgbtqFriendly = true,
        erpFriendly = false,
        mdni = false,
        glances = {
            { icon = DEFAULT_GLANCE_ICONS[1], title = "", detail = "" },
            { icon = DEFAULT_GLANCE_ICONS[2], title = "", detail = "" },
            { icon = DEFAULT_GLANCE_ICONS[3], title = "", detail = "" },
            { icon = DEFAULT_GLANCE_ICONS[4], title = "", detail = "" },
            { icon = DEFAULT_GLANCE_ICONS[5], title = "", detail = "" },
        },
        gratitude = CopyTableDeep(defaultSettings.gratitude),
        flyout = {},
        isIC = true,
        walkUp = "WELCOME",
        presetIndex = 1,
    }
    return SyncProfileFields(p)
end

local function EnsureProfileStructure(p)
    if type(p) ~= "table" then return end
    p.profileName  = p.profileName or "Main Character"
    p.icon         = (p.icon and p.icon ~= "") and p.icon or "INV_Helmet_46"
    p.titlePrefix  = p.titlePrefix or ""
    p.firstName    = p.firstName or ""
    p.lastName     = p.lastName or ""
    p.title        = p.title or ""
    p.nickname     = p.nickname or ""
    p.houseName    = p.houseName or ""
    p.motto        = p.motto or ""
    p.pronouns     = p.pronouns or ""
    p.race         = p.race or ""
    p.class        = p.class or ""
    p.age          = p.age or ""
    p.height       = p.height or ""
    p.weight       = p.weight or ""
    p.eyeColor     = p.eyeColor or ""
    p.birthplace   = p.birthplace or ""
    p.residence    = p.residence or ""
    p.relationship = RELATIONSHIP_LABELS[tostring(p.relationship or "0")] and tostring(p.relationship) or "0"
    p.rpStyle      = RPSTYLE_LABELS[tostring(p.rpStyle or "1")] and tostring(p.rpStyle) or "1"
    p.currently    = SanitizeFontText(p.currently or "")
    p.description  = p.description or ""
    p.history      = p.history or ""
    if p.isIC == nil then p.isIC = true end
    if p.walkUp ~= "WELCOME" and p.walkUp ~= "ASK" and p.walkUp ~= "CLOSED" then
        p.walkUp = "WELCOME"
    end
    p.glances = p.glances or {}
    for i = 1, 5 do
        p.glances[i] = p.glances[i] or { icon = DEFAULT_GLANCE_ICONS[i], title = "", detail = "" }
        p.glances[i].icon   = p.glances[i].icon or DEFAULT_GLANCE_ICONS[i]
        p.glances[i].title  = p.glances[i].title or ""
        p.glances[i].detail = p.glances[i].detail or ""
    end
    return SyncProfileFields(p)
end

local function BindProfileSettings(p)
    if not ns.db or type(p) ~= "table" then return end
    SyncProfileFields(p)
    ns.db.gratitude = p.gratitude
    ns.db.flyout = p.flyout
end

local function ProfileHasContent(p)
    if type(p) ~= "table" then return false end
    if (p.lastName and p.lastName ~= "")
        or (p.titlePrefix and p.titlePrefix ~= "")
        or (p.title and p.title ~= "")
        or (p.houseName and p.houseName ~= "")
        or (p.nickname and p.nickname ~= "")
        or (p.motto and p.motto ~= "")
        or (p.birthplace and p.birthplace ~= "")
        or (p.residence and p.residence ~= "")
        or (p.description and p.description ~= "")
        or (p.history and p.history ~= "")
        or (p.oocNotes and p.oocNotes ~= "")
        or (p.oocInfo and p.oocInfo ~= "")
        or (p.age and p.age ~= "") then
        return true
    end
    if type(p.glances) == "table" then
        for i = 1, 5 do
            if p.glances[i] and ((p.glances[i].title and p.glances[i].title ~= "") or (p.glances[i].detail and p.glances[i].detail ~= "")) then
                return true
            end
        end
    end
    return false
end

function ns:SnapshotActiveProfile()
    if not ns.db or not ns.profile or not ns.activeProfileId then return end
    SyncProfileFields(ns.profile)
    BindProfileSettings(ns.profile)
    local bucket = GetCharProfileBucket()
    if ProfileHasContent(ns.profile) then
        bucket.profileBackups[ns.activeProfileId] = CopyTableShallow(ns.profile)
    end
end

function ns:GetWalkUpLabel(code)
    return WALKUP_LABELS[code or (ns.profile and ns.profile.walkUp) or "WELCOME"] or "Walk-Ups Welcome"
end

function ns:CycleWalkUpStatus()
    if not ns.profile then return "WELCOME" end
    local cur = ns.profile.walkUp or "WELCOME"
    local nextIdx = 1
    for i, code in ipairs(WALKUP_ORDER) do
        if code == cur then
            nextIdx = (i % #WALKUP_ORDER) + 1
            break
        end
    end
    ns.profile.walkUp = WALKUP_ORDER[nextIdx]
    ns:SnapshotActiveProfile()
    if ns.SyncMSP then ns:SyncMSP() end
    return ns.profile.walkUp
end

function ns:GetRelationshipLabel(code)
    local key = tostring(code or (ns.profile and ns.profile.relationship) or "0")
    return RELATIONSHIP_LABELS[key] or "Not Specified"
end

function ns:CycleRelationshipStatus()
    if not ns.profile then return "0" end
    local cur = tostring(ns.profile.relationship or "0")
    local nextIdx = 1
    for i, code in ipairs(RELATIONSHIP_ORDER) do
        if code == cur then
            nextIdx = (i % #RELATIONSHIP_ORDER) + 1
            break
        end
    end
    ns.profile.relationship = RELATIONSHIP_ORDER[nextIdx]
    ns:SnapshotActiveProfile()
    if ns.SyncMSP then ns:SyncMSP() end
    return ns.profile.relationship
end

function ns:GetRPStyleLabel(code)
    local key = tostring(code or (ns.profile and ns.profile.rpStyle) or "1")
    return RPSTYLE_LABELS[key] or "Normal"
end

function ns:CycleRPStyle()
    if not ns.profile then return "1" end
    local cur = tostring(ns.profile.rpStyle or "1")
    local nextIdx = 1
    for i, code in ipairs(RPSTYLE_ORDER) do
        if code == cur then
            nextIdx = (i % #RPSTYLE_ORDER) + 1
            break
        end
    end
    ns.profile.rpStyle = RPSTYLE_ORDER[nextIdx]
    ns:SnapshotActiveProfile()
    if ns.SyncMSP then ns:SyncMSP() end
    return ns.profile.rpStyle
end

local function DeepMergeDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(target[k]) ~= "table" then
                target[k] = {}
            end
            if #v > 0 then
                if #target[k] == 0 then
                    for i, item in ipairs(v) do
                        target[k][i] = item
                    end
                end
            else
                DeepMergeDefaults(target[k], v)
            end
        elseif target[k] == nil then
            target[k] = v
        end
    end
end

function ns:PlayUISound(soundId)
    if ns.db and ns.db.ui and ns.db.ui.soundEffects and PlaySound then
        local id = soundId or (SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) or 856
        pcall(PlaySound, id)
    end
end

function ns:FormatTokens(template, targetRawName, spellName)
    local firstName = ns:GetUnitRPName(targetRawName, true)
    local fullName = ns:GetUnitRPName(targetRawName, false)
    local classStr = "traveler"
    local raceStr = "stranger"

    if UnitExists(targetRawName) then
        classStr = UnitClass(targetRawName) or classStr
        raceStr = UnitRace(targetRawName) or raceStr
    else
        local short = strsplit("-", targetRawName or "")
        if UnitExists(short) then
            classStr = UnitClass(short) or classStr
            raceStr = UnitRace(short) or raceStr
        end
    end

    local out = template or "thanks %name for the %spell."
    out = string.gsub(out, "%%fullname", fullName)
    out = string.gsub(out, "%%name", firstName)
    out = string.gsub(out, "%%spell", spellName or "aid")
    out = string.gsub(out, "%%class", classStr)
    out = string.gsub(out, "%%race", raceStr)
    return SanitizeFontText(out)
end

function ns:SwitchProfile(profileId)
    local charKey = ns:GetPlayerCharKey()
    local bucket = GetCharProfileBucket(charKey)
    if not bucket.profiles[profileId] then return end
    bucket.activeProfileId = profileId
    ns.db.profiles = bucket.profiles
    ns.db.profileBackups = bucket.profileBackups
    ns.activeProfileId = profileId
    ns.profile = bucket.profiles[profileId]
    EnsureProfileStructure(ns.profile)
    BindProfileSettings(ns.profile)
    if ns.LoadProfileIntoUI then ns:LoadProfileIntoUI() end
    if ns.SyncMSP then ns:SyncMSP() end
    if ns.RefreshControllerUI then ns:RefreshControllerUI() end
    if ns.RefreshMinimapButton then ns:RefreshMinimapButton() end
end

function ns:CreateNewProfile()
    local bucket = GetCharProfileBucket()
    local id = "prof_" .. time() .. "_" .. math.random(100, 999)
    local count = 1
    for _ in pairs(bucket.profiles) do count = count + 1 end
    bucket.profiles[id] = ns:CreateBlankProfile("Profile #" .. count)
    ns.db.profiles = bucket.profiles
    ns:SwitchProfile(id)
    print("|cff8ab4f8[PadRP]|r Created and switched to |cfffdd663" .. ns.profile.profileName .. "|r.")
end

function ns:CycleProfile(delta)
    local bucket = GetCharProfileBucket()
    local ids = {}
    for id in pairs(bucket.profiles) do table.insert(ids, id) end
    table.sort(ids)
    if #ids <= 1 then return end

    local curIdx = 1
    for i, id in ipairs(ids) do
        if id == ns.activeProfileId then curIdx = i break end
    end
    local nextIdx = ((curIdx - 1 + (delta or 1)) % #ids) + 1
    ns:SwitchProfile(ids[nextIdx])
    ns:PlayUISound()
end

function ns:DeleteCurrentProfile()
    local bucket = GetCharProfileBucket()
    local ids = {}
    for id in pairs(bucket.profiles) do table.insert(ids, id) end
    if #ids <= 1 then
        print("|cfff28b82[PadRP]|r Cannot delete your only profile.")
        return
    end
    local oldId = ns.activeProfileId
    ns:CycleProfile(1)
    bucket.profiles[oldId] = nil
    ns.db.profiles = bucket.profiles
    ns:RefreshControllerUI()
end

function ns:CreateBindButton(name, onClick)
    if type(name) ~= "string" or name == "" then
        error("PadRP: CreateBindButton requires a non-empty global button name.")
    end
    if type(onClick) ~= "function" then
        error("PadRP: CreateBindButton requires an OnClick callback for " .. name)
    end

    local btn = _G[name] or CreateFrame("Button", name, UIParent)
    btn:RegisterForClicks("AnyUp")

    local lastFire = 0
    btn:SetScript("OnClick", function(self, button)
        local now = (GetTime and GetTime()) or 0
        if (now - lastFire) < 0.12 then
            return
        end

        lastFire = now
        onClick(self, button)
    end)

    return btn
end

local function IsSafeNonEmptyString(val)
    if type(val) ~= "string" then return false end
    if type(issecretvalue) == "function" and issecretvalue(val) then return false end
    return val ~= ""
end

local function InitRPChatFilter()
    if ns._rpNameChatFilterInstalled then return end
    ns._rpNameChatFilterInstalled = true

    local function RPChatFilter(_, _, msg, author, ...)
        if not ns.db or not ns.db.ui or not ns.db.ui.chatRPNames then
            return false
        end
        if not IsSafeNonEmptyString(author) or not IsSafeNonEmptyString(msg) then
            return false
        end
        local data = ns:GetCachedMSP(author)
        if data and data.NA and data.NA ~= "" then
            local cleanRP = string.gsub(data.NA, "|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            local shortAuthor = strsplit("-", author)
            if cleanRP ~= shortAuthor and not string.find(msg, cleanRP, 1, true) then
                local newMsg = "|cff8ab4f8[" .. cleanRP .. "]|r " .. msg
                return false, newMsg, author, ...
            end
        end
        return false
    end

    local chatEvents = {
        "CHAT_MSG_SAY",
        "CHAT_MSG_YELL",
        "CHAT_MSG_TEXT_EMOTE",
        "CHAT_MSG_EMOTE",
        "CHAT_MSG_WHISPER",
        "CHAT_MSG_PARTY",
        "CHAT_MSG_PARTY_LEADER",
    }
    for _, ev in ipairs(chatEvents) do
        pcall(ChatFrame_AddMessageEventFilter, ev, RPChatFilter)
    end
end

local wasICBeforeAFK = false

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_LOGOUT")
eventFrame:RegisterEvent("PLAYER_FLAGS_CHANGED")

eventFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == addonName then
        PadRPDB = PadRPDB or {}
        DeepMergeDefaults(PadRPDB, defaultSettings)
        PadRPDB.profiles = PadRPDB.profiles or {}
        PadRPDB.profileBackups = PadRPDB.profileBackups or {}
        PadRPDB.activeProfileByChar = PadRPDB.activeProfileByChar or {}
        PadRPDB.charProfiles = PadRPDB.charProfiles or {}
        PadRPDB.notes = PadRPDB.notes or {}
        PadRPDB.mspCache = PadRPDB.mspCache or {}
        ns.db = PadRPDB

        SanitizeList(ns.db.currentlyPresets)
        SanitizeList(ns.db.gratitude.icPhrases)
        SanitizeList(ns.db.gratitude.oocPhrases)
        SanitizeList(ns.db.gratitude.resPhrases)
        SanitizeList(ns.db.gratitude.summonPhrases)
        SanitizeList(ns.db.gratitude.specialPhrases)

        if ns.ApplyTheme then pcall(ns.ApplyTheme, ns) end
    elseif event == "PLAYER_LOGIN" then
        local charKey = ns:GetPlayerCharKey()
        local bucket = GetCharProfileBucket(charKey)

        if next(bucket.profiles) == nil and type(ns.db.profiles) == "table" then
            local legacyId = bucket.activeProfileId or (ns.db.activeProfileByChar and ns.db.activeProfileByChar[charKey])
            if not legacyId and type(ns.db.activeProfileByChar) == "table" then
                local shortName = strsplit("-", charKey)
                for savedCharKey, savedProfId in pairs(ns.db.activeProfileByChar) do
                    if string.find(savedCharKey, "^" .. shortName .. "%-") and ns.db.profiles[savedProfId] then
                        legacyId = savedProfId
                        break
                    end
                end
            end
            if legacyId and ns.db.profiles[legacyId] then
                bucket.profiles[legacyId] = CopyTableDeep(ns.db.profiles[legacyId])
                bucket.activeProfileId = legacyId
                if ns.db.profileBackups and ns.db.profileBackups[legacyId] then
                    bucket.profileBackups[legacyId] = CopyTableDeep(ns.db.profileBackups[legacyId])
                end
            end
        end

        ns.db.profiles = bucket.profiles
        ns.db.profileBackups = bucket.profileBackups

        local profId = bucket.activeProfileId
        if not profId or not bucket.profiles[profId] then
            for id in pairs(bucket.profiles) do
                profId = id
                break
            end
        end
        if not profId or not bucket.profiles[profId] then
            profId = "default_" .. charKey
            local initialProfile = ns:CreateBlankProfile(UnitName("player") or "Main Character")
            initialProfile.firstName = UnitName("player") or ""
            bucket.profiles[profId] = initialProfile
        end

        if not ProfileHasContent(bucket.profiles[profId]) and bucket.profileBackups[profId] then
            bucket.profiles[profId] = CopyTableShallow(bucket.profileBackups[profId])
        end

        bucket.activeProfileId = profId
        ns.activeProfileId = profId
        ns.profile = bucket.profiles[profId]
        EnsureProfileStructure(ns.profile)
        BindProfileSettings(ns.profile)
        ns:SnapshotActiveProfile()

        local initSteps = {
            ns.ApplyTheme,
            ns.InitMSPProtocol,
            ns.InitNameplates,
            ns.InitGratitude,
            ns.InitTargetHUD,
            ns.InitControllerUI,
            ns.InitDossierWindow,
            ns.InitFlyoutWheel,
            ns.ApplyTheme,
        }
        for _, fn in ipairs(initSteps) do
            if type(fn) == "function" then
                pcall(fn, ns)
            end
        end
        pcall(InitRPChatFilter)

        pcall(ns.CreateBindButton, ns, "PadRP_ToggleICButton", function()
            local isIC = ns:ToggleICOOC()
            print("|cff8ab4f8[PadRP]|r Status: " .. (isIC and "|cff81c995In Character (IC)|r" or "|cfff28b82Out of Character (OOC)|r"))
            if ns.RefreshControllerUI then ns:RefreshControllerUI() end
            if ns.RefreshMinimapButton then ns:RefreshMinimapButton() end
        end)

        pcall(ns.CreateBindButton, ns, "PadRP_CycleWalkUpButton", function()
            local code = ns:CycleWalkUpStatus()
            print("|cff8ab4f8[PadRP]|r Walk-Up Flag: |cfffdd663" .. ns:GetWalkUpLabel(code) .. "|r")
            if ns.RefreshControllerUI then ns:RefreshControllerUI() end
            if ns.RefreshMinimapButton then ns:RefreshMinimapButton() end
        end)

        pcall(ns.CreateBindButton, ns, "PadRP_ToggleWalkButton", function()
            ns:PlayUISound()
            if ns.ShowStatusToast then
                ns:ShowStatusToast("Bind Walk/Run directly in WoW Movement Keys.")
            end
        end)

        local loadedLabel = (ns.profile.firstName and ns.profile.firstName ~= "") and ns.profile.firstName or (ns.profile.profileName or UnitName("player"))
        print("|cff8ab4f8[PadRP]|r PadRP Suite v1.3.4 loaded. Profile: |cfffdd663" .. loadedLabel .. "|r.")
    elseif event == "PLAYER_LOGOUT" then
        ns:SnapshotActiveProfile()
    elseif event == "PLAYER_FLAGS_CHANGED" and arg1 == "player" then
        if not ns.db or not ns.db.ui.autoAFKOOC or not ns.profile then return end
        local isAFK = UnitIsAFK("player")
        if isAFK and ns.profile.isIC then
            wasICBeforeAFK = true
            ns.profile.isIC = false
            if ns.SyncMSP then ns:SyncMSP() end
            if ns.RefreshControllerUI then ns:RefreshControllerUI() end
            if ns.RefreshMinimapButton then ns:RefreshMinimapButton() end
            print("|cff8ab4f8[PadRP]|r Auto-switched to |cfff28b82OOC|r while AFK.")
        elseif not isAFK and wasICBeforeAFK then
            wasICBeforeAFK = false
            ns.profile.isIC = true
            if ns.SyncMSP then ns:SyncMSP() end
            if ns.RefreshControllerUI then ns:RefreshControllerUI() end
            if ns.RefreshMinimapButton then ns:RefreshMinimapButton() end
            print("|cff8ab4f8[PadRP]|r Welcome back! Restored |cff81c995In Character (IC)|r status.")
        end
    end
end)

local function ResetCameraCVarsFallback()
    local function SetCamSpeed(name, val)
        if C_CVar and type(C_CVar.SetCVar) == "function" then
            pcall(C_CVar.SetCVar, name, tostring(val))
        elseif type(SetCVar) == "function" then
            pcall(SetCVar, name, tostring(val))
        end
    end
    SetCamSpeed("GamePadCameraYawSpeed", 1)
    SetCamSpeed("GamePadCameraPitchSpeed", 1)
    if type(SetGamePadFreeLook) == "function" then
        pcall(SetGamePadFreeLook, true)
    end
    print("|cff8ab4f8[PadRP]|r Restored GamePad camera speed.")
end

function ns:HandleSlashCommand(msg)
    local raw = strtrim(tostring(msg or ""))
    local cmd, rest = raw:match("^(%S+)%s*(.-)$")
    cmd = string.lower(cmd or "")
    rest = strtrim(rest or "")

    if cmd == "fetch" or cmd == "pull" then
        if rest == "" then
            print("|cff8ab4f8[PadRP]|r Usage: /padrp fetch <CharacterName or RP Name>")
            return
        end
        local targetID, shortKey
        if ns.ResolveRemotePlayerTarget then
            targetID, shortKey = ns:ResolveRemotePlayerTarget(rest)
        else
            targetID = ns.GetMSPUnitID and ns:GetMSPUnitID(rest) or rest
            shortKey = ns.GetUnitKey and ns:GetUnitKey(rest) or rest
        end
        if targetID and ns.RequestUnitMSP then
            ns:RequestUnitMSP(targetID, true, true, false)
            print(string.format("|cff8ab4f8[PadRP]|r Requested live RP profile from |cfffdd663%s|r...", shortKey or targetID))
        end
    elseif cmd == "open" or cmd == "view" or cmd == "inspect" then
        local targetID, shortKey
        if rest ~= "" then
            if ns.ResolveRemotePlayerTarget then
                targetID, shortKey = ns:ResolveRemotePlayerTarget(rest)
            else
                targetID = ns.GetMSPUnitID and ns:GetMSPUnitID(rest) or rest
                shortKey = ns.GetUnitKey and ns:GetUnitKey(rest) or rest
            end
        elseif UnitExists("target") and UnitIsPlayer("target") then
            targetID = ns.GetMSPUnitID and ns:GetMSPUnitID("target") or "target"
            shortKey = ns.GetUnitKey and ns:GetUnitKey("target") or UnitName("target")
        end

        if targetID and shortKey then
            if ns.RequestUnitMSP then
                ns:RequestUnitMSP(targetID, true, true, false)
            end
            if ns.OpenTargetDossier then
                ns:OpenTargetDossier(shortKey)
            end
        else
            print("|cff8ab4f8[PadRP]|r Usage: /padrp open <CharacterName or RP Name> (or target a player).")
        end
    elseif cmd == "thank" or cmd == "quickthank" then
        if ns.QuickThankAction then
            ns:QuickThankAction()
        end
    elseif cmd == "minimap" then
        if ns.ResetMinimapButton then
            ns:ResetMinimapButton()
        end
    elseif cmd == "wheel" or cmd == "flyout" then
        if ns.ToggleFlyoutWheel then
            ns:ToggleFlyoutWheel()
        end
    elseif cmd == "lang" or cmd == "language" then
        if ns.CycleSpokenLanguage then
            ns:CycleSpokenLanguage()
        elseif _G.PadRP_CycleLanguageButton and _G.PadRP_CycleLanguageButton.Click then
            _G.PadRP_CycleLanguageButton:Click("LeftButton")
        end
    elseif cmd == "resetcam" then
        if ns.ResetFlyoutWheelCamera then
            ns:ResetFlyoutWheelCamera()
        elseif SlashCmdList["PADRPWHEEL"] then
            SlashCmdList["PADRPWHEEL"]("resetcam")
        else
            ResetCameraCVarsFallback()
        end
    elseif cmd == "scan" then
        if ns.ScanNearbyPlayers then
            ns:ScanNearbyPlayers()
        end
    elseif cmd == "clearcache" and ns.ClearMSPCache then
        local removed = ns:ClearMSPCache()
        print(string.format("|cff8ab4f8[PadRP]|r Cleared |cfffdd663%d|r cached RP profiles.", removed))
    elseif cmd == "dev" or cmd == "console" or cmd == "debug" or cmd == "sniff" then
        if ns.db and ns.db.ui then
            ns.db.ui.devMode = true
        end
        if cmd == "debug" or cmd == "dev" then ns.mspDebug = true end
        if cmd == "sniff" then ns.mspSniff = true; ns.mspDebug = true end
        if ns.mainFrame and ns.mainFrame:IsShown() and ns.RefreshControllerUI then
            ns:RefreshControllerUI()
        end
        if ns.ToggleNetInspector then
            ns:ToggleNetInspector(true)
        end
    elseif cmd == "test" then
        if ns.db and ns.db.ui then
            ns.db.ui.devMode = true
        end
        if ns.mainFrame and ns.mainFrame:IsShown() and ns.RefreshControllerUI then
            ns:RefreshControllerUI()
        end
        if ns.ToggleNetInspector then
            ns:ToggleNetInspector(true)
        end
        if ns.RunMSPSelfTest then
            ns:RunMSPSelfTest()
        end
    else
        if ns.ToggleMainFrame then
            ns:ToggleMainFrame()
        end
    end
end

SLASH_PADRP1 = "/padrp"
SLASH_PADRP2 = "/padtoggle"
SlashCmdList["PADRP"] = function(msg)
    ns:HandleSlashCommand(msg)
end