---
name: eso-console-game-entry
description: "Use when an ESO console call must count as the game's."
version: 1.0.0
license: see LICENSING.md
metadata:
  kind: reference
---

# Running the game's own code as the game

Holds the technique that makes the game's own entry points call a game function on an add-on's data, so the engine counts the call as the game's (proven with guild history requests, PlayStation, API 101051, 2026-12-10), with its guards and the routes that failed.

## When to use
- A public function behaves differently for an add-on (a slower queue, a flag "from add-on", a refusal)
- Considering `CallSecureProtected`, an `OnUpdate` handler or pushing a game screen to get the game's treatment: read what failed first
- Not for: private functions (never call them) or protected ones in combat

## The rule
The engine decides whose a call is by the entry it came in through, not by the functions on the stack. An add-on's handler is an add-on's entry even when it runs only game functions.

## The method
1. Find a game entry that ends in a loop over a table: a `ZO_CallbackObject`'s listeners, `DIRECTIONAL_INPUT`'s objects (`UpdateDirectionalInput` each frame), or `ZO_MostRecentEventHandler.OnUpdate` used as such an object's update (any function, any arguments, once).
2. Put the game's function in that table with a stand-in table of yours as its argument; call nothing yourself.
3. The stand-in carries every field and method the game's function reads (read its source); your one function on it is the last thing the method reaches.
4. Read the engine's witness (for history: `GetGuildHistoryRequestFlags`) and log it.
5. Take the object out of the lists within the call or after a one-second timeout, by hand.

Code: [GameEntry.lua](../../docs/console/game-entry/src/GameEntry.lua), [GuildHistoryExample.lua](../../docs/console/game-entry/src/GuildHistoryExample.lua), offline test [run.lua](../../docs/console/game-entry/test/run.lua). Full write-up and failed routes: [running-game-code-as-the-game.md](../../docs/console/running-game-code-as-the-game.md).
