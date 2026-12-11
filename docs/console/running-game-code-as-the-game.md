# Running the game's own code as the game

How an add-on gets the game to call one of the game's own functions from one of the game's own entry points, on data the add-on supplies, so that the engine counts the call as the game's and not as an add-on's. It was the hardest problem met in this workspace: about a dozen console rounds on one day, most of them failures, listed below so you need not repeat them.

**Proven on**: PlayStation, 2026-12-10, live game API 101051 (12.1.x); the game source read is 12.0.5 / API 101050 (`env/reference/esoui`), whose line numbers are cited. **Proven with**: guild history requests, whose flags say whose a request is. **Code**: [game-entry/src/GameEntry.lua](game-entry/src/GameEntry.lua) (the three techniques, standalone), [game-entry/src/GuildHistoryExample.lua](game-entry/src/GuildHistoryExample.lua) (the guild history case as an add-on, with its manifest), [game-entry/test/run.lua](game-entry/test/run.lua) (offline test against the game's own Lua: `ESOUI=env/reference/esoui/esoui luajit -joff docs/console/game-entry/test/run.lua` → `38 passed, 0 failed`: GameEntry.lua's three techniques and guards, and GuildHistoryExample.lua's two routes and its stop run on the game's own guild history classes, with the engine's request functions stood in). The example files are the proven code rewritten to stand alone; as rewritten they have passed the offline test and a syntax check, not a console run.

## The problem
Some public engine functions treat an add-on's call differently from the game's. Guild history is the case here: `CreateGuildHistoryRequest` and `RequestMoreGuildHistoryEvents` are public, but a request the engine counts as an add-on's waits in a queue for add-ons, one answer per 240 s (field: one answer every 240 s over two days of play held 2 of 28 days of a guild's sales). The game's own history screen asks every `GetGuildHistoryRequestMinCooldownMs()` (2 s), 13 to 500 events an answer. ZeniMax's description of the flag (esoui.com forums, thread 10724): `GUILD_HISTORY_REQUEST_FLAG_QUEUED_FROM_ADDON` "will be set if either the request was created by an add-on or if the call to RequestMoreEvents was fired from an add-on". The request's flags (`GetGuildHistoryRequestFlags(requestId)`: `..._CREATED_FROM_ADDON`, `..._QUEUED_FROM_ADDON`, `..._RESPONSE_PENDING_FROM_ADDON`) are the witness of whose a request is: log them.

## The rule the engine applies
The engine counts a call the game's or an add-on's by **the entry it came in through**: the handler the engine itself invoked to enter Lua. What the console showed:

| Entry | Function that made the request | Counted as | Shown |
|---|---|---|---|
| the add-on's own code | the add-on's | add-on | flags `created/queued (add-on)`, answered after 240 s |
| a handler the add-on set on its own control (`OnUpdate`) | the game's own `FilterScrollList`, only game functions on the stack | add-on | flagged "made by an add-on", answered 204 s later |
| the game's history screen, the player's own press | the game's | game | a guild's month in 43-132 s |
| the game's own event handler, with an add-on callback run and returned just before it in the same call | the game's | game | answered ~2 s apart |
| the game's own event handler or frame update, calling a game function the add-on listed (this technique) | the game's | game | "asked by the game's frame: the game counts the ask its own"; 34 answers in 77 s |

So calling a game function is not enough, and the functions on the stack do not decide it. The entry must be one the game registered.

## The technique
Lua tables carry no owner. Many of the game's entries end in a loop over a table of functions or objects. An add-on puts a **game** function into such a table, with a table of its own as the argument, and then calls nothing. When the game's entry runs, the game calls its own function on the add-on's data.

**1. A callback object's listeners** (`libraries/utility/zo_callbackobject.lua:23-61`: each listener is `{ function, argument }`; `FireCallbacks`, `:109-149`, calls `function(argument, ...)`). Registering is a table insert:
```lua
-- GUILD_HISTORY_MANAGER fires "CategoryUpdated" from its own handler of the guild history event
GUILD_HISTORY_MANAGER:RegisterCallback("CategoryUpdated", ZO_GuildHistory_Shared.FilterScrollList, stand)
```
Use it where a game event already happens when you need the call. A listener registered with a priority (4th argument) runs ahead of those without (`:54-60`): an add-on function there can prepare the stand-in just before the game's function reads it, and the entry stays the game's.

