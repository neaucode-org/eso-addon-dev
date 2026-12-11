-- luajit test/buffer.lua : the export buffer is bounded by bytes and lines, evicts oldest first, never shifts arrays
local function d() end
_G.d = d
LibConsoleLogger = { State = {}, _runtimeEnabled = true }
-- minimal stubs the WebExport module touches at load
EVENT_MANAGER = { RegisterForEvent = function() end, RegisterForUpdate = function() end, UnregisterForUpdate = function() end, UnregisterForEvent = function() end }
GetGameTimeMilliseconds = function() return 0 end
GetFrameTimeMilliseconds = function() return 0 end
zo_callLater = function() end
local order = {}
for line in io.lines("src/LibConsoleLogger.addon") do if line:match("^%S+%.lua$") then order[#order + 1] = line end end
for _, f in ipairs(order) do
    local fn = assert(loadfile("src/" .. f))
    local ok, err = pcall(fn)
    if not ok then print("load warn " .. f .. ": " .. tostring(err)) end
end
local W = assert(LibConsoleLogger.WebExport, "WebExport module")
-- enable runtime
if LibConsoleLogger.SetEnabled then pcall(LibConsoleLogger.SetEnabled, LibConsoleLogger, true) end
if LibConsoleLogger.Enable then pcall(LibConsoleLogger.Enable, LibConsoleLogger) end

W.BufferClear()
assert(W.BufferCount() == 0)
for i = 1, 10 do W.BufferD("line " .. i) end
assert(W.BufferCount() == 10, "10 lines: " .. W.BufferCount())
local lines = W.BufferGetLines(); assert(lines[1] == "line 1" and lines[10] == "line 10", "ordered")

-- line cap: 4000 short lines max, oldest evicted
for i = 11, 9000 do W.BufferD("line " .. i) end
assert(W.BufferCount() == 4000, "capped at 4000 lines: " .. W.BufferCount())
lines = W.BufferGetLines(); assert(lines[1] == "line 5001" and lines[4000] == "line 9000", "oldest evicted: " .. lines[1] .. " .. " .. lines[#lines])

-- byte cap: 1 MB of 10 KB lines. A line that long is kept as six lines of at most 1900 bytes (a saved string
-- holds no more), so the megabyte is some 104 of them, 620 to 630 lines
W.BufferClear()
local big = string.rep("x", 10000)
for i = 1, 300 do W.BufferD(big) end
assert(W.BufferCount() <= 632 and W.BufferCount() >= 615, "byte cap holds ~104 x 10 KB lines, six lines each: " .. W.BufferCount())
for _, line in ipairs(W.BufferGetLines()) do assert(#line <= 1900, "no buffered line is longer than a saved string holds: " .. #line) end

-- renumbering keeps working after many evictions (indices compacted)
W.BufferClear()
for i = 1, 40000 do W.BufferD(tostring(i)) end
assert(W.BufferCount() == 4000 and W.BufferGetLines()[4000] == "40000", "still correct after 40k appends")

-- configurable line cap: lowering trims immediately, clamped to [50, 4000], persists via the pending slot
W.BufferClear()
for i = 1, 1000 do W.BufferD("l" .. i) end
assert(W.SetMaxLines(200) == 200)
assert(W.BufferCount() == 200 and W.BufferGetLines()[1] == "l801", "SetMaxLines trims: " .. W.BufferCount() .. " " .. W.BufferGetLines()[1])
for i = 1001, 1300 do W.BufferD("l" .. i) end
assert(W.BufferCount() == 200 and W.BufferGetLines()[200] == "l1300", "cap stays at 200")
assert(W.SetMaxLines(10) == 50 and W.SetMaxLines(99999) == 4000, "clamped")
assert(LibConsoleLogger:GetMaxLines() == 4000 and LibConsoleLogger:SetMaxLines(500) == 500 and LibConsoleLogger:GetMaxLines() == 500, "public API")
W.SetMaxLines(4000)

-- clear releases everything
W.BufferClear(); assert(W.BufferCount() == 0 and #W.BufferGetLines() == 0)
print("BUFFER TESTS PASSED")
