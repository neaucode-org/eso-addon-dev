# Architecture

Two purposes, one log: say which add-on left a game function or button untrusted, and say how the add-ons'
memory grew, how the UI load before ended and, when that was a crash, what led up to it: the trail, the
long frames and whose time they were, and how old the record can be. See `README.md`
for the lines.

```mermaid
flowchart LR
    subgraph load [file scope, before later add-ons load]
        M[Main.lua] --> H[HookActions: follows ZO_PreHook / ZO_PostHook]
        M --> B[ButtonActions: follows the keybind strip, dialogs, scenes]
        M --> E[ErrorActions: EVENT_LUA_ERROR]
    end
    H -- records --> S[(state.hooks)]
    A[player in world + 3 s] --> SC[ScanActions: IsTrustedFunction over game globals]
    S --> SC
    EV[every later add-on's load event] --> LD[LoadActions: last scan's names, trusted or not]
    LD --> SC
    SC -- this scan's names --> SV[(saved variables: followed on the next UI load)]
    SV --> LD
    SC --> L[LogUtils -> LibConsoleLogger buffer]
    B --> L
    E --> L
    T[every 5 s, each arrival, each later add-on's load event] --> ME[MemoryActions: pool, heap, map pins]
    E -- the low memory notice --> ME
    ME -- every reading --> R[(saved variables: this UI load's record)]
    SE[SessionActions: logout, ReloadUI, save data events] --> R
    TR[TrailActions: scenes shown, banks and stations, travel calls] -- the trail --> R
    ST[StoreActions: a merchant's visit, sell / buy / repair calls by add-on] -- the trail --> R
    ST --> L
    CO[ControlActions: every control under GuiRoot, every 5 min] -- the count --> R
    CO --> L
    R -- at the next UI load --> SE
    SE -- a crash --> CR[(saved variables: the crashes on record)]
    ME -- the pool at load --> RU[(saved variables: the run of the game, its first UI load and where the pool rose)]
    RU -- at every UI load of the run --> SE
    ME --> L
    SE --> L
    TR -- every state of a scene --> LG[LedgerActions: pool and heap as a scene begins to leave, by scene; events counted]
    ME -- every reading --> LG
    B -- who showed a scene --> LG
    LG -- the entries by scene --> R
    LG --> L
    FR[every frame] --> SA[StallActions: the game's clock, a frame's whole time; the add-ons' time in a long one]
    SA -- the count and the last runs, changed in place --> R
    SA -- a run long enough: the trail --> R
    SA --> L
    T5[every 5 s] --> DA[DiskActions: the room the saved variables take on disk; a figure that moved is a write]
    TR -- when a scene was shown --> DA
    DA -- the writes by what came before --> R
    DA --> L
```

| File | Role |
|---|---|
| `Main.lua` | Places the hooks at file scope, attaches saved variables, queues the scan |
| `ErrorCatcherGameUtils.lua` | Guarded reads of the game: trust, traceback, scene name, `SecureHook`, `Guard` |
| `ErrorCatcherTraceUtils.lua` | Parses a trace into frames; add-ons, hook wrappers and the one-line chain |
| `ErrorCatcherErrorUtils.lua` / `ErrorActions` | One line per distinct Lua error; the frame an "untrusted N frames" count lands on |
| `ErrorCatcherButtonUtils.lua` / `ButtonActions` | Untrusted keybind strip buttons, dialogs asked for, scenes shown from add-on code |
| `ErrorCatcherHookUtils.lua` / `HookActions` | Hook calls by add-ons, held until the scan names their tables |
| `ErrorCatcherLoadUtils.lua` / `LoadActions` | Add-ons loaded before and after; the last scan's names checked at each load event, so a wrap gets a moment |
| `ErrorCatcherScanUtils.lua` / `ScanActions` | The once-per-load pass over the globals, a slice of tables per frame |
| `ErrorCatcherMemoryUtils.lua` / `MemoryActions` | The add-on pool at load, per later add-on and every 5 s; when a reading is a line |
| `ErrorCatcherFrameUtils.lua` / `FrameActions` | The add-ons' time in a frame: at each load event, every frame after, the pool every frame while the arrival lasts |
| `ErrorCatcherStallUtils.lua` / `StallActions` | Long frames by their whole time, the game's own work included: counted, grouped into runs, each with the add-ons' share; the last runs in the record |
| `ErrorCatcherDiskUtils.lua` / `DiskActions` | Writes of the saved variables seen (the disk figure moved), counted by what came just before: a loading screen, a scene shown, neither |
| `ErrorCatcherLedgerUtils.lua` / `LedgerActions` | The pool's change by scene, read as each scene begins to leave; a few game events counted; a line for each stretch in which the pool rose |
| `ErrorCatcherSessionUtils.lua` / `SessionActions` | The record of a UI load in the saved variables, how the one before ended, the run of the game and its memory against the run's first UI load, the crashes on record, save errors, add-ons the game disabled, priority saves |
| `ErrorCatcherTrailUtils.lua` / `TrailActions` | The trail: the last things done, kept in the record; scenes, interaction events and travel calls put on it |
| `ErrorCatcherStoreUtils.lua` / `StoreActions` | A visit to a merchant: who, what there was to sell, and the sell, buy and repair calls by add-on |
| `ErrorCatcherControlUtils.lua` / `ControlActions` | The count of the UI's controls by top-level window, a slice per frame |
| `ErrorCatcherWhoUtils.lua` / `WhoActions` | Whose memory and time it is while a login lasts: the pool's rise at each new global while the add-ons' files run, by the add-on whose file defines it; the pool, heap and time over each callback an add-on registers with the event manager; the collection at the game's low memory warning; the forced UI reloads on record |
| `ErrorCatcherLogUtils.lua` | Buffer-only lines, the lines of detail (`LogUtils.Detail`, written with `/ec detail on`), once-per-load lines (capped), lines held until the load event, a listing's digest to tell whether it changed since the UI load before |

