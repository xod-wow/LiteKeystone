--[[----------------------------------------------------------------------------

  Copyright 2020 Mike Battersby

  LiteKeystone is free software: you can redistribute it and/or modify it under
  the terms of the GNU General Public License, version 2, as published by
  the Free Software Foundation.

  LiteKeystone is distributed in the hope that it will be useful, but WITHOUT
  ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or
  FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for
  more details.

  The file LICENSE.txt included with LiteKeystone contains a copy of the
  license. If the LICENSE.txt file is missing, you can find a copy at
  http://www.gnu.org/licenses/old-licenses/gpl-2.0.txt

----------------------------------------------------------------------------]]--

local addonName, ns = ...

local function IsBNetWowAccount(gameAccountInfo)
    return gameAccountInfo ~= nil
        and gameAccountInfo.clientProgram == BNET_CLIENT_WOW
        and gameAccountInfo.wowProjectID == 1
        and gameAccountInfo.isInCurrentRegion == true
end

local function GetWoWGameAccountID(bnFriendIndex)
    for gameAccountIndex = 1, C_BattleNet.GetFriendNumGameAccounts(bnFriendIndex) do
        local info = C_BattleNet.GetFriendGameAccountInfo(bnFriendIndex, gameAccountIndex)
        if IsBNetWowAccount(info) then
            return info.gameAccountID
        end
    end
end

local LOR = LibStub('LibOpenRaid-1.0', true)
local LKS = LibStub('LibKeystone', true)

--[[------------------------------------------------------------------------]]--

LiteKeystone = CreateFrame('Frame')

function LiteKeystone:RequestData()
    LOR.RequestKeystoneDataFromGuild()
    self:RequestKeysFromGuild()
    self:RequestKeysFromFriends()
end

function LiteKeystone:SlashCommand(arg)
    local arg1, arg2 = string.split(' ', arg)
    local n = arg1:len()

    if  arg1 == '' or arg1 == ('show'):sub(1,n) then
        LiteKeystoneInfo:Show()
        return true
    end

    if arg1 == 'push' then
        self:PushMyKeys()
        self:PushSyncKeys()
        return true
    end

    if arg1 == 'scan' then
        self:ScanAndPushKeys('COMMANDLINE')
        return true
    end

    if arg1 == ('request'):sub(1,n) then
        self:RequestData()
        return true
    end

    if arg1 == 'reset' then
        self:Reset()
        return true
    end

    if arg1 == ('keys'):sub(1,n) then
        if IsInGroup(LE_PARTY_CATEGORY_HOME) then
            self:ReportKeys('IsGroup', 'PARTY')
        end
        return true
    end

    if arg1 == ('mykeys'):sub(1,n) then
        if IsInGroup(LE_PARTY_CATEGORY_HOME) then
            self:ReportKeys('IsMySource', 'PARTY')
        end
        return true
    end

    if arg1 == ('report'):sub(1,n) then
        if IsInGroup(LE_PARTY_CATEGORY_HOME) then
            self:ReportKeys('IsMyFaction', 'PARTY')
        elseif IsInGuild() then
            self:ReportKeys('IsMyFaction', 'GUILD')
        end
        return true
    end

    if arg1 == 'scale' and tonumber(arg2) then
        local scale = Clamp(tonumber(arg2), 0.5, 1.5)
        self.db.uiScale = scale
        ns.Fire()
        return true
    end

    --@debug@
    if arg1 == 'teleportdata' and _G._LiteLiteText then
        local data = ns.TeleportData()
        local text = C_EncodingUtil.SerializeJSON(data)
        _G._LiteLiteText.EditBox:SetText(text)
        _G._LiteLiteText:Show()
        _G._LiteLiteText.EditBox:SetText(text)
        return true
    end
    --@end-debug@

    ns.printf('Usage:')
    ns.printf(' /lk keys')
    ns.printf(' /lk mykeys')
    ns.printf(' /lk push')
    ns.printf(' /lk request')
    ns.printf(' /lk scan')
    ns.printf(' /lk scale 0.5 - 1.5')
    return true
