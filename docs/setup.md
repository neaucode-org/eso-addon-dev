# Setup: editor, types, the game's source

1. **Clone** with submodules (README, Clone). `env/reference/esoui` is the game's UI source.
2. **Move the game's source to the live version**: `git -C env/reference/esoui fetch origin live pts && git -C env/reference/esoui checkout origin/live` (the same command as SOURCES.md). Check: `head -c 80 env/reference/esoui/ESOUIDocumentation.txt` names the API version.
3. **Type definitions** for the editor: download them into `env/types/eso-api/` ([env/types/README.md](../env/types/README.md)).
4. **Editor**: VS Code or Cursor with the "Lua" extension by sumneko (LuaLS). `.vscode/settings.json` sets Lua 5.1 and the types folder. The game runs Lua 5.1: its own source calls the global `unpack` (gone in 5.2), e.g. `libraries/zo_mostrecenteventhandler/zo_mostrecenteventhandler.lua:40`; write nothing newer (no `goto`, no `//`, no `utf8` library). That the console's VM matches 5.1 exactly: to confirm.
5. **LuaJIT** for tests and syntax checks: `brew install luajit`; `luajit -bl file.lua > /dev/null` compiles a file without running it (a syntax check), `luajit -joff test/run.lua` runs a harness ([testing-offline.md](testing-offline.md)).
6. **The uploader**: Wine and the CLI ([env/uploader/README.md](../env/uploader/README.md)), your login in `env/.env` ([SECRETS.md](../SECRETS.md)).
7. **The log receiver**: Python 3, nothing else ([logs-from-console.md](logs-from-console.md)).

## Reading the game's source
The source answers most "can I", "when does it" and "what does it call" questions before a console run does. Files are CRLF:
```bash
tr -d '\r' < env/reference/esoui/esoui/libraries/zo_directionalinput/zo_directionalinput.lua | cat -n | sed -n '150,180p'
grep -n '^\* GetGuildHistoryRequestFlags' env/reference/esoui/ESOUIDocumentation.txt   # signature and returns
grep -rn 'ZO_SavePlayerConsoleProfile' env/reference/esoui/esoui --include='*.lua'      # who calls it
```
- `ESOUIDocumentation.txt` lists every function the engine exposes with its arguments and returns, every event and every constant. Lines `* Name(...)` are functions; the `h5.` headings group constants.
- The documentation does not mark every private function (`SetSetting` has no mark in the 101050 file and is private on the console): ask the game with `IsPrivateFunction("Name")` before calling anything you have not seen the game's own UI code call (console/console-facts.md, Calls).
- Gamepad screens live under `esoui/ingame/**/gamepad/` and `esoui/libraries/zo_*`; what the console shows is the gamepad UI, so read those, not the keyboard files.