## Rules

- A hook body runs on the game's stack after its function returned: it is wrapped in `Guard` (pcall), calls
  no game function beyond plain readers, and allocates nothing for a button already judged.
- This add-on has no dependency and is flagged a library; LibConsoleLogger names it under
  `OptionalDependsOn`, so the game loads it ahead of the library (the other way round would be a loop).
  Every line is held until the library says it has loaded (`LibConsoleLogger.loaded`, 0.7.1+), asked at each
  load event and a frame after the library's own, and for the last time on entering the world.
- The globals are read in one frame (a key added between frames could be missed); tables are read a slice
  per frame. The steps are registered before the globals are read, so a read cut short still finishes.
- A table counts as the game's when it has a trusted function of its own, a `ZO_` name, or a trusted class.
- A name is checked at an add-on's load event, which comes after that add-on's files and before its own
  handler of the event. What the handler wraps shows at the next event, so a moment names both add-ons.
- The game's add-on list is read in a queued step of its own, so the scan does not hang on it. What else the
  add-on manager says, and the first priority save, each have a step too: a call the game refuses in a way
  pcall cannot catch ends only its own step.
- A game function is looked up by name through `GameUtils.Global`, which asks `IsPrivateFunction` first;
  naming a private one raises past pcall.
- The record is one table in the saved variables, changed in place by every reading: whatever the game last
  wrote is the newest state a crash can leave. A logout or reload flag older than 45 s was called off.
- A figure per add-on is the Lua heap's growth between two load events; the pool figure is totalled beside
  it. Both are read live. Whether that stretch holds the add-on's files is not assumed: the load order of
  the UI load before is kept, and at this add-on's own load event the globals of the add-ons that loaded
  after it then are looked for. The scan measures its own allocations inside its own steps.
- The save is asked for with every reading, limited to one request a minute, and sooner (ten seconds after
  the last) at an arrival and when a merchant opens. The record counts the requests and the console's save
  data writes and keeps when the last of each came, so the UI load after can say how its last save stood to
  both: what makes a console save is learned from the field, not assumed.
- The trail is words in the record, never a line: a line reaches the disk only with the log's own saved
  variables, the record's entry with the record. Entries are cut at 90 characters, twelve are kept, and the
  same words twice running are one entry. Nothing saved comes near 2000 bytes (a saved string that long
  fails the whole save on a console); the harness asserts it.
- A crash is a game clock below the record's with no logout on record. A clock that ran on by less than the
  wall clock is a console that slept. A crash early in a run leaves a small clock that the run after has
  passed by its first UI load: a clock under five minutes there is a game just started and counts as a
  crash, said with what it goes by; an older one cannot be told from a long sleep, the line says so, and no
  crash is counted.
- The controls are counted with an explicit stack, a thousand game calls a frame, each step in a pcall of
  its own: a count the game refuses stops, lets go of the controls it held and says so, rather than fail
  every frame.
- A call's caller is every add-on on the stack, innermost first: the innermost alone may be a library, or a
  wrapper another add-on put around the call.
