# Your add-ons

One folder per add-on, `projects/<name>/`, each its own git repository: `git init` or `git clone` it here. This repository ignores every folder under `projects/` except the four below, so your add-ons stay yours and are never committed to the workspace. Inside one, `src/` is what ships (it holds `<Name>.addon` and the files it lists; `upload.sh` zips `src/` under the manifest's name) and `test/` is the offline harness, never shipped. An add-on two levels down reaches the shared tooling by `../../env` (type definitions, the game's source), and `./env/uploader/upload.sh --src-dir projects/<name>/src` releases it from the workspace's root.

Part of this repository:

| Folder | What it is |
|---|---|
| `foobar-addon/` | the boilerplate: copy it to start an add-on (docs/getting-started.md) |
| `console-logger/` | LibConsoleLogger, the in-game log library, and the receiver that runs on your computer |
| `error-catcher/` | records crashes, memory and untrusted calls into that log |
| `leak-audit/` | downloads published add-ons and audits them for memory growth ([leak-audit/README.md](leak-audit/README.md)) |
