-- WubEx Picklock tab, ported from LockSmith Express 1.4.4, Copyright (c) 2026 Sogoten, MIT (Picklock/LICENSE).
-- Changed 2026-12-31 for WubEx. Network names (LSEXP1, LSExpressNet) are kept on purpose.
local ADDON, W = ...
local PREFIX = "LSEXP1"
local CHANNEL = "LSExpressNet"
local PICK_LOCK_SPELL = 1804
local LOCKPICKING_SKILL_LINE = 633

local BOXES = {
    {6354, 1, "Small Locked Chest"},
    {4632, 1, "Ornate Bronze Lockbox"},
    {4633, 25, "Heavy Bronze Lockbox"},
    {4634, 70, "Iron Lockbox"},
    {6355, 70, "Sturdy Locked Chest"},
    {4636, 125, "Strong Iron Lockbox"},
    {4637, 175, "Steel Lockbox"},
    {13875, 175, "Ironbound Locked Chest"},
    {4638, 225, "Reinforced Steel Lockbox"},
    {5758, 225, "Mithril Lockbox"},
    {5759, 225, "Thorium Lockbox"},
    {5760, 225, "Eternium Lockbox"},
    {13918, 250, "Reinforced Locked Chest"},
}

local db
local skill, skillSource = 0, "unverified"
local online = false
local selectedBox = 1
local results = {}
local queryNonce = nil
local frame, Render
local ui = {}
local function RefreshBar() end
local asked = {} -- full sender name -> time we sent a request
local scroll, zoneFilter, searching, netNote, lastSearch, searchCount = 0, nil, false, nil, 0, 0

local function Print(msg)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff33ccffWubEx Picklock:|r " .. tostring(msg)) end
end

local function IsRogue()
    local _, class = UnitClass("player")
    return class == "ROGUE"
end

local function HasPickLock()
    if IsPlayerSpell then
        local ok, known = pcall(IsPlayerSpell, PICK_LOCK_SPELL)
        if ok then return known == true end
    end
    if IsSpellKnown then
        local ok, known = pcall(IsSpellKnown, PICK_LOCK_SPELL)
        if ok then return known == true end
    end
    return false
end

-- Read only an actual skill value exposed by the client. Never estimate from character level,
-- never reuse a stale saved value, and never accept a manually entered skill.
local function ReadLockpickingSkill()
    if not IsRogue() or not HasPickLock() then return 0, "Pick Lock not learned" end

    local CS = C_SkillInfo
    if CS and CS.GetNumSkillLines and CS.GetSkillLineInfo then
        local okN, count = pcall(CS.GetNumSkillLines)
        if okN and type(count) == "number" then
            for i = 1, count do
                local ok, info = pcall(CS.GetSkillLineInfo, i)
                if ok and type(info) == "table" and not info.isHeader then
                    local id = info.skillLineID or info.skillID or info.skillLine
                    local name = tostring(info.skillName or info.name or ""):lower()
                    if id == LOCKPICKING_SKILL_LINE or name:find("lockpick", 1, true) or name:find("lockpicking", 1, true) then
                        local rank = tonumber(info.skillRank or info.rank or info.skillLevel)
                        local modifier = tonumber(info.skillModifier or info.modifier or info.skillBonus or 0) or 0
                        modifier = modifier + (tonumber(info.numTempPoints or info.tempPoints or 0) or 0)
                        if rank and rank > 0 then return rank + modifier, "C_SkillInfo" end
                    end
                end
            end
        end
    end

    if C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoBySkillLineID then
        local ok, info = pcall(C_TradeSkillUI.GetProfessionInfoBySkillLineID, LOCKPICKING_SKILL_LINE)
        if ok and type(info) == "table" then
            local rank = tonumber(info.skillLevel)
            if rank and rank > 0 then
                return rank + (tonumber(info.skillModifier or 0) or 0), "C_TradeSkillUI"
            end
        end
    end

    return 0, "skill unavailable in client API"
end

local function RefreshSkill()
    skill, skillSource = ReadLockpickingSkill()
    if online and skill <= 0 then
        online = false
        if db then db.online = false end
    end
    if Render then Render() end
end

-- Addon messages are refused on General/Trade/LocalDefense, so the addon uses its own
-- hidden channel. It is joined only on a user action, long after the game's own channels,
-- so it does not take their slot numbers.
local function ChannelId()
    if not GetChannelName then return nil end
    local id = tonumber((GetChannelName(CHANNEL)))
    if id and id > 0 then return id end
end

local function HideChannel()
    local remove = ChatFrame_RemoveChannel or (ChatFrameUtil and ChatFrameUtil.RemoveChannel)
    if not remove then return end
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local chat = _G["ChatFrame" .. i]
        if chat then pcall(remove, chat, CHANNEL) end
    end
end

-- Runs callback(channelNumber) once joined, or callback(nil) after about 5 seconds.
local function WithChannel(callback)
    local id = ChannelId()
    if id then HideChannel() return callback(id) end
    local join = JoinTemporaryChannel or JoinChannelByName
    if not (join and C_Timer) then return callback(nil) end
    pcall(join, CHANNEL)
    local tries = 0
    local function check()
        tries = tries + 1
        local joined = ChannelId()
        if joined then HideChannel() return callback(joined) end
        if tries >= 10 then return callback(nil) end
        C_Timer.After(0.5, check)
    end
    C_Timer.After(0.5, check)
end

