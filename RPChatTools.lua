local _, ns = ...

local lastMentionPingTime = 0

local function IsSafeString(v)
    if type(v) ~= "string" then return false end
    if type(issecretvalue) == "function" and issecretvalue(v) then
        return false
    end
    return true
end

local function EnsureChatDefaults()
    if not ns.db then return end
    ns.db.ui = ns.db.ui or {}
    if ns.db.ui.chatRPNames == nil then ns.db.ui.chatRPNames = true end
    if ns.db.ui.mentionPing == nil then ns.db.ui.mentionPing = true end
    if ns.db.ui.targetChatHighlight == nil then ns.db.ui.targetChatHighlight = true end
end

local function PlayMentionPingSound()
    if type(PlaySound) ~= "function" then return end
    local soundId = (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081
    local ok = pcall(PlaySound, soundId, "Master")
    if not ok then
        pcall(PlaySound, soundId)
    end
end

-- =========================================================
-- 1. UNIFIED INCOMING RP CHAT FILTER
--    (RP Name Prefix + Mention Ping + [Target] Highlight)
-- =========================================================
local function EscapePattern(str)
    return string.gsub(str, "([%(%)%.%%%+%-%*%?%[%]%^%\$])", "%%%1")
end

local function CollectMyMentionTerms()
    local terms = {}
    local seen = {}

    local function AddTerm(raw)
        if not IsSafeString(raw) then return end
        local clean = strtrim(string.gsub(raw, "|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
        if #clean < 3 then return end
        local low = string.lower(clean)
        if not seen[low] then
            seen[low] = true
            table.insert(terms, { raw = clean, low = low, pat = "%f[%a]" .. EscapePattern(low) .. "%f[%A]" })
        end
    end

    if ns.profile then
        AddTerm(ns.profile.firstName)
        AddTerm(ns.profile.lastName)
        AddTerm(ns.profile.nickname)
    end
    AddTerm(UnitName("player"))

    return terms
end

local function HighlightMatchedTerm(msg, termLow)
    local msgLow = string.lower(msg)
    local s, e = string.find(msgLow, "%f[%a]" .. EscapePattern(termLow) .. "%f[%A]")
    if not s or not e then return msg, false end
    local originalWord = string.sub(msg, s, e)
    local updated = string.sub(msg, 1, s - 1) .. "|cfffdd663" .. originalWord .. "|r" .. string.sub(msg, e + 1)
    return updated, true
end

local function ResolveRPNamePrefix(author)
    if not ns.db or not ns.db.ui or not ns.db.ui.chatRPNames then
        return nil
    end
    if not IsSafeString(author) or author == "" or not ns.GetCachedMSP then
        return nil
    end
    local ok, data = pcall(ns.GetCachedMSP, ns, author)
    if not ok or type(data) ~= "table" or not IsSafeString(data.NA) or data.NA == "" then
        return nil
    end
    local cleanRP = strtrim(string.gsub(data.NA, "|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    local shortAuthor = strsplit("-", author)
    if cleanRP ~= "" and cleanRP ~= shortAuthor then
        return cleanRP
    end
    return nil
end

local function UnifiedRPChatFilter(_, event, msg, author, ...)
    if not ns.db or not ns.db.ui or not IsSafeString(msg) or msg == "" then
        return false
    end
    if author ~= nil and not IsSafeString(author) then
        return false
    end

    local ok, modified = pcall(function()
        local myKey = ns.GetUnitKey and ns:GetUnitKey("player") or UnitName("player")
        local authorKey = (author and author ~= "" and ns.GetUnitKey and ns:GetUnitKey(author)) or (author and strsplit("-", author))
        if authorKey and myKey and authorKey == myKey then
            return nil
        end

        local body = msg
        local mentioned = false
        local isWhisper = (event == "CHAT_MSG_WHISPER")

        if not isWhisper and ns.db.ui.mentionPing then
            local terms = CollectMyMentionTerms()
            for _, t in ipairs(terms) do
                if string.find(string.lower(body), t.pat) then
                    local newMsg, didHit = HighlightMatchedTerm(body, t.low)
                    if didHit then
                        body = newMsg
                        mentioned = true
                        break
                    end
                end
            end
        end

        local isTargetSpeaker = false
        if not isWhisper and ns.db.ui.targetChatHighlight and authorKey
            and UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player") then
            local targetKey = ns.GetUnitKey and ns:GetUnitKey("target") or UnitName("target")
            if targetKey and targetKey == authorKey then
                isTargetSpeaker = true
            end
        end

        local rpName = ResolveRPNamePrefix(author)
        if rpName and string.find(body, rpName, 1, true) then
            rpName = nil
        end

        local prefixes = {}
        if mentioned then
            table.insert(prefixes, "|cff81c995>>|r")
            local now = GetTime()
            if (now - lastMentionPingTime) > 3.0 then
                lastMentionPingTime = now
                if ns.db.ui.soundEffects then
                    PlayMentionPingSound()
                end
            end
        elseif isTargetSpeaker then
            table.insert(prefixes, "|cff8ab4f8[Target]|r")
        end

        if rpName then
            table.insert(prefixes, "|cff8ab4f8[" .. rpName .. "]|r")
        end

        if #prefixes == 0 then
            return nil
        end
        return table.concat(prefixes, " ") .. " " .. body
    end)

    if ok and modified and modified ~= msg then
        return false, modified, author, ...
    end
    return false
end

-- =========================================================
-- 2. CONTROLLER SPOKEN-LANGUAGE CYCLING
-- =========================================================
function ns:GetAvailableLanguages()
    local langs = {}
    if type(GetNumLanguages) ~= "function" or type(GetLanguageByIndex) ~= "function" then
        return langs
    end
    local count = GetNumLanguages() or 0
    for i = 1, count do
        local name, langID = GetLanguageByIndex(i)
        if name and langID then
            table.insert(langs, { name = name, id = langID })
        end
    end
    return langs
end

function ns:GetSpokenLanguage()
    if type(ChatEdit_GetActiveWindow) == "function" then
        local activeEB = ChatEdit_GetActiveWindow()
        if activeEB and activeEB.language and activeEB.language ~= "" then
            return activeEB.language, activeEB.languageID
        end
    end
    local eb = DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.editBox
    if eb and eb.language and eb.language ~= "" then
        return eb.language, eb.languageID
    end
    if type(GetDefaultLanguage) == "function" then
        local name, id = GetDefaultLanguage("player")
        return name or "Common", id
    end
    return "Common", nil
end

local function ApplyLanguageToEditBox(eb, langName, langID)
    if not eb then return end
    eb.language = langName
    eb.languageID = langID
    if eb:IsShown() and type(ChatEdit_UpdateHeader) == "function" then
        pcall(ChatEdit_UpdateHeader, eb)
    end
end

function ns:CycleSpokenLanguage()
    local langs = ns:GetAvailableLanguages()
    if #langs <= 1 then
        local curName = ns:GetSpokenLanguage()
        if ns.ShowStatusToast then ns:ShowStatusToast("Only one language known: " .. curName) end
        print("|cff8ab4f8[PadRP]|r Only one spoken language known: |cfffdd663" .. curName .. "|r.")
        return curName
    end

    local curName, curID = ns:GetSpokenLanguage()
    local nextIdx = 1
    for i, entry in ipairs(langs) do
        if (curID and entry.id == curID) or (entry.name == curName) then
            nextIdx = (i % #langs) + 1
            break
        end
    end

    local chosen = langs[nextIdx]
    local count = NUM_CHAT_WINDOWS or 10
    for i = 1, count do
        ApplyLanguageToEditBox(_G["ChatFrame" .. i .. "EditBox"], chosen.name, chosen.id)
    end
    if type(ChatEdit_GetActiveWindow) == "function" then
        ApplyLanguageToEditBox(ChatEdit_GetActiveWindow(), chosen.name, chosen.id)
    end

    if ns.ShowStatusToast then
        ns:ShowStatusToast("Spoken Language: " .. chosen.name)
    end
    print("|cff8ab4f8[PadRP]|r Spoken language set to |cfffdd663" .. chosen.name .. "|r.")
    if ns.RefreshDossierWindow then ns:RefreshDossierWindow() end
    return chosen.name
end

-- =========================================================
-- SELF-INITIALIZATION ON PLAYER_LOGIN
-- =========================================================
local chatToolsInit = CreateFrame("Frame")
chatToolsInit:RegisterEvent("PLAYER_LOGIN")
chatToolsInit:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    EnsureChatDefaults()

    if type(ChatFrame_AddMessageEventFilter) == "function" and not ns._unifiedRPChatFilterInstalled then
        ns._unifiedRPChatFilterInstalled = true
        ns._rpChatToolsFilterInstalled = true
        local events = {
            "CHAT_MSG_SAY",
            "CHAT_MSG_YELL",
            "CHAT_MSG_EMOTE",
            "CHAT_MSG_TEXT_EMOTE",
            "CHAT_MSG_WHISPER",
            "CHAT_MSG_PARTY",
            "CHAT_MSG_PARTY_LEADER",
        }
        for _, ev in ipairs(events) do
            ChatFrame_AddMessageEventFilter(ev, UnifiedRPChatFilter)
        end
    end

    if ns.CreateBindButton then
        ns:CreateBindButton("PadRP_CycleLanguageButton", function()
            ns:CycleSpokenLanguage()
        end)
    end
end)