end

function LiteKeystone:Initialize()

    LiteKeystoneDB = LiteKeystoneDB or {}
    self.db = LiteKeystoneDB
    self.db.playerKeys = self.db.playerKeys or {}
    self.db.uiScale = self.db.uiScale or 1.0

    SlashCmdList.LiteKeystone = function (...) self:SlashCommand(...) end
    _G.SLASH_LiteKeystone1 = "/litekeystone"
    _G.SLASH_LiteKeystone2 = "/lk"

    ns.playerName = string.join('-', UnitFullName('player'))
    ns.playerRealm = GetRealmName()
    ns.playerClass = select(2, UnitClass('player'))

    if UnitFactionGroup('player') == 'Alliance' then
        ns.playerFaction = 0
    else
        ns.playerFaction = 1
    end
    self:RemoveExpiredKeys()
    EventUtil.ContinueOnAddOnLoaded('RaiderIO', function () self:UpdateKeyRatings() end)

    C_ChatInfo.RegisterAddonMessagePrefix('AstralKeys')

    LOR.RegisterCallback(self, 'KeystoneUpdate', 'UpdateOpenRaidKeys')
    LOR.RequestKeystoneDataFromGuild()

    LKS.Register(self, function (...) self:UpdateLibKeystoneKey(...) end)
    LKS.Request('GUILD')

    self:RegisterEvent('CHAT_MSG_ADDON')
    self:RegisterEvent('BN_CHAT_MSG_ADDON')
    self:RegisterEvent('GUILD_ROSTER_UPDATE')
    self:RegisterEvent('CHALLENGE_MODE_COMPLETED')
    self:RegisterEvent('CHALLENGE_MODE_MAPS_UPDATE')
    self:RegisterEvent('CHALLENGE_MODE_START')
    self:RegisterEvent('ITEM_PUSH')
    self:RegisterEvent('ITEM_COUNT_CHANGED')
    self:RegisterEvent('ITEM_CHANGED')
    self:RegisterEvent('CHAT_MSG_PARTY')
    self:RegisterEvent('CHAT_MSG_PARTY_LEADER')
    self:RegisterEvent('LFG_LIST_JOINED_GROUP')
    self:RegisterEvent('GROUP_LEFT')

    C_MythicPlus.RequestMapInfo()
    C_MythicPlus.RequestCurrentAffixes()

    self:DelayScan('Initialize')

    ns.printf('Initialized.')
end

function LiteKeystone:MyKey()
    return self.db.playerKeys[ns.playerName]
end

function LiteKeystone:Reset()
    table.wipe(self.db.playerKeys)
    self:ScanAndPushKeys('Reset')
end

function LiteKeystone:AnnounceNewKeystone(newKey)
    if not IsInGroup(LE_PARTY_CATEGORY_HOME) then
        return
    elseif C_ChallengeMode.IsChallengeModeActive() then
        return
    else
        local msg = string.format("New <%s> %s", addonName, newKey.link)
        SendChatMessage(msg, 'PARTY')
    end
end

function LiteKeystone:ProcessItem(item)
    if not ns.IsKeystoneItem(item) then
        return
    end

    local newKey = ns.Key.GetFromLink(item:GetItemLink())

    ns.Log('Found key: mapid %d (%s), level %d, weekbest %d, rating %d.',
            newKey.mapID, newKey.mapName, newKey.keyLevel, newKey.weekBest, newKey.rating)

    local existingKey = self.db.playerKeys[ns.playerName]

    if ns.Key.IsNewer(existingKey, newKey) then
        ns.Log('New key, saving.')
        self.db.playerKeys[ns.playerName] = newKey
        self:AnnounceNewKeystone(newKey)
        self:PushMyKeys(newKey)
        ns.Fire()
    elseif ns.Key.IsNewPlayerData(existingKey, newKey) then
        ns.Log('New player data, saving.')
        self.db.playerKeys[ns.playerName] = newKey
        self:PushMyKeys(newKey)
        ns.Fire()
    elseif not ns.Key.IsMySource(existingKey) then
        ns.Log('Replacing received key with new key.')
        self.db.playerKeys[ns.playerName] = newKey
    else
        ns.Log('Same key, ignored.')
    end
