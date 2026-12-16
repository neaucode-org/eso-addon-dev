# Uploader

`upload.sh` releases an add-on folder to its Bethesda.net listing through Bethesda's command-line uploader, `ESOAddOnUploaderCli.exe`, run under Wine on macOS or Linux. The CLI only updates listings that exist; a new listing is made on the web (docs/getting-started.md) or with `listing/create_api.py`.

## Setup, once
1. Download the CLI (SOURCES.md) to `env/uploader/ESOAddOnUploaderCli.exe`; install Wine (`brew install wine-stable`, or `sudo apt install wine`).
2. Put your Bethesda.net login in `env/.env` (copy `env/env.example`, `chmod 600 env/.env`) or export `BNET_USERNAME` and `BNET_PASSWORD`. Or log in once by hand: `cd env/uploader && wine ESOAddOnUploaderCli.exe login`, which writes `session.json` here (SECRETS.md).
3. Put the listing ids in the add-on's manifest:
   ```
   ## DevId: xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
   ## ProdId: yyyyyyyy-yyyy-yyyy-yyyy-yyyyyyyyyyyy
   ```
   `upload.sh` uploads to `DevId` by default and to `ProdId` with `--prod` (after a five-second countdown).

## Use, from the repository root
```bash
WINEDEBUG=-all NO_COLOR=1 ./env/uploader/upload.sh --src-dir projects/my-addon/src </dev/null           # to DevId
WINEDEBUG=-all NO_COLOR=1 ./env/uploader/upload.sh --src-dir projects/my-addon/src --prod </dev/null    # to ProdId
WINEDEBUG=-all NO_COLOR=1 ./env/uploader/upload.sh --src-dir projects/my-addon/src --note "Fixes X" </dev/null
```
`WINEDEBUG=-all` silences Wine's own messages; `NO_COLOR=1` and `</dev/null` keep the CLI from waiting on a terminal.

What it does (read `upload.sh`): finds the `.addon` manifest in `--src-dir`; reads `## Version:` and the id; refuses a folder with uncommitted changes (`--allow-dirty` overrides); zips the folder under the manifest's file name (the game loads an add-on only from a folder named as its manifest), leaving out `test/`, `.git*` and `.idea`; names the release `<Label>-<Version>-<timestamp>`, where the label is `--label`, else a `release-label` file beside `src/`, else the manifest's name; writes release notes from the commit subjects that touched the add-on's folder since its previous `## Version:` change (`--note` replaces them); runs `wine ESOAddOnUploaderCli.exe upload <zip> --addon-id <id> --version <v> --note <notes>` from this folder, so the CLI finds `session.json`. Unknown arguments go to the CLI. Done when it prints `Release published successfully (<folder> <version>)`.

## listing/
Scripts for the Bethesda.net web API, the same calls the graphical uploader makes (they need `BNET_USERNAME`, `BNET_PASSWORD` and `BNET_CLI_KEY`; SECRETS.md):
- `create_api.py '<Title>' '<Category>' '<overview, at most ~150 characters>' ['<description>']` creates a draft listing and prints `created <uuid>`: that uuid is your `## DevId`.
- `ADDON_ID=<uuid> listing_api.py get | update '<overview>' ['<description>'] | title '<Title>' | deps [<uuid> ...] | publish` reads or edits a listing. `update`, `title` and `deps` only stage a draft on a published listing; `publish` makes it live.
- `ADDON_ID=<uuid> listing_api.py unpublish '<exact title>' | delete '<exact title>'` takes a published listing off the public site, or deletes the listing for good (unpublishing it first). Both refuse unless the title given equals the listing's own.
- `find_cli_key.py <path to ESOAddOnUploaderCli.exe>` prints the CLI's `x-bnet-key`.
