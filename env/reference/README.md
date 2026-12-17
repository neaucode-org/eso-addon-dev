# References

- `esoui/` — the game's UI source, submodule of https://github.com/esoui/esoui. Branch `live` is the game as players have it, `pts` the next version on the public test server; the workspace points the submodule at `live`'s tip. Its `README.md` names the version (`**Last update: 12.1.7 (API 101051) on 09 Nov 2026.**`), and the second line of `ESOUIDocumentation.txt` the API version (`h1. ESO UI Documentation for API Version 101051`).
  - Is it current: `./env/tools/api_version.sh --fetch` from the repository root. Its first two lines name upstream's versions and where the checkout stands; on 2026-12-17 they read `live API: 101051   next (pts): 101052` and `checkout: f819c808 12.1.7 (API 101051), 0 commit(s) behind origin/live`. A count above 0 means the checkout is behind `live`. The lines after them list the add-on manifests whose `## APIVersion:` lacks the live version.
  - Update: `git -C env/reference/esoui fetch origin +refs/heads/live:refs/remotes/origin/live +refs/heads/pts:refs/remotes/origin/pts && git -C env/reference/esoui checkout --detach origin/live`, then commit the moved pointer (`git add env/reference/esoui`). The clone tracks only `live`, so `pts` takes its refspec spelled out as here.
  - Read: `tr -d '\r' < env/reference/esoui/esoui/<path>.lua | cat -n | sed -n '100,140p'`
  - Find an API function: `grep -n '^\* GetGuildId' env/reference/esoui/ESOUIDocumentation.txt`
  - Find who calls it in the game's own code: `grep -rn 'GetGuildId(' env/reference/esoui/esoui --include='*.lua'`
  - What the next version changes: `git -C env/reference/esoui diff origin/live origin/pts -- ESOUIDocumentation.txt`
- `cvars/UserSettings.txt` (where kept) — CVar names from a PC install.
- `console-addons/` — empty until you download a console add-on to read (SOURCES.md, its last paragraph).