end

-- Don't call C_MythicPlus.RequestMapInfo here or it'll infinite loop
function LiteKeystone:ScanAndPushKeys(reason)
    ns.Log('Scanning my keys: %s.', tostring(reason))
    ns.Log("> GetActiveChallengeMapID: %s", tostring(C_ChallengeMode.GetActiveChallengeMapID()))
    ns.Log("> HasSlottedKeystone: %s", tostring(C_ChallengeMode.HasSlottedKeystone()))
    ns.Log("> IsChallengeModeActive: %s", tostring(C_ChallengeMode.IsChallengeModeActive()))
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local item = Item:CreateFromBagAndSlot(bag, slot)
            if not item:IsItemEmpty() then
                item:ContinueOnItemLoad(
                    function () self:ProcessItem(item) end)
            end
        end
    end
end

function LiteKeystone:DelayScan(trigger, delay)
    if trigger then ns.Log('DelayScan ' .. trigger) end
    C_Timer.After(delay or 1, function () self:ScanAndPushKeys(trigger) end)
end

function LiteKeystone:UpdateKeyRatings()
    for _,key in pairs(self.db.playerKeys) do
        ns.Key.UpdateRating(key)
    end
end

function LiteKeystone:RemoveExpiredKeys()
    local thisWeek = ns.WeekNum()
    for player,key in pairs(self.db.playerKeys) do
        if key.weekNum ~= thisWeek then
            self.db.playerKeys[player] = nil
        end
    end
    ns.Fire()
end

function LiteKeystone:RespondToPing(source)
    local msg = 'BNet_query response'
    if type(source) == 'number' then
        BNSendGameData(source, 'AstralKeys', msg)
    else
        C_ChatInfo.SendAddonMessage('AstralKeys', msg, 'WHISPER', nil, source)
    end
end

function LiteKeystone:PushMyKeys(key, recipient)

    key = key or self:MyKey()

    if not key then return end

    local msgWhisper = 'update5 ' .. ns.Key.GetUpdateString(key, true)
    local msgGuild = 'updateV9 ' .. ns.Key.GetUpdateString(key, false)

    if recipient then
        if type(recipient) == 'number' then
            BNSendGameData(recipient, 'AstralKeys', msgWhisper)
        else
            C_ChatInfo.SendAddonMessage('AstralKeys', msgWhisper, 'WHISPER', recipient)
        end
    else
        if IsInGuild() then
            C_ChatInfo.SendAddonMessage('AstralKeys', msgGuild, 'GUILD')
        end

        local numFriends = BNGetNumFriends()
        for i = 1, numFriends do
            local gameAccountID = GetWoWGameAccountID(i)
            if gameAccountID then
                BNSendGameData(gameAccountID, 'AstralKeys', msgWhisper)
            end
        end
    end
end

function LiteKeystone:UpdateWeekly(playerName, weekBest)
    if self.db.playerKeys[playerName] then
        self.db.playerKeys[playerName].weekBest = weekBest
        self.db.playerKeys[playerName].weekTime = ns.WeekTime()
        ns.Fire()
    end
end

