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

-- Trivial callback system, it's terrible but good enough for just
-- updating the UI when new keys info is available.
--
local callbacks = {}

function ns.RegisterCallback(owner, func)
    callbacks[owner] = func
end

function ns.UnregisterCallback(owner)
    callbacks[owner] = nil
end

function ns.Fire()
    for owner, func in pairs(callbacks) do
        func(owner)
    end
end
