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

local _, ns = ...

local function GetRegion()
    local info = C_BattleNet.GetGameAccountInfoByGUID(UnitGUID('player'))
    return info and info.regionID or GetCurrentRegion()
end

local regionStartTimes = {
    [ 1] = 1500390000,  -- US
    [ 2] = 0,           -- KR
    [ 3] = 1500447600,  -- EU
    [ 4] = 1500505200,  -- TW
    [ 5] = 0,           -- CN
}

-- Astral Keys' idea of the week number
function ns.WeekNum()
    local r = GetRegion()
    local startTime = regionStartTimes[r] or regionStartTimes[1]
    return math.floor( (GetServerTime() - startTime) / 604800 )
end

-- How many seconds we are into the current keystone week
function ns.WeekTime()
    local r = GetRegion()
    local startTime = regionStartTimes[r] or regionStartTimes[1]
    return math.floor( (GetServerTime() - startTime ) % 604800 )
end

function ns.IsKeystoneItem(item)
    if type(item) == 'string' then
        if LinkUtil.IsLinkType(item, "keystone") then
            return true
        end
        item = GetItemInfoFromHyperlink(item)
    elseif type(item) == 'table' then
        item = item:GetItemID()
    end
    -- return item == 187786 or item == 180653
    return item == 180653
end


--[[------------------------------------------------------------------------]]--

ns.Key = { }

local function InitKey(t)
    if not t.link then
        ns.Key.UpdateLink(t)
    end
    ns.Key.UpdateRating(t)
    return t
end

function ns.Key.IsMySource(key)
    return key.source == 'mine'
end

function ns.Key.IsMyFaction(key)
    return key.playerFaction == ns.playerFaction
end

function ns.Key.IsGroup(key)
    if key.playerName == ns.playerName then
        return true
    elseif IsInRaid(LE_PARTY_CATEGORY_HOME) then
        for i = 1, GetNumGroupMembers(LE_PARTY_CATEGORY_HOME) do
            local name, realm = UnitName("raid"..i)
            local fullName = name and string.join('-', name, realm or ns.playerRealm)
            if key.playerName == fullName then
                return true
            end
        end
    elseif IsInGroup(LE_PARTY_CATEGORY_HOME) then
        for i = 1, GetNumGroupMembers(LE_PARTY_CATEGORY_HOME) - 1 do
            local name, realm = UnitName("party"..i)
            local fullName = name and string.join('-', name, realm or ns.playerRealm)
            if key.playerName == fullName then
                return true
            end
        end
    else
        return key:IsGuild(true)
    end
end

function ns.Key.IsActiveLFG(key)
    local activityMapID = select(6, C_ChallengeMode.GetMapUIInfo(key.mapID))
    return activityMapID and activityMapID == ns.currentActivityMap
end

function ns.Key.IsGuild(key, requireOnline)
    if not IsInGuild() then return false end
    for i = 1, GetNumGuildMembers() do
        local name, _, _, _, _, _, _, _, isOnline = GetGuildRosterInfo(i)
        if key.playerName == name and ( isOnline or not requireOnline ) then
            return true
        end
    end
end

function ns.Key.IsMySourceAndFactionKey(key)
    return ns.Key.IsMySource(key) and ns.Key.IsMyFaction(key)
end

function ns.Key.IsNewer(existingKey, newKey)
    if not existingKey then
        return true
    else
        return (
            existingKey.mapID ~= newKey.mapID or
            existingKey.keyLevel ~= newKey.keyLevel
        )
    end
end

function ns.Key.IsNewPlayerData(existingKey, newKey)
    if not existingKey then
        return true
    else
        return (
            existingKey.weekBest ~= newKey.weekBest or
            existingKey.rating ~= newKey.rating
        )
    end
end

function ns.Key.GetUpdateString(key, includeFaction)
    if includeFaction then
        -- Update5 format, with faction
        return format('%s:%s:%d:%d:%d:%d:%d:%d',
                       key.playerName,
                       key.playerClass,
                       key.mapID,
                       key.keyLevel,
                       key.weekBest,
                       key.weekNum,
                       key.playerFaction,
                       key.rating
                    )

    else
        -- UpdateV9 format, no faction included
        return format('%s:%s:%d:%d:%d:%d:%d',
                       key.playerName,
                       key.playerClass,
                       key.mapID,
                       key.keyLevel,
                       key.weekBest,
                       key.weekNum,
                       key.rating
                    )
    end
end

function ns.Key.GetSyncString(key, isGuild)
    if isGuild then
        return format('%s:%s:%d:%d:%d:%d:%d:%d',
                       key.playerName,
                       key.playerClass,
                       key.mapID,
                       key.keyLevel,
                       key.weekBest,
                       key.weekNum,
                       key.weekTime,
                       key.rating
                    )
    else
        return format('%s:%s:%d:%d:%d:%d:%d:%d:%d',
                       key.playerName,
                       key.playerClass,
                       key.mapID,
                       key.keyLevel,
                       key.weekNum,
                       key.weekTime,
                       key.playerFaction,
                       key.weekBest,
                       key.rating
                    )
    end
