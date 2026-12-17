-- luajit test/addons.lua : once a UI load, after every add-on has loaded, the log lists the add-ons and libraries
-- installed (name, AddOnVersion, library or not, switched on or off, load state), sorted by name, in a few lines
local S = dofile("test/eso_stub.lua")

-- The game's add-on manager, as ESOUIDocumentation.txt gives it ("h3. AddOnManager"): GetNumAddOns(),
-- GetAddOnInfo(i) -> name, title, author, description, enabled, state, isOutOfDate, isLibrary, and
-- GetAddOnVersion(i) -> integer. Any other method is refused, and every call is counted.
ADDON_STATE_NO_STATE, ADDON_STATE_TOC_LOADED, ADDON_STATE_ENABLED, ADDON_STATE_DISABLED = 0, 1, 2, 3
ADDON_STATE_VERSION_MISMATCH, ADDON_STATE_DEPENDENCIES_DISABLED, ADDON_STATE_ERROR_STATE_UNABLE_TO_LOAD = 4, 5, 6
EVENT_PLAYER_ACTIVATED = 131

local installed, calls = {}, 0
local manager = setmetatable({
    GetNumAddOns = function() calls = calls + 1; return #installed end,
    GetAddOnInfo = function(_, i)
        calls = calls + 1
        local a = assert(installed[i], "GetAddOnInfo: index in range")
        return a[1], "|c00ff00" .. a[1] .. "|r", "@someone", "a description", a[4], a[5], false, a[3]
    end,
    GetAddOnVersion = function(_, i) calls = calls + 1; return assert(installed[i], "GetAddOnVersion: index in range")[2] end,
}, { __index = function(_, k) error("the add-on manager stand-in does not model " .. tostring(k)) end })
GetAddOnManager = function() return manager end

-- Public add-ons in the order the game might hand them out (not sorted): name, AddOnVersion, isLibrary,
-- enabled, state.
local E, OFF, DEP = ADDON_STATE_ENABLED, ADDON_STATE_DISABLED, ADDON_STATE_DEPENDENCIES_DISABLED
local public = {
    { "LibAddonMenu-2.0", 41, true, true, E }, { "Dustman", 20240512, false, true, E },
    { "LibHarvensAddonSettings", 10903, true, true, E }, { "pChat", 10050, false, true, E },
    { "LibConsoleLogger", 900, true, true, E }, { "FCOItemSaver", 2340, false, true, E },
    { "LibGPS", 300, true, true, E }, { "Untaunted", 0, false, false, OFF },
    { "LibMapPins-1.0", 10039, true, true, E }, { "Destinations", 3020, false, false, DEP },
    { "LibDebugLogger", 271, true, true, E }, { "AutoCategory", 40104, false, true, E },
    { "LibCustomMenu", 730, true, true, E }, { "CombatMetrics", 10802, false, true, E },
    { "LibChatMessage", 108, true, true, E }, { "HarvestMap", 31002, false, true, E },
    { "LibSavedVars", 60003, true, true, E }, { "HarvestMapData", 1, false, true, E },
    { "LibLazyCrafting", 4027, true, true, E }, { "SkyShards", 10204, false, true, E },
    { "LibSets", 81, true, true, E }, { "LoreBooks", 10204, false, true, E },
    { "LibFilters-3.0", 362, true, true, E }, { "WritCreater", 4013, false, true, E },
    { "LibCombat", 72, true, true, E }, { "TamrielTradeCentre", 145, false, true, ADDON_STATE_VERSION_MISMATCH },
    { "LibMediaProvider-1.0", 28, true, true, E }, { "ArkadiusTradeTools", 2120, false, true, E },
    { "LibTextFilter", 200, true, true, E }, { "MasterMerchant", 39012, false, true, E },
    { "LibMapPing", 1302, true, true, E }, { "AwesomeGuildStore", 1918, false, true, E },
    { "LibPromises", 3, true, true, E }, { "PersonalAssistant", 20817, false, true, E },
    { "LibQuestData", 334, true, true, E }, { "Azurah", 2804, false, true, E },
    { "LibResearch", 41, true, true, E }, { "BanditsUserInterface", 200, false, true, E },
    { "LibDialog", 129, true, true, E }, { "DressingRoom", 912, false, true, E },
    { "LibAddonMenuSoundSlider", 3, true, true, E }, { "CraftStoreFixedAndImproved", 324, false, true, E },
    { "LibZone", 919, true, true, E }, { "QuickmenuPlus", 0, false, true, E },
    { "LibGroupBroadcast", 105, true, true, E }, { "ItemTrig", 20221, false, true, E },
    { "LibShifterBox", 610, true, true, E }, { "SetTracker", 523, false, true, E },
    { "LibUespQuestData", 1, true, true, E }, { "PotionMaker", 6110, false, true, E },
    { "CustomCompassPins", 33, true, true, E }, { "AlphaGear", 6410, false, true, E },
    { "LibMainMenu-2.0", 41, true, true, E }, { "RaidNotifier", 2914, false, true, E },
    { "LibAlchemy", 2, true, true, E }, { "Postmaster", 108, false, true, ADDON_STATE_ERROR_STATE_UNABLE_TO_LOAD },
    { "libCommonInventoryFilters", 230, true, true, E }, { "TTCompanion", 101, false, true, E },
    { "LibUnits2", 20, true, true, E }, { "WPamA", 8000, false, true, E },
}

