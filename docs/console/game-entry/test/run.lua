-- Offline test of GameEntry.lua and GuildHistoryExample.lua against the game's own Lua files (the esoui source).
--
--   ESOUI=env/reference/esoui/esoui luajit -joff docs/console/game-entry/test/run.lua
--
-- It loads the game's real ZO_Object, ZO_CallbackObject, ZO_MostRecentEventHandler and DIRECTIONAL_INPUT, with
-- stand-ins only for the engine functions those files call at load or per frame. It proves the mechanics: which
-- function the game's code calls, with which arguments, how often, and how an object gets out of the frame's list.
-- It cannot prove the engine's trust rule (whose a call is counted): only a console shows that.

local ESOUI = os.getenv("ESOUI") or "env/reference/esoui/esoui"
local SELF = arg and arg[0] or ""
local HERE = SELF:match("^(.*)/test/run%.lua$") or (SELF == "test/run.lua" and ".") or "docs/console/game-entry"

local failures, passes = 0, 0
local function check(cond, what)
    if cond then
        passes = passes + 1
    else
        failures = failures + 1
        print("FAIL " .. what)
    end
end

-- Engine stand-ins: only what the loaded files touch.
local frameMs = 0
local updates = {}
EVENT_MANAGER = {
    RegisterForUpdate = function(_, name, _, fn) updates[name] = fn end,
    UnregisterForUpdate = function(_, name) updates[name] = nil end,
    RegisterForEvent = function() end,
}
WINDOW_MANAGER = { CompareControlVisualOrder = function() return 0 end }
-- Controls are userdata in the engine: the stand-in is too, so a table-only guard fails here as on the console.
GuiRoot = newproxy(true)
getmetatable(GuiRoot).__index = { IsControlHidden = function() return false end }
function GetFrameTimeSeconds() return frameMs / 1000 end
function GetFrameTimeMilliseconds() return frameMs end
function WasGamepadLeftStickConsumedByOverlay() return false end
function GetCVar() return "0" end
function SetGamepadLeftStickConsumedByUI() end
function SetGamepadRightStickConsumedByUI() end

local function load(path)
    local chunk = assert(loadfile(path))
    chunk()
end
load(ESOUI .. "/libraries/globals/globalapi.lua")
load(ESOUI .. "/libraries/utility/baseobject.lua")
load(ESOUI .. "/libraries/utility/zo_tableutils.lua")
load(ESOUI .. "/libraries/utility/zo_callbackobject.lua")
load(ESOUI .. "/libraries/zo_mostrecenteventhandler/zo_mostrecenteventhandler.lua")
load(ESOUI .. "/libraries/zo_directionalinput/zo_directionalinput.lua")
load(HERE .. "/src/GameEntry.lua")

-- One game frame: every registered update runs, the game's DirectionalInput first, as the engine would.
local function frame()
    frameMs = frameMs + 16
    local input = updates["DirectionalInput"]
    if input then input() end
    for name, fn in pairs(updates) do
        if name ~= "DirectionalInput" then fn() end
    end
end

local function listed(object)
    for _, o in ipairs(DIRECTIONAL_INPUT.inputObjects) do
        if o == object then return true end
    end
    return false
end