**2. The directional input objects** (`libraries/zo_directionalinput/zo_directionalinput.lua`: `Activate`, `:65-86`; the game's frame update, `:152-176`, calls `inputObject:UpdateDirectionalInput(deltaS)` on every activated object):
```lua
stand.UpdateDirectionalInput = ZO_GuildHistory_Shared.FilterScrollList
DIRECTIONAL_INPUT:Activate(stand, GuiRoot)    -- the game's next frame runs FilterScrollList(stand, deltaS)
```
The call on demand, with no event to wait for. Take the object out again within that same call, or it runs every frame.

**3. Any game function with any arguments, once** (`libraries/zo_mostrecenteventhandler/zo_mostrecenteventhandler.lua:38-43`: `OnUpdate` calls `self.handlerFunction(unpack(eventInfo))` for each entry of `self.events`, then empties the list). Used as a directional input object's update:
```lua
local request = {}                              -- a plain table: the game's function writes request.requestId
local caller = {
    UpdateDirectionalInput = ZO_MostRecentEventHandler.OnUpdate,
    handlerFunction = ZO_GuildHistoryRequest.Initialize,
    events = { { request, guildId, GUILD_HISTORY_EVENT_CATEGORY_TRADER, newestTimeS, oldestTimeS } },
}
DIRECTIONAL_INPUT:Activate(caller, GuiRoot)     -- next frame: Initialize(request, guildId, category, newest, oldest)
-- #caller.events == 0 says it ran; then take caller out of DIRECTIONAL_INPUT's lists
```
A result comes back only through a table the function writes to. Proven: six guild history requests for chosen windows of time, made by `ZO_GuildHistoryRequest.Initialize` (`ingame/guildhistory/guildhistory_data.lua:7-13`) and asked by `ZO_GuildHistoryRequest.RequestMoreEvents` (`:47-50`) this way, were counted the game's own and answered within seconds (field, 2026-12-10). `GameEntry.CallOnNextFrame` in the example wraps this with the watch and the timeout.

## The stand-in
A game method reads `self`. The argument is a plain table standing in for the game's object: the fields the method reads, and the game's own functions for the methods it calls. For `FilterScrollList` (`ingame/guildhistory/guildhistory_shared.lua:179-291`) and `RefreshLoadingSpinner` (`:329-343`):
```lua
local shared = ZO_GuildHistory_Shared
local stand = {
    guildId = guildId, selectedEventCategory = GUILD_HISTORY_EVENT_CATEGORY_TRADER, selectedSubcategoryIndex = 1,
    autoRequestEnabled = true, totalNumEvents = 0, currentPage = 1,
    cachedEventIndicesByPage = {}, list = { data = {} },
    entryDataPool = ZO_ObjectPool:New(ZO_EntryData, ZO_ObjectPool_DefaultResetObject),
    GetRequestForSelection = shared.GetRequestForSelection,   -- the game's own: the game's request for that guild
    RefreshLoadingSpinner = shared.RefreshLoadingSpinner,     -- the game's own
    UpdateDirectionalInput = shared.FilterScrollList,
    SetShowLoadingSpinner = OnRefreshRan,                     -- the add-on's: the last thing the method reaches
}
```
- Read the method's source and supply every field and method it touches; one the stand-in lacks throws inside the game's call.
- One add-on function on the stand-in is safe where it is the **last** thing the method reaches, after the engine call you care about (`:290`, `:342`). It is the hook that tells you the call ran: take the object out of the directional input list there and read the result.
- `GetRequestForSelection` returns the game's own request object for the guild (its `REQUEST_LOOKUP`, `:58-80`), the one the game's screen uses when the player opens it.
- With `totalNumEvents = 0` the refresh asks for the next older events (`:271-275`, `:281-286`), 500 an answer: two guilds the game held nothing of came back whole, 17,500 sales in 77 s and 11,000 in 52 s; a guild with no sales answered once with nothing and held up no other (field, 2026-12-10).

## Guards
- **Check the engine's own answer.** Read the witness inside or right after the game's call: the request's flags here, `IsTrustedFunction(fn)` for a closure the call built. Log it.
- **A wrong-lane call can stick.** A history request made as an add-on's stays an add-on's until the UI reloads, and the game's own screen then shares it. On a game version new to you, try the entry on something harmless first.
- **A throw inside the directional input update is dangerous.** The update never reaches its end: `updating` stays set, your object stays in the list and throws again every frame, and `DIRECTIONAL_INPUT:Deactivate` only queues behind an update that never finishes (`zo_directionalinput.lua:88-92`, `:152-176`). If your call has not come back within a second or so, remove the object by hand from `inputObjects`, `inputControls` and `queuedActivationOperations` (`GameEntry.Pull`; the offline test plants exactly this throw).
- **Leave the game's real objects alone.** Write your own stand-in: a field written on the game's real history screen made the game's own code throw later (`GuildHistory_Manager.lua:165: table index is nil`).
- **Take every listing off again** when the work ends: `UnregisterCallback(name, fn, argument)`, and the object out of directional input.
- **This is not a hook on the directional input path.** Hooking `UpdateDirectionalInput` or `DIRECTIONAL_INPUT:*` puts an add-on frame on the stack of the game's `IsKeyDown` poll and raises the private-function error every frame ([console-facts.md](console-facts.md), Calls). Adding an object whose update is a game function is different: the game's own objects poll the pad (`IsKeyDown`, `zo_directionalinput.lua:281-335`) in their own calls, when no frame of yours is on the stack; your code runs only inside your object's call (in route B, `OnRefreshRan`, reached last) and has returned before theirs.

## What was tried and did not work
In the order tried, each a console round with its log (PlayStation, 2026-12-10, API 101051):
1. **The add-on's own request**, queued: one answer per 240 s; while it waited in the game's queue it also blocked the player's own "Show More" ("Guild history requests can be done once every 2 seconds"). The PC library LibHistoire never leaves a request in the game's queue for this reason (it asks without queueing and keeps its own queue; its release notes: "fixed automated requests blocking manual requests").
2. **The game's own `TryShowMore` (`guildhistory_shared.lua:301-310`) run as the `OnUpdate` handler of a control the add-on made**, standing in for the game's screen: the engine ran it and its functions read trusted, but the game refused every request.
3. **The game's own `FilterScrollList` on that control, with the queue empty**: it made a request, flagged "made by an add-on", answered 204 s later. This round established that the entry, not the stack, decides.
4. **`CallSecureProtected("CreateGuildHistoryRequest", ...)`**: returned `false, "requested function was not found or is not protected"` and called nothing. It applies to protected functions only.
5. **Writing the page and the guild on the game's own history screen** (`GUILD_HISTORY_GAMEPAD.currentPage`, `guildId`) from a priority listener of the history event: this worked, in the game's lane (a guild's month in 43-132 s), but only with the screen open and built by the game. Written at the game's event instead of from a priority listener, the page was read one answer late and the chain stalled. Writing more fields (`totalNumEvents`, the category) made the game's own refresh throw (`table index is nil`).
6. **Opening the game's history screen from add-on code**: when that push was the screen's first showing in the UI load, every button on it was born untrusted, and the player's own presses there asked as an add-on until `/reloadui` (the log: "queued, queued (add-on), made by an add-on" six seconds after the player's press). The menus on the way have the same fault, so the walk to the screen cannot be automated.
7. **The stand-in run by the game's own entries** (techniques 1 and 2): every request the game's own, in a reloaded UI and straight after a game start with no game screen ever shown. Then technique 3 for any function with any arguments.

## Agent skill
[skills/eso-console-game-entry/SKILL.md](../../skills/eso-console-game-entry/SKILL.md)