function LiteKeystone:ReceiveKey(newKey, action, isReliable)
    local existingKey = self.db.playerKeys[newKey.playerName]

    -- Don't accept our own keys back from other people
    if existingKey and existingKey.source == 'mine' then
        return
    elseif newKey.playerName == ns.playerName then
        return
    end

    if existingKey and not isReliable and existingKey.weekTime >= newKey.weekTime then
        return
    end

    if existingKey then
        newKey.weekBest = math.max(existingKey.weekBest or 0, newKey.weekBest or 0)
        newKey.rating = math.max(existingKey.rating or 0, newKey.rating or 0)
    end

    if ns.Key.IsNewer(existingKey, newKey) then
        ns.Log('%s via %s: %s %s', newKey.source, action, newKey.playerName, newKey.link or UNKNOWN)
        self.db.playerKeys[newKey.playerName] = newKey
        ns.Fire()
    end
end

-- XXX I should turn this into a proper iterator
local function batch(keyList, max)
    local batches = { }
    local msg

    for _,k in ipairs(keyList) do
       if not msg then
            msg = k
        elseif msg:len() + k:len() + 1 > max then
            table.insert(batches, msg)
            msg = k
        else
            msg = msg .. '_' .. k
        end
    end
    if msg then
        table.insert(batches, msg)
    end

    return batches
end

function LiteKeystone:PushSyncKeys()
    if not IsInGuild() then return end

    local guildKeys = {}

    for i = 1, GetNumGuildMembers() do
        local name = GetGuildRosterInfo(i)
        if name ~= ns.playerName and self.db.playerKeys[name] then
            local msg = ns.Key.GetSyncString(self.db.playerKeys[name], true)
            table.insert(guildKeys, msg)
        end
    end

    if #guildKeys == 0 then return end

    for _,msg in ipairs(batch(guildKeys, 240)) do
        C_ChatInfo.SendAddonMessage('AstralKeys', 'sync6 ' .. msg, 'GUILD')
    end
end

-- Assumes LibOpenraid-1.0 and LibStub exist, don't call unless true

-- LibOpenRaid doesn't pass self even though it insists on a method
function LiteKeystone.UpdateOpenRaidKeys()
    local self = LiteKeystone

    for unitName, info in pairs(LOR.GetAllKeystonesInfo()) do
        if info.challengeMapID ~= 0 then
            local newKey = ns.Key.GetFromOpenRaid(unitName, info)
            if ns.Key.IsGuild(newKey) then
                self:ReceiveKey(newKey, 'LibOpenRaid', true)
            end
        end
    end
end

function LiteKeystone:UpdateLibKeystoneKey(keyLevel, mapID, rating, playerName)
    -- LibKeystone sends us an update with just the rating for 'player' if
    -- we don't own a keystone, which seems pretty pointless but I guess is
    -- needed for whatever BigWigs UI it is written specifically for.
    if keyLevel == 0 then return end

    if playerName:find('-', nil, true) == nil then
        playerName = string.format('%s-%s', playerName, ns.playerRealm)
    end

    ns.Log('DATA LibKeystone %s: %d %d %d', playerName, keyLevel, mapID, rating)
    local oldKey = self.db.playerKeys[playerName]
    local newKey = ns.Key.GetFromLibKeystone(keyLevel, mapID, rating, playerName, oldKey)
    if ns.Key.IsGuild(newKey) then
        self:ReceiveKey(newKey, 'LibKeystone', true)
    end
end

function LiteKeystone:RequestKeysFromGuild()
    if IsInGuild() then
        C_ChatInfo.SendAddonMessage('AstralKeys', 'request', 'GUILD')
        LKS.Request('GUILD')
    end
end

function LiteKeystone:RequestKeysFromFriends()
    local numFriends = BNGetNumFriends()
    for i = 1, numFriends do
        local gameAccountID = GetWoWGameAccountID(i)
        if gameAccountID then
            BNSendGameData(gameAccountID, 'AstralKeys', 'BNet_query ping')
        end
    end

    for i = 1, C_FriendList.GetNumFriends() do
        local info = C_FriendList.GetFriendInfoByIndex(i)
        if info.connected and not info.mobile then
            C_ChatInfo.SendAddonMessage('AstralKeys', 'BNet_query ping', 'WHISPER', nil, info.name)
        end
    end
