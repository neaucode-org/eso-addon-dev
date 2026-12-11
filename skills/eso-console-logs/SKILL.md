---
name: eso-console-logs
description: "Use when an ESO console add-on does nothing, or a log is read."
version: 1.0.0
license: see LICENSING.md
metadata:
  kind: task
---

# Logs from an ESO console

Produces log lines on your computer holding what the add-on's code received on the console, then a fix driven by them.

## When to use
- An add-on loads but a feature never fires; "nothing is logged"; a button does nothing
- Reading an export: errors, untrusted calls, memory lines
- Not for: uploading (`eso-console-release`)

## Procedure
1. **Receiver up**: `python3 projects/console-logger/src/log_receiver.py >> console.log` on the computer; its LAN address and port are the Export URL in the console's Console Logger settings. Done when a test request appears: `curl -s "http://<address>:7878/?d=$(printf '[Test] hello\n' | base64 | tr '+/' '-_')"`.
2. **The add-on logs through LibConsoleLogger**: `LibConsoleLogger:For("MyAddon")`, `logger:Log` / `logger:Buffer`, a `/myaddon export` command calling `LibConsoleLogger:Export()`; LibConsoleLogger in the manifest and as a required mod on the listing.
3. **Instrument the boundary**: every engine callback's entry with `tostring`/`type` of its arguments, every early return with its reason.
4. **Round trip**: upload, the player reloads and reproduces, sets Scope to the add-on, exports; check chunk numbers run 1..M; read `[Errors]` lines first.
5. **Fix what the log shows**, then strip the instrumentation behind a debug setting.

Details: [docs/logs-from-console.md](../../docs/logs-from-console.md), [docs/debugging-from-logs.md](../../docs/debugging-from-logs.md).

## Gotchas
- `d()` output is not evidence on a console.
- An export that comes back `empty` has nothing under the selected Scope: check the Scope row first.
- Logs hold other players' account names: never commit them.
