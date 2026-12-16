---
name: eso-console-addon
description: "Use when writing, structuring or reviewing an ESO console add-on."
version: 1.0.0
license: see LICENSING.md
metadata:
  kind: reference
---

# ESO console add-on

Holds what a console (gamepad) Elder Scrolls Online add-on may do, where to look things up, and the stages from an empty folder to a release.

## When to use
- Starting an add-on, or changing one that hooks the game's UI, shows a dialog or screen, saves data or registers events
- Answering "can an add-on do X on console" before building X
- Not for: memory (`eso-console-memory`), a call the engine treats as an add-on's (`eso-console-game-entry`), logs (`eso-console-logs`), uploading (`eso-console-release`)

## Rules that hold on every console add-on
1. Look it up in the game's own source first: `env/reference/esoui/esoui/` (CRLF; read through `tr -d '\r'`) and `env/reference/esoui/ESOUIDocumentation.txt` (`grep -n '^\* Name'`). Read the gamepad files.
2. Never call or read a private function: `IsPrivateFunction("X")` first. Indexing one raises, and `pcall` does not catch it.
3. Hook game functions with `SecurePostHook`, never `ZO_PreHook`/`ZO_PostHook`: closures the game builds inside an add-on's closure are untrusted for ever.
4. Show no dialog from add-on code unless it ends in public calls, never wrap `ZO_Dialogs_ShowDialog`, and push a game screen only when the game has shown it this UI load (`screen.initialized`).
5. Never hook the per-frame directional input path.
6. Every hook and callback body runs inside one guard that catches and logs; a throw aborts the game's own call chain silently.
7. One handler per namespace and event; give each its own name.
8. Engine controls and `WINDOW_MANAGER` are userdata: never guard them with `type(x) == "table"`.
9. No saved string of 2,000 bytes or more; cut text into pieces under 1,900.
10. Lua 5.1 only.
11. Register on a game object (`RegisterCallback`) with no priority, and where a scene's state is all you need read `scene:GetState()` from an update instead: the listeners are one list every add-on shares, and a priority reorders all of it.
12. To hide the UI and keep the game playable, set `GuiRoot:SetAlpha(0)`; `SetGuiHidden` blinds the reticle. Controls marked not to inherit alpha draw through it.

Each rule's evidence: [docs/console/console-facts.md](../../docs/console/console-facts.md).

## Stages
| Stage | Read |
|---|---|
| Account, listing, manifest, dependencies, APIVersion | [docs/getting-started.md](../../docs/getting-started.md) |
| Editor, types, game source | [docs/setup.md](../../docs/setup.md) |
| Boilerplate | [projects/foobar-addon](../../projects/foobar-addon/README.md) |
| Performance | [docs/performance.md](../../docs/performance.md) |
| Offline tests | [docs/testing-offline.md](../../docs/testing-offline.md) |
