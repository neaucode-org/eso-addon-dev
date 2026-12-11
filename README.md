# ESO console add-on development environment

A workspace for writing Elder Scrolls Online add-ons for the consoles (PlayStation, Xbox: the gamepad UI), with what was learned doing it: how to set up, what the console allows, how memory behaves, how to get the game to run its own code as the game, how to ship to a console and how to get logs back from one.

Everything stated as a fact here carries how it was shown: a line of the game's UI source (`env/reference/esoui`, file and line), a line from a console log, or a measurement with its date. Facts marked "field" were seen in the author's own console logs, exported from a PlayStation, and carry the date they were seen; those logs are not included, since they hold other players' names. What is believed but not shown says "to confirm". Facts are dated because the game changes: they were seen on a PlayStation between 2025-12 and 2026-12, API 101048 to 101051.

## Start here, in order

| Stage | Read | You end with |
|---|---|---|
| 0. Accounts and the shape of an add-on | [docs/getting-started.md](docs/getting-started.md) | a Bethesda.net account, and what a listing, a manifest and a dependency are (making the listing needs stage 1 first) |
| 1. Clone and fetch the references | [Clone](#clone) below, [docs/setup.md](docs/setup.md) | the game's UI source to read, type definitions in your editor |
| 2. Start an add-on | [projects/foobar-addon](projects/foobar-addon/README.md) | a copy of the boilerplate under your own name |
| 3. Learn the console's rules | [docs/console/console-facts.md](docs/console/console-facts.md) | what an add-on may call, hook and save on a console |
| 4. Memory | [docs/memory.md](docs/memory.md) | code that keeps the shared add-on memory pool low, and how to tell a leak from holes |
| 5. Performance | [docs/performance.md](docs/performance.md) | the time limits and how to measure against them |
| 6. Test off the console | [docs/testing-offline.md](docs/testing-offline.md) | a luajit harness that loads the game's own Lua |
| 7. Upload to a console | [docs/releasing.md](docs/releasing.md), [env/uploader](env/uploader/README.md) | a release on your dev listing, installable on the console |
| 8. Get logs back | [docs/logs-from-console.md](docs/logs-from-console.md) | console log lines on your computer |
| 9. Debug from logs | [docs/debugging-from-logs.md](docs/debugging-from-logs.md) | a fix driven by what the console recorded |
| Advanced | [docs/console/running-game-code-as-the-game.md](docs/console/running-game-code-as-the-game.md) | the game's own code making a call for you, counted as the game's |

Secrets (where your Bethesda.net login goes, what the session file is): [SECRETS.md](SECRETS.md). Where every download comes from: [SOURCES.md](SOURCES.md). What is whose: [LICENSING.md](LICENSING.md).

## For AI agents

`skills/` holds the same knowledge as agent skills (a `SKILL.md` per topic, with a description that says when to load it). Point your agent at `AGENTS.md`, or copy the folders in `skills/` into its skills directory.

## Clone

```bash
git clone <this repository's URL> eso-addon-dev
cd eso-addon-dev
git submodule update --init --recursive
```

The one submodule is the game's UI source (`env/reference/esoui`). `examples/` and `projects/` start empty of add-ons: yours go in `projects/`, each as its own repository ([projects/README.md](projects/README.md)), and add-ons you read go in `examples/`.

Then follow [docs/setup.md](docs/setup.md) for the downloads that are not in git (the type definitions, the uploader CLI).

## Layout

```
README.md            this file
AGENTS.md            the entry point for an AI agent
SOURCES.md           every download: where, which version was used here, the command
SECRETS.md           every secret: where it goes, how to obtain it
LICENSING.md         what is whose
docs/                the guides, one per stage; docs/console/ the console facts and the game-entry technique
skills/              the guides as agent skills
env/                 shared tooling: uploader helper, type definitions (downloaded), references, tools
examples/            empty: other authors' add-ons you put here to read, ignored by git (examples/README.md)
projects/            your add-ons, one repository per folder, ignored by git (projects/README.md); foobar-addon (the
                     boilerplate), console-logger, error-catcher and leak-audit are the development tools that live here
```
