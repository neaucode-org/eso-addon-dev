-- Stub harness for Error Catcher. Usage (project root): luajit test/run.lua
-- NO_TRUST=1 luajit test/run.lua runs it as on a client without IsTrustedFunction.
-- WRAPPED_BEFORE=1 luajit test/run.lua loads it after an add-on that already wrapped ZO_Dialogs_ShowDialog.
-- USERDATA_MANAGER=1 makes the event manager a userdata whose functions sit in its metatable, as in the game.
-- HOOKED_AFTER=1 has another add-on hook the globals' metatable and RegisterForEvent after this one.
-- WATCH_ENDS=1 runs the files of the add-ons in a frame the add-ons have nearly used up, and stops there.
-- DETAIL_OFF=1 runs the whole harness as a player has it, without "/ec detail on": the checks, which read
--   the lines by their place with the detail on, are passed over; it fails on an error, an internal error
--   line, or a line of the hunt gone missing.
local src = arg[1] or "src"
local noTrust = os.getenv("NO_TRUST") ~= nil
local wrappedBefore = os.getenv("WRAPPED_BEFORE") ~= nil
local userdataManager = os.getenv("USERDATA_MANAGER") ~= nil
local hookedAfter = os.getenv("HOOKED_AFTER") ~= nil
local watchEnds = os.getenv("WATCH_ENDS") ~= nil
-- AS_SHIPPED=1 runs the whole harness as the add-on is released: ErrorCatcher.intrusive left false (every
--   other mode sets it), without the detail. It fails on an error, an internal error line, a metatable on
--   the globals, an event manager function replaced, or a collection run.
local asShipped = os.getenv("AS_SHIPPED") ~= nil
local detailOff = os.getenv("DETAIL_OFF") ~= nil or asShipped
local fullCollections = 0
if asShipped then
    local real = collectgarbage
    collectgarbage = function(what, ...)
        if what == nil or what == "collect" then fullCollections = fullCollections + 1 end
        return real(what, ...)
    end
end
local failures = 0
local function check(cond, msg)
    if detailOff then return end
    print((cond and "  ok   " or "  FAIL ") .. msg)
    if not cond then failures = failures + 1 end
end

-- ------------------------------------------------------------------ the game, as far as the add-on reads it
local lines = {}
if detailOff then
    -- A check that reads a line by its place finds a string there, whatever the place holds.
    setmetatable(lines, { __index = function() return "" end })
