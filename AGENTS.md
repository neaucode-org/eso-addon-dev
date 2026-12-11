# Agent guide

This repository is a workspace for Elder Scrolls Online add-ons for the consoles (gamepad UI). Read `README.md` for the stages, then load the skill for the task at hand:

| Task | Skill |
|---|---|
| Starting, structuring or reviewing a console add-on; what the console allows | `skills/eso-console-addon/SKILL.md` |
| Code that saves, derives or holds data; memory that climbs | `skills/eso-console-memory/SKILL.md` |
| Making the game's own code run a game function (a call the engine treats differently for add-ons) | `skills/eso-console-game-entry/SKILL.md` |
| A feature that does nothing on the console; reading an exported log | `skills/eso-console-logs/SKILL.md` |
| Releasing to a console, listing fields, dependencies, APIVersion | `skills/eso-console-release/SKILL.md` |

Facts that hold for every console add-on:
- The game's UI source is in `env/reference/esoui/esoui/` (a submodule; files are CRLF, read them through `tr -d '\r'`). `env/reference/esoui/ESOUIDocumentation.txt` lists the API: `grep -n '^\* FunctionName' env/reference/esoui/ESOUIDocumentation.txt`.
- A private function cannot be called, or even read, from add-on code: `IsPrivateFunction("X")` first (docs/console/console-facts.md, Calls).
- `d()` output is not dependable on a console; evidence comes from logs exported off the console (docs/logs-from-console.md).
- Offline tests are a filter; a change to UI, events, timing or memory is proven by a console run with logs.
- Never write a secret into a tracked file: `SECRETS.md` says where each one goes. Run `python3 env/tools/pii_scan.py tree .` before a commit that adds data from a console.
