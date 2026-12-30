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

-- This is a developer tool, not used in the addon itself

function ns.TeleportData()
    local ChallengeModeMaps = {}
    for id = 1, 10000 do
        local name = C_ChallengeMode.GetMapUIInfo(id)
        if name then
            ChallengeModeMaps[name] = id
        end
    end

    local TeleportSpells = {}
    for i = 1, GetNumFlyouts() do
        local id = GetFlyoutID(i)
        local numSlots = select(3, GetFlyoutInfo(id))
        for slotIndex = 1, numSlots do
            local spellID = GetFlyoutSlotInfo(id, slotIndex)
            local spellDescription = C_Spell.GetSpellDescription(spellID)
            if spellDescription and spellDescription:find('Teleport to', nil, true) then
                TeleportSpells[spellID] = spellDescription
            end
        end
    end

    local function GetTeleportSpells(name)
        local out = { }
        for id, desc in pairs(TeleportSpells) do
            if desc:find(name, nil, true) then
                table.insert(out, id)
            end
        end
        return out
    end

    local function GetMapContinent(mapID)
        while true do
            local info = C_Map.GetMapInfo(mapID)
            if not info then
                return
            elseif info.mapType == Enum.UIMapType.Continent then
                return mapID, info.name
            elseif mapID == info.parentMapID then
                return
            else
                mapID = info.parentMapID
            end
        end
    end

    local out = {}

    for tierIndex = 1, EJ_GetNumTiers()-1 do
        EJ_SelectTier(tierIndex)
        local dungeonIndex = 1
        while true do
            local instanceID, name, _description = EJ_GetInstanceByIndex(dungeonIndex, false)
            if not instanceID then break end

            if ChallengeModeMaps[name] then
                -- With luck EJ_SelectInstance has filled in the mapID return
                EJ_SelectInstance(instanceID, false)
                local mapID = select(8, EJ_GetInstanceByIndex(dungeonIndex, false))
                local mapInfo = C_Map.GetMapInfo(mapID)

                table.insert(out,
                    {
                        mapID = mapID,
                        parentMapID = ( mapInfo and mapInfo.parentMapID or 0 ),
                        continentMapID = GetMapContinent(mapID),
                        name = name,
                        spellID = GetTeleportSpells(name),
                        challengeModeID = { ChallengeModeMaps[name] },
                        tier = tierIndex
                    })

            end

            dungeonIndex = dungeonIndex + 1
        end
    end

    table.sort(out,
        function (a, b)
            if a.tier == b.tier then
                return a.name < b.name
            else
                return a.tier < b.tier
            end
        end)

    return out
end