end

function LiteKeystone:RequestKeysFromParty()
    LKS.Request('PARTY')
end

function LiteKeystone:GetPlayerName(key, useColor, hideRealm)
    local p = key.playerName
    if hideRealm then
        p = strsplit('-', p)
    else
        p = p:gsub('-.*'..ns.playerRealm, '')
    end
    if useColor then
        return RAID_CLASS_COLORS[key.playerClass]:WrapTextInColorCode(p)
    else
        return p
    end
end

function LiteKeystone:GetPrintString(key, useColor, hideRealm)
    local player = self:GetPlayerName(key, useColor, hideRealm)
    return string.format('%s : %s', player, key.link)
end

local sorts = {}
do
    sorts.KEYLEVEL = function (a, b)
        if a.keyLevel ~= b.keyLevel then
            return a.keyLevel > b.keyLevel
        end
        if a.mapID ~= b.mapID then
            local aName = C_ChallengeMode.GetMapUIInfo(a.mapID)
            local bName = C_ChallengeMode.GetMapUIInfo(b.mapID)
            return aName < bName
        end
        if a.playerName ~= b.playerName then
            return a.playerName < b.playerName
        end
    end
    sorts.KEYNAME = function (a, b)
        if a.mapID ~= b.mapID then
            local aName = C_ChallengeMode.GetMapUIInfo(a.mapID)
            local bName = C_ChallengeMode.GetMapUIInfo(b.mapID)
            return aName < bName
        end
        if a.keyLevel ~= b.keyLevel then
            return a.keyLevel > b.keyLevel
        end
        if a.playerName ~= b.playerName then
            return a.playerName < b.playerName
        end
    end
    sorts.PLAYERNAME = function (a, b)
        if a.playerName ~= b.playerName then
            return a.playerName < b.playerName
        end
        if a.mapID ~= b.mapID then
            local aName = C_ChallengeMode.GetMapUIInfo(a.mapID)
            local bName = C_ChallengeMode.GetMapUIInfo(b.mapID)
            return aName < bName
        end
        if a.keyLevel ~= b.keyLevel then
            return a.keyLevel > b.keyLevel
        end
    end
    sorts.WEEKBEST = function (a, b)
        if a.weekBest ~= b.weekBest then
            return a.weekBest > b.weekBest
        end
        return sorts.KEYLEVEL(a, b)
    end
    sorts.RATING = function (a, b)
        if a.rating == b.rating then
            return sorts.KEYLEVEL(a, b)
        elseif not a.rating then
            return false
        elseif not b.rating then
            return true
        else
            return a.rating > b.rating
        end
    end
end

function LiteKeystone:SortedKeys(filterMethod, sortType)

    local filter = ns.Key[filterMethod]

    local sortedKeys = {}

    for _,key in pairs(self.db.playerKeys) do
        if not filter or filter(key) then
            table.insert(sortedKeys, key)
        end
    end

    table.sort(sortedKeys, sorts[sortType] or sorts.KEYLEVEL)

    return sortedKeys
end

-- Other than correctly formatted hyperlinks you can't send colors in chat
-- messages. It doesn't cause an error, the message is just silently discarded

function LiteKeystone:ReportKeys(filterMethod, chatType, chatArg)
    local sortedKeys = self:SortedKeys(filterMethod)
    for _,key in ipairs(sortedKeys) do
        local msg = ns.GetPrintString(key, false, chatType == 'PARTY')
        SendChatMessage(msg, chatType, nil, chatArg)
    end
end

