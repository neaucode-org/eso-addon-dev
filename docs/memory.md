# Memory on a console: keeping the add-on pool low, and finding a leak

Measured on a PlayStation between 2026-11 and 2026-12 through exported logs (an add-on reading the pool at its own entry points, and a debugging add-on's memory lines). "Offline" figures are LuaJIT on a Mac, JIT off.

## The pool
- **One pool of 100 MB holds every enabled add-on together.** The game warns at 70 MB (the error event carries `Low Add-On memory: 70 MB/100 MB`) and at **90**, not 100, switches every add-on off and reloads the UI, which a player reports as a crash (field, 2026-11 to 12: crash records whose pool stood near 90 MB, with the add-ons' time far from its limit, were followed by a load with every add-on switched off). Count headroom to 90.
- Read it with `GetTotalUserAddOnMemoryPoolUsageMB()` (and `...CapacityMB()`). `collectgarbage("count")` is the whole Lua heap, the game's own UI included: read the two side by side and never take one for the other. There is no per-add-on figure. The game's own readout: `/addonmemdisplay`.
- **What an add-on can read understates the peak.** The switch-off came three times with the last figure Lua could read at 67 to 73 MB, not 90 (field, 2026-12-14: once from 70.1 MB after a long job, a menu's closing took the pool to 72.5 as the next screen showed, and the UI went within 280 ms). A menu that closes asks the game to save (`ZO_SavePlayerConsoleProfile`), and around that moment the pool rose 9 to 10 MB within the gamepad Inventory's 156 ms hide, coming back in seconds to a minute (field, 2026-12-14, 19 MB of saved data on disk across all add-ons; that the save is what allocates is inferred from the timing). So a pool that rests near 70 has no room for a menu's closing: count headroom from where the pool rests, and keep saved data small.
- **Arrival is the peak.** Every add-on works on entering the world: with 55 add-ons the pool went from 66 to 88 MB in six seconds (field, 2026-11-24). A heavy job of your own waits until well after arrival.

## What the pool holds
1. **Code**: about 200 bytes per line of code once loaded (field: 38,478 lines took 7.56 MB, 196 bytes a line, the same at two logins). Comments and blank lines cost nothing. Less code is the only lever: features switched off but shipped, old engines kept beside new ones, fallbacks for cases that never happen are paid at every login.
2. **Saved data**: loaded whole at login and standing at about twice its size on disk in memory (field: 9 MB on disk, the pool rose 20.65 MB between the add-ons' files and the load event). Written whole on every menu close in one frame of about 215 ms for 11.7 MB (console-facts.md, Saved variables). Saved megabytes cost twice: memory, and a stutter.
3. **What the add-on holds while running.**
4. **Garbage not yet collected.**
5. **Holes** (next section).
6. **Some of the game's own memory, charged to add-on code**: the first question about an item by its link costs about 0.8 KB that only a game restart returns (field: 38,309 items asked about, +30.2 MB of pool with the heap level); laying out an item tooltip costs about 0.16 MB that the game hands back shortly after (field: +22.0 MB over 134 layouts, the heap +1.6).

## Holes: growth with no leak
- The pool behaves as a high-water mark. Work makes throwaway objects; the collector frees them; the console returns freed memory to the pool only in part, by shape (field, 2026-12-07, 8 MB of heap made and released per step):

  | Made and released | Pool took | Pool gave back |
  |---|---|---|
  | 52,000 small tables of 4 fields | +9.3 MB | 5.0 |
  | 34,000 small tables again, after the first were let go | +1.0 (the freed room reused) | none |
  | 393,216 numbers in 4 flat arrays | +8.1 | 8.1 |
  | one string of 8 MB | +28.8 (its making included) | 28.8 |
  | strings of 425-1,700 bytes (a saved block's size), 4 MB | +1.3 to +2.8 | 0.00 to 0.38 |

- So each burst of garbage leaves the pool higher; each new kind of work or higher peak raises the mark. Under steady work the pool settles into a band and holds; it returns to its login level only at a UI reload (field: a 738 s session ran 35.4-49.4 MB, a reload returned it to 35.8 against 35.4 at login).
- **Holes are not a leak.** Three readings tell them apart: a UI reload returns the pool to its login figure; the pool holds a band over a long stretch of the same activity; the Lua heap after a collection returns to its level while the pool stays up. **A leak is live data that grows**: the heap after each collection stands higher than after the one before, in step with something you can count (events, screens opened, items seen).
- **The size of the holes follows the garbage made, not the data kept**: one add-on made about 270 MB of throwaway in twelve minutes out of 4 MB of saved text, by deriving everything again at every refresh, and its pool stood 10-18 MB over its login level all session (field, 2026-12-08).

## What makes the garbage (largest first, as measured)
1. **Deriving again from everything**: a refresh that reads every saved record to rebuild figures a change touched a few of.
2. **A table made new inside a loop over items**: a memo per source thrown away (one per trader was 73% of one job's 8.56 MB a run, offline), a row table per record, a result list per call.
3. **A string made only to compare or look up**: a key built per record (19,400 a batch, 18% of a 3.2 MB batch, offline), `string.sub` or captures per field, `string.format` or `..` per record.
4. **Text grown by appending**: `text .. more` makes the whole text anew; a 1 KB block appended to 2,000 times is 2 MB of garbage. Append to a list of small pieces and join rarely.
5. A field decoded only to be skipped (139-174 bytes a read, offline), a closure per call, results packed into a table (`{ pcall(f) }`), a comparator made per sort.
6. Tables keyed by text made for the purpose: 14,500 items' figures cost +1.81 MB keyed by new text against +0.13 MB in arrays by position (offline).

Lua keeps one copy of equal strings: making text equal to a string still alive allocates nothing. So a string rebuilt the same way each time costs little, and the same code fed varied input costs a new string per call. Measure a string's garbage with the varied input real play produces: one log buffer made 0.2 MB for 1,000 identical lines and 4.4 MB once a different line came every tenth (offline).

## Writing code that keeps the pool low
1. **Make less garbage** before anything else: what is never made leaves no hole.
2. **Read packed text in place**: walk bytes with `string.byte`, turn digits into numbers arithmetically, step over a field by its length; make a substring only for text you keep.
3. **Reuse**: one scratch table per job, emptied in place (`for k in pairs(t) do t[k] = nil end` keeps its room); one closure defined outside the loop.
4. **Many items as a few arrays by position**, not a table per item. The bytes are about the same; the object count falls by orders of magnitude, and the object count is what the console gives back badly (offline: an index went from 50,840 tables at its peak to 110, bytes −14%).
5. **Compare by number**: give each item a place in one list; build its text key once, when first seen.
6. **Change only what changed**: keep derived figures and re-derive only the entries an event touched, each from all its sources; prove it with a test comparing every entry against one built from nothing.
7. **Build an expensive reading once, after what it depends on**, refuse to begin where its cost would reach the limit, and keep it through a change of its source: one let go and rebuilt stands as garbage under its successor (field: an index rebuilt stood at 80.7 then 88.7 MB with the old one under it; 72.5 after one collection). Where one must go, collect twice before building the next.
8. **Ask the game nothing per item inside a pass over many items**: cache the answers per item; a pass that must ask reads the pool each frame and stops with a reserve.
9. **Let a job's temporaries go when the job ends**; hold a lookup only for the round that uses it.
10. **Save little**: the facts collected, packed, once. A derivable figure, a copy of another add-on's data or a kept sort order is megabytes at login and frame time at every menu close.
11. **Check a packed form against what reads it** before measuring its saving: a median cannot be rebuilt from sums.
12. **Add a settings page's rows once and change them in place.** On a LibHarvensAddonSettings page made with `allowRefresh`, the library never lets go of a removed row: `AddonSettingsControl:New` registers `ValueChanged` on the page's callback manager, and `RemoveSettings`, `RemoveAllSettings` and `Clear` never unregister it (2.2.2, `Main.lua:40`). Every rebuild keeps all the old rows and their closures for the session, and each later value change walks them all. A page that must rebuild calls `callbackManager:UnregisterAllCallbacks("ValueChanged")` right after `RemoveAllSettings`. Without `allowRefresh` the page has no callback manager and nothing is kept.
13. **Work in steps, a few milliseconds a frame, and let the collector keep up**: while a job runs, call `collectgarbage("step", 1000)` in a loop for 1-2 ms a frame (field: 150,492 steps of about 70 µs freed 153.5 MB of heap and 47.1 MB of pool over a session, with no long frame). A full `collectgarbage("collect")` is a frame of 40-95 ms whatever the frame, the first call after a release often frees nothing (call it twice, as the game's own `debugutils.lua` does), and it returns little of the pool: 1-2 MB at 72-77 MB (field).

## Finding whose memory it is
- **Measure at the doors.** Route every entry into your add-on from the game (event, callback, hook, update) through one guard function that reads the pool and the heap on entry and on return (outermost entry only) and sums the change by label. The pool's change over a stretch minus that sum came from outside your add-on. One log line per megabyte risen, naming the doors, turns a session's log into an account of where the memory went.
- **Read the pair**: pool and heap up together during a job is garbage being made; pool up with the heap level or falling is the game's own memory or a hole being counted; pool down outside your code is the game's collector.
- **Code by file**: read the pool as each file ends; the differences are each file's cost.
- **Saved data by part**: walk the saved global itself (`_G[savedVariablesName]`). The table `ZO_SavedVars` returns is an interface whose own keys are its functions and defaults, so `pairs` over it walks none of the data.
- **Controls are never destroyed** (ESOUIDocumentation.txt lists no function that destroys one) and lie outside the pool (counted by window on a console; field): count controls per top-level window over time; a window whose count grows is a leak the pool does not show. Pool controls with `ZO_ObjectPool` / `ZO_ControlPool`.
- **A leak probe offline**: a weak-keyed table of the objects, release them, `collectgarbage("collect")` twice, count survivors, under `luajit -joff` (offline, LuaJIT 2.1 here: with the JIT on, every object of such a probe read as leaked).
- **The switch test settles it**: the suspect add-on off for the same stretch of play, the curves compared.

## What does not help
- A forced full collection after the fact: it frees the heap and returns one or two megabytes of pool. Most of a large heap drop is the game's own UI's garbage.
- A memory-cleaner add-on: it runs the same collector at chosen moments; it cannot close holes.
- Expecting a menu close or a save to free memory: the pool never fell across a save (field, 17 of 18 writes); saved variables are the live table, not a copy.
- A UI reload as routine advice: it returns the holes; a full game restart returns everything; both cost the player.

## Agent skill
[skills/eso-console-memory/SKILL.md](../skills/eso-console-memory/SKILL.md)
