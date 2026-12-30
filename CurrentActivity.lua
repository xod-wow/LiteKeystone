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

local function Update(resultID)
    if resultID ~= nil then
        local searchResultInfo = C_LFGList.GetSearchResultInfo(resultID)
        local activityID = searchResultInfo.activityIDs[1]
        local isWarMode = searchResultInfo.isWarMode
        local activityInfo = C_LFGList.GetActivityInfoTable(activityID, nil, isWarMode)
        if activityInfo.isMythicPlusActivity then
            ns.currentActivityMap = activityInfo.mapID
        end
    else
        ns.currentActivityMap = nil
    end
    ns.Fire()
end

local function OnEvent(_self, event, ...)
    if event == 'LFG_LIST_JOINED_GROUP' then
        local resultID, _kstringGroupName = ...
        Update(resultID)
    elseif event == 'GROUP_LEFT' then
        Update(nil)
    end
end

local eventFrame = CreateFrame('Frame')
eventFrame:SetScript('OnEvent', OnEvent)
eventFrame:RegisterEvent('LFG_LIST_JOINED_GROUP')
eventFrame:RegisterEvent('GROUP_LEFT')
