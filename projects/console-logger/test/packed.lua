-- luajit test/packed.lua : an export packs its chunks (DEFLATE) unless that is switched off. What goes out is
-- read back by the receiver itself (S.receive: src/log_receiver.py --decode, python3), and has to be the log,
-- under the same chunk lines text sent as it is carries, in far fewer chunks.
local S = dofile("test/eso_stub.lua")

-- What a receiver has once the chunk lines are taken out again (and a line split between two chunks joined).
local function body(stream)
    stream = stream:gsub("\n%[LibConsoleLogger%] %-%-%- export %d+ chunk %d+/%d+[^\n]*continues the line above %-%-%-\n", "")
    return (stream:gsub("%[LibConsoleLogger%] %-%-%- export %d+ chunk %d+/%d+[^\n]* %-%-%-\n", ""))
end

-- a log the way the add-ons write one
local frames = "ZO_SceneManager_Leader.lua:177 'ZO_SceneManager_Leader:PopScenes' < ZO_CallbackObject.lua:132 'ZO_CallbackObjectMixin:FireCallbacks' < ZO_Scene.lua:163 'ZO_Scene:SetState'"
local function logLines(tag, n)
    local out = {}
    for i = 1, n do
        if i % 3 == 0 then
            out[i] = string.format("[%s] scene gamepad_inventory_root shown from add-on code | frames: %s", tag, frames)
        elseif i % 3 == 1 then
            out[i] = string.format("[%s] memory (new high): add-on pool %.1f/100 MB | %d s after UI load, zone=\195\159raham's Rest", tag, 50 + i / 40, i * 7)
        else
            out[i] = string.format("[%s] Unbox +%dms: blocked (slot %d, attempt %d)", tag, i * 13, i % 200, i)
        end
    end
    return out
end

local L, W, save = S.uiLoad()
L:SetEnabled(true)
W.SetUrl("192.168.1.50:7878")
assert(L:IsCompressing() == true, "packing is on unless switched off")

