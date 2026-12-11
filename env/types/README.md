# Type definitions

The editor's knowledge of the game API (function signatures, constants, events, classes) comes from LuaLS / EmmyLua annotation files. They are a download, not tracked.

1. Get the release for the current API version from its esoui.com page, https://www.esoui.com/downloads/info2654-ESOUIluaAPIautocompletionforJetBrainsIntelliJIDEAIDEEmmyLuapluginesouisourcessearch.html (current file 101051; older ones under "Other files", 101049 dated 2026-06-06; read 2026-12-10). The archives are named `eso-api-lua-intellij-baertram_API<version>.zip` (the author's thread https://www.esoui.com/forums/showthread.php?t=9875); the `Releases/` folder of https://github.com/Baertram/IntelliJ_ESOUI_AutoCompletion holds the same names, some with a `_<n>` suffix, but only up to API 101042 (GitHub API, 2026-12-10). The set used here was `eso-api-lua-intellij-baertram_API101049`: `ESOUIDocumentation.txt` plus `eso-api_game.lua`, `eso-api_globals.lua`, `eso-api_events.lua`, `eso-api_classes.lua`, `eso-api_sounds.lua`, `eso-api_base_Manual_NonGenerated.lua`, `eso-api_aliases*.lua` and an `xml/` folder.
2. Unpack it so the files sit directly in `env/types/eso-api/` (ignored by git).
3. `.vscode/settings.json` already points `Lua.workspace.library` at `env/types/eso-api`; an add-on's own `src/.luarc.json` points `workspace.userThirdParty` there too (see `projects/foobar-addon/src/.luarc.json`).
4. Install the "Lua" extension by sumneko (LuaLS) in VS Code or Cursor and let it index (it takes a while the first time).

When the game moves to a new API version and no new release is out yet, the previous one still covers almost everything: compare `ESOUIDocumentation.txt` in `env/reference/esoui` (always current with the `live` branch) for what changed.
