-- GuildHistoryExample: guild trader history asked for by the game's own code, with no screen open.
-- The worked case of docs/console/running-game-code-as-the-game.md. Depends only on GameEntry.lua and the game.
--
-- Proven on PlayStation 5, 2026-12-10, live API 101051, by the private add-on this was cut from: requests made
-- by both routes below carried none of the "from add-on" flags and were answered ~2.2 s apart (34 answers in
-- 77 s, about 500 sales an answer), where a request the add-on makes itself is answered once per 240 s.
-- This file is that code rewritten to stand alone. As written here it has been syntax-checked and run offline
-- (test/run.lua: both routes and /gameentry stop, on the game's own guild history classes with the engine's
-- request functions stood in); this exact file has not been run on a console. Read the game's source at your API version before relying on any line number below.
--
-- Slash commands (type them in chat):
--   /gameentry windows <guildIndex>   one request per day for the last three days, made and asked by the game
--   /gameentry fill <guildIndex>      the game's own page refresh on a stand-in, answer after answer
--   /gameentry stop                   take every listing off again
--
-- Every line it logs goes through Log() below: to LibConsoleLogger when it is installed, else to chat.

local NAME = "GameEntryExample"
local CATEGORY = GUILD_HISTORY_EVENT_CATEGORY_TRADER
local DAY = 86400
local UPDATE = "CategoryUpdated"     -- GUILD_HISTORY_MANAGER fires it from its own event handler
local FIRST = 1                      -- a listener with a priority runs ahead of those without (zo_callbackobject.lua:54-60)

local logger = nil
local function Log(text)
    local lib = rawget(_G, "LibConsoleLogger")
    if lib and not logger then
        logger = lib:For(NAME)
    end
    if logger then
        logger:Log(text)
    else
        d("[" .. NAME .. "] " .. text)
    end
end

-- The witness: the engine's own flags on the request (ESOUIDocumentation.txt, GuildHistoryRequestFlags).
-- Read them; never assume which lane a request went into.
local function Whose(requestId)
    if not requestId or requestId == 0 then
        return "no request"
    end
    local flags = GetGuildHistoryRequestFlags(requestId)
    local has = ZO_FlagHelpers.MaskHasFlag
    if has(flags, GUILD_HISTORY_REQUEST_FLAG_CREATED_FROM_ADDON) or has(flags, GUILD_HISTORY_REQUEST_FLAG_QUEUED_FROM_ADDON)
        or has(flags, GUILD_HISTORY_REQUEST_FLAG_RESPONSE_PENDING_FROM_ADDON) then
        return "the add-on's (slow lane, 240 s)"
    end
    return "the game's own"
end

-------------------------------------------------------------------------------------------------------------------
-- Route A: any game function with any arguments, once (technique 3).
-- ZO_GuildHistoryRequest.Initialize(self, guildId, category, newestTimeS, oldestTimeS) writes
-- self.requestId = CreateGuildHistoryRequest(...) (guildhistory_data.lua:7-13); RequestMoreEvents(self, queue)
-- calls RequestMoreGuildHistoryEvents(self.requestId, queue) (:47-50). Plain tables stand in for `self`.
-------------------------------------------------------------------------------------------------------------------
local function AskWindows(guildId)
    local now = GetTimeStamp()
    local requests, makeArgs = {}, {}
    for day = 1, 3 do
        requests[day] = {}
        makeArgs[day] = { requests[day], guildId, CATEGORY, now - (day - 1) * DAY, now - day * DAY }
    end
    GameEntry.CallOnNextFrame(ZO_GuildHistoryRequest.Initialize, makeArgs, function(made)
        if not made then
            Log("windows: the game's frame did not make the requests within a second; nothing was asked")
            return
        end
        local askArgs = {}
        for k = 1, #requests do
            askArgs[k] = { requests[k], true }
            Log("windows: request " .. k .. " made, id " .. tostring(requests[k].requestId) .. ", " .. Whose(requests[k].requestId))
        end
        GameEntry.CallOnNextFrame(ZO_GuildHistoryRequest.RequestMoreEvents, askArgs, function(asked)
            for k = 1, #requests do
                Log("windows: request " .. k .. (asked and " asked, " or " NOT asked, ") .. Whose(requests[k].requestId))
            end
        end)
    end)
