# LibConsoleLogger

A shared logging library for Elder Scrolls Online **console (gamepad)** addons.

Consoles have no `d()` output and no `SavedVariables` file you can read from disk mid-session. LibConsoleLogger fills that gap with three complementary tools:

- **Chat log output** — logged lines are mirrored to the console text chat as system messages (toggleable in settings).
- **An in-game log viewer** — a gamepad dialog that shows the buffered log without leaving the game.
- **A web export transport** — ships the buffered log off-console by encoding it into URLs opened in the console's built-in web browser, received by any HTTP endpoint you control (a reference receiver is included).
- **Error capture** — a console shows no error window, so the library records the game's Lua errors itself, from any addon or the base UI (see Errors).

## Installation

Ship it like any other library. Consumers declare it in their manifest:

```
## ConsoleDependsOn: LibConsoleLogger
```

The manifest declares `## AddOnVersion`, so if multiple addons bundle different copies, the game loads only the newest one.

Settings UI requires [LibHarvensAddonSettings](https://www.esoui.com/downloads/info2860-LibHarvensAddonSettingsforConsole.html); the library degrades gracefully without it (logging and the API still work, but there is no in-game settings page).

The settings page is listed as **Console Logger** among the add-on settings (Settings → Add-Ons), which sorts it by that name; the add-on itself, its manifest Title, the global and the saved variables keep the name LibConsoleLogger. The page opens on **Export buffered logs**, so one press starts an export; below it come the submenus **Logging and export** (the switches, the Export URL, Scope, View logs, Clear), **Past exports** and **For addon developers**.

## Quick start (for addon authors)

```lua
-- Get a logger scoped to your addon. Every line is prefixed "[MyAddon] ",
-- immediate exports carry source:MyAddon in their metadata header, and
-- MyAddon becomes a scope the user can pick in the settings (see Scopes).
local logger = LibConsoleLogger:For("MyAddon")

logger:Log("Loaded v1.0")               -- buffer a line + mirror to chat (if chat mirror on)
logger:Log("state:", someTable)          -- tables are expanded recursively (cycle-safe)
logger:Buffer("silent line")             -- buffer-only, never chats; returns ok, reason
logger:Debug("urgent", details)          -- export immediately (requires configured URL)
logger:Export()                          -- export everything buffered so far
logger:Clear()                           -- drop the buffer
```

You can also call the same methods on `LibConsoleLogger` directly (unscoped, no prefix). Short aliases exist for interactive use: `L` = `Log`, `DD`/`Buffer` = `DebugDeferred`, `D`/`ExportNow` = `Debug`, `E` = `Export`, `C` = `Clear`.

### Semantics you should know

- **Everything is a no-op until the user enables the library** (settings page or `LibConsoleLogger:Enable()`). `Log` silently does nothing when disabled; `Buffer`/`Debug`/`Export` return `false, "disabled"`. Log calls are cheap enough to leave in shipping code.
- **Chat mirroring**: when enabled (default on, "Log to chat" in settings or `SetChatEnabled`), every `Log` line also lands in the user's chat log as a system message. `Buffer` never chats.
- **Buffering never requires an export URL.** You can log and read the dialog without ever configuring one. Only `Debug` (immediate export) and `Export` need the URL.
- **The buffer is bounded** at 1 MB **and a configurable number of lines** (ring buffer, O(1) eviction); oldest lines are evicted first. The line cap is the "Buffer size" setting (50–4000, default 4000; `GetMaxLines`/`SetMaxLines`). One export round trip carries a URL's worth: with packing on (the default, 0.8.0+) some 20-30 KB of log text, without it ~6 KB (~80 short lines), so a busy session's export is a handful of browser open/close cycles. Disabling the library clears the buffer and cancels any export in progress.
- **A line handed in before the library's own load event is dropped**: the saved "enabled" switch is not read until then. `LibConsoleLogger.loaded` is `true` from that event on (0.7.1+). An add-on that loads ahead of the library holds its lines until it is set.
- **Nothing the library saves is a string of 2000 bytes or more** (0.7.2+). The game does not save such a string, and on the console a saved table that holds one fails the whole save: the "auto save file is corrupted" prompt, after which nothing any add-on saves reaches the disk until the game is restarted (2026-11-24, 0.7.0 and 0.7.1: the kept chunks of an export were strings of some 6 KB, and the prompt followed each export). A buffered line longer than 1900 bytes is kept as several lines, the later ones under the same `[Name] ` tag and marked `(continues the line above) `; the kept chunks of an export are held in pieces. What an earlier version saved is made safe at load: a long line is cut the same way, an export kept in long strings is dropped.
- **The buffer survives `/reloadui`, zone changes and relogs.** It lives in the library's saved variables, which the game writes at every loading screen, reload and logout, and each UI load appends one marker line: `[LibConsoleLogger] --- UI loaded 2026-11-14 21:03:05 (game clock 42155.5 s, 212 earlier lines kept, v0.7.3) ---`. The game clock restarts with the game, so a low value marks a full restart; the version (0.7.3+) says which build of the library wrote the log. Lines logged after the last loading screen are lost if the game is force-closed or crashes. `Export` and `Clear` empty the saved copy too; an export's chunks are kept apart (see Past exports).

## Scopes

A scope is the name an addon logs under: `LibConsoleLogger:For("MyAddon")` registers it and tags each of its lines `[MyAddon] `. The tag on the line is the scope, so a line saved by an earlier UI load keeps its scope, and an addon that writes `[MyAddon] ` in front of an unscoped `Log` call counts too. Lines without a tag belong to no scope and show only under "All scopes".

The settings page has a **Scope** row listing "All scopes" and every scope known: the ones registered this session, the ones with lines in the buffer, and the one selected. The selection is saved, and it filters what the user sees and sends:

- **View logs** shows that scope's lines under a `Scope: MyAddon` heading.
- **Log to chat** mirrors only that scope's lines.
- **Export** (the settings button, `LibConsoleLogger:Export()` and so any addon's own export command) sends only that scope's lines, then removes those lines from the buffer; the other scopes stay buffered.

The library's own lines, the `UI loaded` markers, show under every scope, since they are the only clock a log has; so do the game's errors while "Include errors" is on (see Errors). Every scope keeps being buffered whatever is selected, so the user can switch after the fact. Because a scoped export carries one addon's lines, the buffer can stay at its full size without the export taking dozens of round trips. `Clear` empties every scope.

From code: `LibConsoleLogger:GetScopes()` returns the sorted names, `GetScope()` the selection (`""` for all scopes) and `SetScope(name)` sets it.

## Errors

While logging is enabled the library listens to `EVENT_LUA_ERROR` and buffers every error under the `Errors` scope, whichever addon or part of the game raised it, as if the game had logged it through the library:

```
[Errors] user:/AddOns/MyAddon/MyAddon.lua:42: attempt to index a nil value
[Errors] stack traceback:
[Errors] user:/AddOns/MyAddon/MyAddon.lua:42: in function 'Open'
```

- Each distinct error is recorded once per UI load in full (the first 1000 characters of its text, one tagged line per line of the trace), then as a count when it repeats: `[Errors] x10: <first line>`, `x100`, `x1000`. An error raised every frame therefore costs a handful of lines.
- Errors are buffered only, never mirrored to chat.
- **Include errors** (settings, on by default; `IsIncludingErrors()` / `SetIncludeErrors(b)`) decides whether they come along with a selected scope, in the log dialog and in an export. Under "All scopes" and under the `Errors` scope they show either way, and they are recorded either way.
- A scoped export that carried errors removes them from the buffer with the scope's lines, so the next export does not repeat them.

An addon has no need to register `EVENT_LUA_ERROR` for logging once it depends on this library.

## The add-ons installed

A fault can come from an add-on that logs nothing, so once a UI load, at the first `EVENT_PLAYER_ACTIVATED` (every add-on has loaded by then), the library buffers the list of every add-on and library installed, as the game's add-on manager gives it (`GetAddOnManager()`, `GetNumAddOns`, `GetAddOnInfo`, `GetAddOnVersion`):

```
[LibConsoleLogger] --- add-ons: 60 installed, 30 libraries; states: enabled 57, disabled 1, dependencies_disabled 1, version_mismatch 1 (each: name vAddOnVersion, lib, off when switched off, its state when not enabled) ---
[LibConsoleLogger] add-ons 1/4: AlphaGear v6410, ArkadiusTradeTools v2120, ..., Destinations v3020 off dependencies_disabled, ...
[LibConsoleLogger] add-ons 2/4: LibAddonMenuSoundSlider v3 lib, LibChatMessage v108 lib, ...
```

- **Each add-on** is its name (its folder and manifest name), `v` and its `## AddOnVersion` (`v0` where the manifest has none; the game gives add-on code no `## Version` text), `lib` for a library, `off` where the user has switched it off, and the game's load state (`ADDON_STATE_...` in lower case without the prefix) where it is not `enabled`.
- **Sorted by name, several to a line** (about 400 bytes of entries a line): some 60 add-ons take 5 lines and about 1.8 KB, so a reload does not push a session's own lines out of the buffer. Every line starts `[LibConsoleLogger] ` and then `--- add-ons:` or `add-ons n/m:`, and shows under every scope.
- Written only while logging is enabled, once a UI load (a zone change writes nothing); nothing is kept once it is written.

## The log on screen

A crash of the game takes the lines since its last save with it: the buffer lives in the saved variables, and a game that goes down writes none. A recording of the game keeps what the screen showed up to its last frame. The settings row **Show log on screen** (Off, or one of the four corners; saved) draws the newest lines in that corner as they are logged, over the world and every menu, so the last frame of a recorded crash holds the last thing any add-on logged.

- **A line** is drawn in the call that logs it, with the game's clock in front (`1285.3 [MyAddon] the trader opened`), cut to about two rows. The lines already buffered when it is switched on, or when the UI loads with it on, are drawn first, grey and without a clock.
- **The header** above the lines is written four times a second: wall clock, the game's clock, the scene on show and the add-ons' memory. Where it stands still in a recording is the frame the game stopped at. It says `LOGGING IS OFF` while logging is disabled, since nothing new is drawn then.
- **The scope** selected filters it as it filters chat and the log dialog.
- **A draw that throws** ends nobody's call: the line is buffered as ever, the log on screen switches itself off until the next UI load, and one line in the buffer says why (`the log on screen is switched off until the next UI load: ...`).
- Off, it costs one lookup a line. The lines are the game's own text buffer control, the one its chat windows are made of (`LibConsoleLoggerScreenLog.xml`).

From code: `LibConsoleLogger.ScreenLog.Get()` returns the place (`""` for off, `topleft`, `topright`, `bottomleft`, `bottomright`) and `ScreenLog.Set(place)` chooses it.

## API reference

| Method | Behavior | Returns |
| --- | --- | --- |
| `Log(...)` | Buffer values + mirror to chat; tables expand recursively | nothing |
| `DebugDeferred(...)` | Buffer values (no chat), report success | `ok, reason` |
| `Debug(...)` | Export values immediately (skips buffer) | `ok, reason` |
| `Export()` | Export the buffer, then clear it; with a scope selected, that scope's lines only | `ok, reason` |
| `Clear()` | Drop the buffer, every scope | `ok, cleared` |
| `GetPastExports()` | The last few exports, newest first: `{ id, at, scope, chunks, opened, opens, bytes }` | `table[]` |
| `ExportAgain(id, which)` | Send a past export again; `id` nil is the newest, `which` is nil / `"all"`, `"unopened"` or a chunk number | `ok, reason` |
| `IsEnabled()` / `SetEnabled(b)` / `Enable()` / `Disable()` | Runtime + persisted toggle | — |
| `IsChatEnabled()` / `SetChatEnabled(b)` | Chat mirroring toggle (persisted) | — |
| `GetMaxLines()` / `SetMaxLines(n)` | Buffer line cap, clamped to 50–4000 (persisted); lowering trims the buffer at once | `number` |
| `For(source)` | Cached scoped logger tagging all output with `source`; registers `source` as a scope | `LibConsoleLoggerScoped` |
| `GetScope()` / `SetScope(name)` | The scope viewed, mirrored to chat and exported (persisted); `""` is all scopes | `string` |
| `GetScopes()` | Every scope registered, buffered or selected, sorted | `string[]` |
| `IsIncludingErrors()` / `SetIncludeErrors(b)` | Whether the game's errors come along with a selected scope (persisted, default on) | `boolean` |
| `IsCompressing()` / `SetCompress(b)` | Whether an export packs its chunks (persisted, default on) | `boolean` |

Failure reasons: `"disabled"`, `"no-url"`, `"empty"`, `"busy"` (an export is already running), `"unsupported"` (missing game API, e.g. `RequestOpenUnsafeURL`), `"unknown-export"` (`ExportAgain` with an id no longer kept).

`LibConsoleLogger.WebExport` exposes the lower-level transport (`SetUrl`/`GetUrl`, `BufferGetLines(scope, includeErrors)`, `SubmitBuffered(cfg, scope, includeErrors)`, `CancelExport`, `ExportRaw(type, source, text)`, `Resend(id, which)`, `ClearPastExports()`) for advanced consumers; there the scope and the errors switch are arguments, and leaving them out means all scopes.

## How export works

The only outbound channel on console is opening a URL in the system browser, so the export encodes log text into URL query strings:

```mermaid
flowchart LR
    A[Buffered log text] --> B[Whole lines packed<br/>into chunks, DEFLATE]
    B --> C[URL-safe base64<br/>url?z=...&h=...]
    C --> D[Open in console browser]
    D --> E[Receiver decodes and<br/>appends to stream]
    E --> F{More chunks?}
    F -- "user closes browser" --> D
    F -- no --> G[Done]
```

- Chunks are sized to an 8191-character URL limit: ~6 KB of bytes each.
- **Each chunk is packed** (0.8.0+, "Compress exports" in the settings, on by default; `IsCompressing()` / `SetCompress(b)`): as many whole lines as fit the limit once deflated, since a log repeats itself (tags, stack frames, the same line with another number). Measured on three real exports of 27, 146 and 191 KB: 2, 7 and 6 chunks, where the text as it is took 5, 26 and 32. Every chunk is a complete stream by itself, so chunks can arrive in any order and one sent again needs nothing else.
- Packing happens inside the call that starts the export and is bounded (the first 400 KB of text, 300 ms): past that, and for a line too long for a chunk or text that does not pack, the rest of the export goes out as it is. One export can therefore hold chunks of both kinds, packed ones first.
- When the last chunk has gone the library runs one full garbage collection: an export's working text otherwise stays counted against the add-ons' memory (4 MB after a 32-chunk export, 2026-11-30). A packed export allocates about half of what the same text allocates sent as it is (2.4-2.8 MB against 4.9-6.2 MB under Lua 5.1, for the 146 and 191 KB exports).
- **One chunk per browser open/close cycle**: the library opens the browser, waits for you to close it, then opens the next chunk. If the browser fails to open within 10 s it retries once, then cancels.
- **The confirm trial (0.9.2)**: each chunk brings up the game's "Confirm Open URL" prompt, which the game builds in its internal UI, where add-ons do not run. Once a UI load the library writes which of the prompt's names the add-ons' UI holds (`confirm trial: ConfirmOpenURL ...`). Where `ConfirmOpenURL` is there, 1.5 s after a chunk is asked for and while no browser has opened, the game's own frame calls it with the chunk's URL (`docs/console/running-game-code-as-the-game.md`, technique 3, through `pcall`), and lines say it was called and when the browser opened after it.
- Export progress ("chunk 2/5", "Export complete") appears as a status footer in the log dialog — it is deliberately kept out of the buffer so it never contaminates the exported data.
- **Every chunk goes under one line naming its export and its place in it**: `[LibConsoleLogger] --- export 12 chunk 3/7 ---`. Text sent as it is carries the line; for a packed chunk the receiver writes it, from the `h` parameter. The library sees the browser open and close, never whether the receiver got the request, so the received log is where a missing chunk shows: a gap in the numbers.

### Past exports

An export takes its lines out of the buffer the moment it starts. Its chunks are kept, in the saved variables like the buffer, so a chunk that did not arrive (the browser never opened, the receiver was down, the export was cancelled or the UI reloaded half way) can be sent again:

- The last 5 exports are kept, up to 512 KB of chunk text; older ones are dropped first and the newest is kept whatever its size. Disabling logging forgets them.
- Settings, **Past exports**: choose an export (`#12 11-24 16:06 MyAddon, 5/7 opened`), choose **all** its chunks, the ones **not opened yet**, or **one chunk** by number, then **Send**. From code: `LibConsoleLogger:ExportAgain(id, which)`.
- A chunk sent again says so: `[LibConsoleLogger] --- export 12 chunk 3/7, sent again ---`. It goes to the Export URL as set now, so a wrong URL can be corrected first; a URL much longer than at export time may leave a full chunk no room, which the status line says.
- "Opened" counts browser opens per chunk. It is the most the library knows; a chunk can open and still not arrive.

### Practical limits and known behavior

- A full 1 MB buffer would take some 30-50 open/close cycles packed, ~170 as it is. This transport is built for **dev-loop debugging** (tail a few KB of recent activity), not bulk dumps. Export early and often, or `Clear()` before reproducing an issue.
- The library treats *any* browser-open event as chunk delivery; opening the browser manually for something else mid-export can confuse the state machine. Cancel with `LibConsoleLogger.WebExport.CancelExport()` if that happens.
- A packed chunk always ends on a line. A buffered line is at most 1900 bytes (see above), so as a rule a chunk of text sent as it is ends on a line too. Should a line still be longer than a chunk (a very long Export URL leaves little room), it is split across two; receivers must concatenate the raw decoded stream without inserting anything (the reference receiver does this). The second chunk's line then starts on a line of its own and ends `, continues the line above ---`: take that line and the newline before it out to join the halves.

## Wire format

A request comes in one of two forms; both use the **URL-safe base64 alphabet** (`-` and `_` instead of `+` and `/`, RFC 4648 §5) with `=` padding.

- **Packed** (0.8.0+): `GET <your-url>?z=<base64>&h=<export>.<chunk>.<chunks>[.a]`. `z` decodes to a raw DEFLATE stream (RFC 1951, no zlib or gzip header) of whole lines, complete in itself: `zlib.decompress(data, -15)` in Python. `h` names the chunk; `.a` marks one sent again. The receiver writes the chunk line below, then the inflated text.
- **As it is**: `GET <your-url>?d=<base64>`. Decode and append; do not add newlines. The payload starts with its chunk line.

A receiver that reads only `d` needs "Compress exports" switched off.

The chunk line (0.7.0+), tagged as the library's own:

```
[LibConsoleLogger] --- export 12 chunk 3/7 ---
[LibConsoleLogger] --- export 12 chunk 3/7, sent again ---
```

Immediate exports (`Debug`) carry one metadata line after it:

```
type:debug|source:MyAddon|time:1753500000
```

Buffered exports have no metadata line; buffered lines from scoped loggers carry their `[Source] ` prefix inline.

## Reference receiver

```bash
python3 src/log_receiver.py            # listens on :7878
python3 src/log_receiver.py 9000       # custom port
python3 src/log_receiver.py --filter 'GUILD|NODE'   # filtered view (line-based)
python3 src/log_receiver.py --decode < urls.txt     # no server: decode request URLs, one per line (the tests use it)
```

Then set the export URL in-game (settings page → "Export URL" → Set, or `LibConsoleLogger.WebExport.SetUrl("<your-lan-ip>:7878")`). The scheme is optional — `192.168.1.50:7878` is normalized to `http://192.168.1.50:7878`; an explicit `http://`/`https://` is kept as-is. The receiver writes the reconstructed stream to stdout and serves a self-closing success page so the chunk cycle stays smooth. Without `--filter` the output is a byte-faithful reconstruction; with it, a line-based filtered view.

## Tests

From this folder, one at a time, each file printing its pass line last (`test/eso_stub.lua` stands in for the game; `deflate.lua`, `packed.lua` and the export tests also call `python3`):

```bash
for t in addons buffer confirm deflate errors packed persist reexport scope screenlog settings; do luajit test/$t.lua | tail -1; done
luajit test/wire.lua /tmp/wire.txt    # writes one export's URLs for a real receiver; prints their count
```

`test/settings.lua` lists the settings page in order and checks the name it registers under and that the export button is its first control, above every submenu.

## Releasing

1. Bump `## Version` in `src/LibConsoleLogger.addon` **and** `LibConsoleLogger.version` in `src/LibConsoleLoggerTypes.lua` (they must match).
2. Bump `## AddOnVersion` — integer, scheme `major*10000 + minor*100 + patch` (e.g. 0.1.0 → 100). The game uses this to pick the newest copy when consumers bundle the library.