-- an export of a busy session: a few packed chunks where the text as it is took many
local expected = logLines("Alpha", 1200)
for i = 1, #expected do L:Buffer(expected[i]) end
local text = table.concat(expected, "\n") .. "\n"
local plainChunks = math.ceil(#text / 6000)
assert(L:Export() == true)
assert(W.BufferCount() == 0, "the buffer is emptied when the export starts")
local exports = L:GetPastExports()
local total = exports[1].chunks
assert(#exports == 1 and exports[1].id == 1 and exports[1].opened == 0, "kept at once, nothing opened yet")
assert(total * 4 <= plainChunks, string.format("%d bytes: %d chunks packed, where %d went out before", #text, total, plainChunks))
local stream = ""
for i = 1, total do
    local url = S.opened[#S.opened]
    assert(#url <= W.GetMaxUrlLength(), "chunk " .. i .. " fits the URL limit: " .. #url)
    assert(url:find("^http://192%.168%.1%.50:7878%?z=[%w%-_]+=*&h=1%." .. i .. "%." .. total .. "$"),
        "chunk " .. i .. " rides in z, named in h: " .. url:sub(1, 40) .. " ... " .. url:sub(-24))
    local chunk = S.deliver()
    assert(chunk:find(string.format("^%%[LibConsoleLogger%%] %%-%%-%%- export 1 chunk %d/%d %%-%%-%%-\n", i, total)),
        "the receiver puts chunk " .. i .. " under its line: " .. chunk:sub(1, 80))
    assert(chunk:sub(-1) == "\n", "a packed chunk ends on a line")
    stream = stream .. chunk
end
assert(body(stream) == text, "without the chunk lines the stream is the log, byte for byte")
assert(W.GetLastStatus():find("Export complete: " .. total .. " chunks sent"), W.GetLastStatus())
assert(L:GetPastExports()[1].opened == total, "every chunk opened once")

-- one chunk sent again says so, and is the same lines
assert(total >= 2, "more than one chunk to choose from: " .. total)
assert(L:ExportAgain(1, 2) == true)
assert(S.opened[#S.opened]:find("&h=1%.2%." .. total .. "%.a$"), "sent again is said in h: " .. S.opened[#S.opened]:sub(-24))
local again = S.deliver()
assert(again:find("^%[LibConsoleLogger%] %-%-%- export 1 chunk 2/" .. total .. ", sent again %-%-%-\n"), again:sub(1, 80))
assert(stream:find(body(again), 1, true), "the lines of chunk 2, as they went out the first time")

-- kept across a UI load in strings the game can save, and sent again from there
save()
assert(S.longestSavedString() < 2000, "nothing saved is a string of 2000 bytes: " .. S.longestSavedString())
L, W, save = S.uiLoad()
exports = L:GetPastExports()
assert(#exports == 1 and exports[1].chunks == total and exports[1].opens[2] == 2, "the packed export is still kept after a UI load")
assert(L:ExportAgain() == true)
local resent = ""
for i = 1, total do
    local chunk = S.deliver()
    assert(chunk:find("export 1 chunk " .. i .. "/" .. total .. ", sent again %-%-%-\n"), chunk:sub(1, 80))
    resent = resent .. chunk
end
assert(body(resent) == text, "the whole log again after the UI load")

-- a chunk the receiver cannot read leaves its line behind, with the reason
do
    local broken = "http://192.168.1.50:7878?z=AAAA_w&h=7.3.9"
    local line = S.receive(broken)
    assert(line:find("^%[LibConsoleLogger%] %-%-%- export 7 chunk 3/9 could not be read: .+ %-%-%-\n$"), line)
end

-- nor does the receiver hold whatever a request inflates to: 9 MB of text in 9 KB is refused, with its line
do
    local make = "import zlib, base64; c = zlib.compressobj(9, zlib.DEFLATED, -15); "
        .. "d = c.compress(b'a' * (9 * 1024 * 1024)) + c.flush(); "
        .. "print('http://x/?z=' + base64.urlsafe_b64encode(d).decode() + '&h=4.1.1')"
    local pipe = assert(io.popen('python3 -c "' .. make .. '" | python3 src/log_receiver.py --decode', "r"))
    local out = pipe:read("*a")
    pipe:close()
    assert(out:find("^%[LibConsoleLogger%] %-%-%- export 4 chunk 1/1 could not be read: it holds more than 8 MB of text %-%-%-\n$"),
        "a chunk that inflates past the limit: " .. #out .. " bytes, " .. out:sub(1, 120))
end

-- packing has a budget: past it the rest of the export goes out as it is, in the same stream
do
    local more = logLines("Beta", 1200)
    for i = 1, #more do L:Buffer(more[i]) end
    local betaText = table.concat(W.BufferGetLines(), "\n") .. "\n"
    local now = 0
    GetGameTimeMilliseconds = function() now = now + 200; return now end -- every look at the clock is 200 ms on
    assert(L:Export() == true)
    GetGameTimeMilliseconds = function() return 1000 end
    local count = L:GetPastExports()[1].chunks
    local out, packed, plain = "", 0, 0
    for i = 1, count do
        local url = S.opened[#S.opened]
        assert(#url <= W.GetMaxUrlLength(), "chunk " .. i .. " fits the URL limit")
        if url:find("?z=", 1, true) then
            assert(plain == 0, "the packed chunks come first")
            packed = packed + 1
        else
            plain = plain + 1
        end
        local chunk = S.deliver()
        assert(chunk:find("export 2 chunk " .. i .. "/" .. count .. "[^\n]* %-%-%-\n"), "chunk " .. i .. " under its line: " .. chunk:sub(1, 80))
        out = out .. chunk
    end
    assert(packed >= 1 and plain >= 3, "some chunks packed, the rest as they are: " .. packed .. " and " .. plain)
    assert(body(out) == betaText, "the log, byte for byte, across both kinds of chunk")
    save()
    assert(S.longestSavedString() < 2000, "a kept export of both kinds is still in strings the game can save")
end

-- a line too long for a chunk (raw text handed over by an add-on) goes out as it is, split, and joins again
do
    math.randomseed(7)
    local chars = {}
    for i = 1, 14000 do chars[i] = string.char(math.random(33, 126)) end
    local raw = "a short line first\n" .. table.concat(chars) .. "\nand one after\n"
    assert(W.ExportRaw("probe", "Gamma", raw) == true)
    local count = L:GetPastExports()[1].chunks
    local out = ""
    for _ = 1, count do out = out .. S.deliver() end
    assert(body(out):find(raw, 1, true), "the raw text comes through whole, the long line joined")
    assert(count >= 3, "the long line took chunks of its own: " .. count)
end

-- switched off: the text as it is, in "d", as a receiver that knows nothing of packing reads it
L:SetCompress(false)
assert(L:IsCompressing() == false)
for i = 1, 200 do L:Buffer(expected[i]) end
local smallText = table.concat(W.BufferGetLines(), "\n") .. "\n"
assert(L:Export() == true)
local offCount = L:GetPastExports()[1].chunks
local offStream = ""
for _ = 1, offCount do
    assert(S.opened[#S.opened]:find("?d=", 1, true) and not S.opened[#S.opened]:find("z=", 1, true), "only d goes out")
    offStream = offStream .. S.deliver()
end
assert(body(offStream) == smallText and offCount >= 3, "the same log in plain chunks: " .. offCount)
save()
L, W = S.uiLoad()
assert(L:IsCompressing() == false, "the switch is saved")

print("PACKED TESTS PASSED")