- The log holds a few hundred lines and is shared, so a line earns its place by saying what the UI load
  before did not: a listing that reads the same on every UI load (the scan's, the load order's lists, what
  is followed) is written when its digest differs from the one kept, the scan as the names and hooks that
  came and went since the scan before, and a probe or a request that went as it should writes nothing.
  `/ec scan` and `/ec order` list in full.
- What has to outlast the log is kept in the saved variables and worded again at every UI load: the run's
  first UI load and the one where the pool first stood above it, like the crashes on record. A run ends
  only on a clock that started again; what the clocks leave open goes on in the same run and is said.
- The ledger's entries by scene are the record's own table, changed in place: no copy is made to save
  them. A stretch ends when its scene begins to leave (`SCENE_HIDING`), not when the next is shown, so a
  screen's building counts to that screen. Its event handlers are one addition each and run unguarded;
  an event of every unit in sight is counted with a unit tag filter or not at all.
- A frame's whole time is the game's clock from one frame to the next, read in an update of its own: it
  goes on where the game gives no add-on time, and the add-ons' time is asked for only once a frame was
  long. A run of long frames is one table, in the record from the moment it is worth keeping and changed
  there in place: what a freeze leaves is the run it began with. Loading and the twenty seconds after an
  arrival are no frames of play. The trail takes a run only when it is long enough for a line, since a
  hitch as a screen is built would fill its twelve entries.
- A write of the saved variables is seen, never assumed: the record changes with every reading, so the room
  on disk moves with every write. The reading says so itself when the figure is not live (still across two
  loading screens, where the game does write) and ends. The write that leaves a record is not in that
  record's count, which is seen only afterwards.
- From 0.10.1 `ErrorCatcher.intrusive` is false and this add-on changes nothing other add-ons run on, nor
  runs the collector: `WhoActions.Begin` installs nothing, no floor is set for `OnPool`, `OnWarning` words
  the warning without a collection (README, Whose memory and whose time, says why). As built, for where the
  switch is on:
- The two places this add-on changes what other add-ons run on are bounded by the login and undone after
  it. The metatable on the globals has `__newindex` alone, stores the value first and reads in a pcall, goes
  on only where the globals had none, and is taken off at the first load event of any add-on if it is still its own.
  The event manager's `RegisterForEvent` and `RegisterForUpdate` are replaced by functions that pass every
  argument on and swap the callback alone, and only one that is an add-on's; a probe registration through
  them at once puts the game's own back if it raises; they are put back twenty seconds into the world. A
  callback the game trusts is never wrapped, so no game callback ever runs inside this add-on's code.
- Only a callback the game says is untrusted is wrapped (`IsTrustedFunction` false), and without that check
  nothing is replaced: one of the game's own callbacks inside this add-on's function would run untrusted,
  which is the fault this add-on exists to find.
- Looking the stack up costs add-on time in the frame the add-ons load in, where the game stops running
  add-on code at 1000 ms: past 600 ms in the frame no stack is looked up, and the watch on new globals ends.
- A collection while a login lasts is run from the frame update, never from inside another add-on's
  callback, so the shares of the callbacks do not hold it; three a UI load, skipped in a frame with more
  than 300 ms of add-on time behind it. The one at the game's warning is run from the warning's own handler,
  which may be inside an add-on's callback (that callback's share then holds what it gave back): four a UI
  load, two passes, one past 600 ms of add-on time in the frame, none past 850.
- The files' shares end at the first load event of any add-on, where the watch on new globals is taken off
  ahead of everything else this add-on does at a load event: an error in its own start cannot leave the
  metatable on. Only this add-on's `__newindex` is taken off a metatable another add-on has put a key on.
- The builtins the watch and the registering functions use (`rawset`, `pcall`, `type`, `next`) are locals
  of the file: they run inside other add-ons' code, where a later add-on may have replaced a global.
- A wrapped callback is called without pcall, its results passed through by a vararg tail: an add-on's error
  reaches the game with its own trace. A reading left under way by one that raised is let go at the next
  frame. What a callback took lives in a table of the record, changed in place.
- The stack is looked up as text, the add-on names matched out of it, with no frame tables built: a lookup
  runs while other add-ons load, and what it allocates is left out of the next reading. Lookups are capped
  (1500 for the files, 800 for a login's callbacks) and kept by the name registered under.
- A line of detail is asked for through `LogUtils.Detail`; whether it is written is the saved switch, which
  for a line held before the saved variables attach is decided when the held lines go out.
- A memory line is written on a new high, never on every change: garbage moves the pool by megabytes within
  seconds. Memory lines are capped per UI load; the record goes on past the cap.
