-- luajit test/reexport.lua : the chunks of the last exports are kept, so a chunk that did not arrive can be
-- sent again; every chunk goes out under a line naming its export and its place in it
local S = dofile("test/eso_stub.lua")
local function names(items) local out = {}; for i = 1, #items do out[i] = items[i].name end; return table.concat(out, " | ") end
-- What a receiver reads once the chunk lines are taken out again (and a split line joined).
local function body(stream)
    stream = stream:gsub("\n%[LibConsoleLogger%] %-%-%- export %d+ chunk %d+/%d+[^\n]*continues the line above %-%-%-\n", "")
    return (stream:gsub("%[LibConsoleLogger%] %-%-%- export %d+ chunk %d+/%d+[^\n]* %-%-%-\n", ""))
end

local L, W, save = S.uiLoad()
L:SetEnabled(true)
-- The text goes out as it is here: these checks count chunks of plain text and read the lines they open
-- with. test/packed.lua goes through the same steps with packing on, as it is by default.
L:SetCompress(false)
W.SetUrl("192.168.1.50:7878")
assert(#L:GetPastExports() == 0, "no past export on a fresh install")
assert(select(2, L:ExportAgain()) == "unknown-export", "nothing to send again yet")

-- an export of several chunks: each chunk says which export and which chunk it is
local expected = {}
for i = 1, 300 do
    local line = string.format("[Alpha] line %03d %s", i, string.rep("x", 60))
    L:Buffer(line)
    expected[#expected + 1] = line
end
local text = table.concat(expected, "\n") .. "\n"
assert(L:Export() == true)
assert(W.BufferCount() == 0, "the buffer is emptied when the export starts")
local exports = L:GetPastExports()
assert(#exports == 1 and exports[1].id == 1 and exports[1].chunks >= 3 and exports[1].opened == 0, "kept at once, nothing opened yet: " .. exports[1].chunks)
local total = exports[1].chunks
assert(exports[1].at:find("^%d%d%d%d%-%d%d%-%d%d %d%d:%d%d:%d%d$"), "when it started: " .. exports[1].at)
local stream = ""
for i = 1, total do
    assert(#S.opened[#S.opened] <= W.GetMaxUrlLength(), "chunk " .. i .. " fits the URL limit with its line")
    local chunk = S.deliver()
    assert(chunk:find(string.format("^%%[LibConsoleLogger%%] %%-%%-%%- export 1 chunk %d/%d %%-%%-%%-\n", i, total)), "chunk " .. i .. " opens with its line: " .. chunk:sub(1, 80))
    stream = stream .. chunk
end
assert(body(stream) == text, "without the chunk lines the stream is the log, byte for byte")
assert(W.GetLastStatus():find("Export complete: " .. total .. " chunks sent"), W.GetLastStatus())
exports = L:GetPastExports()
assert(exports[1].opened == total and exports[1].opens[1] == 1 and exports[1].scope == "", "every chunk opened once")

-- sent again in full: the same chunks, marked
assert(L:ExportAgain() == true, "the newest export, all of it")
assert(select(2, L:ExportAgain()) == "busy", "one export at a time")
stream = ""
for i = 1, total do
    local chunk = S.deliver()
    assert(chunk:find(string.format("export 1 chunk %d/%d, sent again %%-%%-%%-\n", i, total)), "marked as sent again: " .. chunk:sub(1, 80))
    stream = stream .. chunk
end
assert(body(stream) == text and L:GetPastExports()[1].opens[total] == 2, "the same log again, and counted")
assert(W.GetLastStatus():find("Export 1 sent again: " .. total .. " chunks"), W.GetLastStatus())

-- one chunk by its number
local before = #S.opened
assert(L:ExportAgain(1, 2) == true)
local one = S.deliver()
assert(#S.opened == before + 1 and one:find("export 1 chunk 2/" .. total .. ", sent again"), "only chunk 2 goes out: " .. one:sub(1, 80))
assert(L:GetPastExports()[1].opens[2] == 3)
assert(select(2, L:ExportAgain(1, total + 1)) == "empty" and select(2, L:ExportAgain(99)) == "unknown-export", "no such chunk, no such export")

-- an export cut short: the first chunk went out, then it was cancelled. Its lines are out of the buffer,
-- but the chunks are kept and the ones never opened can be sent
L:SetScope("Beta")
local betaLines = {}
for i = 1, 200 do
    betaLines[i] = string.format("[Beta] line %03d %s", i, string.rep("y", 70))
    L:Buffer(betaLines[i])
end
assert(L:Export() == true)
local first = S.deliver()
W.CancelExport()
assert(W.GetLastStatus():find("cancelled at chunk 2/") and W.GetLastStatus():find("Past exports"), W.GetLastStatus())
assert(#W.BufferGetLines("Beta") == #W.BufferGetLines("LibConsoleLogger"), "Beta's lines left the buffer with the export")
exports = L:GetPastExports()
assert(#exports == 2 and exports[1].id == 2 and exports[1].scope == "Beta" and exports[1].opened == 1 and exports[1].chunks >= 3, "newest first, one of its chunks opened")
local betaTotal = exports[1].chunks

-- the same after a UI load: the kept exports are saved with the settings, in strings the game can save
save()
assert(S.longestSavedString() > 500 and S.longestSavedString() < 2000, "no saved string reaches 2000 bytes with two exports kept: " .. S.longestSavedString())
L, W, save = S.uiLoad()
exports = L:GetPastExports()
assert(#exports == 2 and exports[1].id == 2 and exports[1].opened == 1 and exports[2].opened == total, "kept across a UI load")
assert(L:ExportAgain(2, "unopened") == true)
local rest = ""
for i = 2, betaTotal do
    local chunk = S.deliver()
    assert(chunk:find(string.format("export 2 chunk %d/%d, sent again", i, betaTotal)), "unopened chunk " .. i .. ": " .. chunk:sub(1, 80))
    rest = rest .. chunk
end
local whole = body(first .. rest)
assert(whole:find(betaLines[1] .. "\n", 1, true) and whole:sub(-#betaLines[200] - 1) == betaLines[200] .. "\n", "first chunk + the rest is Beta's whole log")
assert(L:GetPastExports()[1].opened == betaTotal and select(2, L:ExportAgain(2, "unopened")) == "empty", "none left unopened")

-- the settings rows: choose an export, choose its chunks, send
local exportRow, chunkRow, sendRow = S.row("Past export"), S.row("Chunks to send again"), S.row("Send past export again")
local exportItems = exportRow.items()
assert(#exportItems == 2 and exportItems[1].name:find("^#2 %d%d%-%d%d %d%d:%d%d Beta, " .. betaTotal .. "/" .. betaTotal .. " opened$"), names(exportItems))
assert(exportItems[2].name:find("^#1 .* all scopes, " .. total .. "/" .. total .. " opened$"), names(exportItems))
assert(exportRow.getFunction() == exportItems[1].name, "the newest is chosen until another is")
local chunkItems = chunkRow.items()
assert(#chunkItems == 1 + betaTotal and chunkItems[1].name == "All " .. betaTotal .. " chunks" and chunkItems[2].name == "Chunk 1/" .. betaTotal .. " (opened)", names(chunkItems))
exportRow.setFunction(nil, exportItems[2].name, exportItems[2])
assert(exportRow.getFunction() == exportItems[2].name and chunkRow.getFunction() == "All " .. total .. " chunks", "export 1 chosen")
chunkItems = chunkRow.items()
assert(chunkItems[3].name == "Chunk 2/" .. total .. " (opened 3 times)", names(chunkItems))
chunkRow.setFunction(nil, chunkItems[4].name, chunkItems[4])
assert(chunkRow.getFunction() == "Chunk 3/" .. total .. " (opened twice)" or chunkRow.getFunction():find("^Chunk 3/"), chunkRow.getFunction())
before = #S.opened
sendRow.clickHandler()
local sentAgain = S.deliver()
assert(#S.opened == before + 1 and sentAgain:find("export 1 chunk 3/" .. total .. ", sent again"), "the button sends the chosen chunk: " .. sentAgain:sub(1, 80))

-- an export left unfinished lists its unopened chunks as a choice
L:SetScope("")
for i = 1, 200 do L:Buffer(string.format("plain %03d %s", i, string.rep("z", 70))) end
assert(L:Export() == true); S.deliver(); W.CancelExport()
exportRow, chunkRow, sendRow = S.row("Past export"), S.row("Chunks to send again"), S.row("Send past export again")
exportRow.setFunction(nil, exportRow.items()[1].name, exportRow.items()[1])
chunkItems = chunkRow.items()
assert(chunkItems[2].name:find("^Not opened yet: %d+$") and chunkItems[4].name:find("%(not opened%)$"), names(chunkItems))
chunkRow.setFunction(nil, chunkItems[2].name, chunkItems[2])
sendRow.clickHandler()
assert(S.deliver():find("export 3 chunk 2/%d+, sent again"), "the button sends the unopened chunks")
W.CancelExport()

-- a line too long for a saved string is kept as several, the later ones marked under the same tag; joined
-- they are the line again
L:Clear()
local long = "[Alpha] " .. string.rep("0123456789", 900)
L:Buffer(long)
local parts = W.BufferGetLines("Alpha")
local MARK = "[Alpha] (continues the line above) "
local joined = parts[1]
for i = 2, #parts do
    assert(parts[i]:sub(1, #MARK) == MARK and #parts[i] <= 1900, "part " .. i .. " is marked and short: " .. parts[i]:sub(1, 60))
    joined = joined .. parts[i]:sub(#MARK + 1)
end
assert(#parts == 5 and #parts[1] == 1900 and joined == long, "a 9008 byte line is five lines that join back to it: " .. #parts)
local accented = "[Alph] " .. string.rep("\195\159", 1500)   -- 3000 bytes of a two byte character, the 1900th byte the first of one
L:Clear(); L:Buffer(accented)
parts = W.BufferGetLines("Alph")
assert(#parts == 2 and #parts[1] == 1899 and parts[1] .. parts[2]:sub(#"[Alph] (continues the line above) " + 1) == accented, "a cut never falls inside a character: " .. #parts[1])
L:Clear(); L:Buffer(long)
assert(L:Export() == true)
local a = S.deliver(); local b = S.deliver()
assert(b:find("^%[LibConsoleLogger%] %-%-%- export 4 chunk 2/2 %-%-%-\n"), "its chunks begin on a line: " .. b:sub(1, 90))
save()
assert(S.longestSavedString() < 2000, "and no saved string reaches 2000 bytes: " .. S.longestSavedString())

-- only the last few are kept; ids keep counting
for n = 1, 6 do
    L:Buffer("small export " .. n)
    assert(L:Export() == true); S.deliver()
end
exports = L:GetPastExports()
assert(#exports == 5 and exports[1].id == 10 and exports[5].id == 6, "five kept, oldest dropped: " .. #exports .. " newest " .. exports[1].id)

-- an immediate export (Debug) is kept as well, under its source
assert(L:For("Alpha"):Debug("urgent") == true)
local debugChunk = S.deliver()
assert(debugChunk:find("^%[LibConsoleLogger%] %-%-%- export 11 chunk 1/1 %-%-%-\ntype:debug|source:Alpha|time:%d+\nurgent\n$"), debugChunk)
assert(L:GetPastExports()[1].scope == "Alpha")

-- a URL that has grown since leaves a full kept chunk no room: said, not sent
save()
L, W, save = S.uiLoad()
for i = 1, 300 do L:Buffer(string.format("fill %03d %s", i, string.rep("w", 60))) end
assert(L:Export() == true); S.deliver(); W.CancelExport()
W.SetUrl("192.168.1.50:7878/" .. string.rep("p", 300))
before = #S.opened
assert(L:ExportAgain(nil, 1) == true and #S.opened == before, "nothing opened")
assert(W.GetLastStatus():find("does not fit the export URL"), W.GetLastStatus())
assert(select(2, L:ExportAgain(nil, 1)) ~= "busy", "and the export is not left running")
W.SetUrl("192.168.1.50:7878")

-- saved exports that cannot be read (hand-edited, another format) are dropped, the readable ones kept
save()
S.disk.exports.list[#S.disk.exports.list + 1] = { id = 99, chunks = "x" }
S.disk.exports.list[#S.disk.exports.list + 1] = "text"
L, W, save = S.uiLoad()
exports = L:GetPastExports()
assert(#exports == 5 and exports[1].id == 12, "unreadable records dropped: " .. #exports .. " newest " .. exports[1].id)
L:Buffer("after"); assert(L:Export() == true); S.deliver()
assert(L:GetPastExports()[1].id == 13, "ids go on from the last readable export: " .. L:GetPastExports()[1].id)
S.disk.exports = "junk"
L, W, save = S.uiLoad()
assert(#L:GetPastExports() == 0, "an unreadable store reads as empty")

-- the browser never opens: one retry, then the export stops; nothing was opened, and all of it can be sent
for i = 1, 200 do L:Buffer(string.format("stuck %03d %s", i, string.rep("v", 70))) end
assert(L:Export() == true)
before = #S.opened
S.pass(10000)
assert(#S.opened == before and W.GetLastStatus():find("retrying chunk 1/"), "the wait for the browser runs out: " .. W.GetLastStatus())
S.pass(0)
assert(#S.opened == before + 1 and W.GetLastStatus():find("chunk 1/%d+ %(attempt 2%)"), "one retry: " .. W.GetLastStatus())
S.pass(10000)
assert(#S.opened == before + 1 and W.GetLastStatus():find("browser did not open%): chunk 1/") and W.GetLastStatus():find("Past exports"), W.GetLastStatus())
exports = L:GetPastExports()
assert(exports[1].opened == 0 and W.BufferCount() == 0, "nothing opened, and the lines are in the kept export only")
assert(L:ExportAgain(nil, "unopened") == true)
local stuck = ""
for _ = 1, exports[1].chunks do stuck = stuck .. S.deliver() end
assert(body(stuck):find("\nstuck 001 ") and body(stuck):find("stuck 200 v+\n$") and L:GetPastExports()[1].opened == exports[1].chunks, "the whole export goes out on the second try")

-- disabling logging forgets the kept exports, on disk too
L:Buffer("secret"); assert(L:Export() == true)
assert(#L:GetPastExports() == 2)
L:SetEnabled(false)
save()
assert(#L:GetPastExports() == 0 and #S.disk.exports.list == 0, "disabled: no export kept")
assert(select(2, L:ExportAgain()) == "disabled")
S.disk.exports.list[1] = { id = 1, at = "x", scope = "", chunks = { "stale\n" }, opens = { 0 }, bytes = 6 }
L, W, save = S.uiLoad()
save()
assert(#L:GetPastExports() == 0 and #S.disk.exports.list == 0, "a disabled load drops stale exports")
print("REEXPORT TESTS PASSED")