-- The client reports refusals as a return value (0 or true means sent), not as a Lua error.
local function SendAddon(distribution, target, message)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false, "no API" end
    local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, message, distribution, target)
    if ok and (result == nil or result == true or result == 0) then return true end
    return false, tostring(result)
end

local function CurrentZone()
    return (GetZoneText and GetZoneText()) or "Unknown"
end

local function SafeField(s)
    return (tostring(s or ""):gsub("[|;\r\n]", " "):sub(1, 32))
end

local function PriceText(copper)
    if (tonumber(copper) or 0) <= 0 then return "Free" end
    local g, s, c = math.floor(copper / 10000), math.floor(copper % 10000 / 100), copper % 100
    local out = {}
    if g > 0 then out[#out + 1] = g .. "|cffffd700g|r" end
    if s > 0 then out[#out + 1] = s .. "|cffc7c7cfs|r" end
    if c > 0 or #out == 0 then out[#out + 1] = c .. "|cffeda55fc|r" end
    return table.concat(out, " ")
end

local function Now() return GetTime and GetTime() or 0 end

---------------------------------------------------------------- network

-- One query asks every online Rogue (item 0); the box filter is applied locally.
local function StartSearch()
    searchCount = searchCount + 1
    local nonce = tostring(math.floor(Now() * 1000)) .. tostring(searchCount)
    queryNonce, searching, lastSearch = nonce, true, Now()
    netNote = nil
    Render()
    local function fail(text)
        if nonce ~= queryNonce then return end
        searching, netNote = false, text
        Render()
    end
    WithChannel(function(id)
        if nonce ~= queryNonce then return end
        if not id then return fail("Could not join " .. CHANNEL .. ". Free a chat channel slot (/leave number).") end
        local tries = 0
        local function try()
            if nonce ~= queryNonce then return end
            tries = tries + 1
            local sent, why = SendAddon("CHANNEL", ChannelId() or id, "Q|" .. nonce .. "|0|" .. (UnitGUID("player") or ""))
            if sent then
                -- After the replies had time to arrive, drop Rogues who did not answer.
                C_Timer.After(6, function()
                    if nonce ~= queryNonce then return end
                    for i = #results, 1, -1 do
                        if results[i].nonce ~= nonce then table.remove(results, i) end
                    end
                    searching = false
                    Render()
                end)
            elseif tries < 5 then
                C_Timer.After(2, try)
            else
                fail("Search was not sent (code " .. why .. "). Press Refresh.")
            end
        end
        try()
    end)
end

local function RequestRogue(r)
    if asked[r.sender] and Now() - asked[r.sender] < 30 then return end
    if SendAddon("WHISPER", r.sender, "H|" .. BOXES[selectedBox][1]) then
        asked[r.sender] = Now()
        Print("Order sent to " .. r.name .. ". Accept the group invite when it appears.")
    else
        Print("Order was not sent. Try again in a few seconds.")
    end
    Render()
end

local function ToggleOnline()
    RefreshSkill()
    if online then
        online, db.online = false, false
        Print("You are now offline.")
        RefreshBar()
        return Render()
    end
    if not IsRogue() or skill <= 0 then
        Print("Cannot go online: your Lockpicking skill could not be verified.")
        return
    end
    WithChannel(function(id)
        if not id then Print("Could not join " .. CHANNEL .. ". Free a chat channel slot and try again.") return end
        if skill <= 0 then return end
        online, db.online = true, true
        RefreshBar()
        Print(("You are online with verified skill %d."):format(skill))
        Render()
    end)
end

local function Invite(name)
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if invite then invite(name) else Print("Invite manually: /invite " .. name) end
end

if StaticPopupDialogs then
    StaticPopupDialogs["WUBEX_PICKLOCK_ORDER"] = {
        text = "WubEx Picklock:\n%s needs a %s opened.",
        button1 = "Invite",
        button2 = "Decline",
        OnAccept = function(_, data)
            Invite(data)
            SendAddon("WHISPER", data, "A|1")
        end,
        OnCancel = function(_, data, reason)
            if reason == "clicked" or reason == "timeout" then SendAddon("WHISPER", data, "A|0") end
        end,
        timeout = 30,
        whileDead = false,
        hideOnEscape = true,
    }
end

---------------------------------------------------------------- auto whisper

local DEFAULT_ADVERT = "Rogue LockSmith here, {price} per box. Whisper me or use the WubEx addon!"
local DEFAULT_MATCH = "lockpick, lock pick, pick lock, picklock, lockbox, lock box, locked chest, locked box"
local DEFAULT_IGNORE = "premade, wsg"
local CHANNELS = {
    {"general", "General"}, {"trade", "Trade"}, {"lookingforgroup", "LFG"},
    {"yell", "Yell"}, {"say", "Say"}, {"services", "Services"},
}

-- "Trade (Services)" counts as Services, not as Trade.
local function ChannelKey(name)
    name = (name or ""):lower()
    if name:find("services", 1, true) then return "services" end
    for _, c in ipairs(CHANNELS) do
        if name:find(c[1], 1, true) then return c[1] end
    end
end

local function Phrases(list)
    local out = {}
    for phrase in (list or ""):lower():gmatch("[^,]+") do
        phrase = phrase:match("^%s*(.-)%s*$")
        if phrase ~= "" then out[#out + 1] = phrase end
    end
    return out
end

local whispered, lastWhisper = {}, 0

local OFFERS = {"open for", "bring your", "tips", " tip", "i can open", "i will open", "offering"}

-- Fallback only, used when the sender's class cannot be read.
local function LooksLikeOffer(text)
    text = text:lower()
    for _, k in ipairs(OFFERS) do
        if text:find(k, 1, true) then return true end
    end
    return false
end

local function WantsLockpick(text)
    text = text:lower()
    for _, k in ipairs(Phrases(db.match)) do
        if text:find(k, 1, true) then return true end
    end
    -- "rogue" together with open / box / chest, e.g. "need rogue to open box"
    return text:find("rogue", 1, true) and (text:find("open", 1, true) or text:find("box", 1, true) or text:find("chest", 1, true)) and true or false
end

-- Ignore phrases match whole words only, so "ab" does not match "about".
local function IsIgnored(text)
    local function words(t) return " " .. t:lower():gsub("[%p%s]+", " ") .. " " end
    local hay = words(text:gsub("|H.-|h", " "))
    for _, k in ipairs(Phrases(db.ignore)) do
        if hay:find(words(k), 1, true) then return true end
    end
    return false
end

local function IsMe(sender, guid)
    if guid and guid ~= "" then return guid == UnitGUID("player") end
    local name = strsplit("-", sender or "")
    return (name or ""):lower() == (UnitName("player") or ""):lower()
end

-- WTS/WTB lockboxes is trading, not a customer, unless they also ask for a Rogue or an opening.
local function IsBoxTrade(text)
    local t = " " .. text:lower():gsub("|h.-|h", " "):gsub("%[.-%]", " ") .. " "
    if not (t:find("%f[%a]wt[sb]%f[%A]") or t:find("%f[%a]selling%f[%A]") or t:find("%f[%a]buying%f[%A]")) then return false end
    for _, k in ipairs({"rogue", "lockpick", "lock pick", "pick lock", "picklock", "unlock", "%f[%a]open"}) do
        if t:find(k) then return false end
    end
    return true
end

local function Flash()
    if FlashClientIcon then pcall(FlashClientIcon) end
end

local function CanInvite()
    if IsInRaid and IsInRaid() then return false end
    if not (IsInGroup and IsInGroup()) then return true end
    if not (UnitIsGroupLeader and UnitIsGroupLeader("player")) then return false end
    return GetNumGroupMembers() < 5
end

local function AutoWhisper(text, sender, channelName, guid)
    if not (db and online and db.autoWhisper) then return end
    local key = ChannelKey(channelName)
    if not (key and db.listen[key]) then return end
    if not WantsLockpick(text or "") or IsIgnored(text or "") or IsBoxTrade(text or "") then return end

    local name = strsplit("-", sender)
    if IsMe(sender, guid) then return end
    local who = (guid and guid ~= "" and guid) or sender
    -- Other Rogues have their own Pick Lock: never whisper them.
    local class = guid and select(2, GetPlayerInfoByGUID(guid))
    if class == "ROGUE" then return end
    if not class and LooksLikeOffer(text or "") then return end
    if UnitAffectingCombat("player") or IsInInstance() then return end
    local now = Now()
    if now - lastWhisper < 5 then return end
    if whispered[who] and now - whispered[who] < 600 then return end

    local price = PriceText(db.priceCopper):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local msg = (db.advert or DEFAULT_ADVERT):gsub("{price}", function() return price end)
    SendChatMessage(msg:sub(1, 255), "WHISPER", nil, sender)
    whispered[who], lastWhisper = now, now
    if db.autoInvite and CanInvite() then
        Invite(sender)
        Print("Auto-whispered and invited " .. name)
    else
        Print("Auto-whispered " .. name)
    end
end

-- Flash the game on any whisper while online.
local function WhisperReceived()
    if online then Flash() end
end

---------------------------------------------------------------- advert helper and thank-you

local DEFAULT_POST = "WubEx Picklock is open for business outside the OG AH! Bring your lockboxes, tips are welcome!"
local THANKS = "Thank you sir and enjoy your loot! You can find me and other Rogues (Tell your rogue friends) with the <WubEx> addon. HAPPY NEW YEAR <3 :*"
local adStep, adToken, adOpened, adQueue = nil, 0, 0, {} -- adStep: a channel key or nil
local tradeOpen, thanked = false, false
local thankedAt = {} -- trade partner (GUID) -> time of the last thank-you
local THANK_COOLDOWN = 600
local thankTry = nil -- the thank-you whisper being sent: {list, index, time}

local function AdChannelId(key)
    for i = 1, 20 do
        local id, name = GetChannelName(i)
        if id and id > 0 and name and ChannelKey(name) == key then return id end
    end
end

local function AdMessage()
    return (db.post and db.post ~= "") and db.post or DEFAULT_POST
end

local function AdStop(note)
    adStep = nil
    adToken = adToken + 1
    if note then Print(note) end
end

-- Opens the chat box with the message ready: the player presses Enter to send it.
local function AdOpen(step, text)
    adStep, adToken, adOpened = step, adToken + 1, Now()
    ChatFrame_OpenChat(text)
    local token = adToken
    if C_Timer then
        C_Timer.After(90, function()
            if adToken == token and adStep then AdStop("Ad cancelled (waited too long).") end
        end)
    end
end

-- Opens the next chosen destination, skipping channels you are not in.
local function AdNext()
    local key = table.remove(adQueue, 1)
    while key do
        local id = key ~= "yell" and AdChannelId(key)
        if key == "yell" or id then
            return AdOpen(key, (id and ("/" .. id) or "/y") .. " " .. AdMessage():sub(1, 255))
        end
        Print("Ad: no " .. key .. " channel here, skipped.")
        key = table.remove(adQueue, 1)
    end
    AdStop("Ad finished.")
end

local function StartAd()
    if not db then return end
    if not IsRogue() then return Print("Only Rogues can post the ad.") end
    adQueue = {}
    for _, key in ipairs({"yell", "trade", "general", "lookingforgroup", "services"}) do
        if db.post_to[key] then adQueue[#adQueue + 1] = key end
    end
    if #adQueue == 0 then return Print("Choose where to post the ad in Settings.") end
    AdNext()
end

-- Called for our own Yell and channel messages.
local function AdProgress(kind, channelName)
    if not adStep then return end
    if (adStep == "yell" and kind == "yell") or (kind == "channel" and ChannelKey(channelName) == adStep) then
        AdNext()
    end
end

-- Escape (or any other way of closing the chat box) cancels the ad.
if hooksecurefunc and ChatEdit_DeactivateChat then
    hooksecurefunc("ChatEdit_DeactivateChat", function()
        if not adStep or not C_Timer or Now() - adOpened < 0.5 then return end
        local token = adToken
        C_Timer.After(1.5, function()
            if adToken ~= token or not adStep then return end
            if ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() then return end
            AdStop("Ad cancelled.")
        end)
    end)
end

-- On WoW Forever a player has two names (e.g. "Dayalana Lul"). UnitName returns the
-- second one in the realm slot, so we try "Name-Surname" first and "Name Surname" second.
local function TradePartnerTargets()
    local n, r = UnitName("NPC")
    local list = {}
    if n and r and r ~= "" then
        list[1], list[2] = n .. "-" .. r, n .. " " .. r
    else
        local shown = TradeFrameRecipientNameText and TradeFrameRecipientNameText:GetText()
        if shown then shown = shown:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
        local one = (shown and shown ~= "") and shown or n
        if one then list[1] = one end
    end
    return list
end

local function SendThank()
    local t = thankTry
    local target = t and t.list[t.index]
    if not target then
        thankTry = nil
        return Print("Could not whisper your trade partner.")
    end
    t.time = Now()
    SendChatMessage(THANKS, "WHISPER", nil, target)
end

-- "No player named ..." right after our thank-you: try the next name format.
local NOT_FOUND = ERR_CHAT_PLAYER_NOT_FOUND_S and ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("([%.%-%(%)%[%]%+%*%?%^%$])", "%%%1"):gsub("%%s", "(.+)") or "No player named '(.+)' is currently playing%."
local function ThankFailed(message)
    local t = thankTry
    if not t or Now() - t.time > 3 or not (message or ""):match(NOT_FOUND) then return end
    t.index = t.index + 1
    SendThank()
end

-- A box was opened while a trade is open: thank the other player (once per trade).
local function Thank()
    if thanked or not db or not (db.thankWhisper or db.thankSay) then return end
    thanked = true
    local partner = (UnitGUID and UnitGUID("NPC")) or UnitName("NPC")
    if partner then
        if thankedAt[partner] and Now() - thankedAt[partner] < THANK_COOLDOWN then return end
        thankedAt[partner] = Now()
    end
    if db.thankWhisper then
        local list = TradePartnerTargets()
        if #list > 0 then
            thankTry = {list = list, index = 1, time = Now()}
            SendThank()
        end
    end
    if db.thankSay and not adStep then ChatFrame_OpenChat("/s " .. THANKS) end
end

local function HandleAddonMessage(prefix, message, distribution, sender)
    if prefix ~= PREFIX or type(message) ~= "string" or type(sender) ~= "string" then return end
    local short = Ambiguate and Ambiguate(sender, "short") or sender
    local kind, a, b, c, d = strsplit("|", message)
    -- Only our own search (Q) comes back to us. Older versions send no GUID, so fall back to the name.
    if kind == "Q" then
        if c and c ~= "" then
            if c == UnitGUID("player") then return end
        elseif short == UnitName("player") then
            return
        end
    end
    if kind == "Q" then
        local itemID = tonumber(b)
        if not online or skill <= 0 or not a or itemID ~= 0 then return end
        local price = math.max(0, math.floor(tonumber(db.priceCopper) or 0))
        SendAddon("WHISPER", sender, ("R|%s|%d|%d|%s"):format(a, skill, price, SafeField(CurrentZone())))
    elseif kind == "R" then
        local remoteSkill, price = tonumber(b), math.max(0, math.floor(tonumber(c) or 0))
        if a ~= queryNonce or not remoteSkill then return end
        local entry
        for _, r in ipairs(results) do if r.sender == sender then entry = r end end
        if not entry then entry = {sender = sender, name = short} results[#results + 1] = entry end
        entry.nonce, entry.skill, entry.price, entry.zone = a, remoteSkill, price, d or "Unknown"
        table.sort(results, function(x, y)
            if x.price ~= y.price then return x.price < y.price end
            if x.skill ~= y.skill then return x.skill > y.skill end
            return x.name < y.name
        end)
        Render()
    elseif kind == "H" then
        if not online or not StaticPopup_Show then return end
        for _, box in ipairs(BOXES) do
            if box[1] == tonumber(a) and skill >= box[2] then
                if StaticPopup_Visible and StaticPopup_Visible("WUBEX_PICKLOCK_ORDER") then
                    SendAddon("WHISPER", sender, "A|0")
                else
                    StaticPopup_Show("WUBEX_PICKLOCK_ORDER", short, box[3], sender)
                    if FlashClientIcon then pcall(FlashClientIcon) end
                end
                return
            end
        end
    elseif kind == "A" then
        if not asked[sender] then return end
        if a == "1" then
            Print(short .. " accepted and is inviting you.")
        else
            asked[sender] = nil
            Print(short .. " is not available. Try another Rogue.")
        end
        Render()
    end
end

---------------------------------------------------------------- widgets (WubEx theme)

local T = W.Theme

local FONT = {
    GameFontNormalLarge = {"heading", "white"}, GameFontNormal = {"body", "white", "bold"},
    GameFontHighlight = {"body", "white"}, GameFontHighlightSmall = {"sub", "muted"},
    GameFontDisable = {"sub", "quiet"}, GameFontDisableSmall = {"sub", "quiet"},
}
local function Font(parent, font, justify)
    local f = FONT[font] or FONT.GameFontHighlight
    return T.Text(parent, f[1], f[2], justify or "CENTER", f[3])
end

local function Text(parent, font, x, y, width, justify)
    local t = Font(parent, font, justify or "LEFT")
    t:SetPoint("TOPLEFT", x, y)
    if width then t:SetWidth(width) end
    return t
end

local function Box(parent, x, y, w, h, color, kind)
    local f = CreateFrame(kind or "Frame", nil, parent)
    f:SetSize(w, h)
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    f.bg = T.Rounded(f, color or "card", 14, "BACKGROUND", 0)
    return f
end

local function Button(parent, x, y, w, h, label, callback)
    local b = Box(parent, x, y, w, h, "card", "Button")
    b.label = Font(b, "GameFontNormal")
    b.label:SetPoint("CENTER")
    b.label:SetText(label)
    T.Press(b)
    b:SetScript("OnClick", callback)
    return b
end

-- One gold button per screen, violet for what is chosen, card for the rest.
local function Style(b, fill)
    b.bg:SetColor(fill)
    b.label:SetTextColor(T.RGB(fill == "gold" and "ink" or "white"))
end

-- Theme labels are one line by default: let long hints wrap inside their width.
local function Wrapped(parent, font, x, y, width)
    local t = Text(parent, font, x, y, width)
    t:SetWordWrap(true)
    return t
end

-- Slim scroll bar. onScroll receives the new position, from 0 to max.
local function ScrollBar(parent, x, y, height, onScroll)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(4, height)
    bar:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    bar:EnableMouse(true)
    local thumb = bar:CreateTexture(nil, "ARTWORK")
    local r, g, b = T.RGB("accent")
    thumb:SetColorTexture(r, g, b, 0.8)
    thumb:SetWidth(4)
    local pos, max, size = 0, 0, height

    function bar:Update(newPos, newMax, visible)
        pos, max = newPos, newMax
        if max <= 0 then self:Hide() return end
        size = math.max(24, height * visible)
        thumb:SetHeight(size)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPLEFT", 0, -(height - size) * pos / max)
        self:Show()
    end

    local function Follow()
        local _, cy = GetCursorPosition()
        local offset = bar:GetTop() - cy / bar:GetEffectiveScale() - size / 2
        onScroll(math.max(0, math.min(1, offset / math.max(1, height - size))) * max)
    end
    bar:SetScript("OnMouseDown", function() Follow() bar:SetScript("OnUpdate", Follow) end)
    bar:SetScript("OnMouseUp", function() bar:SetScript("OnUpdate", nil) end)
    bar:SetScript("OnHide", function() bar:SetScript("OnUpdate", nil) end)
    bar:Hide()
    return bar
end

---------------------------------------------------------------- render

Render = function()
    if not frame or not frame:IsShown() then return end
    local page = ui.showSettings and "settings" or (db.tab == "rogue" and "rogue" or "find")
    for _, key in ipairs({"find", "rogue", "settings"}) do
        Style(ui.tabs[key], key == page and "accent" or "card")
    end
    ui.find:SetShown(page == "find")
    ui.rogue:SetShown(page == "rogue")
    ui.view:SetShown(page == "settings")
    local box = BOXES[selectedBox]
    ui.boxName:SetText(box[3])
    ui.boxSkill:SetText(("%d skill"):format(box[2]))

    local zones, seen, able, shown = {}, {}, 0, {}
    for _, r in ipairs(results) do
        if r.skill >= box[2] then
            able = able + 1
            if not seen[r.zone] then seen[r.zone] = 0 zones[#zones + 1] = r.zone end
            seen[r.zone] = seen[r.zone] + 1
        end
    end
    if zoneFilter and not seen[zoneFilter] then zoneFilter = nil end
    table.sort(zones, function(x, y) if seen[x] ~= seen[y] then return seen[x] > seen[y] end return x < y end)
    for i, chip in ipairs(ui.chips) do
        local zone = zones[i - 1]
        if i == 1 or zone then
            chip.zone = zone
            chip.label:SetText(zone or "All")
            Style(chip, zoneFilter == zone and "accent" or "card")
            chip:Show()
        else
            chip:Hide()
        end
    end

    for _, r in ipairs(results) do
        if r.skill >= box[2] and (not zoneFilter or r.zone == zoneFilter) then shown[#shown + 1] = r end
    end
    scroll = math.max(0, math.min(scroll, #shown - #ui.cards))
    ui.bar:Update(scroll, math.max(0, #shown - #ui.cards), #ui.cards / math.max(1, #shown))
    ui.count:SetText(("%d can open  ·  %d online%s"):format(able, #results, online and "  ·  you are ONLINE" or ""))
    for i, card in ipairs(ui.cards) do
        local r = shown[i + scroll]
        card.result = r
        if r then
            card.name:SetText(r.name)
            card.info:SetText(("Skill %d · %s"):format(r.skill, r.zone))
            card.price:SetText(PriceText(r.price))
            local waiting = asked[r.sender] and Now() - asked[r.sender] < 30
            card.button.label:SetText(waiting and "Sent" or "Open")
            Style(card.button, "panel")
            card:Show()
        else
            card:Hide()
        end
    end
    local empty = netNote or (#shown == 0 and (searching and "Looking for Rogues..." or "No Rogue online can open this right now.")) or ""
    ui.empty:SetText(empty)
    ui.art:SetShown(#shown == 0)
    ui.more:SetText(#shown > #ui.cards and ("Scroll for more (%d-%d of %d)"):format(scroll + 1, scroll + #ui.cards, #shown) or "")

    if skill > 0 then
        local n = 0
        for _, bx in ipairs(BOXES) do if skill >= bx[2] then n = n + 1 end end
        ui.skill:SetText(("Lockpicking |cfff9c53e%d|r"):format(skill))
        ui.can:SetText(("Verified from the game. You can open %d of %d boxes."):format(n, #BOXES))
    else
        ui.skill:SetText("Lockpicking unavailable")
        ui.can:SetText(skillSource)
    end
    ui.online.label:SetText(online and "You are online · go offline" or "Go online")
    Style(ui.online, not IsRogue() and "card" or (online and "accent" or "gold"))
end

-- A page inside the WubEx tab: 360 wide, from under the header row to the tab bar.
local VIEW_HEIGHT, SETTINGS_HEIGHT = 384, 544

local function CreateUI(parent)
    if frame then return end
    frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints(parent)
    local title = T.Text(frame, "title", "white", "LEFT", "bold")
    title:SetPoint("LEFT", frame, "TOPLEFT", 16, -28)
    title:SetText("Picklock")

    ui.tabs = {}
    local function Tab(i, key, label)
        ui.tabs[key] = Button(frame, 16 + (i - 1) * 111, -52, 106, 30, label, function()
            ui.showSettings = key == "settings"
            if key ~= "settings" then db.tab = key end
            ui.list:Hide()
            if key == "rogue" then RefreshSkill() end
            if key == "find" then StartSearch() else Render() end
        end)
    end
    Tab(1, "find", "Find")
    Tab(2, "rogue", "LockSmith")
    Tab(3, "settings", "Options")

    local find = CreateFrame("Frame", nil, frame)
    local rogue = CreateFrame("Frame", nil, frame)
    local view = CreateFrame("ScrollFrame", nil, frame)
    for _, page in ipairs({find, rogue, view}) do
        page:SetSize(360, VIEW_HEIGHT)
        page:SetPoint("TOPLEFT", 0, -94)
    end
    local settings = CreateFrame("Frame", nil, view)
    -- Non-Rogues have no settings, so their page does not scroll.
    local settingsHeight = IsRogue() and SETTINGS_HEIGHT or VIEW_HEIGHT
    settings:SetSize(360, settingsHeight)
    view:SetScrollChild(settings)
    ui.find, ui.rogue, ui.view = find, rogue, view

    local position, settingsBar = 0, nil
    local function ScrollSettings(value)
        local max = settingsHeight - VIEW_HEIGHT
        position = math.max(0, math.min(max, value))
        view:SetVerticalScroll(position)
        settingsBar:Update(position, max, VIEW_HEIGHT / settingsHeight)
    end
    settingsBar = ScrollBar(view, 351, 0, VIEW_HEIGHT, ScrollSettings)
    settingsBar:SetFrameLevel(view:GetFrameLevel() + 10)
    ScrollSettings(0)
    view:EnableMouseWheel(true)
    view:SetScript("OnMouseWheel", function(_, delta) ScrollSettings(position - delta * 40) end)

    -- Find
    ui.select = Button(find, 16, 0, 328, 40, "", function() ui.list:SetShown(not ui.list:IsShown()) end)
    T.Icon(ui.select, "lock", 18, "accent"):SetPoint("LEFT", 14, 0)
    ui.boxName = Font(ui.select, "GameFontNormal", "LEFT")
    ui.boxName:SetPoint("LEFT", 42, 0)
    ui.boxSkill = Font(ui.select, "GameFontHighlightSmall", "RIGHT")
    ui.boxSkill:SetPoint("RIGHT", -14, 0)
    ui.chips = {}
    for i = 1, 4 do
        local chip
        chip = Button(find, 16 + (i - 1) * 83, -46, 79, 26, "", function()
            zoneFilter, scroll = chip.zone, 0
            Render()
        end)
        chip.label:SetWidth(73)
        chip.label:SetHeight(12)
        ui.chips[i] = chip
    end
    ui.count = Text(find, "GameFontHighlightSmall", 16, -80, 328)
    ui.cards = {}
    for i = 1, 4 do
        local card = Box(find, 16, -98 - (i - 1) * 54, 328, 50, "card")
        card.name = Text(card, "GameFontNormal", 14, -9, 170)
        card.name:SetHeight(14)
        card.info = Text(card, "GameFontHighlightSmall", 14, -29, 190)
        card.info:SetHeight(12)
        card.price = Text(card, "GameFontNormal", 190, -18, 60, "RIGHT")
        card.price:SetTextColor(T.RGB("gold"))
        card.button = Button(card, 260, -10, 58, 30, "Open", function()
            if card.result then RequestRogue(card.result) end
        end)
        ui.cards[i] = card
    end
    ui.bar = ScrollBar(find, 351, -98, 212, function(value)
        scroll = math.floor(value + 0.5)
        Render()
    end)
    ui.art = T.Icon(find, "lock", 48, "accent")
    ui.art:SetPoint("TOP", find, "TOP", 0, -150)
    ui.empty = Text(find, "GameFontDisable", 16, -212, 328, "CENTER")
    ui.more = Text(find, "GameFontDisableSmall", 16, -318, 328, "CENTER")
    Style(Button(find, 16, -338, 328, 40, "Find a LockSmith", StartSearch), "gold")
    find:EnableMouseWheel(true)
    find:SetScript("OnMouseWheel", function(_, delta) scroll = scroll - delta Render() end)

    ui.list = Box(find, 16, -44, 328, #BOXES * 22 + 8, "panel")
    ui.list:SetFrameLevel(find:GetFrameLevel() + 20)
    ui.list:EnableMouse(true)
    for i, bx in ipairs(BOXES) do
        Button(ui.list, 4, -4 - (i - 1) * 22, 320, 21, ("%s  |cfff9c53e%d|r"):format(bx[3], bx[2]), function()
            selectedBox, scroll = i, 0
            ui.list:Hide()
            Render()
        end)
    end
    ui.list:Hide()

    -- LockSmith
    local status = Box(rogue, 16, 0, 328, 74, "card")
    ui.skill = Text(status, "GameFontNormalLarge", 14, -12, 300)
    ui.can = Wrapped(status, "GameFontHighlightSmall", 14, -38, 300)
    Text(rogue, "GameFontNormal", 16, -90):SetText("Your price per box")
    local edits = {}
    local function SavePrice()
        local g, s, c = tonumber(edits[1]:GetText()) or 0, tonumber(edits[2]:GetText()) or 0, tonumber(edits[3]:GetText()) or 0
        db.priceCopper = g * 10000 + s * 100 + c
    end
    local p = db.priceCopper
    local values = {math.floor(p / 10000), math.floor(p % 10000 / 100), p % 100}
    for i, unit in ipairs({"|cffffd700g|r", "|cffc7c7cfs|r", "|cffeda55fc|r"}) do
        local x = 16 + (i - 1) * 112
        local edit = Box(rogue, x, -112, 80, 32, "card", "EditBox")
        edit:SetFontObject("ChatFontNormal")
        edit:SetJustifyH("CENTER")
        edit:SetAutoFocus(false)
        edit:SetNumeric(true)
        edit:SetMaxLetters(i == 1 and 5 or 2)
        edit:SetText(tostring(values[i]))
        edit:SetScript("OnTextChanged", function() if edits[3] then SavePrice() end end)
        edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        edit:SetScript("OnTabPressed", function() edits[i % 3 + 1]:SetFocus() end)
        edits[i] = edit
        Text(rogue, "GameFontNormal", x + 86, -120):SetText(unit)
    end
    Wrapped(rogue, "GameFontDisableSmall", 16, -156, 328):SetText("Stay online to receive orders. A popup appears with Invite / Decline. You go offline on logout or /reload.")
    ui.online = Button(rogue, 16, -208, 328, 40, "Go online", ToggleOnline)
    local post = Button(rogue, 16, -256, 328, 36, "Post ad", StartAd)
    if not IsRogue() then
        post:Disable()
        post:SetAlpha(0.45)
        ui.online:Disable()
        ui.online:SetAlpha(0.45)
    end
    Wrapped(rogue, "GameFontDisableSmall", 16, -302, 328):SetText("Post ad fills your chat box for one channel at a time: press Enter to send each, Esc cancels. Message and channels: Options. Also /picklock ad.")

    -- Options
    local function Check(x, y, label, store, key, width)
        local toggle = T.Toggle(settings, store[key], function(on) store[key] = on and true or false end)
        toggle:SetPoint("TOPLEFT", settings, "TOPLEFT", x, y)
        Text(settings, "GameFontHighlightSmall", x + 50, y - 6, width):SetText(label)
    end
    local function Field(y, key, max)
        local e = Box(settings, 16, y, 328, 28, "card", "EditBox")
        e:SetFontObject("ChatFontNormal")
        e:SetAutoFocus(false)
        e:SetMaxLetters(max)
        e:SetTextInsets(8, 8, 0, 0)
        e:SetText(db[key])
        e:SetCursorPosition(0)
        e:SetScript("OnTextChanged", function(self) db[key] = self:GetText() end)
        e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    end
    local function Label(y, text) Text(settings, "GameFontNormal", 16, y, 328):SetText(text) end
    local function Hint(y, text) Text(settings, "GameFontDisableSmall", 16, y, 328):SetText(text) end

    if not IsRogue() then
        Hint(-8, "Only Rogues have Picklock options.")
    else
        Check(16, 0, "Auto-whisper players asking", db, "autoWhisper", 270)
        Field(-30, "advert", 200)
        Hint(-62, "{price} = your price. Online only, 1 per player / 10 min.")
        Check(16, -80, "Auto-invite after the whisper", db, "autoInvite", 270)

        Label(-114, "Listen in")
        for i, c in ipairs(CHANNELS) do
            Check(16 + (i - 1) % 3 * 110, -132 - math.floor((i - 1) / 3) * 28, c[2], db.listen, c[1], 56)
        end
        Label(-194, "Match any of these (comma separated)")
        Field(-212, "match", 250)
        Label(-248, "Ignore messages with any of these")
        Field(-266, "ignore", 250)
        Hint(-298, "\"rogue\" with open / box / chest always matches.")

        Label(-320, "Advert message")
        Field(-338, "post", 250)
        Label(-374, "Post ad to")
        local destinations = {{"yell", "Yell"}, {"trade", "Trade"}, {"general", "General"}, {"lookingforgroup", "LFG"}, {"services", "Services"}}
        for i, c in ipairs(destinations) do
            Check(16 + (i - 1) % 3 * 110, -392 - math.floor((i - 1) / 3) * 28, c[2], db.post_to, c[1], 56)
        end

        Label(-454, "Thank-you after a box is opened")
        Check(16, -474, "Thank-you /w", db, "thankWhisper", 110)
        Check(180, -474, "Thank-you /s", db, "thankSay", 110)
        Hint(-508, "Once per trade. /w is automatic, /s waits for your Enter.")
    end

    -- Refresh every 30 seconds while the list is on screen.
    frame:SetScript("OnUpdate", function()
        if db.tab ~= "rogue" and not ui.showSettings and Now() - lastSearch >= 30 then StartSearch() end
    end)
end

local function OnEvent(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON then return end
        WubExPicklockDB = WubExPicklockDB or {}
        db = WubExPicklockDB
        db.priceCopper = tonumber(db.priceCopper) or 0
        db.online = false -- never silently advertise after login/reload
        if db.autoWhisper == nil then db.autoWhisper = false end
        db.advert = db.advert or DEFAULT_ADVERT
        db.post = db.post or DEFAULT_POST
        if db.thankWhisper == nil then db.thankWhisper = false end
        if db.thankSay == nil then db.thankSay = false end
        if db.autoInvite == nil then db.autoInvite = false end
        db.match = db.match or DEFAULT_MATCH
        db.ignore = db.ignore or DEFAULT_IGNORE
        db.listen = db.listen or {general = true, trade = true, lookingforgroup = true, yell = true}
        db.post_to = db.post_to or {yell = true, trade = true}
    elseif event == "PLAYER_LOGIN" then
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
        end
        RefreshSkill()
    elseif event == "CHAT_MSG_CHANNEL" or event == "CHAT_MSG_YELL" then
        local text, sender, _, channelName, _, _, _, _, _, _, _, guid = ...
        local isYell = event == "CHAT_MSG_YELL"
        if IsMe(sender, guid) then
            AdProgress(isYell and "yell" or "channel", channelName)
        else
            AutoWhisper(text, sender, isYell and "yell" or channelName, guid)
        end
    elseif event == "CHAT_MSG_SAY" then
        local text, sender, _, _, _, _, _, _, _, _, _, guid = ...
        if not IsMe(sender, guid) then AutoWhisper(text, sender, "say", guid) end
    elseif event == "CHAT_MSG_WHISPER" then
        local _, sender, _, _, _, _, _, _, _, _, _, guid = ...
        WhisperReceived(sender, guid)
    elseif event == "CHAT_MSG_SYSTEM" then
        ThankFailed((...))
    elseif event == "TRADE_SHOW" then
        tradeOpen, thanked = true, false
        if online then Flash() end
    elseif event == "PARTY_INVITE_REQUEST" then
        if online then Flash() end
    elseif event == "TRADE_CLOSED" then
        tradeOpen = false
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellId = ...
        if unit == "player" and spellId == PICK_LOCK_SPELL and tradeOpen then Thank() end
    elseif event == "CHAT_MSG_ADDON" then
        HandleAddonMessage(...)
    elseif event == "SPELLS_CHANGED" or event == "SKILL_LINES_CHANGED" or event == "PLAYER_EQUIPMENT_CHANGED" then
        RefreshSkill()
    elseif event == "PLAYER_LOGOUT" then
        if db then db.online = false end
    end
end

local events = CreateFrame("Frame")
for _, event in ipairs({"ADDON_LOADED", "PLAYER_LOGIN", "CHAT_MSG_ADDON", "CHAT_MSG_CHANNEL", "CHAT_MSG_YELL", "CHAT_MSG_SAY", "CHAT_MSG_WHISPER", "CHAT_MSG_SYSTEM", "TRADE_SHOW", "TRADE_CLOSED", "SPELLS_CHANGED", "SKILL_LINES_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LOGOUT", "PARTY_INVITE_REQUEST"}) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", OnEvent)
if events.RegisterUnitEvent then events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player") else events:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED") end

SLASH_WUBEXPICKLOCK1 = "/picklock"
SlashCmdList.WUBEXPICKLOCK = function(msg)
    if not db then Print("Addon is still loading.") return end
    if (msg or ""):lower():match("^%s*ad%s*$") then StartAd() return end
    if W.UI and W.UI.Show then W.UI.Show("Picklock") end
end

if W.UI and W.UI.AddTab then
    W.UI.AddTab("Picklock", function(body)
        CreateUI(body)
        local function Open()
            RefreshSkill()
            if db.tab ~= "rogue" then StartSearch() end
        end
        frame:SetScript("OnShow", Open)
        Open()
    end)
end
