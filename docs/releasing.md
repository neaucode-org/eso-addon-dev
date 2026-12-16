# Uploading to a console

Prerequisites: a listing and its uuid in the manifest ([getting-started.md](getting-started.md)), the CLI and Wine, your login ([env/uploader/README.md](../env/uploader/README.md)).

## The loop
1. Commit the add-on's folder (`upload.sh` refuses uncommitted changes in it: a release is a commit, and its notes are the commit subjects).
2. Upload to the dev listing: `WINEDEBUG=-all NO_COLOR=1 ./env/uploader/upload.sh --src-dir projects/<addon>/src </dev/null`. Done at `Release published successfully (src <Label>-<Version>-<timestamp>)`.
3. First time only: publish the listing (`ADDON_ID=<DevId> python3 env/uploader/listing/listing_api.py publish`), and set its required mods ([getting-started.md](getting-started.md), Dependencies). A draft cannot be installed.
4. On the console: the game's add-on browser fetches the new release; the add-on needs a UI reload (`/reloadui` in chat) or a restart of the game to load it. How soon the console sees a new release after "published": to confirm (minutes in use here).
5. Read the result from the console's log ([logs-from-console.md](logs-from-console.md)).
6. To ship: `upload.sh --src-dir projects/<addon>/src --prod`. On a published production listing the release goes live once Bethesda validates it (about a minute).

## What the helper guards
- **The folder name.** The zip's top folder is the manifest's file name, whatever the release is called: the game loads an add-on only from a folder named as its manifest.
- **Tests stay home.** `*/test/*`, `.git*` and `.idea` are left out of the zip.
- **A shared dev listing.** One dev listing can be used by several add-ons in turn; a plain upload replaces whatever it holds. Read its newest `version_name` from the public API first ([getting-started.md](getting-started.md), the curl line).
- **Release notes**: by default the commit subjects that touched the add-on's folder since its previous `## Version:` change, scopes stripped, at most 40 lines; `--note "<text>"` replaces them. After the manifest file itself is renamed, pass `--note`: the helper finds the previous version by the manifest's path, so its default notes begin at the rename and leave out everything before it.

## Renaming an add-on
The add-on's name is its manifest's file name, so a renamed manifest is a new add-on to the game: a new folder, and saved variables that start empty (they are kept by the add-on's name: [console/console-facts.md](console/console-facts.md), Saved variables; the empty start is to confirm on a console). Say so in the release note, and name any game setting the old add-on had changed and would have put back from its saved data. The listing keeps its uuid: a release that renamed the add-on installed as an update of the same listing (field, 2026-12-16).

## Listing images (preview, cover, screenshots)
What the sources here show, read 2026-12-10; nothing below was tried against the site for this page.
- **Graphical uploader**: its create form has three file inputs, "Preview / Cover / Screenshots", none required (the graphical uploader 1.0.2's create form). That images were uploaded through it for an add-on here: to confirm.
- **Command-line uploader**: its README documents authentication, uploading a release, downloading and listing add-ons, and no image command (https://github.com/sirinsidiator/ESOAddOnUploaderCLI, README, read 2026-12-10). `upload.sh` sends releases only.
- **The listing scripts** (`env/uploader/listing/create_api.py`, `listing_api.py`): their requests carry title, overview, description, categories and required mods, and no image field. The API's field or endpoint for images: to confirm.
- **The website** (https://mods.bethesda.net): reported by the author (2026-12-10) to accept images as well; to confirm.
- Sizes, formats, how many screenshots, and whether a changed image waits for `listing_api.py publish` like a text edit: stated by no source here; to confirm.

## The CLI by hand
```bash
cd env/uploader
WINEDEBUG=-all wine ESOAddOnUploaderCli.exe --help
WINEDEBUG=-all wine ESOAddOnUploaderCli.exe login
WINEDEBUG=-all wine ESOAddOnUploaderCli.exe list -o created_at          # your listings, newest first
WINEDEBUG=-all wine ESOAddOnUploaderCli.exe download <uuid> -o 'Z:\tmp\x.zip'   # any public add-on; -o takes a Windows path
```
