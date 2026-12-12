# Getting logs back from a console

A console has no file you can read and no dependable chat output (`d()` prints only into chat, which must be open and scrolled). The one way data leaves the console is the web browser: `RequestOpenUnsafeURL(url)` opens the console's browser on a URL, and a URL can carry about 8,191 characters (a sweep on the console, 2025-12-21: a URL of 64,000 characters opened no browser). LibConsoleLogger uses that: it buffers log lines in the game and exports them as URLs to a receiver on your computer.

## Parts
- **LibConsoleLogger** (`projects/console-logger/src`, also on Bethesda.net): the in-game library. Your add-on calls `LibConsoleLogger:For("MyAddon")` and `logger:Log(msg)` (buffer and chat) or `logger:Buffer(msg)` (buffer only); `LibConsoleLogger:Log(msg)` works too, unscoped and untagged. The buffer survives `/reloadui`, zone changes and relogs (it lives in the library's saved variables); a crash, or the game closed from the console's home screen, loses the lines since the last write ([console/console-facts.md](console/console-facts.md), Saved variables); lines since the last loading screen are lost when the game is closed by force or crashes. Full API: [projects/console-logger/README.md](../projects/console-logger/README.md).
- **The receiver** (`projects/console-logger/src/log_receiver.py`, Python 3 standard library only): an HTTP server that decodes each request and appends the text to its output.

## Steps
1. On your computer: `python3 projects/console-logger/src/log_receiver.py >> console.log` (port 7878; `python3 ... 9000` for another). It listens on every interface: use it on a home network.
2. Find your computer's address on that network (`ipconfig getifaddr en0` on macOS). Keep it fixed (a DHCP reservation on the router, or a manual address), because typing it on a gamepad keyboard is the slow part of every change.
3. On the console: Settings → Add-Ons → Console Logger: switch logging on, set Export URL to `<address>:7878`, choose the Scope (the add-on under study, so an export carries its lines, the `UI loaded` markers and the game's errors only).
4. Reproduce, then export (the settings button, or your add-on's own `/myaddon export` that calls `LibConsoleLogger:Export()`). The console's browser opens once per chunk; close it each time (a page cannot close the browser: `window.close()`, a `javascript:` URL and a second URL while open were each tried, 2025-12-21/22).
5. Read `console.log`. Each chunk arrives under `[LibConsoleLogger] --- export N chunk i/M ---`: check the numbers run 1..M, since the library sees the browser open and close, never whether the request arrived. A missing chunk is sent again from the settings, Past exports.

Wire format, for writing your own receiver: `GET <url>?z=<base64url raw DEFLATE>&h=<export>.<chunk>.<chunks>[.a]` (packed, the default) or `?d=<base64url text>`; `python3 log_receiver.py --decode < urls.txt` decodes URLs without a server ([projects/console-logger/README.md](../projects/console-logger/README.md), Wire format).

## What a log line costs
- The buffer is shared by every add-on that logs; a line per frame fills it in seconds. Log one line per event or per change, and put verbose lines behind your add-on's own debug setting.
- Nothing saved may be a string of 2,000 bytes or more ([console/console-facts.md](console/console-facts.md), Saved variables); the library cuts lines at 1,900 bytes.
- An export of 32 chunks raised the add-on memory pool by over 4 MB in 2 MB steps (2026-11-30); the library runs a full collection after the last chunk.

## The game's errors
A console shows no error window. LibConsoleLogger registers `EVENT_LUA_ERROR` (public, fires on console) and buffers each error as `[Errors]` lines with the head of its stack trace, once per UI load then as counts (`x10`, `x100`). Read those lines first in any export.
