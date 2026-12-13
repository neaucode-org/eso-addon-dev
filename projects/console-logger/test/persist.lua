-- luajit test/persist.lua : the buffer lives in the saved variables, so it survives a UI load (reload, relog)
local function d() end
_G.d = d

-- What the game keeps between UI loads: the saved-variables global, written out and read back as plain data.
local disk = nil
local function serialize(v)
    if type(v) ~= "table" then
        assert(type(v) == "string" or type(v) == "number" or type(v) == "boolean", "unsaveable " .. type(v))
        return v
    end
    assert(getmetatable(v) == nil, "saved table carries a metatable")
    local out = {}
    for k, val in pairs(v) do out[serialize(k)] = serialize(val) end
    return out
end

local clock = 0
local order = {}
for line in io.lines("src/LibConsoleLogger.addon") do if line:match("^%S+%.lua$") then order[#order + 1] = line end end

-- One UI load: a fresh Lua state for the library, the saved variables read from `disk`, ADD_ON_LOADED fired.
local function uiLoad()
    LibConsoleLogger = nil
    local store = disk and serialize(disk) or {}
    local onLoaded
    EVENT_MANAGER = {
        RegisterForEvent = function(_, _, _, fn) onLoaded = onLoaded or fn end,
        RegisterForUpdate = function() end, UnregisterForUpdate = function() end, UnregisterForEvent = function() end,
    }
    ZO_SavedVars = { NewAccountWide = function(_, _, _, _, defaults)
        for k, v in pairs(defaults) do if store[k] == nil then store[k] = v end end
        return setmetatable({}, { __index = store, __newindex = function(_, k, v) store[k] = v end })
    end }
    GetGameTimeMilliseconds = function() return clock end
    GetFrameTimeMilliseconds = function() return clock end
    GetTimeStamp = function() return 1794700000 end
    zo_callLater = function() end
    for _, f in ipairs(order) do pcall(assert(loadfile("src/" .. f))) end
    assert(onLoaded, "Main.lua registered ADD_ON_LOADED")
    onLoaded(nil, "LibConsoleLogger")
    return LibConsoleLogger.WebExport, function() disk = serialize(store) end
end

-- first load: logging gets enabled, lines are buffered, the game saves at the loading screen
local W, save = uiLoad()
LibConsoleLogger:SetEnabled(true)
assert(W.BufferCount() == 0, "a fresh install starts empty")
for i = 1, 5 do W.BufferD("before " .. i) end
save()

-- second load (a relog): the earlier lines are back in front, then one marker, then the new lines
clock = 42155500
W, save = uiLoad()
local lines = W.BufferGetLines()
assert(#lines == 6, "5 kept + the load marker, got " .. #lines)
assert(lines[1] == "before 1" and lines[5] == "before 5", "kept in order: " .. lines[1])
assert(lines[6]:find("UI loaded %d%d%d%d%-%d%d%-%d%d %d%d:%d%d:%d%d %(game clock 42155%.5 s, 5 earlier lines kept, v" .. LibConsoleLogger.version:gsub("%.", "%%.") .. "%)"), "marker, with the library's version: " .. lines[6])
W.BufferD("after 1")
assert(W.BufferGetLines()[7] == "after 1", "new lines follow")
save()

-- the line cap still holds across loads: 50 lines max keeps the newest
LibConsoleLogger:SetMaxLines(50)
for i = 1, 100 do W.BufferD("fill " .. i) end
save()
W, save = uiLoad()
lines = W.BufferGetLines()
assert(#lines == 50 and lines[49] == "fill 100" and lines[50]:find("49 earlier lines kept"), "cap across loads: " .. #lines .. " / " .. lines[50])
LibConsoleLogger:SetMaxLines(4000)

-- a long session keeps working on the saved table after the ring renumbers itself
for i = 1, 40000 do W.BufferD(tostring(i)) end
save()
W, save = uiLoad()
lines = W.BufferGetLines()
assert(#lines == 4000 and lines[3999] == "40000", "renumbered ring saved whole: " .. #lines .. " / " .. tostring(lines[3999]))

-- Clear empties the saved copy too
LibConsoleLogger:Clear()
save()
W, save = uiLoad()
assert(W.BufferCount() == 1 and W.BufferGetLines()[1]:find("0 earlier lines kept"), "cleared log stays cleared")

-- disabling logging drops the saved log, and a disabled load neither keeps nor marks anything
W.BufferD("secret")
LibConsoleLogger:SetEnabled(false)
save()
assert(disk.log.lines == nil, "disabled: nothing left on disk")
W, save = uiLoad()
assert(W.BufferCount() == 0, "disabled load stays empty")
-- lines left on disk by a build that was disabled without clearing are dropped as well
disk.log = { lines = { "stale" }, head = 1, tail = 1, bytes = 6 }
W, save = uiLoad()
save()
assert(W.BufferCount() == 0 and disk.log.lines == nil, "disabled load drops stale lines")

-- a saved log that cannot be read (hand-edited, another format) is treated as empty, not an error
disk.enabled = true
for _, bad in ipairs({ "text", { lines = "x", head = 1, tail = 1 }, { lines = {}, head = 1, tail = 1e9 }, { lines = { 1, "ok" }, head = 1, tail = 2 } }) do
    disk.log = bad
    W, save = uiLoad()
    local n = W.BufferCount()
    assert(n == 1 or (n == 2 and W.BufferGetLines()[1] == "ok"), "unreadable log tolerated: " .. n)
end

-- what 0.7.0 and 0.7.1 left on disk: a kept export whose chunks are strings of some 6 KB, and a line as long.
-- The game does not save such strings (on the console the whole save fails), so the export is dropped and
-- the line cut on the way in; what is saved next holds only short strings
disk.exports = { seq = 3, list = { { id = 3, at = "2026-11-24 21:33:00", scope = "", chunks = { string.rep("c", 6000) }, opens = { 1 }, bytes = 6000 } } }
disk.log = { lines = { "[Old] " .. string.rep("l", 5000) }, head = 1, tail = 1, bytes = 5007 }
W, save = uiLoad()
assert(#LibConsoleLogger:GetPastExports() == 0, "an export kept in long strings is dropped at load")
local old = {}
for _, line in ipairs(W.BufferGetLines("Old")) do if line:find("^%[Old%] ") then old[#old + 1] = line end end
assert(#old == 3 and #old[1] == 1900 and old[2]:find("^%[Old%] %(continues the line above%) l"), "a long saved line is cut into marked lines: " .. #old)
save()
local longest = 0
local function walk(v) if type(v) == "string" then if #v > longest then longest = #v end elseif type(v) == "table" then for k, val in pairs(v) do walk(k); walk(val) end end end
walk(disk)
assert(longest <= 1900, "nothing longer is saved again: " .. longest)
print("PERSIST TESTS PASSED")