local function libraryLines(lines)
    local out = {}
    for i = 1, #lines do
        if lines[i]:find("[LibConsoleLogger] add-ons ", 1, true) or lines[i]:find("[LibConsoleLogger] --- add-ons:", 1, true) then
            out[#out + 1] = lines[i]
        end
    end
    return out
end

-- a first load switches logging on; the next one is an enabled load
installed = public
S.disk = nil
local L, W, save = S.uiLoad()
L:SetEnabled(true)
save()
L, W, save = S.uiLoad()
assert(#libraryLines(W.BufferGetLines()) == 0, "nothing is listed before every add-on has loaded")
assert(calls == 0, "the add-on manager is not read before every add-on has loaded")
local before = W.BufferCount()

-- every add-on has loaded: the player is activated, and the list is buffered
S.fire(EVENT_PLAYER_ACTIVATED, true)
local block = libraryLines(W.BufferGetLines())
assert(W.BufferCount() - before == #block, "the block is all that was added")
local libraries = 0
for i = 1, #public do if public[i][3] then libraries = libraries + 1 end end
assert(block[1]:find("^%[LibConsoleLogger%] %-%-%- add%-ons: 60 installed, " .. libraries .. " libraries; states: "), "heading: " .. block[1])
assert(block[1]:find("enabled 56", 1, true) and block[1]:find("disabled 1", 1, true)
    and block[1]:find("dependencies_disabled 1", 1, true) and block[1]:find("version_mismatch 1", 1, true)
    and block[1]:find("error_state_unable_to_load 1", 1, true), "states counted: " .. block[1])
assert(#block >= 3 and #block <= 6, "60 add-ons take a few lines, packed: " .. #block)

-- read the block back: every add-on once, sorted by name, with its version, library mark, switch and state
local read = {}
for i = 2, #block do
    local n, of, list = block[i]:match("^%[LibConsoleLogger%] add%-ons (%d+)/(%d+): (.+)$")
    assert(tonumber(n) == i - 1 and tonumber(of) == #block - 1, "numbered line: " .. block[i])
    assert(#block[i] < 1900, "a line is under the saved-string limit: " .. #block[i])
    for entry in (list .. ", "):gmatch("(.-), ") do read[#read + 1] = entry end
end
local expected = {}
for i = 1, #public do expected[i] = public[i] end
table.sort(expected, function(a, b) return a[1]:lower() < b[1]:lower() end)
local stateName = { [E] = nil, [OFF] = "disabled", [DEP] = "dependencies_disabled",
    [ADDON_STATE_VERSION_MISMATCH] = "version_mismatch", [ADDON_STATE_ERROR_STATE_UNABLE_TO_LOAD] = "error_state_unable_to_load" }
assert(#read == #public, "every add-on listed once: " .. #read)
for i = 1, #expected do
    local a = expected[i]
    local want = a[1] .. " v" .. a[2] .. (a[3] and " lib" or "") .. (a[4] and "" or " off") .. (stateName[a[5]] and (" " .. stateName[a[5]]) or "")
    assert(read[i] == want, "entry " .. i .. ": " .. tostring(read[i]) .. " ~= " .. want)
end

-- the library's own lines: the list shows whichever scope is selected
L:For("Alpha"):Buffer("a1")
assert(#libraryLines(W.BufferGetLines("Alpha")) == #block, "the list shows under a selected scope")

-- a zone change fires the event again: nothing more is written, nothing listens, nothing runs each frame
assert(S.handlers[EVENT_PLAYER_ACTIVATED] == nil, "the list stops listening once written")
for name in pairs(S.updates) do assert(not name:find("AddOns"), "no update registered for the list: " .. name) end
for k, v in pairs(L.AddOns) do assert(type(v) == "function", "nothing kept after the list is written: " .. k) end

-- what the game saves: no string near 2000 bytes; the next UI load (a reload) writes the list again, once
save()
assert(S.longestSavedString() < 1900, "longest saved string " .. S.longestSavedString())
local bytes = 0
for i = 1, #block do bytes = bytes + #block[i] + 1 end
print(string.format("cost for %d add-ons: %d lines, %d bytes", #public, #block, bytes))
L, W, save = S.uiLoad()
S.fire(EVENT_PLAYER_ACTIVATED, false)
assert(#libraryLines(W.BufferGetLines()) == 2 * #block, "one list per UI load, the earlier one kept")

-- with logging off the manager is not read and nothing is written
L:SetEnabled(false)
save()
calls = 0
L, W, save = S.uiLoad()
S.fire(EVENT_PLAYER_ACTIVATED, true)
assert(calls == 0 and W.BufferCount() == 0, "logging off: nothing read, nothing written")

-- an install with one add-on, the library alone
L:SetEnabled(true)
save()
installed = { { "LibConsoleLogger", 900, true, true, E } }
L, W, save = S.uiLoad()
S.fire(EVENT_PLAYER_ACTIVATED, true)
block = libraryLines(W.BufferGetLines())
assert(#block == 2 and block[1]:find("1 installed, 1 library; states: enabled 1", 1, true)
    and block[2] == "[LibConsoleLogger] add-ons 1/1: LibConsoleLogger v900 lib", "one add-on: " .. table.concat(block, " | "))

print("ADDONS TESTS PASSED")