-- Technique 3: any function, any arguments, once.
do
    local calls = {}
    local function gameFunction(target, a, b)
        calls[#calls + 1] = { a, b }
        target.written = a + b          -- a result comes back through a table the function writes to
    end
    local out1, out2 = {}, {}
    local doneWith = nil
    local handle = GameEntry.CallOnNextFrame(gameFunction, { { out1, 1, 2 }, { out2, 10, 20 } }, function(ran) doneWith = ran end)
    check(#calls == 0, "nothing is called before the game's frame")
    check(listed(handle), "the caller stands in DIRECTIONAL_INPUT's list")
    frame()
    check(#calls == 2 and calls[1][1] == 1 and calls[2][2] == 20, "the frame calls the function once per argument list")
    check(out1.written == 3 and out2.written == 30, "results come back through the tables passed in")
    check(GameEntry.Called(handle), "the game emptied the list, which says it ran")
    check(doneWith == true, "onDone(true) ran from the add-on's own update")
    check(not listed(handle), "the caller is out of the list again")
    frame()
    check(#calls == 2, "nothing runs on a later frame")
end

-- Technique 2: the frame calls object:UpdateDirectionalInput(deltaS); the object takes itself out within that call.
do
    local runs = 0
    local stand = {}
    stand.UpdateDirectionalInput = function(self, deltaS)
        runs = runs + 1
        check(self == stand and type(deltaS) == "number", "the frame passes the object as self, and deltaS")
        GameEntry.Pull(self)
    end
    GameEntry.RunOnNextFrame(stand)
    frame()
    frame()
    check(runs == 1, "a kick that pulls itself out runs once")
    check(not listed(stand), "the stand is out of the list again")
end

-- Technique 1: a game function listed with an argument of ours on a callback object.
do
    local object = ZO_CallbackObject:New()
    local seen = nil
    local function gameFunction(self, value) seen = { self = self, value = value } end
    local stand = {}
    local unlist = GameEntry.List(object, "Updated", gameFunction, stand)
    object:FireCallbacks("Updated", 42)
    check(seen and seen.self == stand and seen.value == 42, "FireCallbacks calls function(argument, ...)")
    seen = nil
    unlist()
    object:FireCallbacks("Updated", 43)
    check(seen == nil, "unlisted, it is not called again")

    -- A listener with a priority runs ahead of one without (zo_callbackobject.lua:54-60).
    local order = {}
    object:RegisterCallback("Ordered", function() order[#order + 1] = "plain" end)
    object:RegisterCallback("Ordered", function() order[#order + 1] = "first" end, nil, 1)
    object:FireCallbacks("Ordered")
    check(order[1] == "first" and order[2] == "plain", "a priority listener runs first")
end

-- Guard: a throw inside the frame's update leaves `updating` set and the object listed; Deactivate only queues.
do
    local bad = { UpdateDirectionalInput = function() error("missing field on the stand-in") end }
    GameEntry.RunOnNextFrame(bad)
    local ok = pcall(updates["DirectionalInput"])
    check(not ok, "the game's update throws with it")
    check(DIRECTIONAL_INPUT.updating == true, "updating stays set after the throw")
    DIRECTIONAL_INPUT:Deactivate(bad)
    check(listed(bad) and #DIRECTIONAL_INPUT.queuedActivationOperations == 1, "Deactivate only queued it")
    GameEntry.Pull(bad)
    check(not listed(bad) and #DIRECTIONAL_INPUT.queuedActivationOperations == 0, "Pull takes it out by hand")
    DIRECTIONAL_INPUT.updating = false
end

-- Guard: a call that never happens times out and is taken out by hand.
do
    local doneWith = nil
    local stuck = GameEntry.CallOnNextFrame(function() end, { { 1 } }, function(ran) doneWith = ran end, 50)
    local saved = updates["DirectionalInput"]
    updates["DirectionalInput"] = nil          -- the game's frame update does not run (as after a throw)
    for _ = 1, 5 do frame() end
    updates["DirectionalInput"] = saved
    check(doneWith == false, "onDone(false) after the timeout")
    check(not listed(stuck), "the stuck caller is out of the list")
end

-- GuildHistoryExample.lua, its two routes end to end, on the game's own guild history classes
-- (ingame/guildhistory/guildhistory_data.lua, guildhistory_manager.lua, guildhistory_shared.lua), with stand-ins for
-- the engine's guild history functions that record every request made and every request asked. The constants'
-- names are the game's (ESOUIDocumentation.txt, GuildHistory* enums); their values are the stand-in's own.
do
    local engine = { created = {}, asked = {}, flags = {}, events = {}, later = {}, chat = {} }
    local function enum(names, flags)
        for i, name in ipairs(names) do _G[name] = flags and 2 ^ (i - 1) or i end
    end
    enum({ "GUILD_HISTORY_EVENT_CATEGORY_ROSTER", "GUILD_HISTORY_EVENT_CATEGORY_ACTIVITY", "GUILD_HISTORY_EVENT_CATEGORY_MILESTONE",
        "GUILD_HISTORY_EVENT_CATEGORY_BANKED_ITEM", "GUILD_HISTORY_EVENT_CATEGORY_BANKED_CURRENCY", "GUILD_HISTORY_EVENT_CATEGORY_TRADER",
        "GUILD_HISTORY_EVENT_CATEGORY_AVA_ACTIVITY" })
    GUILD_HISTORY_EVENT_CATEGORY_ITERATION_BEGIN, GUILD_HISTORY_EVENT_CATEGORY_ITERATION_END = 1, 7
    enum({ "GUILD_HISTORY_EVENT_SUBCATEGORY_ALL", "GUILD_HISTORY_EVENT_SUBCATEGORY_DEPOSITS", "GUILD_HISTORY_EVENT_SUBCATEGORY_WITHDRAWALS",
        "GUILD_HISTORY_EVENT_SUBCATEGORY_PURCHASES", "GUILD_HISTORY_EVENT_SUBCATEGORY_HIRED_TRADER", "GUILD_HISTORY_EVENT_SUBCATEGORY_OWNERSHIP" })
    enum({ "GUILD_HISTORY_BANKED_ITEM_EVENT_ADDED", "GUILD_HISTORY_BANKED_ITEM_EVENT_REMOVED", "GUILD_HISTORY_BANKED_CURRENCY_EVENT_DEPOSITED",
        "GUILD_HISTORY_BANKED_CURRENCY_EVENT_WITHDRAWN", "GUILD_HISTORY_BANKED_CURRENCY_EVENT_KIOSK_BID", "GUILD_HISTORY_BANKED_CURRENCY_EVENT_KIOSK_BID_REFUND",
        "GUILD_HISTORY_BANKED_CURRENCY_EVENT_KIOSK_PURCHASED", "GUILD_HISTORY_BANKED_CURRENCY_EVENT_HERALDRY_EDITED" })
    enum({ "GUILD_HISTORY_REQUEST_FLAG_CHUNKS_DIRTY", "GUILD_HISTORY_REQUEST_FLAG_COMPLETE", "GUILD_HISTORY_REQUEST_FLAG_CREATED_FROM_ADDON",
        "GUILD_HISTORY_REQUEST_FLAG_QUEUED", "GUILD_HISTORY_REQUEST_FLAG_QUEUED_FROM_ADDON", "GUILD_HISTORY_REQUEST_FLAG_RESPONSE_PENDING",
        "GUILD_HISTORY_REQUEST_FLAG_RESPONSE_PENDING_FROM_ADDON" }, true)
    enum({ "GUILD_HISTORY_CATEGORY_UPDATE_FLAG_NEW_INFO", "GUILD_HISTORY_CATEGORY_UPDATE_FLAG_REFRESHED",
        "GUILD_HISTORY_CATEGORY_UPDATE_FLAG_RESPONSE_RECEIVED" }, true)
    enum({ "GUILD_HISTORY_DATA_READY_STATE_INVALID_REQUEST", "GUILD_HISTORY_DATA_READY_STATE_ON_COOLDOWN",
        "GUILD_HISTORY_DATA_READY_STATE_RESPONSE_PENDING", "GUILD_HISTORY_DATA_READY_STATE_READY" })
    EVENT_GUILD_HISTORY_CATEGORY_UPDATED = "EVENT_GUILD_HISTORY_CATEGORY_UPDATED"
    EVENT_MANAGER.RegisterForEvent = function(_, _, event, fn) engine.events[event] = fn end

    -- The engine's guild history functions: every request recorded; no events held, none up to date.
    local nextId = 100
    function CreateGuildHistoryRequest(guildId, category, newestTimeS, oldestTimeS)
        nextId = nextId + 1
        engine.created[#engine.created + 1] = { id = nextId, guildId = guildId, category = category, newest = newestTimeS, oldest = oldestTimeS }
        return nextId
    end
    function RequestMoreGuildHistoryEvents(requestId, queue)
        engine.asked[#engine.asked + 1] = { id = requestId, queue = queue }
        return GUILD_HISTORY_DATA_READY_STATE_RESPONSE_PENDING
    end
    function GetGuildHistoryRequestFlags(requestId) return engine.flags[requestId] or 0 end
    function IsGuildHistoryRequestComplete() return false end
    function IsGuildHistoryRequestTargetingEvents() return false end
    function TryCleanExistingGuildHistoryRequestParameters() end
    function GetNumGuildHistoryEvents() return 0 end
    function GetOldestGuildHistoryEventIndexForUpToDateEventsWithoutGaps() return nil end
    function GetNewestAndOldestRedactedGuildHistoryEventIds() return nil, nil end
    function DoesGuildHistoryEventCategoryHaveUpToDateEvents() return false end
    function ZO_ScrollList_GetDataList(list) return list.data end     -- as zo_templates/scrolltemplates.lua:1309-1311
    function GetGuildId(index) return 5000 + index end
    function GetTimeStamp() return 1765400000 end
    function zo_callLater(fn, ms) engine.later[#engine.later + 1] = { fn = fn, ms = ms } end
    function zo_strsplit(delimiter, text)                             -- the engine's SplitString (globalapi.lua:24)
        local parts = {}
        for part in string.gmatch(text, "[^" .. delimiter .. "]+") do parts[#parts + 1] = part end
        return unpack(parts)
    end
    function d(text) engine.chat[#engine.chat + 1] = text end
    function BitAnd(a, b) return bit.band(a, b) end                   -- the engine's; small flag values only
    function BitOr(a, b) return bit.bor(a, b) end
    SLASH_COMMANDS = {}

    load(ESOUI .. "/libraries/utility/zo_objectpool.lua")
    load(ESOUI .. "/common/zo_entrydata/zo_entrydata.lua")
    load(ESOUI .. "/ingame/guildhistory/guildhistory_data.lua")
    load(ESOUI .. "/ingame/guildhistory/guildhistory_manager.lua")
    load(ESOUI .. "/ingame/guildhistory/guildhistory_shared.lua")
    load(HERE .. "/src/GuildHistoryExample.lua")

    -- One game frame, as frame() above, with the add-on updates taken from a copy of the list: an update may
    -- register another (onDone of the first call asks the second).
    local function gameFrame()
        frameMs = frameMs + 16
        local input = updates["DirectionalInput"]
        if input then input() end
        local list = {}
        for name, fn in pairs(updates) do
            if name ~= "DirectionalInput" then list[#list + 1] = fn end
        end
        for _, fn in ipairs(list) do fn() end
    end
    local function frames(n)
        for _ = 1, n do
            local ok, err = pcall(gameFrame)
            if not ok then
                check(false, "a game frame threw: " .. tostring(err))
                DIRECTIONAL_INPUT.updating = false
                return
            end
        end
    end
    -- The game's answer to a request: the engine fires its event, the game's manager fires "CategoryUpdated".
    local function answer(guildId)
        engine.events[EVENT_GUILD_HISTORY_CATEGORY_UPDATED](EVENT_GUILD_HISTORY_CATEGORY_UPDATED, guildId,
            GUILD_HISTORY_EVENT_CATEGORY_TRADER, GUILD_HISTORY_CATEGORY_UPDATE_FLAG_RESPONSE_RECEIVED)
    end
    local function said(pattern)
        for _, line in ipairs(engine.chat) do
            if line:find(pattern) then return true end
        end
        return false
    end
    local leftBefore = #DIRECTIONAL_INPUT.inputObjects                -- what the earlier checks left listed
    local command = SLASH_COMMANDS["/gameentry"]
    check(type(command) == "function", "the example registers /gameentry")

    -- Route A: /gameentry windows 2 makes three requests, one a day, and asks each, all from the game's frame.
    local guildId = GetGuildId(2)
    command("windows 2")
    check(#engine.created == 0, "windows: nothing is made before the game's frame")
    frames(1)
    check(#engine.created == 3, "windows: the game's frame made three requests")
    local now, contiguous = GetTimeStamp(), true
    for day, r in ipairs(engine.created) do
        contiguous = contiguous and r.guildId == guildId and r.category == GUILD_HISTORY_EVENT_CATEGORY_TRADER
            and r.newest == now - (day - 1) * 86400 and r.oldest == now - day * 86400
    end
    check(contiguous, "windows: one request per day for the last three days, for that guild's trader history")
    engine.flags[engine.created[2].id] = GUILD_HISTORY_REQUEST_FLAG_QUEUED_FROM_ADDON   -- the witness must read the flags
    frames(3)
    check(#engine.asked == 3, "windows: the game's frame asked each request once")
    local askedIds = true
    for k, a in ipairs(engine.asked) do
        askedIds = askedIds and a.id == engine.created[k].id and a.queue == true
    end
    check(askedIds, "windows: each ask names its own request and queues it")
    check(said("request 1 asked, the game's own") and said("request 2 asked, the add%-on's"),
        "windows: the log reports whose each request is from the engine's flags")
    check(#DIRECTIONAL_INPUT.inputObjects == leftBefore, "windows: nothing of the example is left in the frame's list")

    -- Route B: /gameentry fill 1 runs the game's own FilterScrollList on the stand-in; each answer asks again.
    local fillGuild = GetGuildId(1)
    local before = #engine.asked
    command("fill 1")
    frames(1)
    check(#engine.asked == before + 1 and engine.asked[#engine.asked].queue == true, "fill: the game's refresh asked once, queued")
    check(engine.created[#engine.created].guildId == fillGuild and engine.created[#engine.created].newest == nil,
        "fill: the request is the game's own request for that guild (GetRequestForSelection)")
    check(said("fill: the game's refresh ran; its request is the game's own"), "fill: the add-on's spinner hook ran last and logged")
    check(#DIRECTIONAL_INPUT.inputObjects == leftBefore, "fill: the kick took the stand-in out of the frame's list")
    frames(2)
    check(#engine.asked == before + 1, "fill: the kick does not run again on later frames")
    for _ = 1, 3 do answer(fillGuild) end
    check(#engine.asked == before + 4, "fill: each answer makes the game's refresh ask again")
    local guard = engine.later[#engine.later]
    check(guard and guard.ms == 1000, "fill: a one-second guard is set for the kick")
    local chatBefore = #engine.chat
    guard.fn()
    check(#engine.chat == chatBefore, "fill: the guard finds the kick already back and does nothing")

    -- /gameentry stop takes every listing off: an answer then asks nothing.
    command("stop")
    answer(fillGuild)
    check(#engine.asked == before + 4, "stop: an answer after stop asks nothing")
    check(said("stopped"), "stop: logged")
end

print(string.format("%d passed, %d failed", passes, failures))
os.exit(failures == 0 and 0 or 1)