end

-------------------------------------------------------------------------------------------------------------------
-- Route B: the game's own page refresh, ZO_GuildHistory_Shared.FilterScrollList (guildhistory_shared.lua:179-291),
-- run on a stand-in for the game's history screen, kicked once by the game's frame (technique 2) and then run again
-- by every answer through GUILD_HISTORY_MANAGER's "CategoryUpdated" listeners (technique 1).
-- The stand-in carries every field FilterScrollList and RefreshLoadingSpinner (:329-343) read, and the game's own
-- functions for the methods they call. Its one function of ours, SetShowLoadingSpinner, is the last thing the
-- refresh reaches (:290, :342), after the request: it is where we learn the call ran.
-- A page with no rows makes the refresh ask for the next older events (:271-275, :281-286), so the game fills the
-- guild's history from whatever it holds, newest first.
-------------------------------------------------------------------------------------------------------------------
local stand = nil
local unlist = nil
local unlistAhead = nil
local kicked = false

local function OnRefreshRan()
    if kicked then
        kicked = false
        GameEntry.Pull(stand)                 -- the kick is a one-off: out of the frame's list within its own call
    end
    local request = stand:GetRequestForSelection()
    Log("fill: the game's refresh ran; its request is " .. Whose(request:GetRequestId()))
end

local function MakeStand(guildId)
    local shared = ZO_GuildHistory_Shared
    return {
        guildId = guildId,
        selectedEventCategory = CATEGORY,
        selectedSubcategoryIndex = 1,
        autoRequestEnabled = true,
        totalNumEvents = 0,                   -- no rows: the refresh asks for older events
        currentPage = 1,
        cachedEventIndicesByPage = {},
        list = { data = {} },
        entryDataPool = ZO_ObjectPool:New(ZO_EntryData, ZO_ObjectPool_DefaultResetObject),
        GetRequestForSelection = shared.GetRequestForSelection,   -- the game's own
        RefreshLoadingSpinner = shared.RefreshLoadingSpinner,     -- the game's own
        UpdateDirectionalInput = shared.FilterScrollList,         -- what the game's frame runs on a kick
        SetShowLoadingSpinner = OnRefreshRan,                     -- ours, reached last
    }
end

local function Stop()
    if unlist then unlist(); unlist = nil end
    if unlistAhead then unlistAhead(); unlistAhead = nil end
    if stand then GameEntry.Pull(stand) end
    kicked = false
end

local function Fill(guildId)
    Stop()
    stand = MakeStand(guildId)
    -- Ahead of the refresh at every answer: keep the stand on an empty page so each answer asks for more.
    unlistAhead = GameEntry.List(GUILD_HISTORY_MANAGER, UPDATE, function()
        stand.totalNumEvents, stand.currentPage = 0, 1
    end, nil, FIRST)
    unlist = GameEntry.List(GUILD_HISTORY_MANAGER, UPDATE, ZO_GuildHistory_Shared.FilterScrollList, stand)
    kicked = true
    GameEntry.RunOnNextFrame(stand)
    -- Guard: a throw inside the game's refresh leaves the stand in the frame's list for ever.
    zo_callLater(function()
        if kicked then
            kicked = false
            GameEntry.Pull(stand)
            Log("fill: the kick did not come back within a second; taken out by hand")
        end
    end, 1000)
end

local function GuildIdFrom(text)
    local index = tonumber(text) or 1
    return GetGuildId(index)
end

SLASH_COMMANDS["/gameentry"] = function(text)
    local verb, rest = zo_strsplit(" ", text or "")
    if verb == "windows" then
        AskWindows(GuildIdFrom(rest))
    elseif verb == "fill" then
        Fill(GuildIdFrom(rest))
    elseif verb == "stop" then
        Stop()
        Log("stopped")
    else
        Log("usage: /gameentry windows <guildIndex> | fill <guildIndex> | stop")
    end
end