end

function ns.Key.UpdateRating(key)
    if key.playerName == ns.playerName then
        key.rating = C_ChallengeMode.GetOverallDungeonScore()
    elseif RaiderIO and RaiderIO.GetProfile then
        local n, r = string.split('-', key.playerName)
        local p = RaiderIO.GetProfile(n, r)
        if p and p.mythicKeystoneProfile and p.mythicKeystoneProfile.mplusCurrent then
            key.rating = max(key.rating or 0, p.mythicKeystoneProfile.mplusCurrent.score)
        end
    end
end

local function GetMapScore(mapID)
    local _, overallScore = C_MythicPlus.GetSeasonBestAffixScoreInfoForMap(mapID)
    return overallScore or 0
end

local function GetAffixRatingBonus(keyLevel)
    local bonus = 0
    if keyLevel >= 4 then bonus = bonus + 15 end
    if keyLevel >= 7 then bonus = bonus + 15 end
    if keyLevel >= 10 then bonus = bonus + 15 end
    if keyLevel >= 12 then bonus = bonus + 15 end
    return bonus
end

function ns.Key.GetRatingIncreaseForTiming(key)
    local curTotal = GetMapScore(key.mapID)
    local newTotal = 125 + 15*key.keyLevel + GetAffixRatingBonus(key.keyLevel)
    return max(newTotal-curTotal, 0)
end

function ns.Key.GetText(key)
    return string.format('|cffa335ee%s (%d)|r', key.mapName, key.keyLevel)
end

local keystoneAffixes

local function GetAffixes()
    if not keystoneAffixes then
        keystoneAffixes = {}
        local affixInfo = C_MythicPlus.GetCurrentAffixes()
        if not affixInfo then return end
        for _, info in ipairs(affixInfo) do
            table.insert(keystoneAffixes, info.id)
        end
    end
    return keystoneAffixes
end

function ns.Key.UpdateLink(key)
    -- Everything is in the same week so just assume current affixes
    local affixes = GetAffixes()

    -- Sometimes this is called at login before the affix info is available.
    if not affixes then return end

    local affixFormat
    if key.keyLevel >= 12 then
        affixFormat = '%d:%d:%d:%d:0'
    elseif key.keyLevel >= 10 then
        affixFormat = '%d:%d:%d:0:0'
    elseif key.keyLevel >= 7 then
        affixFormat = '%d:%d:0:0:0'
    elseif key.keyLevel >= 4 then
        affixFormat = '%d:0:0:0:0'
    else
        affixFormat = '0:0:0:0:0'
    end

    local affixString = string.format(affixFormat, unpack(affixes))

    key.link = string.format(
            '|cffa335ee|Hkeystone:180653:%d:%d:%s|h[Keystone: %s (%d)]|h|r',
            key.mapID, key.keyLevel, affixString, key.mapName, key.keyLevel
            )
end

function ns.Key.GetFromLink(link)
    local linkType, linkOptions = LinkUtil.ExtractLink(link)
    local fields = { string.split(':', linkOptions) }
    local itemID, mapID, keyLevel

    if linkType == 'keystone' then
        itemID = tonumber(fields[1])
        mapID = tonumber(fields[2])
        keyLevel = tonumber(fields[3])
    elseif linkType == 'item' then
        itemID = fields[1]
        local numBonus = tonumber(fields[13]) or 0
        local numModifiers = tonumber(fields[14+numBonus]) or 0
        for i = 0, numModifiers-1 do
            local k = tonumber(fields[15+numBonus+2*i])
            local v = tonumber(fields[15+numBonus+2*i+1])
            if k == 17 then
                mapID = v
            elseif k == 18 then
                keyLevel = v
            end
        end
    end

    local newKey = {
        itemID=itemID,
        playerName=ns.playerName,
        playerClass=ns.playerClass,
        playerFaction=ns.playerFaction,
        mapID=mapID,
        mapName=C_ChallengeMode.GetMapUIInfo(mapID),
        weekBest=0,
        keyLevel=keyLevel,
        weekNum=ns.WeekNum(),
        weekTime=ns.WeekTime(),
        link=link,
        source='mine',
    }

    for _, info in ipairs(C_MythicPlus.GetRunHistory(false, true)) do
        newKey.weekBest = max(newKey.weekBest or 0, info.level)
    end

    return InitKey(newKey)
end