end
local function has(pattern) for _, line in ipairs(lines) do if line:find(pattern, 1, true) then return line end end return nil end
local function count(pattern) local n = 0 for _, line in ipairs(lines) do if line:find(pattern, 1, true) then n = n + 1 end end return n end
LibConsoleLogger = {
    For = function() return { Buffer = function(_, m) lines[#lines + 1] = m; return true end, Log = function(_, m) lines[#lines + 1] = m end } end,
    Export = function() return true end,
}
SLASH_COMMANDS = { ["/reloadui"] = function() end }   -- made a game function below, once game() is defined
EVENT_ADD_ON_LOADED, EVENT_PLAYER_ACTIVATED, EVENT_LUA_ERROR = 1, 2, 3
EVENT_PLAYER_DEACTIVATED, EVENT_LOGOUT_DEFERRED, EVENT_LOGOUT_DISALLOWED = 4, 5, 6
EVENT_SAVE_DATA_START, EVENT_SAVE_DATA_COMPLETE, EVENT_SLD_SAVE_LOAD_ERROR = 7, 8, 9
EVENT_CONSOLE_ADD_ONS_MEMORY_LIMIT_REACHED, EVENT_CONSOLE_ADD_ONS_SAVED_VARIABLES_LIMIT_REACHED = 10, 11
EVENT_ADDONS_DISABLED_STATE_CHANGED, EVENT_FORCE_DISABLED_ADDONS_UPDATED = 12, 13   -- EVENT_CONSOLE_ADDONS_DISABLED_STATE_CHANGED is left out: an event this client lacks
EVENT_MOD_INSTALL_STATE_CHANGED = 14
MOD_INSTALL_STATE_INSTALLED, MOD_INSTALL_STATE_INSTALLING, MOD_INSTALL_STATE_UPDATE_AVAILABLE = 0, 1, 4
EVENT_OPEN_BANK, EVENT_CLOSE_BANK, EVENT_CHATTER_BEGIN, EVENT_CHATTER_END = 20, 21, 22, 23
EVENT_CRAFTING_STATION_INTERACT, EVENT_END_CRAFTING_STATION_INTERACT, EVENT_OPEN_TRADING_HOUSE = 24, 25, 26   -- the other interaction events are left out: an event this client lacks is passed over
SCENE_SHOWN, SCENE_SHOWING, SCENE_HIDING, SCENE_HIDDEN = "shown", "showing", "hiding", "hidden"
-- Four of the events the ledger counts; the others are left out: an event this client lacks is passed over.
EVENT_LOOT_RECEIVED, EVENT_INVENTORY_SINGLE_SLOT_UPDATE, EVENT_EFFECT_CHANGED, EVENT_CHAT_MESSAGE_CHANNEL = 40, 41, 42, 43
REGISTER_FILTER_UNIT_TAG = 7
EVENT_OPEN_STORE, EVENT_CLOSE_STORE, EVENT_OPEN_FENCE, EVENT_SELL_RECEIPT, EVENT_BUY_RECEIPT = 30, 31, 32, 33, 34
INTERACTION_VENDOR, INTERACTION_STABLE, BAG_BACKPACK = 30, 31, 1
SLD_ERROR_FAILED_SAVE, SLD_ERROR_FILE_CORRUPT = 2, 3
local handlers, updates, later, filters = {}, {}, {}, {}
EVENT_MANAGER = {
    AddFilterForEvent = function(_, ns, ev, kind, value) filters[ns] = { ev, kind, value }; return true end,
    RegisterForEvent = function(_, ns, ev, fn) handlers[ev] = handlers[ev] or {}; handlers[ev][ns] = fn end,
    UnregisterForEvent = function(_, ns, ev) if handlers[ev] then handlers[ev][ns] = nil end end,
    RegisterForUpdate = function(_, name, _, fn) updates[name] = fn end,
    UnregisterForUpdate = function(_, name) updates[name] = nil end,
}
if userdataManager then
    local methods = EVENT_MANAGER
    EVENT_MANAGER = newproxy(true)
    getmetatable(EVENT_MANAGER).__index = methods
end
local stubRegisterForEvent, stubRegisterForUpdate = EVENT_MANAGER.RegisterForEvent, EVENT_MANAGER.RegisterForUpdate
local function fire(ev, ...) for _, fn in pairs(handlers[ev] or {}) do fn(ev, ...) end end
-- The memory reading and the count of controls are updates that stay for the whole UI load: they are run by
-- tick() and census(), not with the scan's.
local MEMORY_UPDATE, CONTROLS_UPDATE, FRAME_UPDATE = "ErrorCatcher_Memory", "ErrorCatcher_Controls", "ErrorCatcher_Frame"
local STALL_UPDATE, DISK_UPDATE = "ErrorCatcher_Stall", "ErrorCatcher_Disk"
local STAYING = { [MEMORY_UPDATE] = true, [CONTROLS_UPDATE] = true, [FRAME_UPDATE] = true, [STALL_UPDATE] = true, [DISK_UPDATE] = true }
local function pendingUpdate() for name in pairs(updates) do if not STAYING[name] then return name end end end
local function runUpdates() local guard = 0 while pendingUpdate() and guard < 1000 do guard = guard + 1 for name, fn in pairs(updates) do if not STAYING[name] then fn() end end end return guard end
function zo_callLater(fn) later[#later + 1] = fn end
local function runLater() local queued = later; later = {} for _, fn in ipairs(queued) do fn() end end
zo_insecurePairs = pairs
function GetString(id) return "string#" .. tostring(id) end

-- Trust: only what the "game" defined below is trusted; a SecurePostHook keeps the trust of what it hooks,
-- a ZO_PreHook wrapper has none.
local trusted = setmetatable({}, { __mode = "k" })
local function game(fn) trusted[fn] = true; return fn end
game(SLASH_COMMANDS["/reloadui"])
if not noTrust then
    function IsTrustedFunction(fn) return trusted[fn] == true end
end
function IsPrivateFunction(name) return name == "Quit" end   -- one the game keeps private: never named, never hooked
function IsProtectedFunction(name) return name == "TravelToKeep" end   -- and one it protects: left alone too
function SecurePostHook(target, name, hook)
    local original = target[name]
    local hooked = function(...)
        local returns = { original(...) }
        hook(...)
        return unpack(returns)
    end
    trusted[hooked] = trusted[original]
    target[name] = hooked
end
ZO_PreHook = game(function(objectTable, existingFunctionName, hookFunction)
    if type(objectTable) == "string" then hookFunction = existingFunctionName; existingFunctionName = objectTable; objectTable = _G end
    local existingFn = objectTable[existingFunctionName]
    objectTable[existingFunctionName] = function(...) if not hookFunction(...) then return existingFn(...) end end
    return existingFn
end)
ZO_PostHook = game(function(objectTable, existingFunctionName, hookFunction)
    local existingFn = objectTable[existingFunctionName]
    objectTable[existingFunctionName] = function(...) local returns = { existingFn(...) }; hookFunction(...); return unpack(returns) end
    return existingFn
end)
ZO_PreHookHandler = game(function() end)
ZO_PostHookHandler = game(function() end)
local shownDialogs = {}
ZO_Dialogs_ShowDialog = game(function(name) shownDialogs[#shownDialogs + 1] = name; return "dialog:" .. name end)
ZO_TestHelper = game(function() end)
-- What the game reads out: the add-on pool, the two clocks, where the player is, the map's pins.
local world = { pool = 40, capacity = 100, wall = 1795000000, clock = 3900, zone = "Vvardenfell^N", subzone = "", pinsActive = 10, pinsBuilt = 20, characterId = "8798292046", disk = 13.06 }
function GetTotalUserAddOnMemoryPoolUsageMB() return world.pool end
function GetTotalUserAddOnMemoryPoolCapacityMB() return world.capacity end
function GetTimeStamp() return world.wall end
function GetGameTimeMilliseconds() return world.clock * 1000 end
function GetPlayerActiveZoneName() return world.zone end
function GetPlayerActiveSubzoneName() return world.subzone end
function GetUnitName(tag) if tag == "interact" then return world.interact end return "Tester^Mx" end
function GetCurrentCharacterId() return world.characterId end
function ShouldWarnConsoleAddOnMemoryLimit() return true end
function ShouldWarnConsoleAddOnSavedVariableLimit() return false end
local function pass(seconds) world.wall = world.wall + seconds; world.clock = world.clock + seconds end
-- The add-ons' time: what the frame under way has used, what the frame before took, what the game allows a frame.
-- The add-ons loaded before this one have used 120 ms of the frame under way when its files run.
local cpu = { now = 120, last = 0, budget = 1000 }
function GetTotalUserAddOnCPUTimeUsedNowMS() return cpu.now end
function GetTotalUserAddOnCPUTimeUsedLastFrameMS() return cpu.last end
function GetTotalUserAddOnCPUTimeAvailableEachFrameMS() return cpu.budget end
local mapPins = { GetActiveObjectCount = function() return world.pinsActive end, GetTotalObjectCount = function() return world.pinsBuilt end }
ZO_WorldMap_GetPinManager = game(function() return mapPins end)
local reloads, logouts = 0, 0
ReloadUI = game(function() reloads = reloads + 1 end)
Logout = game(function() logouts = logouts + 1 end)
Quit = game(function() error("a private function was named") end)
LibConsoleLogger.Utils = { WallClock = function(stamp) return "wall+" .. tostring(stamp - 1795000000) end }
-- The saved variables of the UI load before: the names its scan found untrusted, one of them gone since,
-- and an entry that is no name.
local savedWatch = { "ZO_Alert", "ZO_Dialogs_ShowDialog", "KEYBIND_STRIP.TriggerCooldown", "ZO_NoLongerThere", 5 }
-- The load order it saw: LazyConfirm loaded after it then too, and so did one that is gone since.
local savedOrder = { character = "Other", position = 3, total = 4, after = { "LazyConfirm", "GoneSince" } }
LazyConfirm = {}   -- an add-on of this UI load whose files have run before this add-on's own load event
-- And its record: another character, 4000 s before this load by the wall clock, saved by the loading screen
-- that left Grahtwood. The game's clock stood at 5000 s then and stands at 3900 s now: the game was restarted,
-- 3900 s ago by its clock, which is 100 s after that save.
local savedSession = { loadNumber = 11, version = "0.3.0", character = "Other", zone = "Grahtwood", loadWall = 1794995100,
    wall = 1794996000, gameClock = 5000, age = 900, used = 88.2, capacity = 100, high = 91, heap = 250.14, pinsActive = 900, pinsBuilt = 5200,
    activatedWall = 1794995200, deactivatedWall = 1794996000, savesStarted = 3, savesCompleted = 3,
    trail = { "880 s scene gamepad_store", "890 s scene hud", "895 s FastTravelToNode(214) by TravelWheel", "900 s left Grahtwood" } }
-- The crashes on record so far: four counted, the last of them kept.
local savedCrashes = { { number = 4, wall = 1794900000, character = "Other", kind = "zone", where = "300 s into Deshaan", age = 3060, window = 120,
    used = 77.1, heap = 145.1, trail = { "3050 s scene hud" } } }
local savedEnabled = { character = "Other", names = { "AutoLoot", "LibConsoleLogger", "ErrorCatcher", "MapPins" } }
-- The version numbers it kept: this add-on was updated since, one add-on is gone, three were not there.
local savedVersions = { AutoLoot = 3, LibConsoleLogger = 703, ErrorCatcher = 600, LazyConfirm = 12, GoneSince = 1 }
ZO_SavedVars = { NewAccountWide = game(function(_, _, _, _, defaults)
    defaults.watchNames, defaults.session, defaults.enabled, defaults.loadCount = savedWatch, savedSession, savedEnabled, 11
    defaults.crashes, defaults.crashCount = savedCrashes, 4
    defaults.loadOrder = savedOrder
    defaults.versions = savedVersions
    defaults.detail = not detailOff or nil   -- "/ec detail on": the lines of detail are written, as every version before 0.10.0 wrote them
    return defaults
end) }
ZO_Alert = function() end   -- wrapped by an add-on that loaded before this one
if wrappedBefore then
    local inner = ZO_Dialogs_ShowDialog
    ZO_Dialogs_ShowDialog = function(...) return inner(...) end
end
-- The game's add-on list: one disabled, one whose dependency is missing, the rest enabled.
ADDON_STATE_ENABLED = 2
local ADDON_LIST = { { "AutoLoot", true, 2 }, { "LibConsoleLogger", true, 2 }, { "ErrorCatcher", true, 2 }, { "LazyConfirm", true, 2 },
    { "RideAlong", true, 2 }, { "Disabled", false, 1 }, { "MissingDependency", true, 3 } }
local DISK_MB = { 4.1, 0.01, 0.2, 0, 7.25, 1.5, 0 }   -- saved variables on disk, by the add-on list's index
local ADDON_VERSIONS = { 3, 703, 800, 12, 100, 5, 0 }   -- the manifest's AddOnVersion, by the same index
local forceDisabled = {}
local saveRequests, saveCallWorks = {}, true
function GetAddOnManager()
    return {
        GetNumAddOns = function() return #ADDON_LIST end,
        GetAddOnInfo = function(_, index) local a = ADDON_LIST[index]; return a[1], a[1], "author", "", a[2], a[3] end,
        GetAddOnVersion = function(_, index) return ADDON_VERSIONS[index] end,
        GetTotalUserAddOnSavedVariablesDiskUsageMB = function() return world.disk end,
        GetTotalUserAddOnSavedVariablesDiskCapacityMB = function() return 100 end,
        GetTotalUnusedAddOnSavedVariablesDiskUsageMB = function() return 0.5 end,
        GetUserAddOnSavedVariablesDiskUsageMB = function(_, index) return DISK_MB[index] end,
        GetNumForceDisabledAddOns = function() return #forceDisabled end,
        GetForceDisabledAddOnInfo = function(_, index) return forceDisabled[index], true, forceDisabled[index] .. " title" end,
        RequestAddOnSavedVariablesPrioritySave = function(_, name) if not saveCallWorks then error("no such call") end; saveRequests[#saveRequests + 1] = name end,
    }
end
ZO_KeybindStrip = { AddKeybindButtonGroup = game(function() return true end), TriggerCooldown = game(function() end) }
KEYBIND_STRIP = setmetatable({}, { __index = ZO_KeybindStrip })
ZO_SceneManager_Base = { OnSceneStateChange = game(function() return "changed" end) }
ZO_SceneManager_Leader = setmetatable({ Show = game(function() return "shown" end) }, { __index = ZO_SceneManager_Base })
local storeCalls = {}
for _, name in ipairs({ "SellInventoryItem", "SellAllJunk", "RepairAll", "BuyStoreItem" }) do   -- RepairItem, BuybackItem and LaunderItem are left out: this client lacks them
    _G[name] = game(function() storeCalls[#storeCalls + 1] = name; return name end)
end
function GetInteractionType() return world.interaction end
function IsInteractingWithMyAssistant() return world.assistant == true end
function HasAnyJunk() return world.junk == true end
function GetNumBagUsedSlots() return 143 end
function GetBagSize() return 210 end
function GetNumStoreItems() return 45 end
function GetNumBuybackItems() return 3 end
local travels = {}
for _, name in ipairs({ "FastTravelToNode", "JumpToHouse", "JumpToFriend", "TravelToKeep" }) do   -- the other travel calls are left out: this client lacks them
    _G[name] = game(function(first) travels[#travels + 1] = name .. ":" .. tostring(first); return name end)
end
SCENE_MANAGER = setmetatable({ GetCurrentSceneName = game(function() return "gamepad_inventory_root" end) }, { __index = ZO_SceneManager_Leader })
RETICLE = { UpdateInteractText = game(function() end), OnUpdate = game(function() end) }
SOME_ADDON = { Init = function() end, Run = function() end }   -- an add-on's own ALL_CAPS table: no trusted member
-- The UI's controls: GuiRoot's children are the top-level windows. The map is 1 + 50 + 50 * 49 controls.
local function node(name, children)
    return { children = children, GetName = function() return name end, GetNumChildren = function() return #children end, GetChild = function(self, index) return self.children[index] end }
end
local function leaves(howMany) local children = {} for index = 1, howMany do children[index] = node("", {}) end return children end
local mapRows = {}
for index = 1, 50 do mapRows[index] = node("Row" .. index, leaves(49)) end
local miniMap = node("VotansMiniMap", leaves(149))
local topLevels = { node("ZO_WorldMapContainer", mapRows), miniMap }
for index = 1, 40 do topLevels[#topLevels + 1] = node("Small" .. index, {}) end
GuiRoot = node("GuiRoot", topLevels)

local gameRegisterForEvent, gameRegisterForUpdate = EVENT_MANAGER.RegisterForEvent, EVENT_MANAGER.RegisterForUpdate
for line in io.lines(src .. "/ErrorCatcher.addon") do
    local file = line:match("^(%S+%.lua)%s*$")
    if file then dofile(src .. "/" .. file) end
    -- Released with the intrusive parts off; the checks below are of those parts too.
    if file == "ErrorCatcher.lua" then
        assert(ErrorCatcher.intrusive == false, "the add-on is released with ErrorCatcher.intrusive = false")
        ErrorCatcher.intrusive = not asShipped
    end
end
local untouchedAfterFiles = getmetatable(_G) == nil and EVENT_MANAGER.RegisterForEvent == gameRegisterForEvent
    and EVENT_MANAGER.RegisterForUpdate == gameRegisterForUpdate
local Trace, Errors, Game = ErrorCatcher.TraceUtils, ErrorCatcher.ErrorUtils, ErrorCatcher.GameUtils

local Memory, Session = ErrorCatcher.MemoryUtils, ErrorCatcher.SessionUtils
local function tick() updates[MEMORY_UPDATE]() end
local function census() updates[CONTROLS_UPDATE](); return runUpdates() end
local function frame(took) cpu.last = took; updates[FRAME_UPDATE]() end
local function record() return ErrorCatcher.state.savedVars.session end

-- ------------------------------------------------------------------ whose memory: the files of the add-ons that load after this one
-- Every add-on's files run before the first load event. From this add-on's own files on, each new global is a
-- reading of the pool; the stack says whose file defines it.
do
    local who = ErrorCatcher.state.who
    check(who.files.watching and getmetatable(_G) == who.files.meta, "new globals are watched from this add-on's files on")
    if noTrust then
        -- Without the game's word on which functions are its own, a callback of the game's could end up inside
        -- this add-on's: nothing is replaced.
        check(EVENT_MANAGER.RegisterForEvent == stubRegisterForEvent and EVENT_MANAGER.RegisterForUpdate == stubRegisterForUpdate and not who.calls.measuring
            and who.calls.note ~= nil, "without the trust check the event manager's functions are left alone")
    else
        check(EVENT_MANAGER.RegisterForEvent ~= stubRegisterForEvent and EVENT_MANAGER.RegisterForUpdate ~= stubRegisterForUpdate and who.calls.measuring
            and updates.ErrorCatcher_WhoProbe == nil, "the event manager's registering functions are followed, and the probe registration is gone again")
    end
    local realTraceback, fileOf = Game.Traceback, nil
    Game.Traceback = function() return "stack traceback:\n" .. (fileOf and (fileOf .. ": in main chunk") or "[C]: in ?") end
    if watchEnds then
        -- In a frame the add-ons have nearly used up no stack is looked up: the watch ends with what it has.
        local cpuWas = cpu.now
        cpu.now = 600
        fileOf = "percache:/AddOnsManaged/aaaa/TSCPriceFetcher2/Data.lua:1"
        world.pool = 40.5
        TSC_NAMESPACE = { 1 }
        cpu.now = cpuWas
        check(TSC_NAMESPACE[1] == 1 and not who.files.watching and getmetatable(_G) == nil and who.files.traces == 0
            and who.files.note == "the watch ended at 1 new globals, with 600 ms of add-on time in the frame: the shares hold the files up to there" and who.files.early == 0.5,
            "with 600 ms of add-on time in the frame the watch on new globals ends, the global defined as it would be: " .. tostring(who.files.note))
        TSC_LATER = 2
        check(TSC_LATER == 2 and who.files.count == 1, "and a global after it is the game's own business again")
        print(failures == 0 and "ALL CHECKS PASSED" or (failures .. " CHECK(S) FAILED"))
        os.exit(failures == 0 and 0 or 1)
    end
    fileOf = "percache:/AddOnsManaged/aaaa/TSCPriceFetcher2/Data.lua:1"
    TSC_NAMESPACE = {}            -- its first global; then it fills a table under its own name, which defines none
    world.pool = 40.5
    fileOf = "percache:/AddOnsManaged/bbbb/FurnitureFinderLite/Main.lua:1"
    FFL_NAMESPACE = {}            -- the next add-on's first global: the rise up to it is the last lines of the add-on before
    world.pool = 40.625
    FFL_DATA = { 1, 2, 3 }        -- a global of its own
    fileOf = nil
    FFL_NamedControl = {}         -- a global the game defines for it (a named control): no add-on on the stack
    -- a step that fails inside this add-on leaves the global defined all the same
    local last = who.files.last
    who.files.last = nil
    FFL_WhileTheWatchFails = "kept"
    who.files.last = last
    check(rawget(_G, "FFL_WhileTheWatchFails") == "kept" and who.files.count == 4, "a step of the watch that raises leaves the global defined")
    world.pool = 41
    TSC_SavedVars = { prices = { 1 } }   -- a filled table the game reads for an add-on: no add-on on the stack
    Game.Traceback = realTraceback
    check(TSC_NAMESPACE ~= nil and FFL_DATA[3] == 3 and rawget(_G, "FFL_NamedControl") ~= nil and TSC_SavedVars.prices[1] == 1, "the globals are defined as they would be")
    check(who.files.by.TSCPriceFetcher2 == 0.5 and who.files.by.FurnitureFinderLite == 0.125 and who.files.count == 5,
        "the rise up to another add-on's first global goes to the add-on before, a rise inside an add-on to itself")
    check(who.files.by["TSC_SavedVars (a table with no add-on on the stack)"] == 0.375, "a filled table with no add-on on the stack is listed under its own name, not charged to the add-on before")
    if hookedAfter then
        -- Another add-on, loaded after this one, puts a key of its own on the globals' metatable and hooks
        -- the event manager's function over this add-on's.
        who.files.meta.__index = function() return nil end
        local ours = EVENT_MANAGER.RegisterForEvent
        EVENT_MANAGER.RegisterForEvent = function(...) return ours(...) end
    end
end
local othersRegisterForEvent = EVENT_MANAGER.RegisterForEvent

check(#lines == 0, "nothing is written before the add-on's own load event")
fire(EVENT_ADD_ON_LOADED, "SomethingElse"); check(#lines == 0, "another add-on's load event flushes nothing")
do
    -- The first load event of any add-on: every file has run. The watch is gone before this add-on's own.
    local files = ErrorCatcher.state.who.files
    check(files.over and not files.watching and not files.done and files.endPool == 41, "at the first load event of any add-on the watch on new globals ends")
    if hookedAfter then
        check(getmetatable(_G) == files.meta and files.meta.__newindex == nil and type(files.meta.__index) == "function", "another add-on's key on the metatable is left: this add-on's function alone is taken off")
    else
        check(getmetatable(_G) == nil, "and the metatable is taken off the globals")
    end
    LATER_GLOBAL = 1
    check(files.count == 5, "a global defined after it is not followed")
end
world.pool = 41; pass(2); cpu.now = 340
local realRecordLine = ErrorCatcher.WhoActions.RecordLine
if hookedAfter then
    -- The wording of the record before fails: its error is no line of the record.
    ErrorCatcher.WhoActions.RecordLine = function() error("a fault in the wording") end
end
fire(EVENT_ADD_ON_LOADED, "ErrorCatcher")
ErrorCatcher.WhoActions.RecordLine = realRecordLine
-- This add-on loads ahead of the library: its lines wait until the library's own load event has run.
check(#lines == 0 and #saveRequests == 0 and #later == 1, "at its own load event the lines are held, and the first priority save is queued in a step of its own")
cpu.now = 352
fire(EVENT_ADD_ON_LOADED, "LibConsoleLogger")
check(#lines == 0 and #later == 2, "its handler of the library's load event runs ahead of the library's own: still held")
LibConsoleLogger.loaded = true
runLater()
check(#lines > 0, "a frame later the library has loaded and the held lines are written")
check(has("v" .. ErrorCatcher.version .. " loading: trust check " .. (noTrust and "unavailable" or "on")), "the load line says whether the trust check is on")
check(count("a fault in the wording") == 0, "a wording of the record before that raises leaves no line")
check(has("files: add-on pool +1.0 MB while the files of the add-ons after this one ran (5 new globals, 4 looked up on the stack): TSCPriceFetcher2 0.5, TSC_SavedVars (a table with no add-on on the stack) 0.4; 1 more +0.1 MB together") ~= nil
    and has("files, the largest single steps (the pool's rise up to one new global): FFL_NAMESPACE +0.5 by TSCPriceFetcher2, read at FurnitureFinderLite's first global") ~= nil,
    "what each add-on's files took, and the largest single step with the global it was read at: " .. tostring(has("files: ")) .. " // " .. tostring(has("files, the largest")))
check(ErrorCatcher.state.who.files.done and ErrorCatcher.state.who.files.tail == 0, "at this add-on's load event the shares are summed")
if noTrust then
    check(record().who == nil and has("callbacks: the game does not say here which functions are its own, so callbacks are not followed") ~= nil, "and the log says callbacks are not followed")
else
    check(record().who == ErrorCatcher.state.who.calls.slots and record().whoBase == 41, "the shares of the callbacks are the record's own table, counted from the pool at this add-on's load event")
end
check(has("watching: ZO_PreHook, ZO_PostHook, ZO_PreHookHandler, ZO_PostHookHandler, ZO_KeybindStrip.AddKeybindButtonGroup, ZO_Dialogs_ShowDialog, ZO_SceneManager_Leader.Show, ReloadUI, Logout"), "all seven hooks placed, and the calls that end a UI load followed")
check(not has("Quit") and not has("internal error"), "a function the game keeps private is neither named nor hooked")
check(type(ErrorCatcher.state.savedVars.lineDigests.following) == "string", "what is followed is kept as a digest: the two lines are written again only when they differ from the UI load before")
check(has("also following: ZO_SceneManager_Base.OnSceneStateChange, FastTravelToNode, JumpToHouse, JumpToFriend, SellInventoryItem, SellAllJunk, RepairAll, BuyStoreItem") and not has("TravelToKeep") and not has("JumpToGroupLeader") and not has("LaunderItem"), "the scene changes and the travel calls are followed for the trail; a protected call and one this client lacks are not: " .. tostring(has("also following")))

-- ------------------------------------------------------------------ the ledger at load
-- Where the pool changed, by scene: it begins at this add-on's load event with the add-ons loading and the
-- arrival after it, and counts a few game events from then.
local ledger = ErrorCatcher.state.ledger
check(ledger.started and ledger.arriving and ledger.place == "(loading and arrival)" and ledger.spanPool == 41 and ledger.places["(loading and arrival)"].n == 1
    and record().places == ledger.places, "the ledger begins with the add-ons loading and the arrival, and the record holds its entries")
check(table.concat(ledger.labels, ",") == "loot,slot updates,effects on the player,chat messages" and handlers[EVENT_LOOT_RECEIVED].ErrorCatcher_Ledger1 ~= nil
    and handlers[EVENT_CHAT_MESSAGE_CHANNEL].ErrorCatcher_Ledger4 ~= nil, "the events this client has are counted, the ones it lacks passed over: " .. table.concat(ledger.labels, ","))
check(filters.ErrorCatcher_Ledger3 ~= nil and filters.ErrorCatcher_Ledger3[1] == EVENT_EFFECT_CHANGED and filters.ErrorCatcher_Ledger3[2] == REGISTER_FILTER_UNIT_TAG and filters.ErrorCatcher_Ledger3[3] == "player",
    "an event of every unit in sight is counted for the player alone")
-- It has a section of its own below. Until then it is held off, so that the lines counted on the way are
-- those of the readings alone.
ledger.started = false

-- ------------------------------------------------------------------ the record of the UI load before, and memory at load
check(has("UI load before this one (#11, v0.3.0): Other in Grahtwood, last saved wall+-4000, 67 min before this load and 15 min after its own start: add-on pool 88.2/100 MB (highest 91.0), Lua heap 250.1 MB, map pins 900 in use / 5200 built, save data writes 3 started / 3 completed"), "the record the UI load before left is worded: " .. tostring(has("UI load before")))
check(has("it ended by THE GAME WAS STARTED AGAIN WITH NO LOGOUT ON RECORD: a crash, or the game closed from the dashboard. The last save was the loading screen leaving Grahtwood, so it ended in that loading screen or in the zone after it"), "a restarted game without a logout reads as a crash, with where the record was last saved")
check(has("before that save, newest first: 900 s left Grahtwood < 895 s FastTravelToNode(214) by TravelWheel < 890 s scene hud < 880 s scene gamepad_store"), "with the trail it left: what led up to its last save")
-- the crash goes on a list that outlives the log: what the crashes have in common shows over days
check(has("crash #5 on record: between that save and the game starting again lay 100 s (it started again at wall+-3900)"), "a crash is counted, with how long lay between its last save and the game starting again: " .. tostring(has("crash #")))
check(has("crashes on record: 5 (the last 2 kept, since wall+-100000): 1 last saved by a loading screen, 1 in the middle of a zone; /ec crashes lists them"), "and the crashes on record are summed up by where each was last saved: " .. tostring(has("crashes on record")))
local kept = ErrorCatcher.state.savedVars.crashes
check(ErrorCatcher.state.savedVars.crashCount == 5 and #kept == 2 and kept[2].number == 5 and kept[2].character == "Other" and kept[2].kind == "loading" and kept[2].where == "the loading screen leaving Grahtwood"
    and kept[2].window == 100 and kept[2].used == 88.2 and #kept[2].trail == 4 and kept[2].trail ~= savedSession.trail, "the crash is kept with where, when and the end of its trail")
check(has("this UI load: #12 on record, Tester, wall+2 (game clock 3902.0 s)") and record() ~= savedSession and record().loadNumber == 12 and record().character == "Tester", "this UI load begins a record of its own")
check(has("memory at load: add-on pool 40.0/100 MB when this add-on's files ran, 41.0 at its load event; Lua heap ") and has(" MB over the same (the game's own UI included)"), "the pool and the Lua heap at this add-on's files and at its load event: " .. tostring(has("memory at load")))
-- the version number of every installed add-on, against the ones the UI load before kept: what the console updated
check(has("add-on versions that differ from the UI load before: Disabled (installed since, 5), ErrorCatcher 600 -> 800, GoneSince (gone), MissingDependency (installed since, 0), RideAlong (installed since, 100)"), "the add-ons whose version number differs from the UI load before are named: " .. tostring(has("add-on versions")))
check(ErrorCatcher.state.savedVars.versions ~= savedVersions and ErrorCatcher.state.savedVars.versions.ErrorCatcher == 800 and ErrorCatcher.state.savedVars.versions.GoneSince == nil and not has("across that reload"), "and this UI load's numbers are kept for the next; a restart is no reload to word them across")
-- the run of the game: this UI load follows a restart, so it is the run's first and the ones to come are compared with it
local savedRun = ErrorCatcher.state.savedVars.run
check(has("this run of the game: its first UI load (#12); memory at the ones to come is compared with this one (add-on pool 41.0 MB at this add-on's load event)") and savedRun.count == 1 and savedRun.first.load == 12 and savedRun.first.pool == 41 and savedRun.first.file == 40 and savedRun.rise == nil, "a UI load after a restart begins the run's record: " .. tostring(has("this run of the game")))
check(table.concat(saveRequests, ",") == "ErrorCatcher,LibConsoleLogger" and not has("priority save asked") and ErrorCatcher.state.savedVars.prioritySaveTrying == nil, "the record and the log are asked to be saved first, without a line")
if not noTrust then
    if wrappedBefore then
        check(has("trust before hooks: own closure=false ZO_Dialogs_ShowDialog=false ZO_KeybindStrip.AddKeybindButtonGroup=true ZO_PreHook=true"), "a trust probe that reads other than it should is a line, before the hooks")
        check(has("trust after hooks: own closure=false ZO_Dialogs_ShowDialog=false"), "and after them")
    else
        check(not has("trust before hooks") and not has("trust after hooks"), "trust probes that read as they should write nothing")
    end
    check((ErrorCatcher.state.wrappedBeforeLoad.ZO_Dialogs_ShowDialog == true) == wrappedBefore, "a dialog function wrapped before this add-on loaded is remembered")
else
    check(not has("trust before hooks") and not has("trust after hooks"), "without the trust check there is no probe to word")
end

-- ------------------------------------------------------------------ traces
-- The 2026-11-24 console error: X on the craft bag's quantity prompt.
local PICKUP_ERROR = table.concat({
    "/EsoUI/Ingame/Inventory/ItemTransferDialog_Base.lua:33: Attempt to access a private function 'PickupInventoryItem' from insecure code. The callstack became untrusted 2 stack frame(s) from the top.",
    "stack traceback:",
    "/EsoUI/Ingame/Inventory/ItemTransferDialog_Base.lua:33: in function 'ZO_ItemTransferDialog_Base:Transfer'",
    "<Locals> self = [table:1]{targetBag = 1, slotIndex = 68342, bag = 5}, quantity = 60 </Locals>",
    "/EsoUI/Ingame/Inventory/Gamepad/ItemTransferDialog_Gamepad.lua:19: in function 'buttonCallback'",
    "<Locals> dialog = ud, quantity = 60 </Locals>",
    "/EsoUI/Libraries/ZO_Dialog/Gamepad/ZO_GenericDialog_Gamepad.lua:25: in function 'callback'",
    "<Locals> pressState = F </Locals>",
    "/EsoUI/Libraries/ZO_KeybindStrip/ZO_KeybindStrip.lua:677: in function 'ZO_KeybindStrip:TryHandlingKeybindDown'",
    "<Locals> self = [table:2]{insertionId = 481}, keybind = \"DIALOG_PRIMARY\",",
    " a local that runs over two lines </Locals>",
    "/EsoUI/Ingame/Globals/Globals.lua:12: in function <(main chunk)>",
}, "\n")
local frames = Trace.Frames(PICKUP_ERROR)
check(#frames == 5, "five frames; <Locals> lines, also over two lines, are no frames (got " .. #frames .. ")")
check(frames[3].file == "ZO_GenericDialog_Gamepad.lua" and frames[3].line == 25 and frames[3].fn == "callback", "frame 2 from the top is the dialog's shared button callback")
check(frames[5].fn == "anonymous", "a function without a name reads anonymous")
check(#Trace.Frames("Low Add-On memory: 70 MB/100 MB.") == 0 and #Trace.Frames(nil) == 0, "text without a trace has no frames")
local described = Errors.Describe(PICKUP_ERROR)
check(described:find("insecure call 'PickupInventoryItem' at ItemTransferDialog_Base.lua:33 'ZO_ItemTransferDialog_Base:Transfer'", 1, true) ~= nil, "the line names the refused call")
check(described:find("untrusted frame 2: ZO_GenericDialog_Gamepad.lua:25 'callback' (the button object every gamepad dialog shares)", 1, true) ~= nil, "and the frame the count lands on")
check(described:find("ZO_GenericDialog_Gamepad.lua:25 'callback'* < ZO_KeybindStrip.lua:677", 1, true) ~= nil, "the chain marks that frame")
check(described:find("addons in trace: none", 1, true) ~= nil, "no add-on in a trace of game files")

local ADDON_ERROR = table.concat({
    "percache:/AddOnsManaged/bc6b3b76-f701-4533-9492-c50acb1783bc/PreviewAnywhere/PreviewAnywhereSlotPreviewActions.lua:301: attempt to index a nil value",
    "stack traceback:",
    "[C]: in function 'error'",
    "percache:/AddOnsManaged/bc6b3b76-f701-4533-9492-c50acb1783bc/PreviewAnywhere/PreviewAnywhereSlotPreviewActions.lua:301: in function 'OnBankTargetChanged'",
    "user:/AddOns/RideAlong/RideAlongRideActions.lua:12: in function 'OnReticleUpdated'",
}, "\n")
local addonLine = Errors.Describe(ADDON_ERROR)
check(addonLine:find("addons in trace: PreviewAnywhere, RideAlong", 1, true) ~= nil, "add-ons are read off console and PC paths: " .. addonLine)
check(addonLine:find("frames: [C] 'error' < PreviewAnywhereSlotPreviewActions.lua:301 'OnBankTargetChanged'", 1, true) ~= nil, "a C frame is a frame")
-- The 2026-11-24 console error: Select on a listing of the in-game add-on browser, with Dolgubon's Lazy Writ
-- Creator's ZO_PreHook around ZO_Dialogs_ShowDialog. The game's own browser lives under ".../AddOns/Gamepad/".
local BROWSER_ERROR = table.concat({
    "/EsoUI/PregameAndIngame/AddOns/ModBrowserData.lua:36: Attempt to access a private function 'GetModListingInstallState' from insecure code. The callstack became untrusted 4 stack frame(s) from the top.",
    "stack traceback:",
    "/EsoUI/PregameAndIngame/AddOns/ModBrowserData.lua:36: in function 'ZO_ModBrowserListingSearchData:GetInstallState'",
    "<Locals> self = [table:1]{sortIndex = 10} </Locals>",
    "/EsoUI/PregameAndIngame/AddOns/Gamepad/ModBrowser_Gamepad.lua:215: in function 'setup'",
    "/EsoUI/Libraries/ZO_Dialog/ZO_Dialog.lua:610: in function 'ZO_Dialogs_ShowDialog'",
    "[C]: in function 'PostHookFunction'",
    "/EsoUI/Libraries/Utility/ZO_Hook.lua:19: in function 'ZO_Dialogs_ShowDialog'",
    "/EsoUI/Libraries/ZO_Dialog/ZO_Dialog.lua:367: in function 'ZO_Dialogs_ShowGamepadDialog'",
    "/EsoUI/PregameAndIngame/AddOns/Gamepad/ModBrowser_Gamepad.lua:905: in function 'callback'",
}, "\n")
check(Trace.AddonOf("/EsoUI/PregameAndIngame/AddOns/Gamepad/ModBrowser_Gamepad.lua") == nil and Trace.AddonOf("EsoUI/PregameAndIngame/AddOns/ZO_AddOnManager.lua") == nil, "the game's own add-on manager and browser are no add-on")
check(Trace.AddonOf("user:/AddOns/Gamepad/Gamepad.lua") == "Gamepad", "an add-on of that name still is")
local browserLine = Errors.Describe(BROWSER_ERROR, function(fn) return fn == "ZO_Dialogs_ShowDialog" and { "DolgubonsLazyWritCreator" } or nil end)
check(browserLine:find("addons in trace: none", 1, true) ~= nil, "so a trace through them names none: " .. browserLine)
check(browserLine:find("untrusted frame 4: ZO_Hook.lua:19 'ZO_Dialogs_ShowDialog' (the wrapper a hook put around this game function: hook by DolgubonsLazyWritCreator) | ", 1, true) ~= nil, "the count landing on a hook's wrapper names the add-on that placed it")
check(Errors.Describe(BROWSER_ERROR):find("'ZO_Dialogs_ShowDialog' (the wrapper a hook put around this game function, by an add-on whose hook this add-on did not see) | ", 1, true) ~= nil, "or says that it did not see the hook placed")
check(Errors.Describe(PICKUP_ERROR, function() return { "Any" } end) == described, "a landing frame that is no wrapper reads as before")

local deep = "x: The callstack became untrusted 11 stack frame(s) from the top.\nstack traceback:\n/EsoUI/A.lua:1: in function 'a'\n/EsoUI/B.lua:2: in function 'b'"
check(Errors.Describe(deep):find("untrusted frame 11: below the 2 frames reported", 1, true) ~= nil, "a count past the reported frames says so")

-- the event: one line per distinct error, none for a plain notice
local before = #lines
fire(EVENT_LUA_ERROR, PICKUP_ERROR, 1); fire(EVENT_LUA_ERROR, PICKUP_ERROR, 1)
check(#lines == before + 1 and lines[#lines] == described, "an error is written once per UI load")
world.pool = 70.4; pass(20)
local NOTICE = "Low Add-On memory: 70 MB/100 MB.\nConsider disabling some Add-Ons. Running out of memory will cause Add-Ons to be disabled automatically to prevent a crash."
fire(EVENT_LUA_ERROR, NOTICE, 2); fire(EVENT_LUA_ERROR, NOTICE, 2)
check(#lines == before + 3 and lines[#lines - 1]:find("memory (the game's low memory warning at 70/100 MB): add-on pool 70.4/100 MB (+29.4 in 20 s; last minute 41.0 to 70.4), Lua heap ", 1, true) == 1, "the low memory warning is a memory reading, once: " .. lines[#lines - 1])
check(lines[#lines - 1]:find(" MB, map pins 10 in use / 20 built | 22 s after UI load, zone=Vvardenfell scene=gamepad_inventory_root", 1, true) ~= nil, "a reading says the pins, the time and the place")
check(lines[#lines]:find("at that warning: the game's warning said 70 MB 22 s in, the pool read 70.4 then; a collection then took it to 70.4 (Lua heap ", 1, true) == 1
    and record().warn.mb == 70 and record().warn.during == nil and ErrorCatcher.state.who.collects == 1,
    "at the warning the collector is run at once, and the record keeps what the warning found: " .. lines[#lines])
check(#saveRequests == 2, "a priority save is not asked again within the minute")
world.pool = 41.5

-- ------------------------------------------------------------------ hooks placed by add-ons
local OWN = "percache:/AddOnsManaged/11111111-1111-1111-1111-111111111111/ErrorCatcher/"
local function traceFrom(...)
    return table.concat({ "stack traceback:", "[C]: in function 'pcall'", OWN .. "ErrorCatcherGameUtils.lua:45: in function 'Traceback'",
        OWN .. "ErrorCatcherHookActions.lua:40: in function <" .. OWN .. "ErrorCatcherHookActions.lua:38>", ... }, "\n")
end
local trace = traceFrom()
Game.Traceback = function() return trace end

local originalShow = ZO_Dialogs_ShowDialog
trace = traceFrom("percache:/AddOnsManaged/8fbbe7ae-8178-4e35-9755-3cafefd42095/LazyConfirm/LazyConfirm.lua:22: in function '(main chunk)'")
local returned = ZO_PreHook("ZO_Dialogs_ShowDialog", function() end)
check(returned == originalShow, "ZO_PreHook still returns the original to its caller")
world.pool = 45
collectgarbage("stop")   -- the Lua heap between two load events is then what was allocated between them
HELD_BY_LAZY_CONFIRM = {}; for index = 1, 400000 do HELD_BY_LAZY_CONFIRM[index] = index end
cpu.now = 392
fire(EVENT_ADD_ON_LOADED, "LazyConfirm")
world.pool = 45.04
trace = traceFrom("percache:/AddOnsManaged/e6c08a97-e33e-4716-83c6-a46ad3c43fbb/RideAlong/RideAlongRideActions.lua:95: in function 'Install'")
ZO_PostHook(RETICLE, "UpdateInteractText", function() end)
ZO_PostHook(RETICLE, "UpdateInteractText", function() end)
cpu.now = 395
fire(EVENT_ADD_ON_LOADED, "RideAlong")
trace = traceFrom("/EsoUI/Ingame/Tooltip/Tooltip.lua:10: in function 'ZO_Tooltip:Initialize'")
ZO_PreHook(RETICLE, "OnUpdate", function() end)   -- the game's own use of its hook: not an add-on's
RETICLE.OnUpdate = game(RETICLE.OnUpdate)
check(ErrorCatcher.state.counters.hooks == 3 and #ErrorCatcher.state.hooks == 3, "three hook calls by add-ons recorded, the game's own left out")
check(not has("hooks by"), "hooks seen while add-ons load wait for the scan")
KEYBIND_STRIP.TriggerCooldown = function() end   -- a function replaced on a singleton without a hook

-- ------------------------------------------------------------------ dialogs
before = #lines
trace = traceFrom("/EsoUI/Libraries/Utility/ZO_Hook.lua:19: in function 'ZO_Dialogs_ShowDialog'",
    "/EsoUI/Libraries/ZO_Dialog/ZO_Dialog.lua:363: in function 'ZO_Dialogs_ShowGamepadDialog'",
    "percache:/AddOnsManaged/a981c79d-3b39-400d-94d1-e164bdd88393/TravelWheel/TravelWheelTravelActions.lua:226: in function 'GoUnstuck'")
check(ZO_Dialogs_ShowDialog("GAMEPAD_UNSTUCK_CONFIRM_DIALOG", nil, nil, true) == "dialog:GAMEPAD_UNSTUCK_CONFIRM_DIALOG", "the dialog still shows and returns")
ZO_Dialogs_ShowDialog("GAMEPAD_UNSTUCK_CONFIRM_DIALOG", nil, nil, true)
check(#lines == before + 1, "the same dialog from the same callers is written once")
local ALSO_BEFORE = wrappedBefore and " | also wrapped before this add-on loaded (by one of the add-ons the scan lists as loaded before)" or ""
check(lines[#lines]:find("dialog GAMEPAD_UNSTUCK_CONFIRM_DIALOG (gamepad) | addons on stack: TravelWheel | wrapped by a hook: ZO_Dialogs_ShowDialog (hook by LazyConfirm)" .. ALSO_BEFORE .. " | frames: ZO_Hook.lua:19", 1, true) ~= nil, "who asked for a dialog, and whose hook it went through: " .. lines[#lines])
check(ErrorCatcher.state.counters.dialogs == 2 and #shownDialogs == 2, "both shows counted")

-- ------------------------------------------------------------------ scenes
before = #lines
trace = traceFrom("/EsoUI/Ingame/MainMenu/Gamepad/ZO_MainMenu_Gamepad.lua:400: in function 'ZO_MainMenuManager_Gamepad:ShowScene'")
check(SCENE_MANAGER:Show("gamepad_inventory_root") == "shown" and #lines == before, "a scene the game shows writes nothing")
trace = traceFrom("/EsoUI/Libraries/ZO_Scene/ZO_SceneManager_Leader.lua:211: in function 'ZO_SceneManager_Leader:Push'",
    "user:/AddOns/BetterCharacterOverview/BetterCharacterOverview.lua:8143: in function 'BCO:Open'")
SCENE_MANAGER:Show("gamepad_inventory_root", true); SCENE_MANAGER:Show("gamepad_inventory_root", true)
check(#lines == before + 1 and lines[#lines]:find("scene gamepad_inventory_root shown from add-on code | addons on stack: BetterCharacterOverview | wrapped by a hook: none | frames: ZO_SceneManager_Leader.lua:211", 1, true) ~= nil, "a scene shown from add-on code is written once: " .. lines[#lines])

-- ------------------------------------------------------------------ buttons
local function dialogButton(callback) return { callback = callback, keybind = "DIALOG_PRIMARY", name = function() return "Retrieve" end, dialog = { name = "ITEM_TRANSFER_REMOVE_FROM_CRAFT_BAG_GAMEPAD" } } end
before = #lines
trace = traceFrom("/EsoUI/Libraries/ZO_Dialog/Gamepad/ZO_GenericDialog_Gamepad.lua:243: in function 'TryShowKeybinds'")
local plain = { callback = game(function() end), keybind = "UI_SHORTCUT_PRIMARY", name = 1234 }
KEYBIND_STRIP:AddKeybindButtonGroup({ plain })
if noTrust then
    KEYBIND_STRIP:AddKeybindButtonGroup({ dialogButton(function() end) })
    check(#lines == before, "without the trust check no button is judged")
else
    check(#lines == before, "a trusted button writes nothing")
    local goodPool = dialogButton(game(function() end))
    KEYBIND_STRIP:AddKeybindButtonGroup({ goodPool }); KEYBIND_STRIP:AddKeybindButtonGroup({ goodPool })
    check(#lines == before + 1 and lines[#lines] == "dialog buttons built trusted (first seen on dialog ITEM_TRANSFER_REMOVE_FROM_CRAFT_BAG_GAMEPAD)", "the first trusted dialog button is confirmed once")

    trace = traceFrom("/EsoUI/Libraries/ZO_Dialog/Gamepad/ZO_GenericDialog_Gamepad.lua:243: in function 'TryShowKeybinds'",
        "/EsoUI/Libraries/ZO_Dialog/Gamepad/ZO_GenericDialog_Gamepad.lua:347: in function 'OnDialogShown'",
        "/EsoUI/Libraries/Utility/ZO_Hook.lua:19: in function 'ZO_Dialogs_ShowDialog'",
        "percache:/AddOnsManaged/a981c79d-3b39-400d-94d1-e164bdd88393/TravelWheel/TravelWheelTravelActions.lua:226: in function 'GoUnstuck'")
    local badPool = dialogButton(function() end)
    before = #lines
    check(KEYBIND_STRIP:AddKeybindButtonGroup({ plain, badPool }) == true, "the strip call still returns")
    check(#lines == before + 1, "an untrusted button writes one line")
    local line = lines[#lines]
    check(line:find("UNTRUSTED button #2 keybind=DIALOG_PRIMARY name='Retrieve' scene=gamepad_inventory_root dialog=ITEM_TRANSFER_REMOVE_FROM_CRAFT_BAG_GAMEPAD (the button object every gamepad dialog shares)", 1, true) ~= nil, "it names the button: " .. line)
    check(line:find("addons on stack: TravelWheel | wrapped by a hook: ZO_Dialogs_ShowDialog | frames: ZO_GenericDialog_Gamepad.lua:243 'TryShowKeybinds'", 1, true) ~= nil, "and what was on the stack when it was built")
    KEYBIND_STRIP:AddKeybindButtonGroup({ plain, badPool }); KEYBIND_STRIP:AddKeybindButtonGroup({ plain, dialogButton(function() end) })
    check(#lines == before + 1 and ErrorCatcher.state.counters.untrustedButtons == 2, "the same button again, or another closure under the same label, is not written twice")
    KEYBIND_STRIP:AddKeybindButtonGroup("not a group"); KEYBIND_STRIP:AddKeybindButtonGroup({ "x", { callback = "y" } })
    check(#lines == before + 1 and not has("internal error"), "odd groups are passed over")
    local called = false
    KEYBIND_STRIP:AddKeybindButtonGroup({ { callback = function() end, keybind = "UI_SHORTCUT_SECONDARY", name = function() called = true; return "Withdraw" end } })
    check(not called and lines[#lines]:find("UNTRUSTED button #1 keybind=UI_SHORTCUT_SECONDARY name='(a function)' scene=gamepad_inventory_root | addons on stack", 1, true) ~= nil, "a screen button's name function is left uncalled: " .. lines[#lines])

    -- The 2026-11-24 console case: the game asks for the ready check through an add-on's hook, and builds its
    -- buttons frames later on a stack that holds no add-on. The button's line says what the asking went through.
    trace = traceFrom("/EsoUI/Libraries/Utility/ZO_Hook.lua:19: in function 'ZO_Dialogs_ShowDialog'",
        "/EsoUI/Libraries/ZO_Dialog/ZO_Dialog.lua:367: in function 'ZO_Dialogs_ShowGamepadDialog'",
        "/EsoUI/Ingame/PlayerToPlayer/PlayerToPlayer.lua:2187: in function 'ZO_PlayerToPlayer:OnUpdate'")
    ZO_Dialogs_ShowDialog("PTP_TIMED_RESPONSE_PROMPT", nil, nil, true)
    trace = traceFrom("/EsoUI/Libraries/ZO_Dialog/Gamepad/ZO_GenericDialog_Gamepad.lua:243: in function 'TryShowKeybinds'",
        "/EsoUI/Libraries/ZO_Scene/ZO_SceneFragmentTemplates.lua:59: in function '(anonymous)'")
    KEYBIND_STRIP:AddKeybindButtonGroup({ { callback = function() end, keybind = "DIALOG_PRIMARY", name = function() return "Ready" end, dialog = { name = "PTP_TIMED_RESPONSE_PROMPT" } } })
    line = lines[#lines]
    check(line:find("UNTRUSTED button #1 keybind=DIALOG_PRIMARY name='Ready' scene=gamepad_inventory_root dialog=PTP_TIMED_RESPONSE_PROMPT (the button object every gamepad dialog shares) | when its dialog was asked for: addons on stack: none | wrapped by a hook: ZO_Dialogs_ShowDialog (hook by LazyConfirm)" .. ALSO_BEFORE, 1, true) ~= nil, "a dialog's untrusted button names the hook its dialog was asked through: " .. line)
    check(line:find(" | when it was built: addons on stack: none | wrapped by a hook: none | frames: ZO_GenericDialog_Gamepad.lua:243 'TryShowKeybinds'", 1, true) ~= nil, "and the stack it was built on")
end

-- ------------------------------------------------------------------ the add-ons' time in a frame
-- Every frame the time the frame before took is read; the longest goes into the record, a long one is a line.
do
    local Frame = ErrorCatcher.FrameUtils
    local stats = ErrorCatcher.state.frame.stats
    local start = #lines
    -- the first reading is of the frame this add-on's load event came in: the add-ons loading, kept apart from the frames of play
    frame(410)
    check(#lines == start and stats.count == 0 and stats.high == 0 and record().frameLoad == 410 and record().frameHigh == nil, "the frame the add-ons loaded in is kept apart: no line, and not the longest frame")
    -- while the arrival lasts the pool is read every frame as well: a rise between two of the five-second readings is kept
    local poolBefore, highBefore = world.pool, record().high
    world.pool = highBefore + 0.4; frame(1)
    check(record().high == highBefore, "a pool reading a little above the record's highest leaves it")
    world.pool = 96.4; frame(1); world.pool = poolBefore; frame(1)
    check(record().high == 96.4 and record().highAge == ErrorCatcher.SessionActions.Age() and record().used ~= 96.4, "a rise and fall of the pool within one frame's reach is the record's highest, with when")
    record().high, record().highAge = highBefore, nil
    stats.count, stats.sum, stats.high = 0, 0, 0
    frame(10); frame(4)
    check(#lines == start and stats.count == 2 and stats.sum == 14 and stats.high == 10 and record().frameHigh == nil, "short frames are counted and write nothing")
    frame(180)
    check(#lines == start and record().frameHigh == 180 and record().frameHighAge == ErrorCatcher.SessionActions.Age() and record().frameBudget == 1000, "a new longest frame of 25 ms or more goes into the record")
    local asked = #saveRequests
    frame(420)
    check(#lines == start + 1 and lines[#lines]:find("add-ons took 420 of the 1000 ms of one frame, " .. ErrorCatcher.SessionActions.Age() .. " s after UI load | zone=Vvardenfell scene=gamepad_inventory_root; last on the trail: ", 1, true) == 1, "a frame that took a fifth of what the game allows is a line, with where and what was last done: " .. lines[#lines])
    frame(450); frame(300)
    check(#lines == start + 1 and record().frameHigh == 450, "one a little longer, and a shorter one, are not; the record follows")
    frame(600)
    check(#lines == start + 2 and lines[#lines]:find("add-ons took 600 of the 1000 ms of one frame", 1, true) == 1 and stats.slow == 5 and stats.count == 7, "half of what the game allows is a line whatever came before: " .. lines[#lines])
    frame(590)
    check(#lines == start + 3 and lines[#lines]:find("add-ons took 590 of the 1000 ms of one frame", 1, true) == 1 and stats.high == 600 and ErrorCatcher.state.frame.written == 600, "and whether or not it is the longest: " .. lines[#lines])
    -- the game's own notice, as it reaches the error event: with or without a trace
    start = #lines
    ErrorCatcher.ErrorActions.OnLuaError("CPU time budget of 1000 ms for add-ons reached this frame, no further add-on scripts will be executed until next frame.")
    check(#lines == start + 1 and lines[#lines]:find("THE ADD-ON TIME LIMIT WAS REACHED: the 1000 ms of one frame ran out and the game ran no more add-on code in it, ", 1, true) == 1
        and lines[#lines]:find("(time #1 this UI load); 395 ms used so far of the frame this line is written in; so far 2554 ms of add-on time over 8 frames, the longest frame 600 of 1000 ms (", 1, true) ~= nil, "the game's notice that the add-ons' time ran out is a line with the frames so far: " .. lines[#lines])
    check(record().frameLimit == 1 and record().trail[#record().trail]:find("ADD-ON TIME LIMIT REACHED", 1, true) ~= nil and record().frameSum == 2554 and record().frameCount == 8 and record().frameSlow == 6 and record().frameKeptAge == ErrorCatcher.SessionActions.Age(), "and it is in the record and on the trail")
    ErrorCatcher.ErrorActions.OnLuaError("CPU time budget of 1000 ms for add-ons reached this frame, no further add-on scripts will be executed until next frame.\nstack traceback:\nuser:/AddOns/LazyConfirm/LazyConfirm.lua:12: in function 'Work'")
    check(record().frameLimit == 2 and has("(time #2 this UI load)") and has("LazyConfirm.lua:12 'Work'"), "with a trace it is counted too, and the error's own line names what was running: " .. tostring(has("LazyConfirm.lua:12")))
    -- the console's add-on installer: whether it says anything while the player is in the world is what its lines are for
    start = #lines
    fire(EVENT_MOD_INSTALL_STATE_CHANGED, MOD_INSTALL_STATE_INSTALLING); fire(EVENT_MOD_INSTALL_STATE_CHANGED, 77)
    check(#lines == start + 2 and lines[start + 1]:find("the game's add-on installer says an add-on is now: installing, ", 1, true) == 1 and lines[start + 2]:find("is now: state 77, ", 1, true) ~= nil
        and record().trail[#record().trail]:find("add-on installer: state 77", 1, true) ~= nil, "a change of the game's add-on installer is a line and on the trail: " .. lines[start + 1])
    -- after a reload nobody asked for, the versions are worded across it: an update loaded by it, or none
    local sv, session = ErrorCatcher.state.savedVars, ErrorCatcher.state.session
    local arrival = session.arrival
    session.arrival = { continues = true, forced = true }
    sv.versions.RideAlong = 99; start = #lines
    ErrorCatcher.LoadActions.ReadVersions()
    check(#lines == start + 1 and lines[start + 1] == "add-on versions that differ across that reload: RideAlong 99 -> 100", "a version that differs across a reload nobody asked for is named, and no cause is claimed: " .. lines[start + 1])
    ErrorCatcher.LoadActions.ReadVersions()
    check(#lines == start + 2 and lines[#lines]:find("no add-on's version number differs across that reload, so no update was loaded by it", 1, true) == 1, "one with no version changed says so")
    session.arrival = { continues = true, forced = false }
    ErrorCatcher.LoadActions.ReadVersions()
    check(#lines == start + 2, "and a UI load that changed nothing and followed no forced reload writes nothing")
    session.arrival = arrival
    local Sess = ErrorCatcher.SessionUtils
    local kept = { wall = 1000, gameClock = 500, age = 6, frameHigh = 412.4, frameHighAge = 2, frameBudget = 1000, frameSum = 2140, frameCount = 310, frameSlow = 6, frameLimit = 1, frameKeptAge = 6, frameLoad = 890 }
    local worded = table.concat((Sess.Previous(kept, { wall = 1028, gameClock = 528 }, tostring)), " // ")
    check(worded:find("its frames: the frame the add-ons loaded in 890 of 1000 ms; the add-ons' longest frame 412 of 1000 ms (2 s in); 2140 ms of add-on time over 310 frames, 6 of them 50 ms or more (as of 6 s in); THE ADD-ON TIME LIMIT WAS REACHED 1 time //", 1, true) ~= nil, "the UI load after words the frames a record kept: " .. worded)
    kept.used, kept.capacity, kept.high, kept.highAge = 27.5, 100, 96.4, 5
    worded = table.concat((Sess.Previous(kept, { wall = 1028, gameClock = 528 }, tostring)), " // ")
    check(worded:find("add-on pool 27.5/100 MB (highest 96.4, 5 s in)", 1, true) ~= nil, "the record's highest pool reading is worded with when it was read")
    check(worded:find("it ended by a UI reload with no logout and no reload call seen: one the game forced, or one made where this add-on cannot see. 28 s lay between its last save and this UI load, where a reload asked from Lua takes 10 to 20 s: room for a UI load with the add-ons switched off in between", 1, true) ~= nil,
        "a reload nobody asked for that took longer than a reload does is said to have room for a UI load with the add-ons off: " .. worded)
    check(not table.concat((Sess.Previous(kept, { wall = 1012, gameClock = 512 }, tostring)), " // "):find("lay between", 1, true), "one that took as long as a reload does is not")
    kept.used, kept.capacity, kept.high, kept.highAge = nil, nil, nil, nil
    check(Frame.RecordLine({}) == nil and Frame.RecordLine({ frameHigh = 30 }) == "its frames: the add-ons' longest frame 30 ms (0 s in)", "a record without frames has no such line; one with only the longest says that")
    check(Sess.Arrival(kept, { wall = 1028, gameClock = 528 }).forced == true and Sess.Arrival({ wall = 1000, gameClock = 500, reloadWall = 999 }, { wall = 1010, gameClock = 510 }).forced == false
        and Sess.Arrival({ wall = 1000, gameClock = 500, logoutWall = 999 }, { wall = 1030, gameClock = 530 }).forced == false and Sess.Arrival(kept, { wall = 5000, gameClock = 40 }).forced == false,
        "a reload in the same run of the game with no logout and no reload call before it is a forced one; a reload asked for, a logout and a restart are not")
    check(Sess.InstallStateName(1, _G) == "installing" and Sess.InstallStateName(4, _G) == "update available" and Sess.InstallStateName(nil, _G) == "state nil", "the installer's states are worded")
    local diff = ErrorCatcher.LoadUtils.VersionDiff({ A = 1, B = 2, C = 3, E = "3", F = {}, G = "gone" }, { A = 1, B = 5, D = 0, E = 3, F = 12 })
    check(table.concat(diff, "; ") == "B 2 -> 5; C (gone); D (installed since, 0)", "the versions that differ, came and went; a kept value that is no number is passed over: " .. table.concat(diff, "; "))
    check(Frame.Between(nil, 30) == 30 and Frame.Between(100, 130) == 30 and Frame.Between(900, 20) == 20, "the time between two readings of the frame under way; a reading below the last is a new frame")
    check(Frame.IsLine(199, 1000, 0) == false and Frame.IsLine(200, 1000, 0) and Frame.IsLine(240, 1000, 200) == false and Frame.IsLine(250, 1000, 200) and Frame.IsLine(500, 1000, 480) and Frame.IsLine(300, nil, 0), "which frames are a line")
    check(Frame.ParseNotice("Low Add-On memory: 70 MB/100 MB.") == nil and Frame.ParseNotice(5) == nil and Frame.ParseNotice("CPU time budget of 1000 ms for add-ons reached this frame") == 1000, "only the game's time notice is taken for one")
end

-- ------------------------------------------------------------------ whose work a login is: the callbacks of add-ons
if not noTrust and not asShipped then   -- the callbacks are followed
    local calls = ErrorCatcher.state.who.calls
    local pool, used, linesBefore = world.pool, cpu.now, #lines
    local TSC = "percache:/AddOnsManaged/aaaa/TSCPriceFetcher2/Main.lua:5: in function 'Init'"
    trace = traceFrom(TSC)
    local got = {}
    EVENT_MANAGER:RegisterForEvent("TSCPriceFetcher2", EVENT_LOOT_RECEIVED, function(event, a, b)
        got[#got + 1] = tostring(event) .. a .. b; world.pool = world.pool + 3; cpu.now = cpu.now + 40; return "kept"
    end)
    local measured = handlers[EVENT_LOOT_RECEIVED].TSCPriceFetcher2
    check(measured("x", "y", "z") == "kept" and got[1] == "xyz", "an add-on's callback gets its arguments and gives back its results")
    local slot = calls.slots.TSCPriceFetcher2
    check(slot and slot.n == 1 and slot.net == 3 and slot.up == 3 and slot.ms == 40 and slot.big == 3 and slot.at == EVENT_LOOT_RECEIVED and calls.last == "TSCPriceFetcher2" and calls.active == nil,
        "and its call is counted to its add-on: the pool's rise, the time, the event")
    -- a library's work is the work of whoever asked for it
    trace = traceFrom("percache:/AddOnsManaged/cccc/LibAsync/LibAsync.lua:10: in function 'Run'", "percache:/AddOnsManaged/dddd/TSCDataHub/Hub.lua:3: in function 'Start'")
    EVENT_MANAGER:RegisterForUpdate("LibAsyncScheduler", 0, function() world.pool = world.pool + 1 end)
    updates.LibAsyncScheduler(); updates.LibAsyncScheduler()
    EVENT_MANAGER:UnregisterForUpdate("LibAsyncScheduler")
    local library = calls.slots["LibAsync<TSCDataHub"]
    check(library and library.n == 2 and library.net == 2 and library.at == "LibAsyncScheduler" and calls.names.LibAsyncScheduler == "LibAsync<TSCDataHub",
        "a library's update is kept under the library and the add-on that called it, looked up once by its name")
    -- zo_callLater makes a new name with every call: looked up each time, never kept
    trace = traceFrom("percache:/AddOnsManaged/e6c0/RideAlong/RideAlong.lua:9: in function 'Later'")
    EVENT_MANAGER:RegisterForUpdate("CallLaterFunction7", 0, function() world.pool = world.pool + 0.25 end)
    updates.CallLaterFunction7(); EVENT_MANAGER:UnregisterForUpdate("CallLaterFunction7")
    check(calls.slots.RideAlong and calls.slots.RideAlong.at == "zo_callLater" and calls.names.CallLaterFunction7 == nil, "a zo_callLater step is counted to the add-on that asked for it")
    -- the game's own callbacks and this add-on's own are registered as they are
    local own, games = function() end, game(function() end)
    EVENT_MANAGER:RegisterForEvent("ErrorCatcher_Own", EVENT_LOOT_RECEIVED, own)
    trace = traceFrom("/EsoUI/Ingame/Loot/Loot.lua:10: in function 'Initialize'")
    EVENT_MANAGER:RegisterForEvent("ZO_Loot", EVENT_LOOT_RECEIVED, games)
    check(handlers[EVENT_LOOT_RECEIVED].ErrorCatcher_Own == own and handlers[EVENT_LOOT_RECEIVED].ZO_Loot == games, "the game's own callbacks and this add-on's own are registered untouched")
    -- an event raised from inside an add-on's callback is the work of that callback
    trace = traceFrom("percache:/AddOnsManaged/ffff/Outer/Outer.lua:1: in function 'Init'")
    EVENT_MANAGER:RegisterForEvent("Outer", EVENT_EFFECT_CHANGED, function() world.pool = world.pool + 0.5; handlers[EVENT_LOOT_RECEIVED].TSCPriceFetcher2(1, "a", "b") end)
    handlers[EVENT_EFFECT_CHANGED].Outer(EVENT_EFFECT_CHANGED)
    check(calls.slots.Outer.net == 3.5 and slot.n == 1 and #got == 2, "a callback run inside another's is counted to the outer one")
    -- a callback that raises: the error reaches the game as before, and the reading is let go at the next frame
    EVENT_MANAGER:RegisterForEvent("Outer", EVENT_CHAT_MESSAGE_CHANNEL, function() error("an add-on's own fault") end)
    local ok, err = pcall(handlers[EVENT_CHAT_MESSAGE_CHANNEL].Outer)
    check(not ok and tostring(err):find("an add-on's own fault", 1, true) ~= nil and calls.active == "Outer", "an add-on's error is still its own error")
    ErrorCatcher.WhoActions.OnFrame()
    check(calls.active == nil, "and the reading it left under way is let go at the next frame")
    -- in a frame the add-ons have taken much of, no stack is looked up: the callback is registered as it is
    do
        local busy, cpuWas = function() end, cpu.now
        cpu.now = 600
        trace = traceFrom("percache:/AddOnsManaged/9999/BusyFrame/Busy.lua:1: in function 'Init'")
        EVENT_MANAGER:RegisterForEvent("BusyFrame", EVENT_LOOT_RECEIVED, busy)
        cpu.now = cpuWas
        check(handlers[EVENT_LOOT_RECEIVED].BusyFrame == busy and calls.missed == 1 and calls.names.BusyFrame == nil, "a registration in a frame with 600 ms of add-on time behind it is left alone, and counted")
        EVENT_MANAGER:UnregisterForEvent("BusyFrame", EVENT_LOOT_RECEIVED)
        calls.missed = 0
    end
    for _, pair in ipairs({ { "TSCPriceFetcher2", EVENT_LOOT_RECEIVED }, { "ErrorCatcher_Own", EVENT_LOOT_RECEIVED }, { "ZO_Loot", EVENT_LOOT_RECEIVED }, { "Outer", EVENT_EFFECT_CHANGED }, { "Outer", EVENT_CHAT_MESSAGE_CHANNEL } }) do
        EVENT_MANAGER:UnregisterForEvent(pair[1], pair[2])
    end
    world.pool, cpu.now = pool, used
    check(#lines == linesBefore, "no line is written while the login lasts")
end

-- ------------------------------------------------------------------ the scan
before = #lines
world.pool = 46; pass(8); forceDisabled = { "MapPins" }
fire(EVENT_PLAYER_ACTIVATED, true); check(#later == 7 and not handlers[EVENT_PLAYER_ACTIVATED].ErrorCatcher and not handlers[EVENT_ADD_ON_LOADED].ErrorCatcher, "the add-on list, what else the add-on manager says, the frames of the arrival, the scan and the count of controls are queued once per UI load, and load events are no longer followed")
-- memory: what each later add-on added, then the reading on entering the world
collectgarbage("restart")
check(lines[before + 1]:find("Lua heap by add-on loaded after this one, MB (gained between the load event before and its own): LazyConfirm +", 1, true) == 1 and not lines[before + 1]:find("RideAlong", 1, true), "the Lua heap's gain at each later add-on's load event names that add-on: " .. tostring(lines[before + 1]))
check(lines[before + 2]:find("by add-on loaded after this one: ", 1, true) == 1 and lines[before + 2]:find(" more under 1.0 MB each, ", 1, true) ~= nil, "small gains are counted, not named: " .. tostring(lines[before + 2]))
check(lines[before + 3]:find("over the 3 add-ons loaded after this one: Lua heap ", 1, true) == 1 and lines[before + 3]:find(" MB, add-on pool figure +4.0 MB", 1, true) ~= nil, "the heap and the pool figure over the same add-ons, side by side: " .. tostring(lines[before + 3]))
check(lines[before + 4]:find("memory (world entered): add-on pool 46.0/100 MB (-24.4 in 8 s; last minute 41.0 to 70.4), Lua heap ", 1, true) == 1, "entering the world is a reading: " .. tostring(lines[before + 4]))
-- the add-ons' time over the same load events: the files of the ones before, every file by its own load event, and each later add-on's share
check(lines[before + 5] == "add-on time while the add-ons loaded, of 1000 ms allowed a frame: 120 ms in the frame under way when this add-on's files ran, 340 at its load event, 395 at the last add-on's; the frame its load event came in took 410 in all", "the time used of the frame under way at this add-on's files, at its load event and at the last add-on's: " .. tostring(lines[before + 5]))
check(lines[before + 6] == "add-on time by add-on loaded after this one, ms (between the load event before and its own): LazyConfirm 40, LibConsoleLogger 12"
    and lines[before + 7] == "add-on time by add-on loaded after this one: 1 more under 5 ms each, 3 ms together" and #lines == before + 7, "and what each later add-on's load event added, the small ones counted: " .. tostring(lines[before + 6]))
check(record().activatedWall == world.wall and record().zone == "Vvardenfell" and record().used == 46 and record().high == 70.4, "the record follows: where, when, the pool and its highest reading")
runLater(); local steps = runUpdates()
check(ErrorCatcher.state.scan.done and not pendingUpdate() and steps >= 1, "the scan ran to its end and stopped its update")
check(has("the add-ons' frames, from this add-on's load event to " .. ErrorCatcher.SessionActions.Age() .. " s after UI load: 2554 ms of add-on time over 8 frames, the longest frame 600 of 1000 ms (") and count("the add-ons' frames, from") == 1, "the frames of the arrival are summed up once, ahead of the scan: " .. tostring(has("the add-ons' frames, from")))
check(has("the add-on pool over the same stretch, read every frame: highest 70.4 MB, ") ~= nil, "with the pool's highest reading over the same stretch: " .. tostring(has("the add-on pool over the same stretch")))
if not noTrust then
    -- The login is over: the shares are worded, memory first, and the event manager's own functions are back.
    local line = has("login work by add-on, from this add-on's load event to ")
    check(line ~= nil and line:find(" s after UI load: add-on pool +5.0 MB, +8.8 MB inside the callbacks of add-ons; outside them -3.8: Outer +3.5 (Lua heap ", 1, true) ~= nil
        and line:find("TSCPriceFetcher2 +3.0 (Lua heap ", 1, true) ~= nil and line:find(", 40 ms, 1 call, at EVENT_LOOT_RECEIVED)", 1, true) ~= nil
        and line:find("LibAsync<TSCDataHub +2.0 (Lua heap ", 1, true) ~= nil and line:find(", 2 calls, +1.0 in one at update LibAsyncScheduler)", 1, true) ~= nil
        and line:find("; 1 more +0.2 together", 1, true) ~= nil and line:find("; most add-on time: Outer 40 ms, TSCPriceFetcher2 40 ms", 1, true) ~= nil,
        "the login's work by add-on: " .. tostring(line))
    local calls = ErrorCatcher.state.who.calls
    if hookedAfter then
        check(EVENT_MANAGER.RegisterForEvent == othersRegisterForEvent and EVENT_MANAGER.RegisterForUpdate == stubRegisterForUpdate and not calls.measuring and not calls.watching,
            "the function another add-on hooked after this one is left as that add-on has it; the other is put back")
    else
        check(EVENT_MANAGER.RegisterForEvent == stubRegisterForEvent and EVENT_MANAGER.RegisterForUpdate == stubRegisterForUpdate and not calls.measuring and not calls.watching,
            "and the event manager's own functions are put back")
    end
    local after = function() end
    EVENT_MANAGER:RegisterForEvent("AfterTheLogin", EVENT_LOOT_RECEIVED, after)
    check(handlers[EVENT_LOOT_RECEIVED].AfterTheLogin == after, "a callback registered after the login is registered as it is")
    EVENT_MANAGER:UnregisterForEvent("AfterTheLogin", EVENT_LOOT_RECEIVED)
end
do
    local high = record().high
    world.pool = 99; frame(1); world.pool = 46
    check(record().high == high, "once the arrival is summed up the pool is left to the readings every five seconds")
    -- 2026-12-01, console: on one login of two the world was entered before the first frame after this add-on's
    -- load event had been read, and the line for the load said "took ? in all". The figure then gets a line of its own.
    local frames, start = ErrorCatcher.state.frame, #lines
    frames.loadWritten, frames.loadFrameRead, frames.loadFrame = false, false, nil
    ErrorCatcher.FrameActions.WriteLoad()
    check(lines[start + 1] == "add-on time while the add-ons loaded, of 1000 ms allowed a frame: 120 ms in the frame under way when this add-on's files ran, 340 at its load event, 395 at the last add-on's" and frames.loadFrameOwed == true,
        "a load whose frame was not read yet says nothing of it: " .. tostring(lines[start + 1]))
    local counted = frames.stats.count
    start = #lines; frame(203)
    check(#lines == start + 1 and lines[#lines] == "add-on time while the add-ons loaded: the frame this add-on's load event came in took 203 ms in all" and record().frameLoad == 203 and frames.stats.count == counted and frames.loadFrameOwed == false,
        "and the frame gets its line when it is read, still kept apart from the frames of play: " .. lines[#lines])
    frame(1); check(#lines == start + 1, "once")
end
-- the controls: never destroyed once built and held outside the add-on pool, so their number is counted
check(has("controls: 2691 under 42 top-level windows, counted over 6 frames; largest: ZO_WorldMapContainer 2501, VotansMiniMap 150"), "the first count of the UI's controls names the largest windows: " .. tostring(has("controls: ")))
check(record().controls == 2691 and record().controlsFirst == 2691 and updates[CONTROLS_UPDATE] ~= nil and count("controls: ") == 1, "the record keeps the count, and it is taken again every few minutes")
-- what the add-on manager says: who is enabled against the UI load before, the saved variables on disk, what the game disabled
check(has("add-ons enabled: 5 on Tester; the UI load before (on Other) had 4"), "the enabled add-ons are counted against the UI load before: " .. tostring(has("add-ons enabled")))
check(has("enabled now, not on the UI load before: LazyConfirm, RideAlong") and has("enabled on the UI load before, not now: MapPins"), "and the difference is named both ways")
check(table.concat(ErrorCatcher.state.savedVars.enabled.names, ",") == "AutoLoot,LibConsoleLogger,ErrorCatcher,LazyConfirm,RideAlong" and ErrorCatcher.state.savedVars.enabled.character == "Tester", "this UI load's set is kept for the next")
check(savedRun.first.enabled == 5 and not has("add-ons enabled, this one"), "the run's first UI load keeps how many add-ons were enabled, for the ones to come to say when theirs differs")
check(has("saved variables on disk: 13.06/100 MB, 0.50 of it left by add-ons no longer installed"), "the saved variables' room on disk")
check(has("largest saved variables, MB: RideAlong 7.25, AutoLoot 4.10, Disabled 1.50, ErrorCatcher 0.20"), "and the add-ons that take most of it, a disabled one too: " .. tostring(has("largest saved variables")))
check(has("add-ons the game force-disabled (1): MapPins") and has("the game holds a notice: add-ons ran out of their memory and were disabled") and not has("for lack of disk space"), "add-ons the game disabled, and the notice it holds")
check(has("; add-on pool 46.0 -> 46.0 MB over the scan, of which the scan's own steps grew the Lua heap by "), "the scan says what the pool did over it, and what its own steps allocated: " .. tostring(has("over the scan")))
if noTrust then
    check(has("scan: 0 untrusted game functions, 0 untrusted members of game tables, 2 hooks by 2 add-ons loaded after this one"), "without the trust check the scan still words the hooks")
else
    check(has("scan: 2 untrusted game functions, 2 untrusted members of game tables, 2 hooks by 2 add-ons loaded after this one"), "the totals: " .. tostring(lines[before + 1]))
    check(has("untrusted game functions: ZO_Alert, ZO_Dialogs_ShowDialog"), "the wrapped globals are listed")
    check(not has("SLASH_COMMANDS."), "add-on slash commands are not listed as wrapped game functions")
    -- when each was wrapped: followed from the names the last UI load's scan saved
    if wrappedBefore then
        check(has("wrapped before this add-on loaded: ZO_Alert, ZO_Dialogs_ShowDialog"), "untrusted at this add-on's load event: wrapped before it")
    else
        check(has("wrapped before this add-on loaded: ZO_Alert") and not has("wrapped before this add-on loaded: ZO_Alert, "), "untrusted at this add-on's load event: wrapped before it")
        check(has("wrapped by the time LazyConfirm had loaded (its files, or the load handler of LibConsoleLogger): ZO_Dialogs_ShowDialog"), "newly untrusted at an add-on's load event: wrapped by it")
    end
    check(has("wrapped after the add-ons loaded: KEYBIND_STRIP.TriggerCooldown"), "untrusted only at the scan: wrapped after the add-ons loaded")
    check(has("first seen untrusted on this scan, followed from the next UI load: RETICLE.UpdateInteractText"), "a name the last scan did not have is followed from the next UI load")
    check(not has("ZO_NoLongerThere"), "a followed name that is gone is passed over")
    local watch = ErrorCatcher.state.savedVars.watchNames
    check(table.concat(watch, ",") == "ZO_Alert,ZO_Dialogs_ShowDialog,KEYBIND_STRIP.TriggerCooldown,RETICLE.UpdateInteractText", "this scan's names are saved for the next UI load: " .. table.concat(watch, ","))
    check(has("untrusted members of game tables: KEYBIND_STRIP.TriggerCooldown, RETICLE.UpdateInteractText") and not has("SOME_ADDON") and not has("EVENT_MANAGER.") and not has("SCENE_MANAGER."), "the wrapped member and the one replaced on a singleton are listed; an add-on's own table is not")
end
-- the load order: written once on entering the world, with each add-on's number in the game's list
check(has("load order: this add-on's load event was #2 of 5 enabled add-ons; on the UI load before (Other) it was #3 of 4, and the add-ons after it differ, or their order does"), "where this add-on stood in the load, against the UI load before: " .. tostring(has("load order:")))
check(has("add-ons loaded before this one (1): AutoLoot #1") and count("add-ons loaded before this one (") == 1, "enabled add-ons not seen loading after this one loaded before it; a disabled one and one that failed to load are left out")
check(has("add-ons loaded after this one (3), in order: LibConsoleLogger #2, LazyConfirm #4, RideAlong #5") and count("add-ons loaded after this one (") == 1, "the add-ons loaded after it, in order, each with its number in the game's add-on list")
check(has("files before events check: of the 1 add-ons after this one that have a global of their own name, 1 had it already at this add-on's own load event: every add-on's files run before the first load event"), "an add-on loaded later whose global was there at this add-on's own load event: " .. tostring(has("files before events check")))
local order = ErrorCatcher.state.savedVars.loadOrder
check(order ~= savedOrder and order.position == 2 and order.total == 5 and table.concat(order.after, ",") == "LibConsoleLogger,LazyConfirm,RideAlong" and order.character == "Tester", "the load order is kept for the next UI load")
-- the next UI load with the same order: one line, the lists left to /ec order
local orderLines = #lines
ErrorCatcher.LoadActions.WriteOrder()
check(#lines == orderLines + 1 and lines[#lines] == "load order: this add-on's load event was #2 of 5 enabled add-ons; on the UI load before (Tester) it was #2 of 5, and the add-ons after it are the same in the same order (/ec order lists them)", "an unchanged load order is one line: " .. lines[#lines])
check(has("hooks by LazyConfirm: ZO_PreHook ZO_Dialogs_ShowDialog"), "a hook on a global names its add-on")
check(has("hooks by RideAlong: ZO_PostHook RETICLE.UpdateInteractText") and count("hooks by RideAlong") == 1, "a hook on a table names the table, once however often placed")

-- a hook placed later is written as it comes
before = #lines
trace = traceFrom("user:/AddOns/BetterCharacterOverview/BetterCharacterOverview.lua:7642: in function 'InstallHeaderTabInjection'")
ZO_TestHeaderRefresh = game(function() end)
ZO_PreHook("ZO_TestHeaderRefresh", function() end); ZO_PreHook("ZO_TestHeaderRefresh", function() end)
check(#lines == before + 1 and lines[#lines] == "hook by BetterCharacterOverview: ZO_PreHook ZO_TestHeaderRefresh", "a later hook is written at once, once")
ZO_TestHeaderRefresh = nil

-- the first scan on record is listed in full, and what it found is kept for the next to be compared with
local scanSaved = ErrorCatcher.state.savedVars
check(table.concat(scanSaved.scanHooks, "; ") == "LazyConfirm: ZO_PreHook ZO_Dialogs_ShowDialog; RideAlong: ZO_PostHook RETICLE.UpdateInteractText" and scanSaved.scanDigests == nil, "the hooks of this scan are kept for the next: " .. table.concat(scanSaved.scanHooks, "; "))
-- a scan with nothing changed since the last: one line; /ec scan lists it all again
before = #lines
ErrorCatcher.ScanActions.Start(false); runUpdates()
check(#lines == before + 1 and lines[#lines]:find("scan: ", 1, true) == 1 and lines[#lines]:find("; the same as the last scan (/ec scan lists everything)", 1, true) ~= nil, "an unchanged result is one line: " .. lines[#lines])
-- a scan that differs from the last, whichever character that was on: the difference, not the listing
scanSaved.scanHooks = { "Gone: ZO_PreHook ZO_Foo", "LazyConfirm: ZO_PreHook ZO_Dialogs_ShowDialog" }
if not noTrust then
    scanSaved.watchNames = { "ZO_Alert", "ZO_Dialogs_ShowDialog", "KEYBIND_STRIP.TriggerCooldown", "ZO_GoneSince", 5 }
    scanSaved.scanNew = { "ZO_Dialogs_ShowDialog" }   -- first seen untrusted on the scan before: this one says when it was wrapped
end
before = #lines
ErrorCatcher.ScanActions.Start(false); runUpdates()
check(lines[before + 1]:find("scan: ", 1, true) == 1 and lines[before + 1]:find("; it differs from the last scan as the lines after this one say (/ec scan lists everything)", 1, true) ~= nil, "a changed result says so: " .. lines[before + 1])
if noTrust then
    check(#lines == before + 3, "without the trust check only the hooks are compared")
else
    check(#lines == before + 6 and lines[before + 2] == "untrusted now, not on the last scan: RETICLE.UpdateInteractText" and lines[before + 3] == "untrusted on the last scan, not now: ZO_GoneSince", "the names that came and went: " .. lines[before + 2] .. " // " .. lines[before + 3])
    check(lines[before + 4] == (wrappedBefore and "wrapped before this add-on loaded: ZO_Dialogs_ShowDialog" or "wrapped by the time LazyConfirm had loaded (its files, or the load handler of LibConsoleLogger): ZO_Dialogs_ShowDialog"), "a name first seen on the scan before gets its moment of wrapping, alone: " .. lines[before + 4])
    check(table.concat(scanSaved.scanNew, ",") == "RETICLE.UpdateInteractText" and table.concat(scanSaved.watchNames, ",") == "ZO_Alert,ZO_Dialogs_ShowDialog,KEYBIND_STRIP.TriggerCooldown,RETICLE.UpdateInteractText", "this scan's new names wait for their moment on the next UI load")
end
check(lines[#lines - 1] == "hooks placed now, not on the last scan: RideAlong: ZO_PostHook RETICLE.UpdateInteractText" and lines[#lines] == "hooks placed on the last scan, not now: Gone: ZO_PreHook ZO_Foo", "the hooks that came and went: " .. lines[#lines - 1] .. " // " .. lines[#lines])
check(count("hooks by LazyConfirm") == 1 and #scanSaved.scanHooks == 2 and scanSaved.scanHooks[2] == "RideAlong: ZO_PostHook RETICLE.UpdateInteractText", "the listing itself is not written again, and this scan's hooks are the ones kept")

before = #lines
SLASH_COMMANDS["/ec"]("scan"); runUpdates()
check(has("scan started") and count("hooks by LazyConfirm") == 2, "/ec scan lists everything again")
check(ErrorCatcher.ScanActions.Start(false) and not ErrorCatcher.ScanActions.Start(false), "a scan that is running is not started twice"); runUpdates()

before = #lines
SLASH_COMMANDS["/ec"](""); SLASH_COMMANDS["/errorcatcher"]("export"); SLASH_COMMANDS["/ec"]("what")
check(lines[before + 1]:find("v" .. ErrorCatcher.version .. ": trust check " .. (noTrust and "unavailable" or "on") .. "; this UI load: 3 errors with a trace, " .. (noTrust and 2 or 3) .. " dialogs, 5 hooks by add-ons", 1, true) ~= nil, "/ec status: " .. lines[before + 1])
check(lines[before + 2] == "export started" and lines[before + 3]:find("/ec status", 1, true) ~= nil, "/ec export and the usage line")
check(not has("internal error") and not has("scan stopped"), "no internal error anywhere")

-- ------------------------------------------------------------------ memory as the UI lives
-- a reading every few seconds; a line on a new high, on many more pins, and after a minute well below the high
local function memoryLines() return count("memory (") end
before = #lines
local written = memoryLines()
for _ = 1, 3 do world.pool = world.pool + 0.5; pass(5); tick() end
check(#lines == before and record().used == 47.5, "readings below the last high written are kept in the record and write nothing")
world.pool = 72.5; pass(5); tick()
check(#lines == before + 1 and lines[#lines]:find("memory (new high): add-on pool 72.5/100 MB (+26.5 in 20 s; last minute 41.0 to 72.5)", 1, true) == 1, "2 MB above the last high written is a line: " .. lines[#lines])
world.pool = 73.9; pass(5); tick(); world.pool = 60; pass(5); tick()
check(#lines == before + 1, "a smaller rise and a fall are not")
world.pinsActive, world.pinsBuilt = 400, 520; pass(5); tick()
check(#lines == before + 2 and lines[#lines]:find("memory (map pins): add-on pool 60.0/100 MB", 1, true) == 1 and lines[#lines]:find("map pins 400 in use / 520 built", 1, true) ~= nil, "500 more map pin controls built is a line: " .. lines[#lines])
for _ = 1, 12 do pass(5); tick() end
check(#lines == before + 3 and lines[#lines]:find("memory (dropped): add-on pool 60.0/100 MB (+0.0 in 50 s)", 1, true) == 1, "a whole minute 10 MB below the last high is a line: " .. lines[#lines])
world.pool = 62.1; pass(5); tick()
check(#lines == before + 4 and lines[#lines]:find("memory (new high): add-on pool 62.1/100 MB", 1, true) == 1, "and growth is counted anew from there: " .. lines[#lines])
world.zone = "Grahtwood^N"; world.subzone = "Elden Root^N"; pass(30)
frame(30); frame(31)
fire(EVENT_PLAYER_DEACTIVATED); local leftAt = world.wall
check(record().frameCount == ErrorCatcher.state.frame.stats.count and record().frameSum == ErrorCatcher.state.frame.stats.sum and record().frameCount >= 9, "leaving a zone puts the frames so far into the record, for a UI load that ends there")
pass(12); fire(EVENT_PLAYER_ACTIVATED, false)
check(#lines == before + 5 and lines[#lines]:find("memory (zone change): add-on pool 62.1/100 MB", 1, true) == 1 and lines[#lines]:find("zone=Elden Root scene=", 1, true) ~= nil, "a zone change is a reading, with the subzone where there is one: " .. lines[#lines])
check(record().deactivatedWall == leftAt and record().activatedWall == world.wall and record().zone == "Elden Root", "the record says when a zone was left and the next entered")
check(memoryLines() == written + 5, "five memory lines over that stretch")
-- 2026-11-30, console: 22 quiet minutes in a house wrote no memory line, so no save was asked for and the crash
-- that ended them left nothing. The save is asked for once a minute whatever the memory does.
local asked = #saveRequests
for _ = 1, 24 do pass(5); tick() end
check(memoryLines() == written + 5 and #saveRequests == asked + 4, "two quiet minutes: no memory line, and the save asked for twice (asked " .. (#saveRequests - asked) / 2 .. " times)")
check(record().asks == #saveRequests / 2 and record().askWall ~= nil and world.wall - record().askWall < 60, "the record counts the requests and keeps when the last was made")
-- a moment worth saving at once (an arrival, a merchant opening) asks again after ten seconds, not sixty
pass(61); ErrorCatcher.SessionActions.RequestSave(); asked = #saveRequests
pass(5); ErrorCatcher.SessionActions.RequestSave(true)
check(#saveRequests == asked, "an urgent request within ten seconds of the last is not made")
pass(5); ErrorCatcher.SessionActions.RequestSave(true); ErrorCatcher.SessionActions.RequestSave(); ErrorCatcher.SessionActions.RequestSave(true)
check(#saveRequests == asked + 2, "after ten seconds it is, once")
check(record().heapHigh ~= nil and record().heapHigh >= record().heap, "the record keeps the Lua heap's highest reading")

-- ------------------------------------------------------------------ how a UI load ends
fire(EVENT_LOGOUT_DEFERRED, 10000, false)
check(record().logoutWall == world.wall and record().logoutQuit == false, "a logout asked for is in the record")
pass(60); tick()
check(record().logoutWall == nil, "one still here a minute later was called off")
Logout(); check(logouts == 1 and record().logoutWall == world.wall, "the game's Logout call is followed, and still runs")
fire(EVENT_LOGOUT_DISALLOWED, false); check(record().logoutWall == nil, "a logout the game disallows is taken back")
ReloadUI("ingame"); check(reloads == 1 and record().reloadWall == world.wall, "a reload asked from Lua is in the record")
record().reloadWall = nil

-- ------------------------------------------------------------------ the trail
-- The last things done, kept in the record: after a crash they say what led up to the last save.
local function trail() return record().trail end
local function lastTrail() return trail()[#trail()] end
local function scene(name) return { GetName = function() return name end } end
local function shown(name) return SCENE_MANAGER:OnSceneStateChange(scene(name), "showing", SCENE_SHOWN) end
check(type(trail()) == "table" and lastTrail():find(" s arrived in Elden Root", 1, true) ~= nil and trail()[#trail() - 1]:find(" s left Elden Root", 1, true) ~= nil, "leaving a zone and arriving in the next are on the trail: " .. tostring(lastTrail()))
before = #lines
pass(7)
check(shown("gamepad_store") == "changed" and lastTrail() == record().age .. " s scene gamepad_store" and record().wall == world.wall, "a scene shown is on the trail with its time, and the record is marked changed: " .. lastTrail())
local length = #trail()
SCENE_MANAGER:OnSceneStateChange(scene("gamepad_store"), SCENE_SHOWN, "hiding"); shown("gamepad_store")
check(#trail() == length, "a scene hiding is not, nor the same scene twice running")
shown("hud"); shown("hudui"); shown("hud")
check(#trail() == length + 1 and lastTrail():find(" s scene hud", 1, true) ~= nil and not lastTrail():find("hudui", 1, true), "the HUD's two scenes read as one")
world.interact = "Nuzhimeh^F"
fire(EVENT_CHATTER_BEGIN, 3); fire(EVENT_OPEN_BANK, 2); fire(EVENT_CLOSE_BANK); fire(EVENT_CRAFTING_STATION_INTERACT, 4, false, 0); fire(EVENT_OPEN_TRADING_HOUSE)
check(table.concat(trail(), "|", #trail() - 4):gsub("%d+ s ", "") == "talking to Nuzhimeh|bank opened|bank closed|crafting station opened (skill 4)|guild trader opened", "talks, banks, stations and traders are on the trail: " .. table.concat(trail(), "|", #trail() - 4))
trace = traceFrom("/EsoUI/Ingame/MainMenu/Gamepad/ZO_MainMenu_Gamepad.lua:616: in function 'activatedCallback'")
ZO_Dialogs_ShowDialog("GAMEPAD_LOG_OUT", nil, nil, true)
check(lastTrail():find(" s dialog GAMEPAD_LOG_OUT", 1, true) ~= nil, "so is a dialog asked for")
trace = traceFrom("percache:/AddOnsManaged/a981c79d-3b39-400d-94d1-e164bdd88393/TravelWheel/TravelWheelTravelActions.lua:140: in function 'Go'")
check(FastTravelToNode(214) == "FastTravelToNode" and lastTrail():find(" s FastTravelToNode(214) by TravelWheel", 1, true) ~= nil, "a travel call names its number and the add-on that made it, and still runs: " .. lastTrail())
trace = traceFrom("/EsoUI/Ingame/Map/WorldMap.lua:900: in function 'callback'")
JumpToFriend("@somebody"); TravelToKeep(7)
check(lastTrail():find(" s JumpToFriend by the game", 1, true) ~= nil and table.concat(travels, ",") == "FastTravelToNode:214,JumpToFriend:@somebody,TravelToKeep:7", "the game's own call says so and names nobody; a protected call is not followed")
for index = 1, 20 do ErrorCatcher.SessionActions.Note("step " .. index) end
check(#trail() == 12 and trail()[1]:find(" s step 9", 1, true) ~= nil and lastTrail():find(" s step 20", 1, true) ~= nil, "the trail keeps the last twelve")
ErrorCatcher.SessionActions.Note(string.rep("x", 300))
check(#lastTrail() < 110 and lastTrail():sub(-3) == "...", "a long entry is cut short")
check(#lines == before + 1 and lines[#lines]:find("dialog GAMEPAD_LOG_OUT (gamepad)", 1, true) == 1, "the trail writes no line of its own: the one line since is the dialog's")

-- ------------------------------------------------------------------ merchants
-- 2026-11-30, console: two crashes of the game around a merchant in one evening, and several add-ons sell or
-- repair the moment one opens. A visit says who the merchant was and which add-on made which call.
local Store = ErrorCatcher.StoreUtils
local MSAL = "percache:/AddOnsManaged/1156c297-4c51-44e7-8267-9f934307f36e/MuchSmarterAutoLoot/AutoLootPlus.lua:780: in function 'OnOpenStore'"
local AUTO_INTERACT = "percache:/AddOnsManaged/ddf1a1e2-b627-4cb5-a40a-a3ece40c609c/AutoInteract/AutoInteract.lua:493: in function 'OnOpenStore_AutoSellJunk'"
local GAME_STORE = "/EsoUI/Ingame/StoreWindow/Gamepad/StoreWindowRepair_Gamepad.lua:60: in function 'callback'"
trace = traceFrom(AUTO_INTERACT); SellInventoryItem(1, 5, 1)
check(#storeCalls == 1 and not has("store opened"), "a sell call with no merchant open still runs and is no part of any visit")
world.interact, world.interaction, world.assistant, world.junk = "Nuzhimeh the Merchant^F", INTERACTION_VENDOR, true, true
pass(11); before = #lines; asked = #saveRequests; later = {}
fire(EVENT_OPEN_STORE)
check(#lines == before + 1 and lines[#lines]:find("store opened: Nuzhimeh the Merchant (vendor, your own assistant); junk in the bag: yes; bag 143/210 slots; 45 items for sale, 3 to buy back; add-on pool 62.1 MB, Lua heap ", 1, true) == 1, "a merchant opening is a line: who, and what there is to sell: " .. lines[#lines])
check(lines[#lines]:find(" MB | " .. record().age .. " s after UI load, zone=Elden Root", 1, true) ~= nil and lastTrail():find(" s store opened (Nuzhimeh the Merchant)", 1, true) ~= nil, "with the time and the place, and an entry on the trail")
check(#saveRequests == asked + 2 and #later == 1, "the save is asked for at once, and the first moments are read a step later")
trace = traceFrom(MSAL); SellAllJunk()
trace = traceFrom(AUTO_INTERACT); SellInventoryItem(1, 5, 1); SellInventoryItem(1, 6, 2)
trace = traceFrom(GAME_STORE); RepairAll()
for _ = 1, 3 do fire(EVENT_SELL_RECEIPT, "Junk", 1, 5) end
fire(EVENT_OPEN_STORE)
check(#lines == before + 1 and #storeCalls == 5, "the calls still run and write nothing as they come; a second opening event of one visit is passed over")
runLater()
check(#lines == before + 2 and lines[#lines] == "store, first 1.5 s: SellAllJunk x1 by MuchSmarterAutoLoot, SellInventoryItem x2 by AutoInteract, RepairAll x1 by the game; sell receipts 3 | SOLD BY MORE THAN ONE ADD-ON: MuchSmarterAutoLoot, AutoInteract", "the first moments of a visit name each call's add-on, and two add-ons selling at once: " .. lines[#lines])
world.pool = 63; pass(12); fire(EVENT_BUY_RECEIPT)
fire(EVENT_CLOSE_STORE); fire(EVENT_CLOSE_STORE)
check(#lines == before + 3 and lines[#lines]:find("store closed after 12 s: SellAllJunk x1 by MuchSmarterAutoLoot, SellInventoryItem x2 by AutoInteract, RepairAll x1 by the game; sell receipts 3, buy receipts 1; add-on pool 62.1 -> 63.0 MB, Lua heap ", 1, true) == 1 and lines[#lines]:find(" MB | SOLD BY MORE THAN ONE ADD-ON: MuchSmarterAutoLoot, AutoInteract", 1, true) ~= nil, "leaving is a line with the whole visit: " .. lines[#lines])
check(lastTrail():find(" s store closed", 1, true) ~= nil and ErrorCatcher.state.store.visit == nil, "and an entry on the trail")
world.pool = 62.1
-- a quiet visit, a fence, and the cap
world.interact, world.interaction, world.assistant, world.junk = "Fence^M", 77, false, false
before = #lines; later = {}
fire(EVENT_OPEN_FENCE, true, true); runLater(); fire(EVENT_CLOSE_STORE)
check(#lines == before + 2 and lines[before + 1]:find("fence opened: Fence (interaction 77); junk in the bag: no; ", 1, true) == 1 and lines[#lines]:find("fence closed after 0 s: no sell, buy or repair call; sell receipts 0, buy receipts 0; ", 1, true) == 1, "a visit where nothing was called says so, and a fence is named one: " .. lines[#lines])
-- a call that came through a library or another add-on's wrapper names the whole chain, innermost first
local LIBRARY = "percache:/AddOnsManaged/33333333-3333-3333-3333-333333333333/LibSeller/LibSeller.lua:12: in function 'Sell'"
before = #lines; later = {}
fire(EVENT_OPEN_STORE)
trace = traceFrom(LIBRARY, AUTO_INTERACT); SellInventoryItem(1, 7, 1)
trace = traceFrom(MSAL); for _ = 1, 64 do SellInventoryItem(1, 8, 1) end
fire(EVENT_CLOSE_STORE); runLater()
check(#lines == before + 2 and lines[#lines]:find(": SellInventoryItem x1 by LibSeller < AutoInteract, SellInventoryItem x59 by MuchSmarterAutoLoot, SellInventoryItem x5 by (caller not read); ", 1, true) ~= nil, "the caller is the chain of add-ons on the stack; past sixty calls of a visit it is no longer read: " .. lines[#lines])
check(not lines[#lines]:find("SOLD BY MORE THAN ONE", 1, true) or lines[#lines]:find("SOLD BY MORE THAN ONE ADD-ON: LibSeller < AutoInteract, MuchSmarterAutoLoot", 1, true) ~= nil, "a call not read is no seller of its own")
check(count("store, first 1.5 s") == 1, "the first moments of a visit already left are not written")
-- a visit whose closing event never came ends when the next merchant opens
before = #lines; later = {}
fire(EVENT_OPEN_STORE); pass(30); world.interact = "Tel Var Merchant^M"; fire(EVENT_OPEN_STORE)
check(#lines == before + 3 and lines[before + 2]:find("store closed after 30 s (no closing event came before the next merchant opened): no sell, buy or repair call; ", 1, true) == 1 and lines[#lines]:find("store opened: Tel Var Merchant (", 1, true) == 1, "a visit left open is closed out by the next: " .. lines[before + 2])
fire(EVENT_CLOSE_STORE)
for _ = 1, 45 do fire(EVENT_OPEN_STORE); fire(EVENT_CLOSE_STORE) end
later = {}
check(count("store opened: ") + count("fence opened: ") == 40 and count("store closed after ") + count("fence closed after ") == 40, "forty visits are written per UI load, the rest only go on the trail")
check(Store.Words({}) == "no sell, buy or repair call" and #Store.Sellers({ { name = "SellAllJunk", caller = "A", count = 2 }, { name = "RepairAll", caller = "B", count = 1 }, { name = "SellInventoryItem", caller = "the game", count = 1 } }) == 1, "selling by one add-on, a repair by another and the game's own sale are no two sellers")
local tally = {}
Store.Add(tally, "SellAllJunk", "A"); Store.Add(tally, "SellAllJunk", "A"); Store.Add(tally, "SellAllJunk", "B")
check(Store.Words(tally) == "SellAllJunk x2 by A, SellAllJunk x1 by B" and table.concat(Store.Sellers(tally), ",") == "A,B", "calls are counted by call and caller, in the order first made")

-- ------------------------------------------------------------------ controls
-- a later count is a line only when a thousand more were built, and names the windows that grew
for _ = 1, 1200 do miniMap.children[#miniMap.children + 1] = node("", {}) end
topLevels[#topLevels + 1] = node("LeakyAddonWindow", leaves(299))
before = #lines
updates[CONTROLS_UPDATE](); updates[CONTROLS_UPDATE](); runUpdates()
check(#lines == before + 1 and lines[#lines]:find("controls: 4191 under 43 top-level windows (+1500 in ", 1, true) == 1 and lines[#lines]:find("); grew most: VotansMiniMap +1200 (now 1350), LeakyAddonWindow +300 (now 300)", 1, true) ~= nil, "a thousand more controls is a line that names the windows that grew: " .. lines[#lines])
for _ = 1, 200 do miniMap.children[#miniMap.children + 1] = node("", {}) end
census()
check(#lines == before + 1 and record().controls == 4391 and record().controlsFirst == 2691, "a smaller growth is kept in the record and writes nothing")
GuiRoot.GetChild = function() error("no such child") end
census(); census()
check(count("controls: the count stopped: ") == 1 and not pendingUpdate() and record().controls == 4391 and ErrorCatcher.state.controls.stack == nil, "a count the game refuses stops, says so once, holds nothing and leaves the record as it was")
GuiRoot.GetChild = function(self, index) return self.children[index] end
before = #lines
GuiRoot.GetNumChildren = function() return #topLevels + 1 end   -- one slot the game gives no window for
SLASH_COMMANDS["/ec"]("controls"); SLASH_COMMANDS["/ec"]("controls"); runUpdates()
check(count("a count is already running") == 1 and ErrorCatcher.state.controls.stack == nil and ErrorCatcher.state.controls.root == nil, "a count under way is not started twice, and holds no control once it ends")
check(has("count started") and lines[#lines]:find("controls: 4391 under 44 top-level windows", 1, true) == 1 and lines[#lines]:find("largest: ZO_WorldMapContainer 2501, VotansMiniMap 1550, LeakyAddonWindow 300", 1, true) ~= nil, "/ec controls counts now and lists the largest: " .. lines[#lines])

-- ------------------------------------------------------------------ saving
before = #lines
pass(61); ErrorCatcher.SessionActions.RequestSave(); pass(3)
fire(EVENT_SAVE_DATA_START); fire(EVENT_SAVE_DATA_COMPLETE)
check(#lines == before and record().savesStarted == 1 and record().savesCompleted == 1, "the console's save data writes are counted in the record, without a line")
check(record().writeWall == world.wall and record().wall == world.wall and record().savesAfterAsk == 1, "a write that begins within 15 s of a priority save request is counted as one, and the record says when it began")
pass(30)
fire(EVENT_SAVE_DATA_START); pass(6); fire(EVENT_SAVE_DATA_COMPLETE)
check(record().savesAfterAsk == 1 and record().writeWall == world.wall - 6, "one that begins later is not")
check(#lines == before + 1 and lines[#lines]:find("save data: a write took 6.0 s", 1, true) == 1, "a slow write is a line: " .. lines[#lines])
fire(EVENT_SAVE_DATA_START); pass(2)
fire(EVENT_SLD_SAVE_LOAD_ERROR, SLD_ERROR_FILE_CORRUPT)
check(lines[before + 2]:find("SAVE/LOAD ERROR from the game: SLD_ERROR_FILE_CORRUPT, ", 1, true) == 1 and lines[before + 2]:find("save data writes this UI load: 3 started / 2 completed, one under way for 2.0 s", 1, true) ~= nil, "a save error names its kind and the writes so far: " .. lines[before + 2])
check(#lines == before + 4 and lines[before + 3]:find("memory (save/load error): ", 1, true) == 1 and lines[#lines]:find("at the save/load error: saved variables on disk: 13.06/100 MB", 1, true) == 1, "with a memory reading and the room on disk")
fire(EVENT_SAVE_DATA_COMPLETE)
fire(EVENT_CONSOLE_ADD_ONS_MEMORY_LIMIT_REACHED)
check(has("the game says add-ons ran out of their memory: it disables them now") and lines[#lines]:find("memory (add-on memory limit reached): ", 1, true) == 1, "the game's memory limit event is a line and a reading")
check(record().trail[#record().trail]:find("ADD-ON MEMORY LIMIT REACHED", 1, true) ~= nil, "and on the trail, for the UI load after to word")
fire(EVENT_CONSOLE_ADD_ONS_SAVED_VARIABLES_LIMIT_REACHED)
check(has("the game says saved variables failed to save for lack of disk space, ") and lines[#lines]:find("at that notice: saved variables on disk: 13.06/100 MB", 1, true) == 1, "so is its saved variables limit")
fire(EVENT_ADDONS_DISABLED_STATE_CHANGED, true); fire(EVENT_ADDONS_DISABLED_STATE_CHANGED, true)
check(count("the game changed whether add-ons are disabled: force-disabled=true") == 1, "the game disabling add-ons is a line, once")
check(record().trail[#record().trail]:find("add-ons force-disabled=true", 1, true) ~= nil, "and on the trail")
before = #lines
forceDisabled = { "MapPins", "AutoLoot" }; fire(EVENT_FORCE_DISABLED_ADDONS_UPDATED); fire(EVENT_FORCE_DISABLED_ADDONS_UPDATED)
check(#lines == before + 1 and lines[#lines] == "add-ons the game force-disabled (2): AutoLoot, MapPins", "a change in what the game force-disabled is a line: " .. lines[#lines])

-- priority saves: stopped and started by hand; a call the game does not have is made once
before = #saveRequests
SLASH_COMMANDS["/ec"]("save off"); pass(120); ErrorCatcher.SessionActions.RequestSave()
check(#saveRequests == before and ErrorCatcher.state.savedVars.prioritySave == false and has("priority saves off"), "/ec save off stops the priority saves")
SLASH_COMMANDS["/ec"]("save on")
check(#saveRequests == before + 2 and has("priority saves on"), "/ec save on asks again at once")
saveCallWorks = false; pass(120); ErrorCatcher.SessionActions.RequestSave(); pass(120); ErrorCatcher.SessionActions.RequestSave()
check(#saveRequests == before + 2 and count("priority save: the game has no such call here") == 1 and ErrorCatcher.state.savedVars.prioritySaveTrying == nil, "a call the game does not have is tried once")
saveCallWorks = true
before = #lines
SLASH_COMMANDS["/ec"]("mem")
check(#lines == before + 5 and lines[before + 1]:find("memory (/ec mem): add-on pool 62.1/100 MB", 1, true) == 1 and lines[before + 2]:find("the add-ons' frames this UI load: ", 1, true) == 1 and lines[before + 2]:find("the limit was reached 2 times", 1, true) ~= nil
    and lines[before + 5] == "save data writes this UI load: 3 started / 3 completed; priority saves on", "/ec mem: " .. lines[before + 1] .. " // " .. lines[before + 2] .. " // " .. lines[before + 5])
SLASH_COMMANDS["/ec"]("save"); check(lines[#lines]:find("/ec status | mem", 1, true) == 1, "/ec save without on or off prints the usage")
before = #lines
SLASH_COMMANDS["/ec"]("crashes")
check(#lines == before + 3 and lines[before + 1]:find("crashes on record: 5 (the last 2 kept", 1, true) == 1, "/ec crashes sums them up: " .. lines[before + 1])
check(lines[before + 2] == "#5 wall+-4000: Other, last saved by the loading screen leaving Grahtwood, 15 min into its UI load; the game started again within 100 s; add-on pool 88.2 MB, Lua heap 250.1 MB; before it: 900 s left Grahtwood < 895 s FastTravelToNode(214) by TravelWheel < 890 s scene hud < 880 s scene gamepad_store", "then lists them, the newest first: " .. lines[before + 2])
check(lines[before + 3] == "#4 wall+-100000: Other, last saved 300 s into Deshaan, 51 min into its UI load; the game started again within 2 min; add-on pool 77.1 MB, Lua heap 145.1 MB; before it: 3050 s scene hud", "each with the end of its trail: " .. lines[before + 3])
before = #lines
SLASH_COMMANDS["/ec"]("order")
check(#lines == before + 4 and lines[before + 1]:find("load order: this add-on's load event was #2 of 5 enabled add-ons; on the UI load before (Tester) it was #2 of 5, and the add-ons after it are the same in the same order", 1, true) == 1 and lines[before + 3]:find("add-ons loaded after this one (3), in order: ", 1, true) == 1, "/ec order lists the load order in full: " .. lines[before + 1])

-- ------------------------------------------------------------------ where the pool changed
-- 2026-12-01, console: the pool climbed from 54 to 73 MB over 26 minutes of one activity, 10 MB of it in the
-- three and a half minutes around the inventory, the settings, the mail and the map. One figure for every
-- add-on names nobody; the scenes and the events of each stretch narrow it down.
do
    local Ledger = ErrorCatcher.LedgerUtils
    local ARRIVAL = "(loading and arrival)"
    local sceneNow = "hud"
    SCENE_MANAGER.GetCurrentSceneName = game(function() return sceneNow end)
    local function state(name, newState) return SCENE_MANAGER:OnSceneStateChange(scene(name), "before", newState) end
    local function stretch() for index = #lines, 1, -1 do if lines[index]:find("pool change: ", 1, true) == 1 then return lines[index] end end return "" end
    local places = ledger.places
    ledger.started = true   -- held off since the load, where it began with the pool at 41
    -- a zone is left: the stretch so far is counted, and what follows until the arrival is over is the arrival's
    world.pool = 50; pass(10); fire(EVENT_PLAYER_DEACTIVATED)
    check(places[ARRIVAL].mb == 9 and places[ARRIVAL].n == 2 and ledger.arriving and ledger.spanPool == 50, "leaving a zone counts the stretch so far and begins an arrival; every loading screen is a visit, two in a row too")
    world.pool = 53; pass(15); fire(EVENT_PLAYER_ACTIVATED, false)
    state("gamepad_store", SCENE_SHOWING); state("gamepad_store", SCENE_SHOWN)
    for _ = 1, 3 do pass(5); tick() end
    check(ledger.arriving and ledger.place == ARRIVAL and places.gamepad_store == nil and ledger.mark.pool == nil, "for twenty seconds after the world is entered the arrival lasts, whatever scene shows")
    world.pool = 56; pass(5); tick()
    check(not ledger.arriving and ledger.place == "hud" and places[ARRIVAL].mb == 15 and places.hud.n == 1 and ledger.mark.pool == 56 and count("pool change") == 0,
        "then it ends: what came since the zone was left is the arrival's, the scene now begins, and the lines count from here")
    -- the scene under way begins to leave: from there the pool is the next scene's, its building included
    for _ = 1, 3 do fire(EVENT_LOOT_RECEIVED, "Tester", "Columbine", 1) end
    for _ = 1, 5 do fire(EVENT_INVENTORY_SINGLE_SLOT_UPDATE, 1, 7) end
    fire(EVENT_EFFECT_CHANGED, 1, 2, "Major Expedition", "player")
    pass(30); world.pool = 56.2; state("gamepad_inventory_root", SCENE_HIDING)
    check(ledger.place == "hud" and places.hud.s == 0, "a scene that is not the one under way leaving changes nothing")
    state("hud", SCENE_HIDING)
    pass(3); world.pool = 56.9; state("hud", SCENE_HIDING); world.pool = 56.2; pass(-3)
    check(ledger.place == nil and math.abs(places.hud.mb - 0.2) < 1e-9 and places.hud.s == 30 and ledger.spanPool == 56.2, "the scene under way beginning to leave ends its stretch, once")
    state("hud", SCENE_HIDDEN); state("gamepad_inventory_root", SCENE_SHOWING)
    world.pool = 58.4; state("gamepad_inventory_root", SCENE_SHOWN)
    check(ledger.place == "gamepad_inventory_root" and places.gamepad_inventory_root.n == 1 and places.gamepad_inventory_root.mb == 0 and places.gamepad_inventory_root.by == "BetterCharacterOverview",
        "the next scene takes the stretch from there, and its entry says which add-on showed it from add-on code: " .. tostring(places.gamepad_inventory_root.by))
    pass(20); state("gamepad_inventory_root", SCENE_HIDING); state("hudui", SCENE_SHOWING); state("hudui", SCENE_SHOWN)
    check(ledger.place == "hud" and places.hud.n == 2 and math.abs(places.gamepad_inventory_root.mb - 2.2) < 1e-9 and places.gamepad_inventory_root.s == 20, "what the pool gained while the inventory built and stood is the inventory's; the HUD's two scenes are one")
    -- a minute after the last line the pool stands above it: a line with the scenes and the events of the stretch
    before = #lines
    pass(10); world.pool = 58.5; tick()
    local line = stretch()
    check(count("pool change: ") == 1 and line:find("pool change: add-on pool 58.5 MB, +2.5 in 60 s (Lua heap ", 1, true) == 1, "a minute on, the pool half a megabyte above the last line is a line: " .. line)
    check(line:find("; by scene: gamepad_inventory_root +2.2 MB (Lua heap ", 1, true) ~= nil and line:find(") in 20 s; hud +0.3 MB (Lua heap ", 1, true) ~= nil and line:find(") in 40 s; counted in that time: ", 1, true) ~= nil,
        "with the scenes of that stretch, the one the pool rose most in first")
    check(line:find("; counted in that time: loot 3, slot updates 5, effects on the player 1 | " .. record().age .. " s after UI load, zone=Elden Root", 1, true) ~= nil, "and how often each counted event came in it")
    check(ledger.mark.pool == 58.5 and ledger.counts[1] == 0 and next(ledger.window) == nil, "the next line counts from there")
    -- a quiet minute is no line; a hook an add-on places again and again is counted
    for _ = 1, 12 do pass(5); tick() end
    check(count("pool change: ") == 1, "a minute in which the pool stood is no line")
    ErrorCatcher.state.counters.hooks = ErrorCatcher.state.counters.hooks + 6
    world.pool = 55
    for _ = 1, 12 do pass(5); tick() end
    line = stretch()
    check(count("pool change: ") == 2 and line:find("pool change: add-on pool 55.0 MB, -3.5 in 2 min (Lua heap ", 1, true) == 1 and line:find("; by scene: hud -3.5 MB (Lua heap ", 1, true) ~= nil
        and line:find("; counted in that time: hook calls by add-ons 6 | ", 1, true) ~= nil, "a whole minute 2 MB below the last line is one, and change is counted anew from there: " .. line)
    -- a scene that shows with none seen leaving
    sceneNow = "gamepad_worldMap"; pass(5); world.pool = 55.5; state("gamepad_worldMap", SCENE_SHOWING)
    check(ledger.place == "gamepad_worldMap" and math.abs(places.hud.mb - (0.3 - 3.5 + 0.5)) < 1e-9, "a scene that shows with none seen leaving ends the stretch of the one before")
    state("gamepad_worldMap", SCENE_HIDING); state("hud", SCENE_SHOWN)
    -- every 5 MB the pool rises the scenes of the whole UI load are listed
    world.pool = 61.2
    for _ = 1, 12 do pass(5); tick() end
    local listing = has("pool change by scene this UI load (add-on pool now 61.2 MB, +20.2 since this add-on's load event): (loading and arrival) +15.0 MB (Lua heap ")
    check(count("pool change: ") == 3 and listing ~= nil and listing:find("; hud +3.0 MB (Lua heap ", 1, true) ~= nil and listing:find(" over 3 visits; gamepad_inventory_root +2.2 MB (Lua heap ", 1, true) ~= nil
        and listing:find(") in 20 s, shown from add-on code by BetterCharacterOverview", 1, true) ~= nil and listing:find(" | written every 5 MB the pool rises", 1, true) ~= nil,
        "5 MB above the last listing the scenes of the UI load are listed, the one the pool rose most in first: " .. tostring(listing))
    check(count("pool change by scene this UI load") == 1 and ledger.listedPool == 61.2, "once, and the next is due 5 MB on")
    -- the game's low memory warning lists them too, and /ec mem says them
    fire(EVENT_LUA_ERROR, "Low Add-On memory: 71 MB/100 MB.", 2)
    check(count("pool change by scene this UI load") == 2 and lines[#lines]:find(" | written at the game's low memory warning at 71 MB", 1, true) ~= nil, "the game's low memory warning lists the scenes: " .. lines[#lines])
    before = #lines
    SLASH_COMMANDS["/ec"]("mem")
    check(#lines == before + 6 and lines[before + 5]:find("pool change by scene this UI load (add-on pool now 61.2 MB, +20.2 since this add-on's load event): ", 1, true) == 1, "/ec mem says where the pool changed: " .. lines[before + 5])
    -- the record holds the entries, so the UI load after one the game ended words where its pool went
    check(record().places == places and record().places.hud.n == 3, "the record's entries are the ledger's own")
    local worded = table.concat((Session.Previous({ wall = 1000, gameClock = 500, places = { hud = { mb = 6.2, heap = 3, s = 1440, n = 3 },
        gamepad_inventory_root = { mb = 9.8, heap = -1.2, s = 100, n = 4, by = "AutoBindSetItems" }, tiny = { mb = 0.1, heap = 0, s = 5, n = 1 }, junk = "x", [5] = {} } },
        { wall = 1300, gameClock = 60 }, tostring)), " // ")
    check(worded:find("// where its add-on pool changed, by scene (+16.1 MB in all, counted from this add-on's load event): gamepad_inventory_root +9.8 MB (Lua heap -1.2) in 100 s over 4 visits, shown from add-on code by AutoBindSetItems; hud +6.2 MB (Lua heap +3.0) in 24 min over 3 visits; 1 more scene +0.1 MB together in 5 s //", 1, true) ~= nil,
        "the UI load after words the scenes a record kept, passing over what is no entry: " .. worded)
    check(Ledger.Total({ hud = { mb = 2, s = 1 }, junk = { mb = 5 }, [3] = { mb = 7, s = 1 }, x = "y" }) == 2, "the sum is over the entries the listing words")
    check(Ledger.RecordLine({}) == nil and Ledger.RecordLine({ places = "x" }) == nil and Ledger.RecordLine({ places = { hud = { mb = 0, s = 0 } } }) == nil, "a record without scenes has no such line")
    -- pure: when a stretch is a line, the cap on scenes kept by name, the events worded
    check(Ledger.Reason(60.5, 60.5, 60, 59) == nil and Ledger.Reason(60.4, 60.4, 60, 60) == nil and Ledger.Reason(60.5, 60.5, 60, 60) == "rise" and Ledger.Reason(57, 58.1, 60, 300) == nil and Ledger.Reason(57, 58, 60, 300) == "fall", "when a stretch is a line")
    local many = {}
    for index = 1, 60 do Ledger.Add(many, "scene" .. index, 1, 0, 1) end
    local kept = 0 for _ in pairs(many) do kept = kept + 1 end
    check(kept == 41 and many["(other scenes)"].mb == 20 and many.scene40.mb == 1 and many.scene41 == nil and Ledger.Total(many) == 60, "forty scenes are kept by name, the rest together")
    check(Ledger.CountWords({ "a", "b", "c" }, { 0, 4, 1 }, { "d 2" }) == "b 4, c 1, d 2" and Ledger.CountWords({ "a" }, { 0 }, {}) == "none of the counted events", "the events that came are worded, the others left out")
    ErrorCatcher.LedgerActions.ShownBy("gamepad_inventory_root", { "Other" }); ErrorCatcher.LedgerActions.ShownBy("hudui", { string.rep("LongAddOnName", 6), "Second" })
    check(places.gamepad_inventory_root.by == "BetterCharacterOverview" and #places.hud.by == 63 and places.hud.by:sub(-3) == "...", "the first add-ons seen showing a scene stay its entry's, cut short where they run long")
    -- a zone left before the arrival of the one before is over: the arrival goes on, and lasts from the last entering
    local arrivals = places[ARRIVAL].n
    fire(EVENT_PLAYER_DEACTIVATED); pass(10); fire(EVENT_PLAYER_ACTIVATED, false); pass(10); fire(EVENT_PLAYER_DEACTIVATED); pass(10); fire(EVENT_PLAYER_ACTIVATED, false)
    for _ = 1, 3 do pass(5); tick() end
    check(ledger.arriving and places[ARRIVAL].n == arrivals + 2, "a zone left inside an arrival: two loading screens, and the arrival lasts from the last entering")
    pass(5); tick()
    check(not ledger.arriving and ledger.place == "gamepad_worldMap", "it ends twenty seconds after that, with the scene then up")
    -- the caps: a hundred lines for a stretch and twelve listings a UI load
    for _ = 1, 110 do world.pool = world.pool + 1; for _ = 1, 12 do pass(5); tick() end end
    check(count("pool change: ") == 100 and stretch():find(" (the last such line of this UI load) | ", 1, true) ~= nil and count("pool change by scene this UI load") == 12 + 1,
        "a hundred lines for a stretch and twelve listings are written per UI load (the thirteenth is /ec mem's): " .. count("pool change: ") .. " / " .. count("pool change by scene this UI load"))
    check(ledger.mark.pool == world.pool, "past the cap the stretches are still counted")
    -- a client that gives no pool figure: nothing is followed and nothing fails
    local poolNow, mbBefore, secondsBefore, arrivalSeconds = world.pool, places.gamepad_worldMap.mb, places.gamepad_worldMap.s, places[ARRIVAL].s
    world.pool = nil; pass(30)
    state("gamepad_worldMap", SCENE_HIDING); fire(EVENT_PLAYER_DEACTIVATED)
    check(places.gamepad_worldMap.mb == mbBefore and places.gamepad_worldMap.s == secondsBefore and ErrorCatcher.LedgerActions.Describe() == nil and ledger.spanPool == nil, "a pool figure the game stops giving ends no stretch")
    world.pool = poolNow; pass(40); fire(EVENT_PLAYER_ACTIVATED, false); pass(20); tick()
    check(not ledger.arriving and places[ARRIVAL].s == arrivalSeconds, "and the stretch it could not end is let go, not counted to the arrival")
    check(not has("internal error"), "no internal error in the ledger")
end

-- the once-lines are capped, and so is the set of keys behind them
local Log = ErrorCatcher.LogUtils
before = #lines
for index = 1, 400 do Log.Once("cap" .. index, "cap line %d", index) end
local kept = 0 for _ in pairs(ErrorCatcher.state.loggedKeys) do kept = kept + 1 end
check(count("cap line") < 300 and count("further ones are dropped") == 1 and kept == 300 and #lines - before == count("cap line") + 1, "once-lines stop at 300 with one notice, and no key is kept past it")

-- ------------------------------------------------------------------ pure helpers
local Scan = ErrorCatcher.ScanUtils
check(Scan.IsGameTableName("ZO_KeybindStrip") and Scan.IsGameTableName("KEYBIND_STRIP") and not Scan.IsGameTableName("LibConsoleLogger") and not Scan.IsGameTableName("_G") and not Scan.IsGameTableName("AB"), "game table names")
local packed = Scan.Pack("t", { "aaaa", "bbbb", "cccc" }, 13)
check(#packed == 2 and packed[1] == "t: aaaa, bbbb" and packed[2] == "t: cccc", "names pack into titled lines of a width")
local LogUtils = ErrorCatcher.LogUtils
check(LogUtils.Digest({ "a", "b" }) ~= LogUtils.Digest({ "ab" }) and LogUtils.Digest({ "a" }) == LogUtils.Digest({ "a" }), "the digest tells lines apart")
local digests = {}
check(LogUtils.Changed(digests, "k", { "a", "b" }) and not LogUtils.Changed(digests, "k", { "a", "b" }) and LogUtils.Changed(digests, "k", { "a", "c" }) and LogUtils.Changed(digests, "other", { "a", "c" }) and not LogUtils.Changed(digests, "k", { "a", "c" }), "lines are told changed against the digest kept under their key, which then holds theirs")
local came, went = Scan.Diff({ "A", "B", 5 }, { "B", "D", "C" })
check(table.concat(came, ",") == "C,D" and table.concat(went, ",") == "A" and #Scan.Diff(nil, {}) == 0 and #select(2, Scan.Diff("x", { "a" })) == 0, "what one list has and the other has not, sorted; an entry that is no name is passed over")
check(table.concat(Scan.SortedUnique({ "b", "a", "b" }), ",") == "a,b", "sorted, each once")

local Load, Hook = ErrorCatcher.LoadUtils, ErrorCatcher.HookUtils
local tn, member = Load.Split("SLASH_COMMANDS./a.b")
check(tn == "SLASH_COMMANDS" and member == "/a.b" and select(2, Load.Split("ZO_Alert")) == "ZO_Alert" and Load.Split("ZO_Alert") == nil, "a scan name splits at its first dot")
check(Load.Resolve("KEYBIND_STRIP.AddKeybindButtonGroup", _G) == ZO_KeybindStrip.AddKeybindButtonGroup and Load.Resolve("NO_TABLE.x", _G) == nil and Load.Resolve("SLASH_COMMANDS", _G) == nil, "a name resolves to the function in use now, through the class too")
check(Load.Title("X", "W") == "wrapped by the time X had loaded (its files, or the load handler of W)" and Load.Title(Load.AFTER) == "wrapped after the add-ons loaded", "the moments are worded")
check(table.concat(Load.Numbered({ "A", "B" }, { A = 7 }), ", ") == "A #7, B" and Load.SameList({ "a", "b" }, { "a", "b" }) and not Load.SameList({ "a" }, { "a", "b" }) and not Load.SameList(nil, {}), "names with their list number; two orders compared")
check(Load.OrderLine(2, 5, { "a", "b" }, { character = "X", position = 2, total = 5, after = { "a", "b" } }):find("on the UI load before (X) it was #2 of 5, and the add-ons after it are the same in the same order", 1, true) ~= nil, "the load order line against an unchanged earlier load")
check(Load.OrderLine(1, 9, {}, nil) == "load order: this add-on's load event was #1 of 9 enabled add-ons; no earlier UI load to compare with", "the load order line without an earlier load")
check(Load.FilesFirstLine(0, 0):find("nothing to go by yet", 1, true) ~= nil and Load.FilesFirstLine(4, 0):find("each add-on's files run just before its own load event", 1, true) ~= nil and Load.FilesFirstLine(4, 2):find("some files run early", 1, true) ~= nil, "what add-ons' globals at this add-on's load event say of the load")
check(Game.HasGlobal("LazyConfirm") and not Game.HasGlobal("NoSuchGlobalAnywhere") and not Game.HasGlobal("Quit") and not Game.HasGlobal(5), "a global is looked for by name, a private name never")
check(Hook.BareName("ZO_Reticle:OnUpdate") == "OnUpdate" and Hook.BareName("ZO_Dialogs_ShowDialog") == "ZO_Dialogs_ShowDialog", "bare function names")
check(table.concat(Hook.NameHookers({ "A", "T:B" }, { B = { "One", "Two" } }), "; ") == "A; T:B (hook by One, Two)", "wrapped functions name their hookers where known")

-- memory and session helpers
check(Memory.ParseNotice("Low Add-On memory: 71 MB/100 MB.") == 71 and select(2, Memory.ParseNotice("Low Add-On memory: 71 MB/100 MB.")) == 100 and Memory.ParseNotice(PICKUP_ERROR) == nil and Memory.ParseNotice(nil) == nil and Memory.ParseNotice("x 5 MB/9 MB\nstack traceback:\n") == nil, "the low memory notice gives its figures; other text and an error with a trace give none")
local ring = { values = {}, next = 1 }
local low, high, full
for index = 1, 12 do low, high, full = Memory.Range(ring, index) end
check(low == 1 and high == 12 and full, "the range of a minute's readings")
low, high = Memory.Range(ring, 5); low, high = Memory.Range(ring, 5)
check(low == 3 and high == 12 and #ring.values == 12, "the ring forgets the oldest")
local mark = { high = 50, used = 50, age = 0, pinsBuilt = 100 }
check(Memory.Reason({ used = 51.9, rangeHigh = 51.9, pinsBuilt = 599 }, mark, true) == nil and Memory.Reason({ used = 52, rangeHigh = 52 }, mark, false) == "new high"
    and Memory.Reason({ used = 30, rangeHigh = 40 }, mark, false) == nil and Memory.Reason({ used = 30, rangeHigh = 40 }, mark, true) == "dropped"
    and Memory.Reason({ used = 50, rangeHigh = 50, pinsBuilt = 600 }, mark, true) == "map pins", "when a reading is worth a line")
check(Memory.Line("x", { used = 12.34, age = 5 }, nil) == "memory (x): add-on pool 12.3/? MB | 5 s after UI load, zone=? scene=?", "a reading with nothing but the pool: " .. Memory.Line("x", { used = 12.34, age = 5 }, nil))
local names, restCount, restMB = Memory.ByAddon({ { name = "A", delta = 0.04 }, { name = "B", delta = 2 }, { name = "C", delta = -0.5 }, { name = "D", delta = 6.25 } }, 0.1)
check(table.concat(names, ", ") == "D +6.2, B +2.0, C -0.5" and restCount == 1 and math.abs(restMB - 0.04) < 1e-9, "gains by add-on, largest first, a release signed: " .. table.concat(names, ", "))
local byAddonLines = Memory.ByAddonLines({ { name = "A", delta = 0.4, heap = 0.4, pool = 1 }, { name = "B", delta = -0.2, heap = -0.2, pool = 2.5 } }, 1, true, 220)
check(#byAddonLines == 1 and byAddonLines[1] == "over the 2 add-ons loaded after this one: Lua heap +0.2 MB, add-on pool figure +3.5 MB", "gains under a megabyte each are summed in one line: " .. tostring(byAddonLines[1]))
byAddonLines = Memory.ByAddonLines({ { name = "A", delta = 3.14, heap = 3.14, pool = 1 }, { name = "B", delta = -0.2, heap = -0.2, pool = 2.5 } }, 1, true, 220)
check(#byAddonLines == 3 and byAddonLines[1] == "Lua heap by add-on loaded after this one, MB (gained between the load event before and its own): A +3.1" and byAddonLines[2] == "by add-on loaded after this one: 1 more under 1.0 MB each, -0.2 MB together", "a gain of a megabyte or more names its add-on: " .. tostring(byAddonLines[1]))
check(#Memory.ByAddonLines({}, 1, true, 220) == 0, "no add-on loaded after this one, no line")
check(table.concat(Memory.Largest({ { name = "A", megabytes = 1 }, { name = "B", megabytes = 3 }, { name = "C", megabytes = 0.01 }, { name = "D", megabytes = 2 } }, 2, 0.05), ", ") == "B 3.00, D 2.00", "the largest saved variables, capped")

check(Session.SaveLoadErrorName(3, _G) == "SLD_ERROR_FILE_CORRUPT" and Session.SaveLoadErrorName(2, _G) == "SLD_ERROR_FAILED_SAVE" and Session.SaveLoadErrorName(99, _G) == "error 99" and Session.SaveLoadErrorName(nil, _G) == "error nil", "save/load error names")
check(Session.Span(90) == "90 s" and Session.Span(900) == "15 min" and Session.Span(9000) == "2.5 h", "spans of time")
local function ended(recordFields, wallGap, clockNow)
    local saved = { wall = 1000, gameClock = 500, zone = "Zone" }
    for key, value in pairs(recordFields) do saved[key] = value end
    return Session.Ended(saved, { wall = 1000 + wallGap, gameClock = clockNow })
end
local verdict, crashed = ended({ logoutWall = 999 }, 60, 560)
check(verdict == "a logout (character select or another character), the game kept running" and not crashed, "a logout, same run of the game: " .. verdict)
verdict, crashed = ended({ logoutWall = 999, logoutQuit = true }, 600, 40)
check(verdict == "a quit, and the game was started again since" and not crashed, "a quit, then a start: " .. verdict)
verdict, crashed = ended({ reloadWall = 999 }, 20, 520)
check(verdict:find("a UI reload asked from Lua", 1, true) == 1 and not crashed, "a reload asked from Lua")
verdict, crashed = ended({}, 20, 520)
check(verdict:find("a UI reload with no logout and no reload call seen: one the game forced", 1, true) == 1 and not crashed, "a reload nobody asked for")
verdict, crashed = ended({ activatedWall = 700 }, 300, 60)
check(crashed and verdict:find("The last save came 300 s into Zone, outside a loading screen (the game saved in the middle of the zone)", 1, true) ~= nil, "a crash after a save in the middle of a zone: " .. verdict)
verdict, crashed = ended({ activatedWall = 700, deactivatedWall = 1000 }, 300, 60)
check(crashed and verdict:find("The last save was the loading screen leaving Zone", 1, true) ~= nil, "a crash after a loading screen's save")
verdict, crashed = ended({}, 300, 60)
check(crashed and verdict:find("The last save came before the world was entered", 1, true) ~= nil, "a crash before the world was entered")
verdict, crashed = ended({ reloadWall = 999 }, 300, 60)
check(crashed and verdict:find("The last save was a UI reload; the UI load after it left no record", 1, true) ~= nil, "a crash in a UI load that never saved")
-- 2026-11-30, console: a console put to sleep resumes the same run of the game, and its clock stands still
-- while asleep. So a clock that ran on, but by less than the wall clock, is no restart.
local function run(wallGap, clockNow) return Session.Run({ wall = 1000, gameClock = 500 }, { wall = 1000 + wallGap, gameClock = clockNow }) end
check(run(20, 520) == "same" and run(300, 60) == "restarted", "one run of the game, and a game started again")
check(run(400, 600) == "away" and select(2, run(400, 600)) == 300, "a clock that ran on while this run began before the last save: the console slept, here for 300 s")
check(run(8000, 700) == "unclear", "a clock above the record's in a run that by its clock began after the last save: a long sleep, or a crash and a restart that stood a while")
-- A crash early in a run, then a restart: the record's clock is small, and the new run's clock passes it before
-- the UI loads. A clock that young is a game just started: a console would have had to sleep in the first
-- minutes of a run to read the same.
check(Session.Run({ wall = 1000, gameClock = 100 }, { wall = 1200, gameClock = 150 }) == "fresh" and Session.Run({ wall = 1000, gameClock = 100 }, { wall = 1700, gameClock = 300 }) == "unclear", "a clock above the record's but only minutes old is a game started again")
verdict, crashed = ended({ gameClock = 100, activatedWall = 990 }, 200, 150)
check(crashed and verdict:find("THE GAME WAS STARTED AGAIN WITH NO LOGOUT ON RECORD, going by its clock of 3 min (a console that slept in the first minutes of a run reads the same): a crash, or the game closed from the dashboard. The last save came 10 s into Zone", 1, true) == 1, "and counts as a crash, with what it goes by: " .. verdict)
verdict, crashed = ended({ activatedWall = 700, deactivatedWall = 1000 }, 400, 600)
check(not crashed and verdict:find("NO LOGOUT AND NO RESTART: the game's clock ran on but stood still for 5 min of the 7 min since the last save, so the console slept in between", 1, true) == 1, "a sleep is no crash: " .. verdict)
verdict, crashed = ended({ activatedWall = 700 }, 8000, 700)
check(not crashed and verdict == "A SLEEP OR A CRASH, the clocks cannot say which: either the console slept longer than the run had lasted before its last save, or the game crashed, was started again and stood 12 min before this UI load. Not counted as a crash", "what the clocks cannot tell apart is said, and not counted: " .. verdict)
verdict, crashed = ended({ logoutWall = 999 }, 400, 600)
check(verdict == "a logout, and the console slept or the game was started again since" and not crashed, "a logout, then a sleep: " .. verdict)
local kind, where = Session.Where({ wall = 1000, zone = "Zone", activatedWall = 700, deactivatedWall = 1000 })
check(kind == "loading" and where == "the loading screen leaving Zone", "where a record was last saved: a loading screen")
kind, where = Session.Where({ wall = 1000, zone = "Zone", activatedWall = 700 })
check(kind == "zone" and where == "300 s into Zone", "in the middle of a zone")
check(Session.Where({ wall = 1000 }) == "before" and Session.Where({ wall = 1000, reloadWall = 999, activatedWall = 700 }) == "reload", "before the world, and by a UI reload")
-- what the record says of saving: whether the writes follow the requests, and how fresh the last save was
local previous, previousCrashed = Session.Previous({ wall = 1000, gameClock = 500, loadNumber = 3, version = "0.5.0", character = "C", zone = "Z", age = 600,
    used = 50, capacity = 100, heap = 120, heapHigh = 131.26, savesStarted = 9, savesCompleted = 9, asks = 7, savesAfterAsk = 6, writeWall = 990, askWall = 985,
    activatedWall = 700 }, { wall = 1300, gameClock = 60 }, tostring)
check(previous[1]:find("Lua heap 120.0 MB (highest 131.3)", 1, true) ~= nil and previous[1]:find("save data writes 9 started / 9 completed, 6 of them within 15 s of one of 7 priority save requests", 1, true) ~= nil, "the record's heap high and its writes against its requests: " .. previous[1])
check(previous[2] == "that save came 10 s after the last save data write began and 15 s after the last priority save request", "how the last save stood to the last write and the last request: " .. previous[2])
check(previous[3]:find("it ended by THE GAME WAS STARTED AGAIN", 1, true) == 1 and previousCrashed == true and #previous == 3, "then how it ended, and whether that was a crash")
-- the run of the game: the pool at each UI load's start against the run's first, and where it first stood above it.
-- 2026-11-30 and 12-01, console: a UI reload the game forced left 23-27 MB counted in the pool before any add-on
-- ran, and every character switch after it started that much higher; the UI load where it began had left the log.
local arrival = Session.Arrival({ wall = 1000, gameClock = 500, used = 33.6, high = 40 }, { wall = 1020, gameClock = 520 })
check(arrival.continues and not arrival.unclear and arrival.ended == "a UI reload with no logout and no reload call seen" and arrival.high == 40, "the UI load after a reload nobody asked for goes on in the same run: " .. tostring(arrival.ended))
check(Session.Arrival({ wall = 1000, gameClock = 500, reloadWall = 999, used = 33.6 }, { wall = 1020, gameClock = 520 }).ended == "a UI reload asked from Lua" and Session.Arrival({ wall = 1000, gameClock = 500, used = 33.6 }, { wall = 1020, gameClock = 520 }).high == 33.6, "a reload asked from Lua; without a highest reading the last one stands in")
check(Session.Arrival({ wall = 1000, gameClock = 500, logoutWall = 999 }, { wall = 1300, gameClock = 60 }).continues == false and Session.Arrival(nil, { wall = 1, gameClock = 1 }).continues == false, "a game started again, or no record, begins a new run")
arrival = Session.Arrival({ wall = 1000, gameClock = 500, logoutWall = 999, logoutQuit = false }, { wall = 1400, gameClock = 600 })
check(arrival.continues and arrival.ended == "a logout" and Session.Arrival({ wall = 1000, gameClock = 500 }, { wall = 1400, gameClock = 600 }).ended == "a sleep of the console", "a console that slept goes on in the same run")
arrival = Session.Arrival({ wall = 1000, gameClock = 500 }, { wall = 9000, gameClock = 700 })
check(arrival.continues and arrival.unclear and arrival.ended == "a sleep or a crash", "what the clocks cannot tell apart goes on in the same run, and is said")
local runRecord, runLine = Session.RunStep(nil, { continues = false }, { load = 61, pool = 30.2, file = 0.6, heap = 108.8 })
check(runRecord.count == 1 and runRecord.first.load == 61 and runLine == "this run of the game: its first UI load (#61); memory at the ones to come is compared with this one (add-on pool 30.2 MB at this add-on's load event)", "the first UI load of a run: " .. runLine)
runRecord, runLine = Session.RunStep(runRecord, { continues = true, ended = "a UI reload with no logout and no reload call seen", high = 33.6 }, { load = 62, pool = 53.4, file = 25.8, heap = 107.7 })
check(runLine == "this run of the game: UI load 2 of it; add-on pool 53.4 MB at this add-on's load event, +23.2 against its first (#61: 30.2), Lua heap -1.1; when this add-on's files ran 25.8 against 0.6; above it for the first time on this UI load, which follows one that ended by a UI reload with no logout and no reload call seen (highest pool there 33.6 MB)", "the UI load where the pool first stands above the run's first says how the one before ended: " .. runLine)
check(runRecord.count == 2 and runRecord.rise.load == 62 and runRecord.first.load == 61, "and the run keeps it")
runRecord, runLine = Session.RunStep(runRecord, { continues = true, ended = "a logout", high = 80.3 }, { load = 63, pool = 51.2, file = 36.1, heap = 102.6 })
check(runLine == "this run of the game: UI load 3 of it; add-on pool 51.2 MB at this add-on's load event, +21.0 against its first (#61: 30.2), Lua heap -6.2; when this add-on's files ran 36.1 against 0.6; first seen above it on #62 (+23.2), the UI load after one that ended by a UI reload with no logout and no reload call seen (highest pool there 33.6 MB)", "every UI load after it names the one where it began, however long ago: " .. runLine)
runRecord, runLine = Session.RunStep(runRecord, { continues = true, unclear = true, ended = "a sleep or a crash" }, { load = 64, pool = 31 })
check(runLine == "this run of the game: UI load 4 of it; add-on pool 31.0 MB at this add-on's load event, +0.8 against its first (#61: 30.2); back from the +23.2 first seen on #62; the clocks cannot say whether the game was started again before this UI load, which would make it the first of a new run" and runRecord.rise == nil, "a pool back at the run's first is said, and what the clocks leave open: " .. runLine)
runRecord, runLine = Session.RunStep(runRecord, { continues = true, ended = "a logout" }, { load = 65, pool = 39.9 })
check(runLine == "this run of the game: UI load 5 of it; add-on pool 39.9 MB at this add-on's load event, +9.7 against its first (#61: 30.2)" and runRecord.rise == nil, "under 10 MB above the run's first is no rise: " .. runLine)
runRecord, runLine = Session.RunStep(runRecord, { continues = false }, { load = 66, pool = 29 })
check(runRecord.count == 1 and runRecord.first.load == 66 and runRecord.rise == nil and runRecord.partial == nil, "a game started again begins the run's record anew")
runRecord, runLine = Session.RunStep({ count = "x" }, { continues = true, ended = "a logout" }, { load = 73, pool = 51.2 })
check(runRecord.partial == true and runLine == "this run of the game: its earlier UI loads are not on record; memory at the ones to come is compared with this one (#73, add-on pool 51.2 MB at this add-on's load event)", "a run already under way when the record begins says that its first is not the run's: " .. runLine)
runRecord, runLine = Session.RunStep(runRecord, { continues = true, ended = "a logout" }, { load = 74, pool = 52.8 })
check(runLine == "this run of the game: UI load 2 on record of it; add-on pool 52.8 MB at this add-on's load event, +1.6 against the first on record (#73: 51.2)", "and the ones after it are compared with the first on record: " .. runLine)
check(Session.RunEnabledLine({ load = 61, enabled = 59 }, 53) == "this run of the game: its first UI load (#61) had 59 add-ons enabled, this one has 53, which is part of the difference in memory" and Session.RunEnabledLine({ load = 61, enabled = 53 }, 53) == nil and Session.RunEnabledLine({ load = 61 }, 53) == nil, "a set of add-ons that differs from the run's first is said beside the figures")
local Controls = ErrorCatcher.ControlUtils
check(table.concat(Controls.Largest({ A = 150, B = 99, C = 4000, D = 100 }, 2, 100), ", ") == "C 4000, A 150" and #Controls.Largest({ A = 5 }, 8, 100) == 0, "the largest windows, capped, small ones left out")
check(table.concat(Controls.Grew({ A = 150, B = 600, C = 4000, N = 70 }, { A = 150, B = 100, C = 3940 }, 50, 8), ", ") == "B +500 (now 600), N +70 (now 70), C +60 (now 4000)", "the windows that grew, most first, a new one counted from nothing")
previous = Session.Previous({ wall = 1000, gameClock = 500, controls = 4391, controlsFirst = 2691 }, { wall = 1300, gameClock = 60 }, tostring)
check(previous[1]:find(": controls 4391 (1700 more than at its first count), save data writes ", 1, true) ~= nil, "the record's controls are worded by the UI load after: " .. previous[1])
local crashList = {}
for index = 1, 15 do Session.AddCrash(crashList, { number = index, wall = index, kind = "zone" }, 12) end
check(#crashList == 12 and crashList[1].number == 4 and crashList[12].number == 15, "the list keeps the last twelve crashes")
local entry = Session.CrashEntry({ wall = 1000, gameClock = 500, character = "C", zone = "Z", age = 60, used = 50, heap = 120, activatedWall = 990, trail = { 1, "a", "b", "c", "d", "e", "f" } }, { wall = 1100, gameClock = 150 }, 7)
check(entry.number == 7 and entry.kind == "zone" and entry.where == "10 s into Z" and entry.window == 0 and table.concat(entry.trail, ",") == "b,c,d,e,f", "an entry keeps the last five of the trail; a game that by its clock started before the save reads as no time between: " .. tostring(entry.where))
check(Session.CrashSummary({}, 0, tostring) == "crashes on record: none", "no crash on record says so")
local Trail = ErrorCatcher.TrailUtils
check(Trail.Words({ "5 s a", "9 s b", "12 s c" }, 2) == "12 s c < 9 s b (+1 earlier)" and Trail.Words({}, 5) == "nothing" and Trail.Words(nil, 5) == "nothing" and Trail.Words({ "1 s a", 7 }, 5) == "1 s a", "the trail in words, newest first")
previous = Session.Previous({ wall = 1000, gameClock = 500, trail = { "580 s scene gamepad_store", "590 s scene hud", "600 s left Z" } }, { wall = 1300, gameClock = 60 }, tostring)
check(previous[2] == "before that save, newest first: 600 s left Z < 590 s scene hud < 580 s scene gamepad_store", "the UI load after words the trail it finds: " .. previous[2])
check(select(2, Session.Previous({ wall = 1000, gameClock = 500, logoutWall = 999 }, { wall = 1060, gameClock = 560 }, tostring)) == false, "a logout is none")
check(Session.Previous(nil, { wall = 1, gameClock = 1 }, tostring)[1]:find("no record", 1, true) ~= nil and #Session.Previous({ wall = "x" }, { wall = 1, gameClock = 1 }, tostring) == 1, "no record, or one that cannot be read, says so")
local added, removed = Session.EnabledDiff({ "A", "B" }, { "B", "C", "D" })
check(table.concat(added, ",") == "C,D" and table.concat(removed, ",") == "A", "enabled add-ons against the UI load before")
check(Session.EnabledHeading(3, "X", nil, false) == "add-ons enabled: 3 on X" and Session.EnabledHeading(3, "X", { character = "Y", names = { "a", "b", "c" } }, false) == "add-ons enabled: 3 on X, the same set as the UI load before (on Y)", "the heading without and with an unchanged set")
local command, argument = ErrorCatcher.SlashCommandUtils.ParseCommand("  SAVE Off ")
check(command == "save" and argument == "off" and select(2, ErrorCatcher.SlashCommandUtils.ParseCommand("mem")) == "" and ErrorCatcher.SlashCommandUtils.ParseCommand(nil) == "", "a slash command and the word after it")
check(Game.Global("Quit") == nil and Game.Global("NoSuchGameFunction") == nil and Game.Read("GetUnitName", "player") == "Tester^Mx" and Game.CharacterName() == "Tester", "a private or missing game function is never called; names lose their grammar suffix")

check(not has("internal error"), "no internal error in the whole run")
local handle = ErrorCatcher.SlashCommandActions.HandleCommand
ErrorCatcher.SlashCommandActions.HandleCommand = function() error("broken command") end
check(pcall(SLASH_COMMANDS["/ec"], "crashes") == true, "a slash command that fails raises nothing (its line is past the cap of once-lines by now)")
ErrorCatcher.SlashCommandActions.HandleCommand = handle

-- a figure the game stops giving: one line, the update is gone, and nothing more is worded of the frames
do
    local start, frames = #lines, ErrorCatcher.state.frame
    cpu.last = nil; updates[FRAME_UPDATE]()
    check(#lines == start + 1 and lines[#lines]:find("add-on time: the game gave no figure for the frame before (nil); frames are not followed from here", 1, true) == 1 and updates[FRAME_UPDATE] == nil and frames.readLast == nil, "a figure that is no number is one line and the end of the following: " .. lines[#lines])
    check(ErrorCatcher.FrameActions.Describe() == "the add-ons' frames: the game gives no figure for them here", "and /ec mem says so")
    frames.budget = nil
    check(ErrorCatcher.FrameActions.Describe() == nil, "a client that allows the add-ons no time at all has nothing to say of frames")
    frames.budget = 1000
    local manager = GetAddOnManager; GetAddOnManager = function() return nil end
    start = #lines; ErrorCatcher.LoadActions.ReadVersions(); GetAddOnManager = manager
    check(#lines == start and ErrorCatcher.state.savedVars.versions.ErrorCatcher == 800 and not has("internal error in Load"), "without an add-on manager the versions are left as they were")
end

-- ------------------------------------------------------------------ long frames: the whole frame, the game's own work included
-- 2026-12-03, console: "long frames, then the game crashed", and nothing of them on record: the add-ons' time
-- in a frame was all that was read, and it stood at 186 of 1000 ms at most. The time from one frame to the
-- next is read too now, and a long frame is kept with the add-ons' share of it.
do
    local Stall = ErrorCatcher.StallUtils
    local stall = ErrorCatcher.state.stall
    local long = record().long
    local function near(value, wanted) return type(value) == "number" and math.abs(value - wanted) < 0.01 end
    local sceneNow = Game.SceneName()
    local function settle() stall.lastMs = GetGameTimeMilliseconds() end
    local function whole(ms, addon) cpu.last = addon or 0; pass(ms / 1000); updates[STALL_UPDATE]() end
    check(type(long) == "table" and type(long.runs) == "table" and updates[STALL_UPDATE] ~= nil, "the record holds the long frames from this add-on's load event on, and every frame's whole time is read")
    -- priority saves were left failed by the section on saving: on again, so a run worth keeping can ask for one
    SLASH_COMMANDS["/ec"]("save on")
    -- a loading screen and the arrival after it are no frames of play: the longest of them is kept apart
    fire(EVENT_PLAYER_DEACTIVATED); settle()
    whole(5400)
    check(near(long.loadHi, 5400) and long.loadHiAge == ErrorCatcher.SessionActions.Age() and long.n100 == 0 and stall.run == nil, "a long frame in a loading screen is kept apart: the longest of them, and no run")
    pass(3); fire(EVENT_PLAYER_ACTIVATED, false); settle()
    whole(800)
    check(near(long.loadHi, 5400) and long.n100 == 0 and stall.run == nil, "so is one in the twenty seconds after an arrival")
    pass(21); settle()
    local start, asked = #lines, #saveRequests
    whole(16); whole(120, 4)
    check(long.n100 == 1 and long.n250 == 0 and long.n1000 == 0 and near(long.hi, 120) and long.hiAdd == 4 and long.hiAge == ErrorCatcher.SessionActions.Age() and long.hiScene == sceneNow
        and stall.run ~= nil and #long.runs == 0, "a frame of 100 ms or more is counted, the longest with the add-ons' share and the scene; one such frame alone is no run to keep")
    pass(3); settle(); whole(16)
    check(stall.run == nil and #lines == start and #saveRequests == asked, "two seconds without another end the run: no line, no save asked for")
    whole(300, 280)
    check(#long.runs == 1 and long.runs[1] == stall.run and long.runs[1].n == 1 and near(long.runs[1].hi, 300) and long.runs[1].add == 280 and long.runs[1].scene == sceneNow
        and long.runs[1].a == ErrorCatcher.SessionActions.Age() and record().trail[#record().trail]:find(" s long frames", 1, true) == nil and #saveRequests == asked,
        "a frame of 250 ms or more is a run the record keeps at once; a hitch that short is left off the trail, and no save is asked for")
    pass(3); settle(); whole(16)
    check(#lines == start and stall.run == nil, "under half a second it is no line")
    -- a run of them: in the record as it grows, a line once it is over
    whole(620, 3)
    check(record().trail[#record().trail] == ErrorCatcher.SessionActions.Age() .. " s long frames" and #saveRequests == asked + 2 and record().wall == world.wall,
        "half a second puts the run on the trail, where it stands among the scenes shown, marks the record changed and asks for a save")
    whole(40); whole(2140, 5); whole(130, 2)
    local run = long.runs[2]
    check(#long.runs == 2 and run == stall.run and run.n == 3 and near(run.hi, 2140) and run.hiAdd == 5 and near(run.sum, 2890) and run.add == 10 and near(run.d, 2930)
        and long.n100 == 5 and long.n250 == 3 and long.n1000 == 1 and near(long.hi, 2140) and long.hiAdd == 5 and #lines == start,
        "a run under way is in the record as it grows, so a freeze that ends the UI load leaves it there; no line while it lasts")
    pass(2.5); settle(); whole(16)
    check(#lines == start + 1 and lines[#lines]:find("long frames: 3 of 100 ms or more within 2.9 s, the longest 2140 ms, 2890 ms in all; add-on code took 10 ms of them (the game's own work) | from " .. run.a
        .. " s after UI load, scene=" .. sceneNow .. ", zone=", 1, true) == 1 and lines[#lines]:find("; before it on the trail: ", 1, true) ~= nil, "over, it is a line that says whose time it was: " .. lines[#lines])
    whole(600, 580); pass(2.5); settle(); whole(16)
    check(#lines == start + 2 and lines[#lines]:find("long frames: 1 of 600 ms; add-on code took 580 ms of it (mostly add-on code) | from ", 1, true) == 1, "a single frame of half a second is a line too, and add-on code is named when it was that: " .. lines[#lines])
    stall.readLast = nil
    whole(700, 650); pass(2.5); settle(); whole(16)
    check(#lines == start + 3 and lines[#lines]:find("long frames: 1 of 700 ms; the game gives no add-on time for it | from ", 1, true) == 1 and long.runs[#long.runs].add == nil, "without the add-ons' time the line says so: " .. lines[#lines])
    stall.readLast = GetTotalUserAddOnCPUTimeUsedLastFrameMS
    -- the record keeps the last six runs, the log twenty lines a UI load
    for _ = 1, 5 do whole(260, 1); pass(2.5); settle(); whole(16) end
    check(#long.runs == 6 and near(long.runs[1].hi, 700) and near(long.runs[6].hi, 260) and #lines == start + 3, "the record keeps the last six runs")
    stall.lines = 19
    whole(900); pass(2.5); settle(); whole(16)
    check(#lines == start + 4 and lines[#lines]:find("(the last such line of this UI load; the record goes on)", 1, true) ~= nil, "the twentieth line says it is the last")
    whole(900); pass(2.5); settle(); whole(16)
    check(#lines == start + 4 and long.n100 == 14, "and past it the record alone goes on")
    -- a clock the game stops giving ends the reading with one line
    local clock = stall.readClock
    stall.readClock = function() return nil end; updates[STALL_UPDATE]()
    check(#lines == start + 5 and lines[#lines] == "long frames: the game gave no clock (nil); a frame's whole time is not read from here" and updates[STALL_UPDATE] == nil, "a clock that is no number is one line and the end of the reading")
    stall.readClock = clock
    -- worded by the UI load after, and by /ec mem
    local kept = { wall = 1000, gameClock = 500, age = 1583, long = { n100 = 14, n250 = 5, n1000 = 1, hi = 2140, hiAge = 1583, hiAdd = 3, hiScene = "gamepad_worldMap", loadHi = 5400, loadHiAge = 12,
        runs = { { a = 1210, n = 1, hi = 260, hiAdd = 180, sum = 260, add = 180, d = 260, scene = "hud" }, { a = 1575, n = 9, hi = 2140, hiAdd = 3, sum = 5300, add = 40, d = 6100, scene = "gamepad_worldMap" } } } }
    local worded = table.concat((ErrorCatcher.SessionUtils.Previous(kept, { wall = 1028, gameClock = 528 }, tostring)), " // ")
    check(worded:find(" // its long frames (a frame's whole time, the game's own work included; loading and the 20 s after an arrival left out): 14 of 100 ms or more, 5 of them 250 ms or more, 1 a second or more; "
        .. "the longest 2140 ms (1583 s in, scene gamepad_worldMap; add-on code 3 ms of it); the longest while loading or arriving 5400 ms (12 s in) // "
        .. "its last runs of long frames, newest first: 1575 s in, scene gamepad_worldMap: 9 of 100 ms or more within 6.1 s, the longest 2140 ms, 5300 ms in all; add-on code took 40 ms of them (the game's own work) < "
        .. "1210 s in, scene hud: 1 of 260 ms; add-on code took 180 ms of it (mostly add-on code) // ", 1, true) ~= nil, "the UI load after words the long frames and the last runs of them: " .. worded)
    kept.long = { n100 = 0, n250 = 0, n1000 = 0, runs = {} }
    worded = table.concat((ErrorCatcher.SessionUtils.Previous(kept, { wall = 1028, gameClock = 528 }, tostring)), " // ")
    check(worded:find(" // its long frames (a frame's whole time, the game's own work included; loading and the 20 s after an arrival left out): none of 100 ms or more // ", 1, true) ~= nil and not worded:find("runs of long frames", 1, true), "a UI load without one says so in a line")
    kept.long = nil
    check(not table.concat((ErrorCatcher.SessionUtils.Previous(kept, { wall = 1028, gameClock = 528 }, tostring)), " // "):find("long frames", 1, true), "a record of an earlier version has no such line")
    check(ErrorCatcher.StallActions.Describe():find("long frames this UI load (a frame's whole time, the game's own work included; loading and the 20 s after an arrival left out): 14 of 100 ms or more, 12 of them 250 ms or more, 1 a second or more; the longest 2140 ms (", 1, true) == 1,
        "/ec mem words them as they stand: " .. ErrorCatcher.StallActions.Describe())
    check(Stall.Share(0, 500) == "the game's own work" and Stall.Share(49, 500) == "the game's own work" and Stall.Share(50, 500) == "add-on code in part" and Stall.Share(250, 500) == "mostly add-on code" and Stall.Share(nil, 500) == nil, "whose time a long frame was, by the add-ons' share of it")
    local crash = ErrorCatcher.SessionUtils.CrashEntry({ wall = 1000, gameClock = 500, age = 1583, long = { n100 = 9, runs = { { a = 1575, n = 9, hi = 2140, hiAdd = 3, sum = 5300, add = 40, d = 6100, scene = "gamepad_worldMap" } } } }, { wall = 1900, gameClock = 30 }, 7)
    check(crash.long == "the last run began 8 s before that save, scene gamepad_worldMap: 9 of 100 ms or more within 6.1 s, the longest 2140 ms, 5300 ms in all; add-on code took 40 ms of them (the game's own work)"
        and ErrorCatcher.SessionUtils.CrashLine(crash, tostring):find("; long frames: the last run began 8 s before that save, scene gamepad_worldMap: 9 of 100 ms or more", 1, true) ~= nil, "a crash is kept with the last run of long frames before it, and /ec crashes words it: " .. tostring(crash.long))
    check(Stall.LastRunWords({ age = 5, long = { runs = {} } }) == "no run of them kept" and Stall.LastRunWords({ age = 5 }) == nil and ErrorCatcher.SessionUtils.CrashEntry({ wall = 1000, gameClock = 500, age = 5 }, { wall = 1900, gameClock = 30 }, 8).long == nil,
        "a record without a run says so; one of an earlier version says nothing")
    check(Stall.Keeps({ n = 1, hi = 249 }) == false and Stall.Keeps({ n = 1, hi = 250 }) and Stall.Keeps({ n = 3, hi = 100 }) and Stall.IsLine({ n = 4, hi = 300, sum = 990 }) == false and Stall.IsLine({ n = 4, hi = 300, sum = 1000 }) and Stall.IsLine({ n = 1, hi = 500, sum = 500 }),
        "which runs the record keeps and which are a line")
end

-- ------------------------------------------------------------------ saved variables seen written
-- What makes a console write the saved variables in play is not known, and a crash leaves what the last
-- write held (2026-11-30 to 12-03: four crash records ended the very second the map or another menu opened).
-- The game gives the room the saved variables take on disk: read every five seconds, a figure that moved is
-- a write seen, and what came just before it is counted.
do
    local Disk = ErrorCatcher.DiskUtils
    local function diskTick() if updates[DISK_UPDATE] then updates[DISK_UPDATE]() end end
    -- a figure that stands still across two loading screens is not read live: one line, and it is read no more
    check(updates[DISK_UPDATE] ~= nil and type(record().disk) == "table", "the room the saved variables take on disk is read every five seconds")
    local start = #lines
    diskTick()
    for _ = 1, 2 do fire(EVENT_PLAYER_DEACTIVATED); pass(8); fire(EVENT_PLAYER_ACTIVATED, false); pass(5); diskTick(); pass(5); diskTick(); pass(5); diskTick() end
    check(count("saved variables on disk: the figure stood still across two loading screens (13.060 MB), where the game writes them: it is not read live here, so a write cannot be seen this way; it is read no more") == 1
        and updates[DISK_UPDATE] == nil and record().disk.still == true, "a figure that stands still across two loading screens is not live: one line, and the reading ends")
    -- live: a write at a loading screen is counted and no line
    ErrorCatcher.DiskActions.Start()
    local disk = record().disk
    start = #lines
    diskTick()
    fire(EVENT_PLAYER_DEACTIVATED); pass(8); world.disk = 13.064; fire(EVENT_PLAYER_ACTIVATED, false); pass(2); diskTick()
    local quiet = true
    for index = start + 1, #lines do if lines[index]:find("saved variables", 1, true) then quiet = false end end
    check(disk.n == 1 and disk.loading == 1 and disk.ask == 1 and quiet and updates[DISK_UPDATE] ~= nil and disk.still == nil, "a write at a loading screen is counted, here as one that followed the request an arrival makes, and writes no line")
    for _ = 1, 2 do fire(EVENT_PLAYER_DEACTIVATED); pass(8); fire(EVENT_PLAYER_ACTIVATED, false); pass(5); diskTick(); pass(5); diskTick(); pass(5); diskTick() end
    check(updates[DISK_UPDATE] ~= nil, "once it moved it is live: loading screens that write nothing new do not end the reading")
    -- in play, after a scene was shown
    pass(61); ErrorCatcher.SessionActions.RequestSave(); pass(30); diskTick()
    SCENE_MANAGER:OnSceneStateChange({ GetName = function() return "gamepad_worldMap" end }, "showing", SCENE_SHOWN)
    pass(4); world.disk = 13.071; start = #lines; diskTick()
    check(#lines == start + 1 and lines[#lines]:find("saved variables were written to disk within the 5 s before this line (the figure for all add-ons moved 13.064 -> 13.071 MB), #2 seen this UI load: 4 s after scene gamepad_worldMap was shown, 34 s after the last priority save request | "
        .. ErrorCatcher.SessionActions.Age() .. " s after UI load, zone=", 1, true) == 1 and disk.n == 2 and disk.scene == 1 and disk.ask == 1 and disk.lastAge == ErrorCatcher.SessionActions.Age(),
        "a write in play is a line with what came before it: " .. lines[#lines])
    -- in play, with no scene shown just before, soon after a request
    pass(61); ErrorCatcher.SessionActions.RequestSave(); pass(5); world.disk = 13.07; diskTick()
    check(#lines == start + 2 and lines[#lines]:find("#3 seen this UI load: no scene shown in the 6 s before (the last was gamepad_worldMap, 70 s before), 5 s after the last priority save request | ", 1, true) ~= nil
        and disk.play == 1 and disk.ask == 2, "one with no scene shown before it says so, and one soon after a request is counted as that: " .. lines[#lines])
    ErrorCatcher.state.disk.lines = 14
    world.disk = 13.08; pass(5); diskTick(); world.disk = 13.09; pass(5); diskTick()
    check(#lines == start + 3 and lines[#lines]:find("(the last such line of this UI load; the record goes on counting)", 1, true) ~= nil and disk.n == 5, "fifteen lines a UI load; the count goes on")
    local kept = { wall = 1000, gameClock = 500, age = 1583, disk = { n = 7, loading = 4, scene = 2, play = 1, ask = 3, lastAge = 1426 } }
    local worded = table.concat((ErrorCatcher.SessionUtils.Previous(kept, { wall = 1028, gameClock = 528 }, tostring)), " // ")
    check(worded:find(" // saved variables were seen written to disk 7 times before that save (the figure on disk moved): 4 at a loading screen, 2 within 6 s of a scene being shown, 1 at neither; 3 of the 7 within 15 s of a priority save request; the last of them 1426 s in // ", 1, true) ~= nil,
        "the UI load after words the writes seen: " .. worded)
    check(Disk.RecordLine({ disk = { n = 0, loading = 0, scene = 0, play = 0, ask = 0 } }) == "no saved variables were seen written to disk before that save (the figure on disk never moved)"
        and Disk.RecordLine({ disk = { n = 0, still = true } }) == "saved variables written to disk could not be seen: the figure on disk is not read live" and Disk.RecordLine({}) == nil, "one that saw none says so, one whose figure is not live says that, an earlier version's record nothing")
    check(Disk.Kind(true, nil) == "loading" and Disk.Kind(false, 6) == "scene" and Disk.Kind(false, 6.5) == "play" and Disk.Kind(false, nil) == "play", "what a write is counted as")
    local before = #lines
    SLASH_COMMANDS["/ec"]("mem")
    check(#lines >= before + 5 and lines[before + 3]:find("long frames this UI load (", 1, true) == 1 and lines[before + 4]:find("saved variables were seen written to disk 5 times so far (the figure on disk moved): 1 at a loading screen, 1 within 6 s of a scene being shown, 3 at neither; ", 1, true) == 1,
        "/ec mem has both: " .. tostring(lines[before + 3]) .. " // " .. tostring(lines[before + 4]))
end

-- ------------------------------------------------------------------ whose it is: pure helpers, the warning, forced UI reloads, detail
do
    local Who, WhoActions = ErrorCatcher.WhoUtils, ErrorCatcher.WhoActions
    local sv
    local CONSOLE = "stack traceback:\n[C]: in function 'traceback'\npercache:/AddOnsManaged/1111/ErrorCatcher/ErrorCatcherGameUtils.lua:41: in function 'Traceback'\n"
        .. "percache:/AddOnsManaged/2222/LibAsync/LibAsync.lua:10: in function 'Run'\npercache:/AddOnsManaged/2222/LibAsync/LibAsync.lua:30: in function 'Step'\n"
        .. "percache:/AddOnsManaged/3333/AutoBindSetItems_1.16.5/Main.lua:4: in function 'Init'\n/EsoUI/Ingame/Globals/Globals.lua:12: in function <(main chunk)>"
    local first, second = Who.Owners(CONSOLE, "ErrorCatcher")
    check(first == "LibAsync" and second == "AutoBindSetItems_1.16.5" and Who.Key(first, second) == "LibAsync<AutoBindSetItems_1.16.5" and Who.Key("TravelWheel", "LibAsync") == "TravelWheel" and Who.Key(nil, nil) == nil,
        "the add-ons on a console's stack, innermost first, this add-on left out; a library is kept with its caller")
    first, second = Who.Owners("stack traceback:\nuser:/AddOns/MapPins/MapPins.lua:9: in function 'Draw'\n/EsoUI/PregameAndIngame/AddOns/Gamepad/AddOnManager.lua:3: in function 'Show'", "ErrorCatcher")
    check(first == "MapPins" and second == nil and Who.Owners("stack traceback:\n/EsoUI/PregameAndIngame/AddOns/Gamepad/AddOnManager.lua:3: in function 'Show'", "ErrorCatcher") == nil
        and Who.Owners(nil, "ErrorCatcher") == nil, "a PC's paths read too, and the game's own add-on manager is no add-on")

    -- the game's warning inside an add-on's callback names that add-on; the record keeps it for the UI load after
    local calls, start = ErrorCatcher.state.who.calls, #lines
    calls.active = "TSCPriceFetcher2"
    world.pool = 61.9
    fire(EVENT_LUA_ERROR, "Low Add-On memory: 85 MB/100 MB.\nConsider disabling some Add-Ons.", 2)
    calls.active = nil
    local warned = nil
    for index = start + 1, #lines do if lines[index]:find("at that warning: ", 1, true) == 1 then warned = lines[index] end end
    check(warned ~= nil and warned:find("the game's warning said 85 MB ", 1, true) ~= nil and warned:find(" s in, the pool read 61.9 then, inside a callback of TSCPriceFetcher2; a collection then took it to 61.9 (Lua heap ", 1, true) ~= nil
        and record().warn.during == "TSCPriceFetcher2" and record().warn.mb == 85,
        "the game's warning names the add-on whose callback it came in: " .. tostring(warned))
    ErrorCatcher.state.savedVars.collect = false
    local collects = ErrorCatcher.state.who.collects
    fire(EVENT_LUA_ERROR, "Low Add-On memory: 86 MB/100 MB.\nConsider disabling some Add-Ons.", 2)
    check(ErrorCatcher.state.who.collects == collects and record().warn.after == nil and record().warn.last == (not noTrust and "Outer" or nil), "/ec collect off: no collection, and between callbacks the last one is named")
    ErrorCatcher.state.savedVars.collect = nil
    do
        -- a collection takes its time out of the frame's: none in a frame the add-ons have nearly used up
        local cpuWas = cpu.now
        collects = ErrorCatcher.state.who.collects
        cpu.now = 850
        fire(EVENT_LUA_ERROR, "Low Add-On memory: 87 MB/100 MB.\nConsider disabling some Add-Ons.", 2)
        check(ErrorCatcher.state.who.collects == collects and record().warn.after == nil and lines[#lines]:find("; no collection, with 850 ms of add-on time in the frame", 1, true) ~= nil,
            "at a warning in a frame the add-ons have nearly used up no collection is run, and the line says so: " .. lines[#lines])
        cpu.now = 700
        fire(EVENT_LUA_ERROR, "Low Add-On memory: 88 MB/100 MB.\nConsider disabling some Add-Ons.", 2)
        check(ErrorCatcher.state.who.collects == collects + 1 and record().warn.after ~= nil, "with 700 ms behind it, one pass")
        cpu.now = cpuWas
        -- the files' line says what came between the first load event and this add-on's own
        local files = ErrorCatcher.state.who.files
        files.tail, files.early = 1.25, 0.5
        local described = (WhoActions.DescribeFiles() or { "" })[1]   -- as released the files are not followed
        files.tail, files.early = 0, 0
        check(described:find("; +0.5 MB before any add-on was seen on the stack; then +1.2 MB up to this add-on's own load event (load events and saved variables of the add-ons before it)", 1, true) ~= nil
            or described:find("; then +1.3 MB up to this add-on's own load event", 1, true) ~= nil, "the files' line with what no add-on's file took: " .. described)
    end

    -- while a login lasts: a collection when the pool stands ten megabytes above where the last one left it
    if not asShipped then   -- as released no floor is set, so OnPool runs none
        local who = ErrorCatcher.state.who
        local easesWas, floorWas, poolWas, cpuWas, easedWas = who.eases, who.easeFloor, world.pool, cpu.now, record().eased
        who.easeFloor, who.eases, record().eased = 40, 0, nil
        start = #lines
        world.pool = 49.9; WhoActions.OnPool(49.9)
        check(#lines == start and who.eases == 0, "under the step no collection is run")
        world.pool, cpu.now = 51, 301; WhoActions.OnPool(51)
        check(#lines == start and who.eases == 0 and who.easeFloor == 40, "nor in a frame the add-ons have taken much of: the next frame asks again")
        cpu.now = 100; WhoActions.OnPool(51)
        check(#lines == start + 1 and lines[#lines]:find(" s after UI load, with the add-on pool 11.0 MB above this add-on's load event: took it from 51.0 to 51.0 MB (Lua heap ", 1, true) ~= nil
            and lines[#lines]:find("collection ", 1, true) == 1 and who.eases == 1 and who.easeFloor == 51 and record().eased[1].from == 51 and record().eased[1].to == 51,
            "a step above this add-on's load event the collector is run, and the line says what it gave back: " .. lines[#lines])
        world.pool = 60.9; WhoActions.OnPool(60.9)
        check(who.eases == 1, "the next is measured from where that one left the pool")
        world.pool = 61.5; WhoActions.OnPool(61.5)
        check(who.eases == 2 and lines[#lines]:find("MB above the collection before: took it from 61.5 to ", 1, true) ~= nil, "and says so: " .. lines[#lines])
        sv = ErrorCatcher.state.savedVars
        sv.collect = false; world.pool = 80; WhoActions.OnPool(80)
        check(who.eases == 2 and who.easeFloor == nil, "/ec collect off stops these too")
        sv.collect = nil
        who.easeFloor, who.eases = 40, 3; WhoActions.OnPool(80)
        check(who.eases == 3 and who.easeFloor == nil and #lines == start + 2, "three a UI load at most")
        check(Who.EasedWords({ { age = 3, from = 51, to = 44.2 }, { age = 5, from = 55, to = 54.9 } }) == "collections run in it (add-on pool, MB): 3 s in 51.0 -> 44.2, 5 s in 55.0 -> 54.9"
            and Who.EasedWords({}) == nil and Who.EasedWords(nil) == nil, "the collections of a record as words")
        who.eases, who.easeFloor, world.pool, cpu.now, record().eased = easesWas, floorWas, poolWas, cpuWas, easedWas
    end

    -- the record's work by add-on, worded by the UI load after; and the forced UI reloads kept past the log's reach
    local killed = { loadNumber = 163, version = "0.10.0", character = "Afterlife", zone = "Broken Light Temple", wall = 1000, gameClock = 500, age = 4, used = 61.9, high = 66.9, heap = 115,
        whoBase = 31.2, who = { TSCPriceFetcher2 = { n = 3, up = 21, net = 20.5, heap = 2, ms = 310, big = 18, at = EVENT_PLAYER_ACTIVATED }, RideAlong = { n = 1, up = 0.1, net = 0.1, heap = 0.1, ms = 2, big = 0.1, at = "zo_callLater" } },
        warn = { mb = 85, age = 4, read = 61.9, during = "TSCPriceFetcher2", after = 57.5 }, eased = { { age = 2, from = 42, to = 41.5 } }, askWall = 990, savesStarted = 1, savesCompleted = 1 }
    local whoLine = WhoActions.RecordLine(killed)
    check(whoLine == "its work by add-on, from this add-on's load event to that save: add-on pool +30.7 MB, +20.6 MB inside the callbacks of add-ons; outside them +10.1: TSCPriceFetcher2 +20.5 (Lua heap +2.0, 310 ms, 3 calls, +18.0 in one at EVENT_PLAYER_ACTIVATED); 1 more +0.1 together; most add-on time: TSCPriceFetcher2 310 ms",
        "a record's shares as the UI load after words them: " .. tostring(whoLine))
    local previous = Session.Previous(killed, { wall = 1029, gameClock = 529 }, function(stamp) return "wall+" .. stamp end, { brief = true, who = whoLine })
    local joined = table.concat(previous, " // ")
    check(joined:find(" // in it the game's warning said 85 MB 4 s in, the pool read 61.9 then, inside a callback of TSCPriceFetcher2; a collection then took it to 57.5 // collections run in it (add-on pool, MB): 2 s in 42.0 -> 41.5 // its work by add-on, from this add-on's load event to that save: ", 1, true) ~= nil
        and joined:find(" // that save came 10 s after the last priority save request // ", 1, true) ~= nil and joined:find("it ended by a UI reload with no logout and no reload call seen", 1, true) ~= nil,
        "the record of a UI load the game ended says what the warning found and whose work the memory was; how stale it is stays without the detail: " .. joined)
    check(WhoActions.RecordLine({ wall = 1, gameClock = 1 }) == nil and WhoActions.RecordLine(nil) == nil and Who.WarnWords(nil) == nil, "an earlier version's record has neither")
    sv = ErrorCatcher.state.savedVars
    sv.forced, sv.forcedCount = { WhoActions.ForcedEntry(killed, 8) }, 8
    local forcedLines = ErrorCatcher.SessionActions.DescribeForced()
    check(#forcedLines == 1 and forcedLines[1]:find("forced UI reload #8 on record: wall+" .. (1000 - 1795000000) .. ", Afterlife in Broken Light Temple, 4 s into UI load #163; add-on pool read 61.9 MB (highest 66.9), Lua heap 115.0; the game's warning said 85 MB 4 s in, the pool read 61.9 then, inside a callback of TSCPriceFetcher2; a collection then took it to 57.5; collections run in it (add-on pool, MB): 2 s in 42.0 -> 41.5; work by add-on: add-on pool +30.7 MB, ", 1, true) == 1,
        "a forced UI reload on record, as /ec forced and an export word it: " .. tostring(forcedLines[1]))
    start = #lines
    check(LibConsoleLogger:Export() == true and count("forced UI reload #8 on record: ") == 1 and #lines == start + 3 and lines[start + 2]:find("files: add-on pool +1.0 MB while ", 1, true) == 1, "every export of the library begins by wording the forced UI reloads on record")
    LibConsoleLogger:Export()
    check(count("forced UI reload #8 on record: ") == 1, "once in five minutes, however often an export is asked for")
    start = #lines
    SLASH_COMMANDS["/ec"]("forced"); SLASH_COMMANDS["/ec"]("files"); SLASH_COMMANDS["/ec"]("who")
    check(lines[start + 1]:find("forced UI reload #8 on record: ", 1, true) == 1 and lines[start + 2]:find("files: add-on pool +1.0 MB while ", 1, true) == 1
        and lines[#lines]:find(noTrust and "no callback of an add-on was followed on this UI load" or "work by add-on this login: add-on pool +5.0 MB, ", 1, true) == 1, "/ec forced, /ec files and /ec who word them on request: " .. lines[#lines])

    -- detail: the lines about untrusted buttons, merchants and saves are written only with /ec detail on
    local Detail = ErrorCatcher.LogUtils.Detail
    start = #lines
    SLASH_COMMANDS["/ec"]("detail off")
    Detail.Line("a line of detail"); local wrote = Detail.Once("detail:key", "a line of detail, once")
    check(#lines == start + 1 and wrote == false and Detail.Seen("detail:key") and not ErrorCatcher.LogUtils.DetailOn(), "with the detail off its lines are not written, and what leads to one is worked out once")
    SLASH_COMMANDS["/ec"]("detail on")
    local onceLines = ErrorCatcher.state.loggedCount
    ErrorCatcher.state.loggedCount = 0   -- the harness has written its 300 distinct lines by now: counted anew for this one
    Detail.Line("a line of detail"); wrote = Detail.Once("detail:other", "a line of detail, once")
    ErrorCatcher.state.loggedCount = onceLines
    check(#lines == start + 4 and wrote == true and lines[#lines] == "a line of detail, once", "with it on they are")
    SLASH_COMMANDS["/ec"]("who off")
    check(sv.who == false and not calls.measuring, "/ec who off is kept: the callbacks are left alone from the next UI load on")
    sv.who = nil
end

-- A saved string of 2000 bytes fails the whole save on a console: nothing this add-on saves comes near it.
local longest = 0
local function walk(value, seen)
    if type(value) == "string" then longest = math.max(longest, #value)
    elseif type(value) == "table" and not seen[value] then
        seen[value] = true
        for key, inner in pairs(value) do walk(key, seen); walk(inner, seen) end
    end
end
walk(ErrorCatcher.state.savedVars, {})
check(longest > 0 and longest < 500, "the longest string in the saved variables is " .. longest .. " bytes")

-- DUMP=1 prints every line the add-on wrote, to read the log as it would arrive
if os.getenv("DUMP") then for _, written in ipairs(lines) do print("  log  " .. written) end end
if asShipped then
    local function need(cond, msg)
        print((cond and "  ok   " or "  FAIL ") .. msg)
        if not cond then failures = failures + 1 end
    end
    need(count("internal error") == 0, "as released no step of the add-on fails: " .. tostring(has("internal error")))
    need(untouchedAfterFiles, "its files leave the globals without a metatable and the event manager's registering functions the game's own")
    need(getmetatable(_G) == nil and EVENT_MANAGER.RegisterForEvent == gameRegisterForEvent and EVENT_MANAGER.RegisterForUpdate == gameRegisterForUpdate,
        "and so they are at the end")
    need(fullCollections == 0, "no collection is run: " .. fullCollections)
    local begins = 0
    for _, written in ipairs(lines) do
        if written:find("files: ", 1, true) == 1 or written:find("login work by add-on", 1, true) == 1 or written:find("collection ", 1, true) == 1 then begins = begins + 1 end
    end
    need(begins == 0, "no line of the files' shares, the callbacks' or a collection is written")
    need(has("at that warning: ") ~= nil and has("memory (") ~= nil and has("insecure call 'PickupInventoryItem' at ") ~= nil,
        "the game's warning, the memory and an insecure call are lines as before")
    need(has("Lua heap by add-on loaded after this one, MB") ~= nil and has("add-on time by add-on loaded after this one, ms") ~= nil,
        "and the figures per load event are written without the detail, as where callbacks are not followed")
    print("  " .. #lines .. " lines written over the whole harness as released")
elseif detailOff then
    local function need(cond, msg)
        print((cond and "  ok   " or "  FAIL ") .. msg)
        if not cond then failures = failures + 1 end
    end
    need(count("internal error") == 0, "without the detail no step of the add-on fails: " .. tostring(has("internal error")))
    need(has("files: add-on pool +1.0 MB while ") ~= nil and has("login work by add-on, from this add-on's load event to ") ~= nil
        and has("at that warning: ") ~= nil and has("memory (") ~= nil, "the lines of the hunt are written without it")
    need(has("insecure call 'PickupInventoryItem' at ") ~= nil, "an insecure call is a line either way")
    need(count("saved variables were written to disk within") == 0 and count("sell receipts") == 0, "and the lines of detail are not (a scan asked for by /ec scan is)")
    print("  " .. #lines .. " lines written over the whole harness without the detail")
end
print(failures == 0 and "ALL CHECKS PASSED" or (failures .. " CHECK(S) FAILED"))
os.exit(failures == 0 and 0 or 1)
