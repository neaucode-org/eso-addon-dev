# Error Catcher

A personal debugging tool for console (gamepad) play. It is published only because a console installs
add-ons from the listing. It has no settings, and from 0.10.1 it leaves the game as it is: it reads and
writes. The two things 0.10.0 did to the game, both about the add-ons' memory
([Whose memory and whose time](#whose-memory-and-whose-time)), are switched off.

It writes to [LibConsoleLogger](../console-logger) under the `ErrorCatcher` scope, buffer only. The library
names it as an optional dependency, so it loads ahead of the library and of every add-on that uses the
library: the earlier it loads, the more of the load it sees. Its lines wait until the library has loaded.
It looks for
two kinds of fault: a game button that does nothing because the game does not trust it (below), and the
game crashing or the add-ons' memory running out ([Memory and crashes](#memory-and-crashes)): what led up
to a crash, kept where a crash cannot take it; with them, how much of each frame the add-ons take
([Add-on time and updates](#add-on-time-and-updates)), the long frames a player sees as a stutter and whether
add-on code or the game took the time ([Long frames](#long-frames)), when the saved variables reach the disk
([When the saved variables are written](#when-the-saved-variables-are-written)), which add-ons the console
updated, and in which scenes the memory rose and what happened then
([Where the memory rises](#where-the-memory-rises)).

The log holds a couple of hundred lines that every add-on shares, so from 0.10.0 the lines are those of the
hunt under way: memory, the add-ons' time, how a UI load ended. The lines of detail are written with
`/ec detail on` (kept across UI loads): the untrusted buttons, dialogs and scenes of the table below with the
scan and the hooks, the load order's lists, a merchant's visit, the writes of the saved variables seen, the
figures per load event and the saved variables on disk. An `insecure call` line is written either way; when
one needs explaining, switch the detail on and reload.

Untrusted buttons first. A button's callback
built while add-on code is on the stack is untrusted until the UI reloads, and pressing it raises
`Attempt to access a private function ... from insecure code` wherever it ends in a private call (withdraw,
deposit, a ready check). That error names the button, not the add-on that spoiled it.

## What it logs

| Line | Written when |
|---|---|
| `insecure call 'X' at ... \| untrusted frame N: ...` | A private call was refused. `N` is the game's count, down from the raising function; the frame named is the untrusted one. When that frame is in `ZO_Hook.lua` it is the wrapper an add-on's `ZO_PreHook` / `ZO_PostHook` put around a game function, and the line names the add-on (`hook by ...`): every use of that game function runs untrusted while the add-on is enabled. |
| `error: ... \| addons in trace: ... \| frames: ...` | Any other Lua error with a trace: the whole call chain on one line, once per UI load. |
| `UNTRUSTED button #i keybind=... dialog=...` | A button whose callback the game does not trust is added to the keybind strip, with what was on the stack then. An add-on's own buttons show here too. |
| `... \| when its dialog was asked for: ... \| when it was built: ...` | The same, for a gamepad dialog's shared button. Those are built frames after the dialog was asked for, on a stack that holds no add-on, so the line gives both moments: the first names the cause. `wrapped by a hook: ZO_Dialogs_ShowDialog (hook by LazyConfirm)` is the add-on seen placing that hook. |
| `dialog buttons built trusted (...)` | The first dialog of a UI load built its buttons clean. |
| `dialog NAME \| addons on stack: ... \| wrapped by a hook: ...` | A dialog was asked for, by whom, and through whose hook. `also wrapped before this add-on loaded` adds a wrapper no trace shows: one placed by an add-on that loaded earlier. |
| `scene NAME shown from add-on code` | An add-on showed or pushed a scene. A game screen first shown this way has untrusted buttons. |
| `scan: ...`, `untrusted game functions: ...`, `untrusted members of game tables: ...` | Twenty seconds after each UI load: every `ZO_` global function and every function member of a game table that reads untrusted, which means an add-on wrapped or replaced it. `SLASH_COMMANDS` is left out: every add-on's slash command is an untrusted member of it. The listing is written on the first scan on record and for `/ec scan`. |
| `scan: ...; the same as the last scan` | Every other scan with nothing changed: one line. |
| `scan: ...; it differs from the last scan ...`, `untrusted now, not on the last scan: ...`, `untrusted on the last scan, not now: ...`, `hooks placed now, not on the last scan: ...`, `hooks placed on the last scan, not now: ...` | A scan that differs from the one before, whichever character that was on: the names and hooks that came and went. A name that came gets its `wrapped by the time ...` line on the UI load after, which is the first to follow it. |
| `load order: this add-on's load event was #K of N enabled add-ons; on the UI load before (CHARACTER) it was #K2 of N2, and the add-ons after it ...` | On entering the world, every UI load: where this add-on stood, against the UI load before. It ends `(/ec order lists them)` when the lists below read as they did on the UI load before, and they are left out. |
| `add-ons loaded before this one (N): AddOn #12, ...`, `add-ons loaded after this one (M), in order: ...` | With it, when they differ from the UI load before: the load order around this add-on. "After" is every add-on whose load event followed this one's, in order; "before" is the rest of what the game has enabled, whose order is not seen. `#12` is the add-on's number in the game's add-on list. A hook placed by an add-on in the first list was placed unseen. |
| `files before events check: of the T add-ons after this one that have a global of their own name, E had it already at this add-on's own load event: ...` | With it: whether the game runs every add-on's files before the first load event (E = T) or each add-on's files just before its own (E = 0). It goes by the load order the UI load before saved. |
| `wrapped before this add-on loaded: ...` | Names from the last UI load's scan that read untrusted at this add-on's own load event: wrapped by one of the add-ons loaded before. |
| `wrapped by the time X had loaded (its files, or the load handler of W): ...` | Names that turned untrusted between two load events: X's files wrapped them, or the handler W runs on its own load event. Covers a function replaced by plain assignment, which the `hooks by` lines cannot see. |
| `wrapped after the add-ons loaded: ...` | Names that turned untrusted later still (a handler of the last add-on, player activation). |
| `first seen untrusted on this scan, followed from the next UI load: ...` | Names the last scan did not have. The first UI load after an install says `no earlier scan to follow`. |
| `hooks by AddOn: ZO_PreHook X` | Which add-on called `ZO_PreHook` / `ZO_PostHook` (or the `Handler` variants) on what. Only calls made once this add-on has loaded are seen. |
| `trust before hooks` / `trust after hooks` | At load, when it reads other than it should: what the game says of a closure of this add-on (has to be `false`) and of its own functions (`true`; `ZO_Dialogs_ShowDialog=false` is a wrap placed before this add-on loaded). Without these lines the trust lines above can be believed. |
| `watching: ...`, `also following: ...` | The game functions this add-on follows. Written when they differ from the UI load before: one missing since is a hook that could not be placed. |

The scan runs 20 s after the world is entered, clear of the arrival peak, and its totals line ends with
`add-on pool A -> B MB over the scan, of which the scan's own steps grew the Lua heap by X MB`: the first is
everything that ran in those frames, the second this add-on's own share.

The log holds a few hundred lines, so what reads the same on every UI load (the scan's listing, the load
order's lists, what is followed) is written when it changes and stands for the UI loads after it; `/ec scan`
and `/ec order` list it in full again. `/ec detail on|off` switches the lines of detail. `/ec` prints counts, `/ec mem` the memory, the add-ons' frames, the long frames, the writes of the saved variables seen and the pool's change by scene now, `/ec crashes` the crashes on record, `/ec controls`
counts the UI's controls now, `/ec order` the load order, `/ec export` sends the buffer.

## Whose memory and whose time

**Off from 0.10.1** (`ErrorCatcher.intrusive = false` in `ErrorCatcher.lua`). 2026-12-05, console, the first
run of 0.10.0: the game went down at every login with this add-on enabled and came up with it disabled (the
user's account; no export was possible, so which part did it is not known: the metatable on the globals, the
event manager's replaced functions, the time both take in the frames the add-ons load in, or the
collections). With the switch off nothing below is installed, no collection is run, the `files:`, `login
work by add-on` and `collection` lines are not written, the figures per load event are written without the
detail as before 0.10.0, and `/ec who on|off` and `/ec collect` answer that they are off. The switch is a
constant of the file because the saved variables arrive after every add-on's files have run. What follows
describes the parts as built, for the day they run again, in an add-on of their own that can be disabled
without losing this one's log.

The game gives one memory figure and one time figure for every add-on together, and switches all of them off
when the memory runs out (2026-12-05, console: its own warning said 85 of 100 MB four seconds into a login and
the add-ons went off that second, with the pool read at 62). Which add-on takes what is read off the two
places an add-on's code can be told apart at, while a login lasts:

- **Its files.** Every add-on's files run in one block before the first load event. From this add-on's own
  files to the first load event of any add-on a metatable on the globals reads the pool each time a new global is defined:
  the rise since the global before is the work of the files that ran in between, and the stack says whose
  file defines it (looked up when the pool rose 20 KB, when the name begins otherwise than the one before,
  and every sixteenth global). The rise up to another add-on's first global is counted to the add-on before
  it, since a table filled under an add-on's own name defines no global; unless that first global is itself
  a filled table. A filled table defined with no add-on on the stack is one the game read for an add-on,
  its saved variables as a rule: it is listed under the global's own name, `TSC_SavedVars (a table with no
  add-on on the stack) 3.2`. The watch ends at the first load event of any add-on, where every file has
  run, and the metatable is taken off (this add-on's function alone, where another add-on has put a key of
  its own on it). `; then +N MB up to this add-on's own load event` is the load events and saved variables
  of the add-ons before this one. Add-ons loaded before this one are not seen.
- **Its callbacks.** The event manager's `RegisterForEvent` and `RegisterForUpdate` are replaced from this
  add-on's files until twenty seconds into the world. A callback an add-on registers in that time (one the
  game does not trust, with an add-on on the stack; never the game's own, never this add-on's) is put inside
  one that reads the pool, the Lua heap and the add-ons' time before and after it. `zo_callLater` goes
  through `RegisterForUpdate`, so its steps count to the add-on that asked. A library is kept with the add-on
  that called it (`LibAsync<TSCPriceFetcher2`). An event raised from inside a callback counts to that
  callback. When the login is over the event manager's own functions are put back, and a wrapped callback
  runs as a plain tail call from then on. Work in a control's own handlers, in hooks and in callbacks of the
  callback manager is not seen: it is the `outside them` of the line. Where the game does not say which
  functions are its own (no trust check), nothing is replaced and callbacks are not followed.

Both look the stack up, which takes add-on time while the add-ons load: in a frame with 600 ms of add-on time
behind it (of the 1000 the game allows) no stack is looked up, the watch on new globals ends there with what
it has, and a callback registered then is left as it is and counted.

**Collections.** The add-ons' arrival takes 20 to 30 MB within seconds, and the game switches every add-on
off at its limit. While a login lasts (to twenty seconds into the world) the pool is read every frame, and
when it stands 10 MB above this add-on's load event, or above where the last collection left it, the Lua
collector is run: three times a UI load at most, and only in a frame with 300 ms of add-on time or less
behind it. Its line says what it gave back, which tells garbage the collector had not come to (room) from
memory some add-on keeps (the add-on to look for in the lines below). `/ec collect off` stops these and the
one at the game's warning.

| Line | Written when |
|---|---|
| `files: add-on pool +24.2 MB while the files of the add-ons after this one ran (N new globals, M looked up on the stack): AddOn 9.1, Other 3.2, ...; K more +2.0 MB together` | At this add-on's load event, when the shares, rounded to whole megabytes, differ from the UI load before; otherwise `files: add-on pool +24.2 MB ..., by add-on as on the UI load before (/ec files lists them)`. |
| `files, the largest single steps (the pool's rise up to one new global): GLOBAL +8.8 by AddOn, ...` | With it: rises of half a megabyte or more, each with the global it was read at. `by A, read at B's first global` is a rise counted to A that may hold B's first lines. |
| `files: ...` / `callbacks: ...` with a reason | The globals took no metatable, or the event manager's functions could not be replaced: that half is not followed. |
| `login work by add-on, from this add-on's load event to N s after UI load: add-on pool +25.3 MB, +19.0 MB inside the callbacks of add-ons; outside them +6.3: AddOn +6.2 (Lua heap +1.0, 310 ms, 41 calls, +3.1 in one at EVENT_PLAYER_ACTIVATED), ...; K more +1.1 together; most add-on time: AddOn 310 ms, ...` | Twenty seconds into the world. The pool's change inside each add-on's callbacks, with the Lua heap's beside it: a rise far above the heap's is memory the game counts to the add-ons outside Lua (a first lookup of an item by its link is one). |
| `collection 3 s after UI load, with the add-on pool 10.4 MB above this add-on's load event: took it from 51.6 to 44.0 MB (Lua heap 98.0 -> 90.1 MB, 85 ms of add-on time)` | A collection run while a login lasts. The record keeps them: `collections run in it (add-on pool, MB): 3 s in 51.6 -> 44.0` at the UI load after and in a forced UI reload on record. |
| `at that warning: the game's warning said 85 MB 4 s in, the pool read 61.9 then, inside a callback of AddOn; a collection then took it to 57.0 (Lua heap 115.0 -> 101.2 MB)` | At the game's low memory warning: whose callback it came in (`between callbacks, the last one of AddOn` otherwise), and what the collection run at once gave back: two passes, one with 600 ms of add-on time behind it in the frame, and `; no collection, with N ms of add-on time in the frame` past 850. Four collections a UI load; `/ec collect off` stops them. |
| `in it the game's warning said ...`, `its work by add-on, from this add-on's load event to that save: ...` | At load, with the record of the UI load before: the shares live in the record, so a UI load the game ended seconds in leaves them. |
| `forced UI reload #N on record: when, who, where, S s into UI load #M; add-on pool read A MB (highest B), Lua heap; the game's warning said ...; work by add-on: ...` | A UI reload nobody asked for (on the screen: every add-on switched off) is kept in the saved variables, the last four. They are worded ahead of every export of the library, with the `files:` listing of this UI load, so an export carries them whatever the log has let go of; `/ec forced` lists them. |

`/ec files` and `/ec who` word the two listings on request; `/ec who off` leaves the callbacks alone from the
next UI load on.

## Memory and crashes

The game gives one memory figure for all add-ons together, the pool (100 MB on console by its own figure; it
warns at 70 and disables the add-ons at 90: 2026-12-01, read every frame, three UI loads ended at 89.6, 89.9
and 90.6 MB and one that peaked at 88.2 lived), and none per add-on. A crash writes nothing: what survives is the saved
variables as last written, at a loading screen, a logout or a UI reload. So this keeps a small record of the
UI load in its saved variables, and words it at the next UI load. The record holds the memory figures, the
trail (the last twelve things done: scenes shown, merchants, banks, travel calls, zones left and entered)
and the count of the UI's controls. It asks the game once a minute to save the record and the log first,
whatever the memory does, and at once on arriving in a zone and when a merchant opens.

| Line | Written when |
|---|---|
| `UI load before this one (#N, vX): CHARACTER in ZONE, last saved ...: add-on pool A/100 MB (highest B), Lua heap, map pins, save data writes` | At load: the record the UI load before left, as it stood at its last save. `no record` on the first run, or when the saved variables were lost. |
| `that save came N s after the last save data write began and M s after the last priority save request` | With it: how the record's last save stood to the console's own writes and to this add-on's requests. Over a few crashes this says what makes a console save. The first line's `save data writes A started / B completed, K of them within 15 s of one of R priority save requests` is the same question over the whole UI load. |
| `before that save, newest first: 1287 s left Imperial Sewers < 1262 s scene hud < 1249 s store closed < ...` | With it: the trail the record held, each entry with its seconds into the UI load. After a crash this is what led up to the last save. A travel call names the add-on that made it (`FastTravelToNode(214) by TravelWheel`). |
| `it ended by ...` | How that UI load ended: a logout, a UI reload asked from Lua, a reload nobody asked for (the game forced it; `N s lay between ...` when the next UI load came later than a reload takes, which is room for a UI load with the add-ons switched off), or `THE GAME WAS STARTED AGAIN WITH NO LOGOUT ON RECORD` (a crash, or the game closed from the dashboard) with where the last save was: a loading screen (it ended in that loading screen or the zone after), or the middle of a zone. A game clock below the record's is a restart; so is one above it but under five minutes old (`going by its clock of N s`: a crash early in a run, then a restart). `NO LOGOUT AND NO RESTART` is a console that slept (the clock stood still, the run of the game went on); `A SLEEP OR A CRASH` is what the clocks cannot tell apart, and is not counted. |
| `crash #N on record: between that save and the game starting again lay S (it started again at ...)` | After a crash: the time in which it happened. A short one means the record's last lines are close to the crash. |
| `crashes on record: N (the last K kept, since ...): A last saved by a loading screen, B in the middle of a zone; /ec crashes lists them` | After a crash, and under `/ec crashes` with a line per crash: when, who, where it was last saved, the memory, the last run of long frames its record kept (`long frames: the last run began 8 s before that save, scene ...`), the end of its trail. The list is in the saved variables, so it outlives the log. |
| `this UI load: #N on record, CHARACTER, wall clock (game clock)` | At load. The number runs on across UI loads; one that starts again at 1 means the saved variables were reset. |
| `memory at load: add-on pool A/100 MB when this add-on's files ran, B at its load event; Lua heap H0 -> H1 MB over the same` | At load. Both figures are read live (2026-11-24, console: a 1.00 MB table moved the pool by 1.02 MB). What lies between the two moments is what the `files before events check` line says. |
| `this run of the game: its first UI load (#N); memory at the ones to come is compared with this one (add-on pool B MB ...)` | At load, on the first UI load after the game started: the figure the run's later UI loads are compared with. `its earlier UI loads are not on record` is a run already under way when the record began. |
| `this run of the game: UI load K of it; add-on pool B MB at this add-on's load event, +D against its first (#N: B0), Lua heap +H; when this add-on's files ran A against A0` | At load, every later UI load of the run: the pool as this UI load began against the run's first, the Lua heap's change beside it. A pool that stands above with a heap that does not is memory no add-on holds: left counted from an earlier UI load, and only a restart of the game gives it back (2026-12-01: 21 MB over five character switches). |
| `...; above it for the first time on this UI load, which follows one that ended by ... (highest pool there X MB)` / `...; first seen above it on #M (+D), the UI load after one that ended by ...` | The same line, once the pool stands 10 MB or more above the run's first: the UI load where that began and how the one before it ended, kept in the saved variables, so every later UI load names it however far back it lies. `back from the +D first seen on #M` is the pool at the run's first again. |
| `this run of the game: its first UI load (#N) had P add-ons enabled, this one has Q, ...` | With the enabled add-ons, when their number differs from the run's first: the memory figures then differ for that reason too. |
| `Lua heap by add-on loaded after this one, MB (gained between the load event before and its own): AddOn +3.1, ...` | On entering the world: the later add-ons at whose load event the Lua heap moved by a megabyte or more, largest first. A collection in between shows as a minus. Where the check says files run before the first load event, this is the add-on's saved variables and the load handler of the one before, not its files. |
| `over the N add-ons loaded after this one: Lua heap +X MB, add-on pool figure +Y MB` | The two figures over the same add-ons, side by side. |
| `memory (world entered)` / `(zone change)` | A reading at every arrival: pool, the change since the line before, the range of the last minute, the whole Lua heap, map pins shown / pin controls built, seconds since the UI load, zone and scene. |
| `memory (new high)` | The pool is 2 MB above the last high written. Garbage makes the pool rise and fall, so growth shows as a run of these. |
| `memory (dropped)` | A whole minute 10 MB below the last high: a collection gave memory back; growth is counted anew from here. |
| `memory (map pins)` | 500 more map pin controls built since the last line. Pin controls are reused, never destroyed, so this figure only grows. |
| `controls: N under T top-level windows, counted over F frames; largest: Window 6120, ...` | The first count of every control the UI holds, about 35 s after the world is entered. Controls are never destroyed and are the game's own memory, outside the add-on pool and the Lua heap. |
| `controls: N under T top-level windows (+D in 10 min); grew most: Window +900 (now 3400), ...` | A later count (one every five minutes) that found a thousand more controls than the last line: the windows that grew. A game screen builds its controls the first time it opens, which is growth once; a window that grows count after count is building new ones each time. |
| `store opened: NAME (vendor, your own assistant); junk in the bag: yes; bag 143/210 slots; 45 items for sale, 3 to buy back; add-on pool, Lua heap \| time, zone` | A merchant or a fence opens. The save is asked for at once. |
| `store, first 1.5 s: SellAllJunk x1 by MuchSmarterAutoLoot, SellInventoryItem x14 by AutoInteract; sell receipts N` | The sell, buy and repair calls made as it opened, each with the add-ons on the stack that made it, innermost first (`LibX < AddOn`; `the game` for the player's own). `SOLD BY MORE THAN ONE ADD-ON: A, B` ends the line when two add-ons sold in one visit. Left out when nothing was called. |
| `store closed after N s: ...; sell receipts, buy receipts; add-on pool A -> B MB, Lua heap C -> D MB` | Leaving: the calls of the whole visit. Forty visits are written per UI load. `(no closing event came before the next merchant opened)` is a visit ended by the next one. |
| `memory (the game's low memory warning at 70/100 MB)` | The game's own warning, with the reading at that moment. |
| `the game says add-ons ran out of their memory ...`, `memory (add-on memory limit reached)` | The pool hit its capacity and the game disables the add-ons. |
| `add-ons enabled: N on CHARACTER; the UI load before (on OTHER) had M`, `enabled now, not on the UI load before: ...` | With the scan: the set of enabled add-ons against the UI load before, so the memory figures of two characters can be told apart by what differs. |
| `saved variables on disk: A/100 MB`, `largest saved variables, MB: ...` | With the scan: the room all saved variables take, and the add-ons that take most. |
| `add-ons the game force-disabled (N): ...`, `the game holds a notice: ...` | With the scan, and when it changes: what the game itself switched off. |
| `save data: a write took N s` | The console's autosave, counted per UI load in the record; a slow one is a line. |
| `SAVE/LOAD ERROR from the game: SLD_ERROR_FILE_CORRUPT, ...` | The game raised a save error (the "auto save file is corrupted" prompt is `FILE_CORRUPT`), with the writes so far, one under way if any, a memory reading and the room on disk. |
| `priority save: ...` | The call that asks the game to write this record and the log first failed. It is made once a minute, and at once on an arrival and when a merchant opens, without a line; when a console then saves is its own matter, and `that save came ...` says how it went. `/ec save off` stops the asking. |

### Reading a crash

1. Export after the game is back up. Find the last `--- UI loaded ---` marker with a low game clock: the game
   was restarted there.
2. The `UI load before this one` and `it ended by` lines under it say who, where, and the memory at the last
   save. A pool near 100 with `add-ons ran out of their memory` is the memory limit; a crash with the pool
   far below it is not the add-ons' memory (the pool is Lua only: textures and controls are outside it, which
   is what `controls N (M more than at its first count)` and `map pins ... built` stand in for).
3. `crash #N on record: between that save and the game starting again lay S` says how stale the record is:
   seconds, and `before that save` is what led up to the crash; many minutes, and the crash itself is not
   on record (2026-11-30: 22 min, when the save was asked for with memory lines only).
4. Above the marker, the `memory (...)`, `controls:` and `store ...` lines of that UI load give what
   happened up to its last save, zone by zone.
5. `/ec crashes` (or the `crashes on record` line) sets it beside the crashes before it: the same kind of
   last save, the same zone or the same screen on the trail is the pattern to chase.
6. A UI load that ends before its first save leaves no record and no lines; the record found is then the one
   before, and `it ended by` says so when a reload came last.
7. Which add-on: compare `memory at load` and `memory by add-on` between two characters whose `add-ons
   enabled` lines differ, or disable the suspect and compare the same lines. The game's own readout is
   `/addonmemdisplay` (a HUD line, pool only).
8. The add-ons switched off seconds into a login (to the player a crash; he enables them again and
   reloads): `it ended by a UI reload with no logout and no reload call seen` on a record a few seconds
   old, with `N s lay between ... room for a UI load with the add-ons switched off`. Read the record's
   own lines: `(highest P, M s in)` near 90 makes it the memory limit, met between two readings;
   `in it the game's warning said N MB` is the game's own count, which stood 23 MB above the reading on
   both records that hold one, and `its work by add-on` says whose callbacks the memory rose in;
   `its frames` with `THE ADD-ON TIME LIMIT WAS REACHED` or a longest frame near what the game allows makes
   it the add-ons' work on arrival; `ADD-ON MEMORY LIMIT REACHED` or `add-ons force-disabled=true` on the
   trail is the game saying so itself; `no add-on's version number differs across that reload` rules an
   update out. A pool and a longest frame both far below their limits leave it to the game.
9. Memory that climbs over an hour: [Where the memory rises](#where-the-memory-rises).
10. Memory high from the first second of a login: read `this run of the game` first. A pool well above the
   run's first with the Lua heap level is left over from the UI load the line names, not held by an add-on;
   closing the game and starting it again is what returns it.
11. "It stuttered, then it crashed": `its long frames` and `its last runs of long frames` under the record
   ([Long frames](#long-frames)). A run seconds before the record's last save, with `the game's own work`,
   is the game going down by itself; `mostly add-on code` is an add-on's work, and the trail entry before
   `long frames` and the run's scene say what was up. No run near the last save means the record ends before
   the stutter: read `saved variables were seen written` for how old a record can be.

## Add-on time and updates

A console allows every add-on together a number of milliseconds of each frame (1000 in 2026) and gives the
time used for all of them together, none per add-on. When the time runs out the game runs no more add-on
code until the next frame and says so: `CPU time budget of 1000 ms for add-ons reached this frame, no
further add-on scripts will be executed until next frame.` (the wording as add-on authors quote it; no log
of ours holds one yet). The first seconds in the world, when every add-on works at once, are where that
would be met.

The game can also switch every add-on off and reload the UI by itself, which on the screen is a crash of
the add-ons: the player enables them again in Options and reloads. 2026-12-01, console (the user's account
of it, with the log): the first login after a game start, six seconds in the world, the pool last read at
27.5 of 100 MB; 28 s later the add-ons were on again, by his hand. Three more of that shape on 2026-11-30,
each 2 to 6 s into the first login after a game start, the pool last read at 28 to 34 MB. Why the game
does it there is open: the pool is read every five seconds and may have risen past its limit in between,
the add-ons' time in a frame was never read at all, and no event of the game's reached this add-on before
the UI went. So both are now read every frame while the arrival lasts, and kept in the record as they
come. The UI load after starts with about 26 MB more in the add-on pool, which only a restart of the game
returns (the `this run of the game` lines).

A console applies add-on updates on its own (an add-on's "Ignore Updates" switch stops it), and the files
it puts in place are loaded by the next UI load, whatever brought it about: on 2026-12-01 Error Catcher
went from 0.5.0 to 0.6.0 across that reload. The version lines say what a reload loaded, not why it came.

| Line | Written when |
|---|---|
| `add-on versions that differ from the UI load before: AddOn 500 -> 600, Other (installed since, 3), Third (gone)` | At load, when the `AddOnVersion` of an installed add-on differs from the one the UI load before kept. An update that kept its number does not show. |
| `add-on versions that differ across that reload: ...` | The same, when the UI load before ended by a reload that no logout and no reload call from Lua came before: an update was loaded by it, which is one thing that happened in between and not yet its cause. `no add-on's version number differs across that reload, so no update was loaded by it` rules an update out. |
| `the add-on pool over the same stretch, read every frame: highest P MB, M s after UI load` | With the frames of the arrival: while it lasts the pool is read every frame, and a reading half a megabyte above the record's highest takes its place there, so `UI load before this one ... (highest P, M s in)` holds a rise the five-second readings missed. |
| `the game's add-on installer says an add-on is now: installing, N s after UI load` | The game's install state event came while this add-on ran (eight lines a UI load; the trail keeps the last). Whether a console sends it for its own updates is what the line is there to show. |
| `add-on time while the add-ons loaded, of 1000 ms allowed a frame: A ms in the frame under way when this add-on's files ran, B at its load event, C at the last add-on's; the frame its load event came in took D in all` | On entering the world. The game's figure for the frame under way, read at three moments of the load: A is the files of the add-ons loaded before this one, B - A the files of every add-on after it and the load events before its own. A figure below the one before it is a new frame begun in between. D is the first reading of the frame before, which is the frame the add-ons loaded in: it is kept apart from the frames of play below. Where the world is entered before that reading comes, the line ends at C and D follows in a line of its own (`add-on time while the add-ons loaded: the frame this add-on's load event came in took D ms in all`). |
| `add-on time by add-on loaded after this one, ms (between the load event before and its own): AddOn 180, Other 95` | With it: what the frame under way gained between two load events, largest first, 5 ms and up. As with the memory figure, the stretch holds the load handler of the add-on before and this one's saved variables being read. |
| `the add-ons' frames, from this add-on's load event to N s after UI load: S ms of add-on time over F frames, the longest frame H of 1000 ms (M s after UI load), K frames of 50 ms or more` | Twenty seconds after the world is entered, ahead of the scan: the arrival summed up. Every frame for as long as the UI lives, the time the frame before took is read (one game call). |
| `add-ons took H of the 1000 ms of one frame, N s after UI load \| zone, scene; last on the trail: ...` | A frame that took a fifth of what the game allows and a quarter more than the longest such line so far, or half of it whatever came before, the longest frame or not. Twelve lines a UI load. |
| `THE ADD-ON TIME LIMIT WAS REACHED: the 1000 ms of one frame ran out ...` | The game's own notice, where it reaches the Lua error event, with the frames so far and where the player was. With a trace, the `error:` line beside it names what was running. Five lines a UI load; the record counts them all. |
| `its frames: the frame the add-ons loaded in D of 1000 ms; the add-ons' longest frame H of 1000 ms (M s in); S ms of add-on time over F frames, K of them 50 ms or more (as of T s in); THE ADD-ON TIME LIMIT WAS REACHED N times` | At load, with the record of the UI load before: the frames it kept. The frame the add-ons loaded in and the longest frame are kept as they come; the sums are taken at a long frame, a notice, the summary of the arrival and when a zone is left, and say when. So a UI load that ends seconds in still tells. |

## Long frames

The add-ons' time in a frame says nothing of a frame the game itself took long over. 2026-12-03, console:
long frames and then a crash, as the player saw it, and the record held an add-on frame of 186 of 1000 ms at
most, which neither shows the stutter nor clears the add-ons of it. So the game's clock is read every frame
too (one call): the time since the frame before is that frame's whole time, the game's own work (drawing,
the network, loading) and the add-ons' together. A frame of 100 ms or more is a long frame; the add-ons'
time in it is read beside it, and what is left was the game's. Long frames no more than two seconds apart
are one run, which is what a stutter or a freeze looks like. Loading screens and the twenty seconds after
an arrival are left out: the game loads and every add-on works at once there, and only the longest such
frame is kept.

A run goes into the record when its longest frame reaches 250 ms or it holds three long frames, and is
changed there in place while it lasts, so a freeze that ends the UI load leaves its run behind; the record
keeps the last six. At half a second in one frame, or a second in all, it is put on the trail (`long
frames`, where it stands among the scenes shown), a save is asked for at once, and it is a line when it is
over. One frame that never ends is seen by nobody: what the record holds is the stutter before it.

| Line | Written when |
|---|---|
| `long frames: 9 of 100 ms or more within 6.1 s, the longest 2140 ms, 5300 ms in all; add-on code took 40 ms of them (the game's own work) \| from N s after UI load, scene=..., zone=...; before it on the trail: ...` | A run is over that held a frame of half a second or a second of long frames in all. The words in brackets go by the add-ons' share of the time: `mostly add-on code` from a half, `add-on code in part` from a tenth, `the game's own work` below. The scene is the one up as the run began. Twenty lines a UI load; the record goes on. |
| `long frames: 1 of 620 ms; add-on code took 580 ms of it (mostly add-on code) \| ...` | The same for a single frame. |
| `its long frames (a frame's whole time, ...): 14 of 100 ms or more, 5 of them 250 ms or more, 1 a second or more; the longest 2140 ms (1583 s in, scene ...; add-on code 3 ms of it); the longest while loading or arriving 5400 ms (12 s in)` | At load, with the record of the UI load before: what it counted up to its last save. `none of 100 ms or more` is a UI load without one. |
| `its last runs of long frames, newest first: 1575 s in, scene gamepad_worldMap: 9 of 100 ms or more within 6.1 s, ... < 1210 s in, scene hud: 1 of 260 ms; ...` | With it: the last six runs the record kept, the one under way at its last save included. After a crash, set the first one's time against the record's last save and the trail. |
| `long frames: the game gave no clock (...)` | The clock could not be read; a frame's whole time is not read from there on. |

`/ec mem` words the count as it stands.

## When the saved variables are written

A crash leaves the record as the game last wrote it, so how old a record can be hangs on when a console
writes the saved variables in play, which is its own matter. Of five crash records whose last moment could
be checked (2026-11-30 to 12-03), four ended the very second the world map (three, in Cyrodiil and Imperial
City) or the notifications opened, and the fifth ten seconds after the map opened: either the game writes
as a menu opens and the crash came minutes later, or the UI stopped there and the write came with the
game's end. The game gives the room all saved variables take on disk, and the record changes with every
reading, so a figure that moved is a write that came since the reading before. It is read every five seconds
(one call), and each write seen is counted by what came just before it.

| Line | Written when |
|---|---|
| `saved variables were written to disk within the 5 s before this line (the figure for all add-ons moved A -> B MB), #N seen this UI load: 4 s after scene gamepad_worldMap was shown, 34 s after the last priority save request \| time, zone, scene` | A write seen in play. `no scene shown in the 6 s before (the last was ..., N s before)` is one no scene led up to. Fifteen lines a UI load; the count goes on. A write at a loading screen, or within ten seconds of an arrival, is counted without a line: that is where the game is known to write. |
| `saved variables were seen written to disk N times before that save (the figure on disk moved): A at a loading screen, B within 6 s of a scene being shown, C at neither; D of the N within 15 s of a priority save request; the last of them T s in` | At load, with the record of the UI load before. The write that left the record is not among them: it is seen only after it was made. B well above what chance gives says a menu opening makes the game write. |
| `saved variables on disk: the figure stood still across two loading screens (...)` | The figure never moved, across two loading screens: it is not read live on this client, a write cannot be seen this way, and it is read no more. The record then says `could not be seen`. |

## Where the memory rises

The pool is one figure for every add-on, so a pool that climbs over an hour names nobody (2026-12-01,
console: 54 to 73 MB in 26 minutes of one activity kept up at one pace, 10 MB of it in the three and a
half minutes around the inventory, the add-on settings, the mail and the map; a full collection at that
height gives back 1 to 2 MB, so it is held, not garbage). What can be told is where the player was while it
rose and what happened then. The pool and the Lua heap are read each time the scene under way begins to
leave, so what the next scene allocates as it builds and shows counts to that scene, and the change goes to
the scene's entry. The stretch from leaving a zone to twenty seconds after arriving in the next is an entry
of its own, `(loading and arrival)`, and the HUD's two scenes are one. What it cannot tell apart: what a
screen frees or builds as its parts hide after it began to leave counts to the scene after it (as a rule
the HUD), and work an add-on does later or in the background counts to whatever scene is up then. A few game events are counted as they
come: loot, inventory slot updates, full inventory updates, interactions, crafts, currency, experience, combat starting and ending,
effects on the player, chat, guild and friend status, mail, subzones, reticle targets, mounting. The events
of combat and of every unit in sight are left alone: a handler there would add to what is measured.

| Line | Written when |
|---|---|
| `pool change: add-on pool P MB, +D in T (Lua heap +H); by scene: SCENE +A MB (Lua heap +B) in S; ...; counted in that time: loot N, slot updates M, ... \| time, zone` | A minute or more after the last such line, when the pool stands half a megabyte above it: the stretch since, the scenes of it (the one the pool rose most in first) and how often each counted event came in it. `hook calls by add-ons N` is `ZO_PreHook`, `ZO_PostHook` and their `Handler` forms called N times in the stretch: a hook placed again each time a screen opens wraps the function once more each time. A whole minute 2 MB below the last line is a line too (`-D`), and change is counted anew from there. A hundred a UI load. |
| `pool change by scene this UI load (add-on pool now P MB, +D since this add-on's load event): SCENE +A MB (Lua heap +B) in S over N visits, shown from add-on code by AddOn; ... \| why` | Every 5 MB the pool rises and at the game's low memory warning (twelve a UI load, each ending in why it was written); `/ec mem` prints the same without that ending, whenever asked. Every scene of the UI load, the one the pool rose most in first; the ones under 0.3 MB and those past the eighth together. `shown from add-on code by` names the add-ons first seen on the stack when that scene was shown (the `scene NAME shown from add-on code` line has the frames). |
| `where its add-on pool changed, by scene (+D MB in all, counted from this add-on's load event): ...` | At load, with the record of the UI load before: the same listing as that UI load last saved it. After the game switched the add-ons off at the limit, this is where the pool went. |

Reading it:

1. A scene that takes megabytes in seconds, visit after visit, with the Lua heap level or falling beside it:
   the pool counts something there the collector does not return. Its `shown from add-on code by` and the
   `scene ... shown from add-on code` line say which add-on's code the screen is built under.
2. The HUD rising for minutes: read the `pool change:` lines of those minutes for the event that comes
   with every rise and stays away from the minutes without one.
3. The test that settles it is still the switch: disable the add-on the lines point to, play the same
   stretch, and compare the two listings.

## Does the order of enabling set the load order

1. At character select, disable every add-on for one character, then enable them in an order you write
   down: Error Catcher and LibConsoleLogger first, three or four others last, in a known order.
2. Log in. In LibConsoleLogger's settings set Scope to `ErrorCatcher` and open View logs (or export).
3. `load order: ... #K of N` is where Error Catcher stood, and `add-ons loaded after this one (M), in order`
   is the order of the rest. If the ones enabled last come last in the order you enabled them, the order of
   enabling sets it. The library names Error Catcher as an optional dependency, which pulls both ahead of
   the first add-on that uses the library whatever was enabled when, so go by the order of the others.
4. Repeat with another order; `on the UI load before ... the add-ons after it are the same in the same
   order` means nothing moved. The `#12` numbers show whether the order follows the game's own list instead.

## Reading a log

1. Set LibConsoleLogger's Scope to `ErrorCatcher` (errors come along) and export after the fault.
2. Find the `insecure call` line: its untrusted frame says which function was spoiled.
3. Look up from there for the `UNTRUSTED button` line of that button, or the `scene ... shown from add-on
   code` line of that screen: its `addons on stack` and `wrapped by a hook` name the cause. For a dialog's
   button read `when its dialog was asked for`; `when it was built` is as a rule empty.
4. `wrapped by a hook: ZO_Foo (hook by AddOn)` names the add-on. Without a name, or with `also wrapped
   before this add-on loaded`, the wrapper was placed before this add-on loaded: the `wrapped before this
   add-on loaded` line confirms it and `add-ons loaded before this one` lists who it can be. Their sources
   say which.
5. The test that settles it: disable the add-on named, reload the UI, show a prompt, export. `dialog buttons
   built trusted` means it was the cause. (2026-11-24: Lazy Confirm's `ZO_PreHook` on
   `ZO_Dialogs_ShowDialog`.)

## How

While a login lasts the globals carry a metatable and the event manager's two registering functions are
replaced ([Whose memory and whose time](#whose-memory-and-whose-time)); both are undone when it is over.
Every other hook is a `SecurePostHook`: it runs after the game's function has returned and leaves nothing of this
add-on on its stack. `ReloadUI` and `Logout` are followed the same way, to know how a UI load ended; so are
the scene manager's state changes and the travel calls (for the trail) and the sell, buy and repair calls
(for a merchant's lines). A call the game protects or keeps private is left alone. Memory is
read every 5 seconds (a handful of game calls, no allocation) and written only as the table above says.
The add-ons' time is read once a frame (one game call) and at each load event; the game's clock once a frame
beside it, and the add-ons' time once more for a frame of 100 ms or more. The room the saved variables take
on disk is read every 5 seconds (one call of the add-on manager).
The controls are counted a thousand game calls a frame (one per control, one per child fetched). It never calls `ZO_PreHook` / `ZO_PostHook`, whose wrappers are the fault it looks for.
Trust is read with `IsTrustedFunction`, the stack with `debug.traceback`; without either the lines that need
it are left out.

- Test: `luajit test/run.lua` (project root), and again with each of `NO_TRUST=1`, `WRAPPED_BEFORE=1`, `USERDATA_MANAGER=1`, `HOOKED_AFTER=1`, `WATCH_ENDS=1`, `DETAIL_OFF=1` and `AS_SHIPPED=1` in front; the head of `test/run.lua` says what each is. Every mode but `AS_SHIPPED=1` sets `ErrorCatcher.intrusive`, so the parts switched off stay tested
- Upload (repo root): `./env/uploader/upload.sh --src-dir projects/error-catcher/src`