function LiteKeystone:ProcessAddonMessage(text, source)
    local action, content = string.split(' ', text, 2)

    if source == ns.playerName then return end

    if action == 'updateV9' or action == 'updateV8' then
        ns.Log('DATA %s: %s %s', tostring(source), action, content)
        local newKey = ns.Key.GetFromUpdateV(content, source)
        if newKey then
            self:ReceiveKey(newKey, action, true)
        end
    elseif action == 'update5' then
        ns.Log('DATA %s: %s %s', tostring(source), action, content)
        local newKey = ns.Key.GetFromUpdate5(content, source)
        if newKey then
            self:ReceiveKey(newKey, action, true)
        end
    elseif action == 'sync6' then
        for entry in content:gmatch('[^_]+') do
            ns.Log('DATA %s: %s %s', tostring(source), action, entry)
            local newKey = ns.Key.GetFromSync6(entry, source)
            if newKey then
                self:ReceiveKey(newKey, action)
            end
        end
    elseif action == 'updateWeekly' then
        ns.Log('DATA %s: %s %s', tostring(source), action, content)
        self:UpdateWeekly(source, tonumber(content))
    elseif action == 'BNet_query' then
        ns.Log('DATA %s: %s %s', tostring(source), action, content)
        if content == 'ping' then
            self:RespondToPing(source)
        elseif content == 'response' then
            self:PushMyKeys(nil, source)
        end
    elseif action == 'request' then
        ns.Log('DATA %s: %s', tostring(source), action)
        self:PushMyKeys()
        self:PushSyncKeys()
    end
end

function LiteKeystone:OnEvent(event, ...)
    if event == 'PLAYER_LOGIN' then
        self:Initialize()
    elseif event == 'CHAT_MSG_ADDON' then
        local prefix, text, _chatType, sender = ...
        if prefix == 'AstralKeys' then
            self:ProcessAddonMessage(text, sender)
        end
    elseif event == 'BN_CHAT_MSG_ADDON' then
        local prefix, text, _chatType, gameAccountID = ...
        if prefix == 'AstralKeys' then
            local gameAccountInfo = C_BattleNet.GetGameAccountInfoByID(gameAccountID)
            if IsBNetWowAccount(gameAccountInfo) then
                self:ProcessAddonMessage(text, gameAccountID)
            end
        end
    elseif event == 'CHAT_MSG_PARTY' or event == 'CHAT_MSG_PARTY_LEADER' then
        local text = ...
        if not issecretvalue(text) and text == '!keys' then
            local key = self:MyKey()
            if key then
                SendChatMessage(key.link, 'PARTY', nil)
            end
        end
    elseif event == 'GUILD_ROSTER_UPDATE' then
        local elapsed = GetServerTime() - (self.lastKeyBroadcast or 0)
        if elapsed > 30 then
            self.lastKeyBroadcast = GetServerTime()
            self:PushMyKeys()
        end
    elseif event == 'CHALLENGE_MODE_MAPS_UPDATE' then
        self:DelayScan(event)
    elseif event == 'CHALLENGE_MODE_START' then
        -- As soon as you start a keystone the key level lowers by one but you don't
        -- get an ITEM_CHANGED event. I used not to care about this but LibOpenRaid
        -- updates it right away which can cause issues. It's equaly annoying that
        -- AstralKeys also has this issue and then we keep flipflopping between
        -- believing AstralKeys and LibOpenRaid.
        self:DelayScan(event)
    elseif event == 'CHALLENGE_MODE_COMPLETED' then
        -- This is to try to force new data for weekbest, but if there is no new
        -- data it won't trigger CHALLENGE_MODE_MAPS_UPDATE and I have no idea how
        -- this is actually meant to work.
        C_MythicPlus.RequestMapInfo()
    elseif event == 'ITEM_PUSH' then
        local _bag, iconID = ...
        if iconID == 525134 or iconID == 531324 or iconID == 4352494 then
            self:DelayScan(event)
        end
    elseif event == 'ITEM_COUNT_CHANGED' then
        -- Not getting ITEM_PUSH for opening the Great Vault since DF.
        local itemID = ...
        if ns.IsKeystoneItem(itemID) then
            self:DelayScan(event)
        end
    elseif event == 'ITEM_CHANGED' then
        -- Keystone trader at the end of finishing a M+ or the keystone downgrader.
        -- The link could be keystone:itemid or item:itemid. This used to use
        -- ProcessItem on an item created from toLink but item: style keystone
        -- links don't have any details in them.
        local _fromLink, toLink = ...
        if ns.IsKeystoneItem(toLink) then
            self:DelayScan(event)
        end
    end
