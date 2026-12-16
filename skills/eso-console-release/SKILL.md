---
name: eso-console-release
description: "Use when releasing an ESO add-on to Bethesda.net for consoles."
version: 1.0.0
license: see LICENSING.md
metadata:
  kind: task
---

# Releasing an ESO console add-on

Produces a release on the add-on's Bethesda.net listing that a console can install, with the listing's required mods and the manifest's APIVersion current.

## When to use
- "upload", "release", "push to prod", a new listing, a dependency change, an "out of date" add-on

## Procedure
1. **APIVersion**: `./env/tools/api_version.sh --fetch`; set `## APIVersion: <live> <next>` in any manifest it lists. Done when it exits 0.
2. **Listing**: the manifest has `## DevId:` (and `## ProdId:` for the public listing); a new one comes from `env/uploader/listing/create_api.py`.
3. **Dependencies**: every library in `## DependsOn`/`## OptionalDependsOn` that players need is also a required mod on the listing: `ADDON_ID=<uuid> python3 env/uploader/listing/listing_api.py deps <lib uuid>...`, then `publish`.
4. **Upload** from a committed folder: `WINEDEBUG=-all NO_COLOR=1 ./env/uploader/upload.sh --src-dir projects/<addon>/src </dev/null` (`--prod` for the public listing). Done at `Release published successfully`.
5. **Publish** a draft listing once (`listing_api.py publish`; on `403 ... Binary pending` retry after a minute or two).
6. **Verify** with the public API: `published: true`, `required_mods`, the newest `version_name`.

Taking a listing down: `ADDON_ID=<uuid> python3 env/uploader/listing/listing_api.py unpublish '<exact title>'`, or `delete '<exact title>'` for good. A dev listing and a public listing of one add-on share its saved variables on the console, so a player moves between them with nothing to migrate; a renamed manifest is a new add-on with empty saved variables, and needs `--note` on its first release.

Details: [docs/releasing.md](../../docs/releasing.md), [docs/getting-started.md](../../docs/getting-started.md), secrets: [SECRETS.md](../../SECRETS.md).
