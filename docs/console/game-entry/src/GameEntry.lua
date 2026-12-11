-- GameEntry: have the game's own entry points run one of the game's own functions on data you supply, so the
-- engine counts the call as the game's and not as an add-on's.
--
-- Read first: docs/console/running-game-code-as-the-game.md (the rule, what was tried and failed, the guards).
--
-- Proven on PlayStation 5, 2026-12-10, game 12.1.x (live API 101051; the esoui source read was 12.0.5 / API
-- 101050), with guild history requests: the requests made this way carried none of the game's "from add-on" flags
-- and were answered every ~2.2 s instead of once per 240 s. The offline test (test/run.lua) runs these functions
-- against the game's own Lua files from esoui; it proves the mechanics, not the engine's trust rule.
--
-- Nothing here calls or reads a private or protected function. Every name used is a plain Lua table or function
-- of the game's UI (ZO_MostRecentEventHandler, DIRECTIONAL_INPUT, ZO_CallbackObject, GuiRoot) or EVENT_MANAGER.
--
--   GameEntry.List(callbackObject, eventName, gameFunction, argument, priority) -> unlist()
--       Technique 1. The game's own FireCallbacks(eventName, ...) then calls gameFunction(argument, ...).
--   GameEntry.RunOnNextFrame(object) -> handle
--       Technique 2. The game's next frame calls object:UpdateDirectionalInput(deltaS), every frame until
--       GameEntry.Pull(object). Set object.UpdateDirectionalInput to a game function.
--   GameEntry.CallOnNextFrame(gameFunction, argumentLists, onDone, timeoutMs) -> handle
--       Technique 3. The game's next frame calls gameFunction(unpack(argumentLists[k])) for each k, once.
--       onDone(ran) is called from an add-on update afterwards: ran is false when the call did not happen
--       within timeoutMs (default 1000) and the caller was taken out by hand.
--   GameEntry.Called(handle) -> true once the game's frame has run a CallOnNextFrame handle
--   GameEntry.Pull(object)     takes an object out of DIRECTIONAL_INPUT's lists by hand (safe at any time)

GameEntry = GameEntry or {}
local GameEntry = GameEntry

local WATCH_PREFIX = "GameEntry_Watch_"
local nextWatch = 0

-- DIRECTIONAL_INPUT keeps three lists (zo_directionalinput.lua:54-63): inputObjects and inputControls side by
-- side, and queuedActivationOperations for (de)activations asked for while its update runs. Deactivate only
-- queues while `updating` is set (:88-92), and `updating` stays set for ever if an object's update throws
-- (:152-170 has no protection), so removal by hand is the dependable way out.
function GameEntry.Pull(object)
    local input = DIRECTIONAL_INPUT
    local objects, controls, queued = input.inputObjects, input.inputControls, input.queuedActivationOperations
    for i = #objects, 1, -1 do
        if objects[i] == object then
            table.remove(objects, i)
            table.remove(controls, i)
        end
    end
    for i = #queued, 1, -1 do
        if queued[i].object == object then
            table.remove(queued, i)
        end
    end
end

-- Technique 1: a callback object's listeners are { function, argument } pairs (zo_callbackobject.lua:23-61),
-- each called as function(argument, ...) by FireCallbacks (:109-149). Registering a GAME function with a table of
-- yours as the argument is a table insert; the game's own FireCallbacks then makes the call.
function GameEntry.List(callbackObject, eventName, gameFunction, argument, priority)
    callbackObject:RegisterCallback(eventName, gameFunction, argument, priority)
    return function()
        callbackObject:UnregisterCallback(eventName, gameFunction, argument)
    end
end

-- Technique 2: the game's frame update calls object:UpdateDirectionalInput(deltaS) on every activated object
-- (zo_directionalinput.lua:152-176). Activate needs a control for ordering; GuiRoot is the game's root window.
function GameEntry.RunOnNextFrame(object)
    DIRECTIONAL_INPUT:Activate(object, GuiRoot)
    return object
end

function GameEntry.Called(handle)
    return handle ~= nil and handle.events ~= nil and #handle.events == 0
end

-- Technique 3: ZO_MostRecentEventHandler.OnUpdate (zo_mostrecenteventhandler.lua:38-43) calls
-- self.handlerFunction(unpack(eventInfo)) for each entry of self.events, then empties self.events. Used as the
-- UpdateDirectionalInput of a table of yours, the game's next frame calls the function you name once per list of
-- arguments. The extra deltaS argument the frame passes lands in OnUpdate's unused second parameter.
-- A result comes back only through a table the called function writes to (pass one in the argument list).
function GameEntry.CallOnNextFrame(gameFunction, argumentLists, onDone, timeoutMs)
    local caller = {
        UpdateDirectionalInput = ZO_MostRecentEventHandler.OnUpdate,
        handlerFunction = gameFunction,
        events = argumentLists,
    }
    GameEntry.RunOnNextFrame(caller)

    -- An add-on update of our own watches for the list to empty and takes the caller out again. It calls no game
    -- function, so it being an add-on's entry costs nothing.
    nextWatch = nextWatch + 1
    local name = WATCH_PREFIX .. nextWatch
    local startedMs = GetFrameTimeMilliseconds()
    local limitMs = timeoutMs or 1000
    EVENT_MANAGER:RegisterForUpdate(name, 0, function()
        local ran = GameEntry.Called(caller)
        if ran or GetFrameTimeMilliseconds() - startedMs > limitMs then
            EVENT_MANAGER:UnregisterForUpdate(name)
            GameEntry.Pull(caller)
            if onDone then
                onDone(ran)
            end
        end
    end)
    return caller
end
