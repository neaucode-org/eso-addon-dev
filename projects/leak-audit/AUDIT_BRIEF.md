# ESO addon memory-leak audit — shared brief

You are auditing Elder Scrolls Online (console/gamepad) Lua addons for **memory leaks and unbounded memory growth**.
Symptom: the game runs out of Lua memory over a play session and crashes / force-reloads UI. At least one addon or
library in this set is responsible. Review is STATIC: read the code, run nothing. Paths are from the repository root. Files may be CRLF: pipe through
`tr -d '\r'` before `sed -n`/`cat -n`.

## Where
- Downloaded originals: `projects/leak-audit/orig/<uuid>/<AddonFolder>/`
- Manifest of uuids/titles/deps: `projects/leak-audit/manifest.json`
- Base-game UI source for reference: `env/reference/esoui/esoui/`
  (`ESOUIDocumentation.txt` at submodule root lists the API: `grep '^\* FuncName'`)
- Write your report to `projects/leak-audit/reports/<slice>.md`
- Do NOT modify anything under `orig/`. Do NOT commit. Read-only investigation.

## Console constraints
- ~100 MB Lua heap cap shared by ALL addons (game warns near it, force-reloads UI at it → looks like a crash).
- SavedVariables are held in memory AND written at every loading screen; big SVs count against the cap.
- Lua 5.1 64-bit sizes: table ≈ 56 B + 40 B per hash node (+16 B per array slot); string ≈ 24 B + len; closure ≈ 40 B + 16 B/upvalue.
- Controls (CreateControl / CreateControlFromVirtual / WINDOW_MANAGER:Create*) are NEVER garbage-collected. Any code
  path that creates controls per-event/per-refresh instead of pooling (ZO_ObjectPool / ZO_ControlPool) is a hard leak.

## Leak patterns to hunt (grep for each, then read the surrounding code)
1. **Unbounded tables**: caches/logs/histories keyed by itemLink, unitTag, timestamp, name, or index that are appended
   to on events and never pruned/cleared (`table.insert`, `t[#t+1]`, `t[key] = {…}` inside event handlers).
2. **Control creation without pooling**: `CreateControl`, `CreateControlFromVirtual`, `WINDOW_MANAGER:CreateControl`,
   `CreateTopLevelWindow` inside functions called more than once (refresh/update/event/OnShow). Also anonymous names
   (nil / `""` name) which allow unlimited duplicates.
3. **Handler/hook stacking**: `ZO_PreHook`, `ZO_PostHook`, `SecurePostHook`, `ZO_PreHookHandler`, `SetHandler`,
   `RegisterCallback`, `RegisterForEvent`, `RegisterForUpdate` called inside functions that run repeatedly (not once
   at load), each time creating a fresh closure. Also `RegisterForEvent` with dynamically generated names.
4. **Timers**: `zo_callLater` / `RegisterForUpdate` loops that re-arm themselves and are never cancelled on hide/
   unload; `RegisterForUpdate` with high frequency (< 100 ms) doing allocations.
5. **Per-frame allocation churn**: OnUpdate / RegisterForUpdate handlers that build tables, concat strings,
   call `GetItemLink`/`zo_strformat`/`string.format` per slot per tick. (Churn is not a leak per se but it drives GC
   pressure and fragmentation on console; note it separately, ranked lower.)
6. **SavedVariables growth**: what is written to SV, is it bounded (e.g. sales history, logs, per-character
   snapshots, item caches). Estimate size after N hours/days.
7. **Big static data**: large embedded data tables/strings (price DBs, pin coords) — estimate decoded in-memory size;
   check whether they are decoded lazily/once and whether decoded results are cached AND the encoded source retained.
8. **Closures in hot paths**: functions creating closures per call (`function() … end` passed to sort/filter/callLater
   inside loops).
9. **Scene/fragment/keybind churn**: `KEYBIND_STRIP:AddKeybindButtonGroup` without matching Remove, fragments added
   repeatedly, `SCENE_MANAGER` callbacks registered per-show.
10. **Tooltip/item-preview buffers, string caches** keyed by item link (links include unique IDs → unbounded).

For libraries also check: does the lib's API let *callers* leak (e.g. a task/queue that keeps references to finished
jobs, callback lists that only grow, per-call control creation)?

## Method
1. Inventory: for each addon in your slice, list files + line counts, read the `.addon` manifest (SavedVariables,
   DependsOn), and read the main init/`EVENT_ADD_ON_LOADED` path fully.
2. Run the greps above across the slice, then read every hit in context.
3. For every finding record: severity (CRITICAL = grows without bound during normal play; HIGH = grows per
   zone/loading screen or per menu open; MEDIUM = bounded but large / churn-heavy; LOW = style), `file:line`,
   the trigger (what event/action makes it grow), growth per trigger in bytes (use the size table), and a one-line
   fix sketch.
4. Rank the slice: which addon in your slice is the most likely crash cause, and why. Also state what you RULED OUT
   (addons you read that look clean) — empty ruled_out is a defect.

## Final message (exactly this shape)
```
status: complete | incomplete | blocked | truncated
slice: <name>
verdict: <one paragraph: most likely leaker in this slice + confidence>
findings:
  - addon: <folder> | severity: CRITICAL|HIGH|MEDIUM|LOW | locator: <path:line> | trigger: <event> | growth: <bytes per trigger or "bounded"> | fix: <one line>
  ...
ruled_out:
  - <addon>: <why it looks clean>
artifacts:
  - projects/leak-audit/reports/<slice>.md
open_questions: [...]
```
The report file must contain the same findings with code excerpts (≤15 lines each) so a reviewer can verify without
re-reading the addon.
