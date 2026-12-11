# References

- `esoui/` — the game's UI source, submodule of https://github.com/esoui/esoui. Branch `live` is the game as players have it, `pts` the next version on the public test server. Its `README.md` names the version (`**Last update: 12.1.7 (API 101051) on 09 Nov 2026.**` on 2026-12-10), and the first line of `ESOUIDocumentation.txt` the API version (`h1. ESO UI Documentation for API Version 101051`).
  - Update: `git -C env/reference/esoui fetch origin live pts && git -C env/reference/esoui checkout origin/live`
  - Read: `tr -d '\r' < env/reference/esoui/esoui/<path>.lua | cat -n | sed -n '100,140p'`
  - Find an API function: `grep -n '^\* GetGuildId' env/reference/esoui/ESOUIDocumentation.txt`
  - Find who calls it in the game's own code: `grep -rn 'GetGuildId(' env/reference/esoui/esoui --include='*.lua'`
- `cvars/UserSettings.txt` (where kept) — CVar names from a PC install.
- `console-addons/` — empty until you download a console add-on to read (SOURCES.md, its last paragraph).
