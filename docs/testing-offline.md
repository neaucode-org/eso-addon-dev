# Testing off the console

The console takes minutes per round trip (upload, reload, reproduce, export). A harness under LuaJIT on your computer catches most faults first. It is a filter: a change to UI, events, timing or memory is proven on the console with logs.

## The shape that works
- **Load the game's real Lua, fake only the engine.** The game's UI classes are plain Lua in `env/reference/esoui/esoui/` and load under LuaJIT with a few engine functions stood in. A test against the real `ZO_CallbackObject`, `DIRECTIONAL_INPUT`, scene manager or list classes fails on a wrong method name, call order or callback contract, where a hand-written fake agrees with whatever you assumed. Worked example: [docs/console/game-entry/test/run.lua](console/game-entry/test/run.lua) loads `libraries/globals/globalapi.lua`, `libraries/utility/baseobject.lua`, `zo_tableutils.lua`, `zo_callbackobject.lua`, `zo_mostrecenteventhandler.lua` and `zo_directionalinput.lua` with stand-ins only for `EVENT_MANAGER`, `WINDOW_MANAGER`, `GuiRoot`, `GetCVar`, `GetFrameTimeSeconds`/`Milliseconds` and three gamepad-stick functions (20 checks, `20 passed, 0 failed`).
- **Run the scenario from the event that starts it**: fire `EVENT_ADD_ON_LOADED`, then the events and frames a player's action produces, through every step. The boilerplate's `projects/foobar-addon/test/run.lua` loads the files in manifest order, fires the load event and runs a slash command.
- **Make stand-ins refuse what the engine refuses.** Engine control handles are userdata, not tables (`type(control) == "userdata"`; `WINDOW_MANAGER` too): a stand-in made of tables lets a `type(x) == "table"` guard pass offline that rejects every real control on the console. Build the stand-in with `newproxy(true)` and `__index`/`__newindex` on its metatable.
- **Fixtures in the real shape**: cut from real exported logs and saved variables, with account and guild names replaced by invented ones before they are committed ([SECRETS.md](../SECRETS.md)).
- **Run with `-joff`** when measuring memory or counting objects: with the JIT on, a weak-table leak probe read every object as leaked (offline, LuaJIT 2.1 here; compiled traces holding the tables is the likely cause).
- **Bound every run**: a probe that stops the collector has no ceiling. Size it on a small input first; cap the process (a `ulimit` where it works, a wrapper that kills at a memory or time cap where it does not, as on macOS).
- **Time on the computer is not time on the console**: a tooltip read that benched at 2.5 ms in LuaJIT (JIT off) took 28-36 ms in the console's hover frame (2026-12-07), about 13 times. Budget a console frame's work at its time divided by that factor.
- A run whose output goes to a file puts a Lua error's text mid-file (stdout buffered, stderr not): read the exit code, not the tail.

## Syntax only
`luajit -bl file.lua > /dev/null` (exit 0 = it compiles). It does not catch a global used before it is defined, or `self` used inside a `local function` handler; a harness run does.
