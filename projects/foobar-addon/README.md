# FooBar: the boilerplate

A minimal console add-on: a manifest, a root table, saved variables, a slash command, logging through LibConsoleLogger, and an offline test.

Proven: this layout is the one the add-ons of this workspace started from, run on PlayStation from API 101043 on; this copy (APIVersion `101051 101052`) has passed its offline test only, not a console run. It logs through `LibConsoleLogger:Log` unscoped; `LibConsoleLogger:For("MyAddon")` gives a logger that tags each line `[MyAddon] ` (projects/console-logger/README.md).

## Make it yours
1. Copy the folder: `cp -R projects/foobar-addon projects/my-addon`.
2. Rename the files and the name inside them (the manifest's file name is the add-on's name: the game loads it only from a folder of that name, and `upload.sh` zips `src/` under it). Portable (macOS and Linux):
   ```bash
   cd projects/my-addon
   for f in src/FooBar*; do mv "$f" "${f/FooBar/MyAddon}"; done
   grep -rl FooBar . | xargs perl -pi -e 's/FooBar/MyAddon/g'
   grep -rl '"/fb"' . | xargs perl -pi -e 's{"/fb"}{"/myaddon"}g'      # the slash command, in src/Main.lua and the test
   ```
3. In the manifest: your `## Author:`; `## APIVersion:` from `./env/tools/api_version.sh`; `## DevId:` the uuid of your dev listing ([docs/getting-started.md](../../docs/getting-started.md)). The placeholder `00000000-...` makes an upload fail until you set it.
4. LibConsoleLogger is a hard dependency here (`## DependsOn`): add it as a required mod on your listing too, or the console will not install it ([docs/getting-started.md](../../docs/getting-started.md), Dependencies). Under `## OptionalDependsOn` instead, the add-on loads without it; then check `rawget(_G, "LibConsoleLogger")` before each call.
5. Run the test: `luajit -joff projects/my-addon/test/run.lua`.
6. Commit, then upload: `WINEDEBUG=-all NO_COLOR=1 ./env/uploader/upload.sh --src-dir projects/my-addon/src </dev/null`.

## Files
- `src/FooBar.addon` the manifest: directives, then the files in load order
- `src/FooBar.lua` the root table (name, version, saved-variables name)
- `src/FooBarTypes.lua` type annotations for the editor
- `src/FooBarState.lua` the initial state
- `src/SlashCommandUtils.lua` / `src/SlashCommandActions.lua` parsing and handling `/fb`
- `src/Main.lua` registers `EVENT_ADD_ON_LOADED`, creates the saved variables, the slash command and a `EVENT_PLAYER_ACTIVATED` handler
- `test/run.lua` loads the files in manifest order under stand-ins and checks the load and the command
