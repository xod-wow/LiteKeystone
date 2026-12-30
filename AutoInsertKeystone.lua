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

-- For putting the keystone in the hole. Seems to be a legit typo from
-- Blizzard that it says receptable instead of receptacle.

local function SlotIt()
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local item = Item:CreateFromBagAndSlot(bag, slot)
            if not item:IsItemEmpty() then
                item:ContinueOnItemLoad(
                    function ()
                        if ns.IsKeystoneItem(item) then
                            C_Container.UseContainerItem(bag, slot)
                        end
                    end)
            end
        end
    end
end

EventRegistry:RegisterFrameEventAndCallback('CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN', SlotIt)
