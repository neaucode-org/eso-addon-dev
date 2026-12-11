-- luajit test/wire.lua <out-file> : the URLs of one export and of one chunk sent again, for a real receiver
local S = dofile("test/eso_stub.lua")
local out = assert(io.open(arg[1], "w"))
local L, W = S.uiLoad()
L:SetEnabled(true)
W.SetUrl(arg[2] or "127.0.0.1:7879")
-- Lines that do not pack to nothing, so that the export is more than one chunk with packing on as well.
math.randomseed(11)
for i = 1, 1200 do
    local word = {}
    for k = 1, 48 do word[k] = string.char(math.random(97, 122)) end
    L:Buffer(string.format("[Wire] line %04d %s", i, table.concat(word)))
end
assert(L:Export() == true)
local total = L:GetPastExports()[1].chunks
assert(total >= 2, "more than one chunk: " .. total)
for _ = 1, total do out:write(S.opened[#S.opened], "\n"); S.deliver() end
assert(L:ExportAgain(nil, 2) == true)
out:write(S.opened[#S.opened], "\n"); S.deliver()
out:close()
print(total)
