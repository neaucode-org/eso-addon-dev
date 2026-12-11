-- luajit test/deflate.lua : every chunk Deflate.Pack makes is a raw DEFLATE stream that zlib reads back as the
-- lines it was given, fits its size limit and ends on a line. The check is made by Python's zlib (python3),
-- the decoder the receiver uses, so the packer is never tested against itself.
assert(loadfile("src/LibConsoleLoggerDeflate.lua"))()
local Deflate = LibConsoleLogger.Deflate

local dir = os.getenv("TMPDIR") or "/tmp"
dir = dir:gsub("/$", "") .. "/lcl-deflate-" .. tostring(os.time())
assert(os.execute("mkdir -p '" .. dir .. "'") == 0)

math.randomseed(20261130)
local cases, files = {}, 0

local function write(path, data)
    local f = assert(io.open(path, "wb"))
    f:write(data)
    f:close()
end

---Pack a whole text at one size limit; every chunk and the text it stands for go to files for zlib to judge.
---@return number chunks
---@return number packedBytes
local function pack(name, text, maxBytes)
    local position, chunks, packed = 1, 0, 0
    while position <= #text do
        local bytes, count, nextPosition = Deflate.Pack(text, position, maxBytes)
        assert(bytes, name .. ": a chunk at " .. position .. " under " .. maxBytes .. " bytes")
        assert(count <= maxBytes, name .. ": chunk of " .. count .. " bytes is over the limit of " .. maxBytes)
        assert(nextPosition > position, name .. ": the chunk takes at least one line")
        assert(nextPosition == #text + 1 or text:sub(nextPosition - 1, nextPosition - 1) == "\n",
            name .. ": the chunk ends on a line, at " .. nextPosition)
        local parts = {}
        for i = 1, count do parts[i] = string.char(bytes[i]) end
        files = files + 1
        write(string.format("%s/%05d.bin", dir, files), table.concat(parts))
        write(string.format("%s/%05d.txt", dir, files), text:sub(position, nextPosition - 1))
        chunks, packed, position = chunks + 1, packed + count, nextPosition
    end
    cases[#cases + 1] = string.format("%-34s %7d bytes -> %3d chunks of <= %4d, %6d bytes packed (%.1fx)",
        name, #text, chunks, maxBytes, packed, #text / math.max(packed, 1))
    return chunks, packed
end

local function lines(n, make)
    local out = {}
    for i = 1, n do out[i] = make(i) end
    return table.concat(out, "\n") .. "\n"
end

-- a log the way the add-ons write one: tags, the same frames again and again, numbers that change
local frames = "ZO_SceneManager_Leader.lua:177 'ZO_SceneManager_Leader:PopScenes' < ZO_SceneManager_Leader.lua:294 'ZO_SceneManager_Leader:Hide' < ZO_CallbackObject.lua:132 'ZO_CallbackObjectMixin:FireCallbacks' < ZO_Scene.lua:163 'ZO_Scene:SetState'"
local log = lines(1500, function(i)
    local kind = i % 5
    if kind == 0 then
        return "[ErrorCatcher] scene gamepad_inventory_root shown from add-on code | addons on stack: AutoBind | frames: " .. frames
    elseif kind == 1 then
        return string.format("[ErrorCatcher] memory (new high): add-on pool %.1f/100 MB (+%.1f in %d s), Lua heap %.1f MB | %d s after UI load", 50 + i / 40, math.random() * 3, math.random(5, 600), 120 + i / 30, i * 7)
    elseif kind == 2 then
        return string.format("[SatchelExchange] Unbox +%dms: blocked (slot %d, attempt %d, next try in %dms): usable=true canInteract=true cooldownMs=%d", i * 13, math.random(1, 200), i, math.random(16, 900), math.random(0, 900))
    elseif kind == 3 then
        return "[JumpToSearch] guildstore shown; action layer pushed"
    end
    return string.format("[Errors] /EsoUI/Ingame/Globals/InGameDialogs.lua:%d: function expected instead of nil", 200 + i % 40)
end)
local plainChunks = math.ceil(#log / 6090)
local logChunks = pack("log", log, 6090)
assert(logChunks * 3 <= plainChunks, "a log goes out in a third of the chunks or fewer: " .. logChunks .. " against " .. plainChunks)
pack("log, small chunks", log:sub(1, 40000), 700)

-- text with nothing to gain: random printable lines, then random bytes (a newline now and then)
pack("random printable", lines(400, function()
    local chars = {}
    for i = 1, math.random(1, 180) do chars[i] = string.char(math.random(32, 126)) end
    return table.concat(chars)
end), 6090)
do
    local chars = {}
    for i = 1, 60000 do
        local value = math.random(0, 255)
        chars[i] = string.char((i % 97 == 0) and 10 or value)
    end
    pack("random bytes", table.concat(chars), 6090)
    pack("random bytes, small chunks", table.concat(chars, "", 1, 9000), 400)
end

-- text that is nearly all repeats
pack("one line 4000 times", lines(4000, function() return "[Same] the very same line every time" end), 6090)
pack("lines of 1900 a", lines(200, function() return string.rep("a", 1900) end), 6090)
pack("lines of 257 bytes", lines(600, function() return string.rep("xy", 128) end), 6090)
pack("empty lines", string.rep("\n", 5000), 6090)

-- edges: tiny texts, no newline at the end, characters of several bytes, every byte value
pack("one newline", "\n", 6090)
pack("one byte", "a", 6090)
pack("two bytes", "ab", 6090)
pack("three bytes and a newline", "abc\n", 6090)
pack("no newline at the end", "first line\nsecond line", 6090)
pack("wide characters", lines(300, function(i) return "[Wide] \195\159raham \226\130\172 \240\159\152\128 " .. i end), 6090)
do
    local all = {}
    for value = 0, 255 do all[#all + 1] = string.char(value) end
    pack("every byte value", string.rep(table.concat(all), 20) .. "\n", 6090)
end

-- a text starting anywhere: the second half of the log, from the middle of a line
do
    local half = log:sub(math.floor(#log / 2))
    pack("from the middle of a line", half, 3000)
end

-- a line that cannot fit says so instead of making a chunk over the limit
do
    local chars = {}
    for i = 1, 3000 do chars[i] = string.char(math.random(33, 126)) end
    local bytes, count, nextPosition = Deflate.Pack(table.concat(chars) .. "\nshort\n", 1, 500)
    assert(bytes == nil and count == 0 and nextPosition == 1, "a first line too long for the chunk: nil, and the position stays")
    assert(Deflate.Pack("anything\n", 10, 6090) == nil, "nothing to pack past the end of the text")
end

-- the same text packs to the same bytes, with or without the working tables of an earlier export
do
    local function packed()
        local bytes, count = Deflate.Pack(log, 1, 6090)
        local parts = {}
        for i = 1, count do parts[i] = string.char(bytes[i]) end
        return table.concat(parts)
    end
    local first = packed()
    Deflate.Pack(lines(500, function(i) return "[Other] another export came in between " .. i end), 1, 6090)
    local second = packed()
    Deflate.Release()
    assert(first == second and second == packed(), "packing does not depend on what was packed before")
end

-- code lengths: never over the limit, and always a complete code (the sum of 2^-length is exactly 1), which
-- is what an inflater insists on. Frequencies that grow like Fibonacci numbers make the deepest trees.
do
    local function checkLengths(name, freq, count, maxBits)
        local lengths = Deflate._CodeLengths(freq, count, maxBits)
        local used, sum, longest = 0, 0, 0
        for symbol = 0, count - 1 do
            local bits = lengths[symbol + 1]
            if (freq[symbol + 1] or 0) > 0 then
                assert(bits >= 1, name .. ": symbol " .. symbol .. " occurs and has no code")
            end
            if bits > 0 then
                used = used + 1
                sum = sum + 2 ^ (maxBits - bits)
                if bits > longest then longest = bits end
            end
        end
        assert(longest <= maxBits, name .. ": a code of " .. longest .. " bits, over the limit of " .. maxBits)
        assert(used >= 2, name .. ": at least two symbols have a code")
        assert(sum == 2 ^ maxBits, name .. ": the lengths are a complete code")
        -- a symbol that occurs more often never has the longer code
        for a = 0, count - 1 do
            for b = 0, count - 1 do
                local fa, fb = freq[a + 1] or 0, freq[b + 1] or 0
                if fa > fb and fb > 0 then
                    assert(lengths[a + 1] <= lengths[b + 1], name .. ": the more frequent symbol has the longer code")
                end
            end
        end
        return longest
    end
    local function fibonacci(n)
        local freq, a, b = {}, 1, 1
        for i = 1, n do freq[i] = a; a, b = b, a + b end
        return freq
    end
    assert(checkLengths("fibonacci 30 under 15", fibonacci(30), 30, 15) == 15, "the limit is reached and held")
    assert(checkLengths("fibonacci 19 under 7", fibonacci(19), 19, 7) == 7, "the limit is reached and held")
    assert(checkLengths("fibonacci 286 capped", (function()
        local freq = fibonacci(40)
        for i = 41, 286 do freq[i] = 1 end
        return freq
    end)(), 286, 15) == 15)
    checkLengths("nothing occurs", {}, 30, 15)
    checkLengths("one symbol", { 0, 0, 5 }, 30, 15)
    checkLengths("symbol 0 alone", { 9 }, 30, 15)
    checkLengths("two symbols", { 3, 0, 0, 7 }, 19, 7)
    checkLengths("all equal", (function() local f = {}; for i = 1, 286 do f[i] = 4 end; return f end)(), 286, 15)
    for round = 1, 3000 do
        local count = (round % 2 == 0) and 19 or ((round % 3 == 0) and 30 or 286)
        local maxBits = (count == 19) and 7 or 15
        local freq = {}
        for i = 1, count do
            local roll = math.random()
            -- most symbols rare or absent, a few very frequent: the shape that overflows the limit
            freq[i] = (roll < 0.3) and 0 or (roll < 0.8) and math.random(1, 3) or math.floor(2 ^ (math.random() * 24))
        end
        checkLengths("random " .. round, freq, count, maxBits)
    end
end

-- many small texts over small alphabets, in chunks small enough that the code length code overflows too
for round = 1, 300 do
    local alphabet = math.random(2, 40)
    local out = {}
    for i = 1, math.random(1, 4000) do
        local value = math.floor(alphabet * math.random() ^ 3)
        out[i] = (math.random(60) == 1) and "\n" or string.char(40 + value)
    end
    local text = table.concat(out)
    local position = 1
    while position <= #text do
        local limit = math.random(60, 900)
        local bytes, count, nextPosition = Deflate.Pack(text, position, limit)
        if not bytes then
            -- a line that cannot fit this limit: give it room and go on
            bytes, count, nextPosition = Deflate.Pack(text, position, 6090)
            limit = 6090
        end
        assert(bytes and count <= limit and nextPosition > position, "fuzz round " .. round)
        local parts = {}
        for i = 1, count do parts[i] = string.char(bytes[i]) end
        files = files + 1
        write(string.format("%s/%05d.bin", dir, files), table.concat(parts))
        write(string.format("%s/%05d.txt", dir, files), text:sub(position, nextPosition - 1))
        position = nextPosition
    end
end

-- zlib reads every chunk back
local check = [[
import sys, zlib, glob, os
d = sys.argv[1]
bad = 0
names = sorted(glob.glob(os.path.join(d, '*.bin')))
for path in names:
    data = open(path, 'rb').read()
    want = open(path[:-4] + '.txt', 'rb').read()
    try:
        inflater = zlib.decompressobj(-15)
        got = inflater.decompress(data) + inflater.flush()
        if got != want or not inflater.eof or inflater.unused_data:
            bad += 1
            print('MISMATCH', os.path.basename(path), len(got), len(want), inflater.eof, len(inflater.unused_data))
    except Exception as error:
        bad += 1
        print('ERROR', os.path.basename(path), error)
print('zlib read %d chunks, %d bad' % (len(names), bad))
sys.exit(1 if bad else 0)
]]
write(dir .. "/check.py", check)
local status = os.execute("python3 '" .. dir .. "/check.py' '" .. dir .. "'")
for _, line in ipairs(cases) do print(line) end
assert(status == 0, "zlib reads every chunk back as its text (files left in " .. dir .. ")")
os.execute("rm -rf '" .. dir .. "'")
print("ok")
