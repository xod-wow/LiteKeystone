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

local messageLog = {}

function ns.Log(...)
    --@debug@
    local ts = TimeUtil.BetterDate(TIMESTAMP_FORMAT_HHMMSS_24HR, time())
    local msg = format(...)
    table.insert(messageLog, ts .. " " .. msg)
    ns.Fire()
    --@end-debug@
end

function ns.GetLogMessages()
    return messageLog
end