end

local function GetSeasonBestForMap(mapID)
    local inTimeInfo, overTimeInfo = C_MythicPlus.GetSeasonBestForMap(mapID)
    if not inTimeInfo then
        return overTimeInfo
    elseif not overTimeInfo then
        return inTimeInfo
    elseif inTimeInfo.dungeonScore >= overTimeInfo.dungeonScore then
        return inTimeInfo
    else
        return overTimeInfo
    end
end

function LiteKeystone:GetResilienceLevel()
    local levels = {}
    for _, mapID in pairs(C_ChallengeMode.GetMapTable()) do
        local inTimeInfo = C_MythicPlus.GetSeasonBestForMap(mapID)
        if inTimeInfo then
            table.insert(levels, inTimeInfo.level)
        else
            return  -- at least one with no timed score, bail out
        end
    end
    local minAllTimed = math.min(unpack(levels))
    if minAllTimed >= 12 then
        return minAllTimed
    end
end

function LiteKeystone:GetLevelString(mapID, level, duration)
    local _, _, mapTimer = C_ChallengeMode.GetMapUIInfo(mapID)
    -- Challenger's Peril adds 90s to timer
    local extraTime = level >= 12 and 90 or 0
    local stars
    if duration < mapTimer * 0.6 + extraTime then
        stars = '+++'
    elseif duration < mapTimer * 0.8 + extraTime then
        stars = '++'
    elseif duration < mapTimer + extraTime then
        stars = '+'
    else
        stars= ''
    end
    return format('%s%d', stars, level)
end

function LiteKeystone:SortedDungeons()
    local output = { }

    for _, mapID in pairs(C_ChallengeMode.GetMapTable()) do
        local mapName, _, mapTimer, _, _, activityMap = C_ChallengeMode.GetMapUIInfo(mapID)
        local info = GetSeasonBestForMap(mapID)
        local outputRow = {
            mapID = mapID,
            mapName = mapName,
            mapTimer = mapTimer,
            isActiveLFG = (activityMap == ns.currentActivityMap),
        }
        if info then
            -- Challenger's Peril adds 90s to timer (not scaled for + rating)
            local extraTime = info.level >= 12 and 90 or 0
            outputRow.mapTimer = mapTimer + extraTime
            outputRow.overallScore = info.dungeonScore
            outputRow.level = self:GetLevelString(mapID, info.level, info.durationSec)
            outputRow.durationSec = info.durationSec
        end
        table.insert(output, outputRow)
    end

    table.sort(output,
        function (a, b)
            if a.overallScore ~= b.overallScore then
                return (a.overallScore or 0) > (b.overallScore or 0)
            else
                return a.mapName < b.mapName
            end
        end)
    return output
end

function LiteKeystone:GetUnitSummaryForMap(unit, mapID)
    local summary = C_PlayerInfo.GetPlayerMythicPlusRatingSummary(unit)
    for _, runInfo in ipairs(summary and summary.runs or {}) do
        if runInfo.challengeModeID == mapID then
            runInfo.bestRunString = self:GetLevelString(mapID, runInfo.bestRunLevel, runInfo.bestRunDurationMS/1000)
            return runInfo
        end
    end
end

do
    LiteKeystone_AddonCompartmentFunc = function () LiteKeystoneInfo:Show() end
    LiteKeystone:SetScript('OnEvent', LiteKeystone.OnEvent)
    LiteKeystone:RegisterEvent('PLAYER_LOGIN')
end