function ns.Key.GetFromUpdate5(content, source)
    local playerName, playerClass, mapID, keyLevel, weekBest, weekNum, playerFaction, rating = string.split(':', content)

    -- Make sure we got all the fields.
    if not rating or not tonumber(rating) then return end

    local newKey = {
        itemID=180653,
        playerName=playerName,
        playerClass=playerClass,
        playerFaction=playerFaction,
        mapID=tonumber(mapID),
        mapName=C_ChallengeMode.GetMapUIInfo(tonumber(mapID)),
        keyLevel=tonumber(keyLevel),
        weekBest=tonumber(weekBest),
        weekNum=tonumber(weekNum),
        weekTime=ns.WeekTime(),
        rating=tonumber(rating),
        source=source
    }

    return InitKey(newKey)
end

-- There are two incompatible sync6 packets coming from AstralKeys
-- GUILD   playerName playerClass mapID keyLevel weekBest weekNum  weekTime rating
-- WHISPER playerName playerClass mapID keyLevel weekNum  weekTime faction  weekBest rating

function ns.Key.GetFromSync6(content, source)
    local fields = { string.split(':', content) }

    local playerName, playerClass, mapID, keyLevel, weekNum, weekTime, playerFaction, weekBest, rating
    if #fields == 9 then
        playerName, playerClass, mapID, keyLevel, weekNum, weekTime, playerFaction, weekBest, rating = unpack(fields)
    else
        playerName, playerClass, mapID, keyLevel, weekBest, weekNum, weekTime, rating = unpack(fields)
    end

    -- Make sure we got all the fields.
    if not rating or not tonumber(rating) then return end

    local newKey = {
        itemID=180653,
        playerName=playerName,
        playerClass=playerClass,
        playerFaction=playerFaction or ns.playerFaction,
        mapID=tonumber(mapID),
        mapName=C_ChallengeMode.GetMapUIInfo(tonumber(mapID)),
        keyLevel=tonumber(keyLevel),
        weekBest=tonumber(weekBest),
        weekNum=tonumber(weekNum),
        weekTime=tonumber(weekTime),
        rating=tonumber(rating),
        source=source
    }

    return InitKey(newKey)
end

-- AK still sending V8 and V9 where V9 has faction appended. V8 is a broken
-- format because we can no longer assume guild members are the same faction
-- as we are. LiteKeystone doesn't use faction for anything anyway.

function ns.Key.GetFromUpdateV(content, source)
    local playerName, playerClass, mapID, keyLevel, weekBest, weekNum, rating, playerFaction = string.split(':', content)

    if not rating then return end

    local newKey = {
        itemID=180653,
        playerName=playerName,
        playerClass=playerClass,
        playerFaction=playerFaction or ns.playerFaction,
        mapID=tonumber(mapID),
        mapName=C_ChallengeMode.GetMapUIInfo(tonumber(mapID)),
        keyLevel=tonumber(keyLevel),
        weekBest=tonumber(weekBest),
        weekNum=tonumber(weekNum),
        weekTime=ns.WeekTime(),
        rating=tonumber(rating),
        source=source
    }

    return InitKey(newKey)
end

function ns.Key.GetFromOpenRaid(unitName, info)
    if not unitName:find('-', nil, true) then
        unitName = unitName .. '-' .. ns.playerRealm
    end
    local newKey = {
        itemID=180653,
        playerName=unitName,
        playerClass=select(2, GetClassInfo(info.classID)),
        playerFaction=ns.playerFaction,
        mapID=info.challengeMapID,
        mapName=C_ChallengeMode.GetMapUIInfo(info.challengeMapID),
        keyLevel=info.level,
        weekBest=0,
        rating=info.rating,
        weekNum=ns.WeekNum(),
        weekTime=ns.WeekTime(),
        source=unitName,
    }
    return InitKey(newKey)
end

local function GetGuildMemberClass(playerName)
    if IsInGuild() then
        for i = 1, GetNumGuildMembers() do
            local name, _, _, _, _, _, _, _, _, _, class = GetGuildRosterInfo(i)
            if playerName == name then
                return class
            end
        end
    end
end

function ns.Key.GetFromLibKeystone(keyLevel, mapID, rating, playerName, oldKey)
    oldKey = oldKey or {}
    local playerClass = (oldKey.playerClass or GetGuildMemberClass(playerName) or 'ADVENTURER')
    local playerFaction = (oldKey.playerFaction or ns.playerFaction)
    local weekBest = (oldKey.weekBest or 0)
    local newKey = {
        itemID=180653,
        playerName=playerName,
        playerClass=playerClass,
        playerFaction=playerFaction,
        mapID=mapID,
        mapName=C_ChallengeMode.GetMapUIInfo(mapID),
        keyLevel=keyLevel,
        weekBest=weekBest,
        rating=rating,
        weekNum=ns.WeekNum(),
        weekTime=ns.WeekTime(),
        source=playerName,
    }
    return InitKey(newKey)
end
