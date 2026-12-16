# Getting started: from nothing to an add-on on your console

Console players install add-ons from Bethesda.net Mods, through the game's own add-on browser. So a console add-on is three things: a folder of Lua and XML with a manifest, a **listing** on Bethesda.net that holds it, and **releases** uploaded to that listing. This page covers the account, the listing, the manifest and dependencies. Uploading itself is [releasing.md](releasing.md).

Sources for this page: `env/uploader/upload.sh` and its README, the listing scripts in `env/uploader/listing/`, the manifests under `projects/`, and the release procedure used for the 38 add-ons of the workspace this was written from. What none of those shows is marked "to confirm".

## 1. Accounts

- **A Bethesda.net account.** Create it at https://mods.bethesda.net (sign in, then create an account). The same login is used by the uploader (`BNET_USERNAME`, `BNET_PASSWORD`: [SECRETS.md](../SECRETS.md)). The exact sign-up steps and whether the account needs your console account linked to it: to confirm.
- **The game on a console**, logged in, to install and run what you upload. Add-ons are switched on in the game's Add-Ons menu; a player can choose to load add-ons whose API version is out of date (the game's own setting, `GetLoadOutOfDateAddOns`, ESOUIDocumentation.txt).
- A computer (macOS or Linux here; Windows runs the uploader natively) on the same network as the console, for logs ([logs-from-console.md](logs-from-console.md)).

## 2. A listing

A listing is a Bethesda.net entry with a uuid. Its uuid is what the uploader needs. Before either way below: clone and fetch the references ([setup.md](setup.md)), put your login in `env/.env` ([SECRETS.md](../SECRETS.md)), and for the web API also the CLI (SOURCES.md) and `BNET_CLI_KEY` taken from it. Two ways to make one:
1. **The web API** (no Windows needed): `python3 env/uploader/listing/create_api.py '<Title>' '<Category>' '<overview>' '<description>'` prints `created <uuid>`. It is the same call the graphical uploader makes (`POST https://api.bethesda.net/ugcmods/v2/content` with `product`, `title`, `overview`, `description`, `categories`, `hardware_platforms: [WINDOWS, PLAYSTATION5, XBOXSERIESX]`). Category names: Ability Bar, Bank & Inventory, Beta, Buffs & Debuffs, Cast Bars & Cooldowns, Character Progression, Chat, Combat, Crafting, Data, Guild Traders & Vendors, Housing, Info & Plug-In Bars, Libraries, Mail, Map & Compass, Miscellaneous, Plug-Ins & Patches, PvP, Roleplay, Social, Tooltip, Trials, UI Graphics, Unit Frames, Utility (read off the graphical uploader 1.0.2's create form).
2. **The graphical uploader** (`ESOAddOnUploader.zip`, Windows; SOURCES.md): sign in, "Create new Add-On", fill Name and Categories (both required), Create. Its listing page's address ends in the uuid.

A listing is taken off the public site, or deleted for good, through the web API as well: `ADDON_ID=<uuid> python3 env/uploader/listing/listing_api.py unpublish '<exact title>'` and `... delete '<exact title>'` (a delete unpublishes first and cannot be undone, so both refuse unless the title given equals the listing's; both calls answered 200 and the listing's public address then answered 404, 2026-12-14).

Facts about listings, each seen in use here between 2025-12 and 2026-12:
- A new listing is a private **draft**. A draft cannot be installed on a console. It becomes installable once it has a release and is **published** (`ADDON_ID=<uuid> python3 env/uploader/listing/listing_api.py publish` → `publish 200`).
- Publishing right after an upload can answer `403 Publishing not allowed - Binary pending`; a retry a minute or two later succeeds.
- Once a listing is published, each new release goes live by itself after Bethesda validates it (the public API shows `release_notes[].published: true` within about a minute).
- `overview` is capped near 150 characters (longer gets `400 Invalid Parameter Values`); `description` is the long text.
- Text, title and required-mod changes on a published listing are staged as a draft until `publish` runs again.
- **The listing's text is not the manifest's.** `## Description:` never updates the listing; `## DependsOn` never becomes the listing's required mods (section 4).
- Check a listing as players see it, with no login (`BNET_SITE_KEY`: [SECRETS.md](../SECRETS.md)): `curl -s "https://api.bethesda.net/ugcmods/v2/content/<uuid>?product=ESO" -H "x-bnet-key: $BNET_SITE_KEY" -H "x-bnet-product: ESO" -H "referer: https://mods.bethesda.net/" -H "origin: https://mods.bethesda.net"` → `published`, `required_mods`, and the newest `version_name`.

**Two listings per add-on.** The manifest names both; the uploader reads them (section 3):
- `## DevId:` a listing you test on. A published listing is visible to every player, so the dev listing's title and description say it is a test build.
- `## ProdId:` the public listing players install. `upload.sh --prod` targets it.
One dev listing can serve several add-ons in turn: a plain upload replaces whatever release it holds, so check its newest `version_name` before uploading to a shared one. An add-on you keep a test build of is better off with a dev listing of its own.

Both listings ship the same add-on: the same folder name and the same saved variables. A console keeps an add-on's saved variables when its listing is uninstalled, unless the player deletes them as well, and the other listing reads them (field, 2026-12-16), so moving from the dev build to the public one needs no migration. Being one folder to the game, only one of the two is installed at a time.

## 3. The manifest

The manifest is `<Name>.addon` (or `<Name>.txt`) inside a folder named `<Name>`: the game loads an add-on only from a folder named as its manifest (a release zipped under another folder name did not load, 2026-12-07; `upload.sh` zips under the manifest's name for this reason). Lines starting `## ` are directives; the other non-blank lines are the files to load, in order.

Every directive in use across the 38 manifests under `projects/` (count of manifests using it):

| Line | What it does | Shown by |
|---|---|---|
| `## Title: Travel Helper` (38) | the name in the game's add-on list | the game's add-on list |
| `## Author: YourName` (38) | shown in the add-on list | same |
| `## Version: 1.2.0` (38) | your version text; `upload.sh` builds the release name from it | `upload.sh` |
| `## APIVersion: 101051 101052` (38) | the game API versions the add-on is written for (below) | `isOutOfDate` from `AddOnManager:GetAddOnInfo` (ESOUIDocumentation.txt) |
| `## Description: ...` (38) | shown in the add-on list; not the listing's text | — |
| `## SavedVariables: MyAddonSavedVars` (28) | global table names the game loads at login and writes to disk; one per name | `ZO_SavedVars` in the game's source |
| `## DependsOn: LibX LibY` (7) | the add-on loads only when these are present and enabled, after them | the game's add-on manager |
| `## OptionalDependsOn: LibX` (20) | loaded after these when they are present; loads anyway when they are not | console load order, below |
| `## ConsoleDependsOn: LibX` (11) | a required dependency on consoles only: same format as `DependsOn` (names, optional `>=<AddOnVersion>`), and the add-on does not load on a console without it; `## PCDependsOn` is its PC-only counterpart and `## DependsOn` applies on both. Neither line reaches the listing: put the library's uuid in the listing's required mods as well (Dependencies, below) | ESOUI forum, "Before you release a new/update your addons" (https://www.esoui.com/forums/showthread.php?t=10790, Baertram, read 2026-12-10: "non optional dependencies (-> DependsOn, or PCDependsOn or ConsoleDependsOn)"); that PC ignores the line: shown by published manifests carrying different PC and console sets (SkyShards 10.64), not by the game's source |
| `## AddOnVersion: 703` (19) | an integer; when several copies of a library are installed the game loads the highest | ESOUI forum, "AddOn Manifest File Changes" (https://www.esoui.com/forums/showthread.php?t=7275), ZeniMax's post for API 100021: "Combined with the '# AddOnVersion:' directive, only the highest version of each library will be loaded" |
| `## IsLibrary: true` (3) | marks a library (`GetAddOnInfo` returns `isLibrary`) | ESOUIDocumentation.txt, `GetAddOnInfo` |
| `## DevId: <uuid>` (35) | **not read by the game**; read by `env/uploader/upload.sh` as the default upload target | `upload.sh`; add-ons carrying it load on console |
| `## ProdId: <uuid>` (20) | **not read by the game**; `upload.sh --prod` target | same |

`## DevId` and `## ProdId` are this workspace's own convention: the game passes over directives it does not know (the 35 manifests here with `## DevId`, 20 of them with `## ProdId` too, load on a console), and `upload.sh` greps them out of the manifest.

### APIVersion: keeping "out of date" away
- The game marks an add-on out of date when its `## APIVersion` does not name the game's current API version; the player sees the add-on flagged and, unless they allow out-of-date add-ons, it does not load. The engine side shows as `GetAddOnInfo(i)` returning `isOutOfDate`, the setting `GetLoadOutOfDateAddOns()`, and the game's notification for out-of-date add-ons (`ingame/contacts/notifications_common.lua:1860-1872`, `ZO_OutOfDateAddonsProvider`). The rule, as ESOUI documents it: the add-on is current when one of the numbers on its `## APIVersion` line equals `GetAPIVersion()`, and only the first two numbers are read, so a third or fourth is ignored (https://wiki.esoui.com/Addon_manifest_(.txt)_format, APIVersion; https://www.esoui.com/forums/showthread.php?t=10790, read 2026-12-10). The comparison itself runs in the engine, not in the game's Lua, so that consoles apply the same rule: to confirm. The game's words: "Out of Date" beside the add-on (`SI_ADDONLOADSTATE4`, `esoui/lang/en_client.lua:328`, shown by `pregameandingame/addons/zo_addonmanager.lua:115-116` when `isOutOfDate`), and the notification "You have out-of-date add-ons." with "Some of your add-ons may not work with this version of The Elder Scrolls Online. Please check for updated versions of these add-ons." (`en_client.lua:8752-8753`, esoui 12.0.5).
- Write two numbers: the live API and the next one on the test server, so the add-on stays current across the next update: `## APIVersion: 101051 101052` (on 2026-12-10).
- Where the numbers come from:
  - live: the first line of `ESOUIDocumentation.txt` on the esoui `live` branch (`h1. ESO UI Documentation for API Version 101051`), and its README (`Last update: 12.1.7 (API 101051) on 09 Nov 2026`);
  - next: the same files on the `pts` branch (`12.2.4 (API 101052) on 30 Nov 2026`);
  - in the game: `GetAPIVersion()` returns the running client's number (log it once).
  - `./env/tools/api_version.sh --fetch` prints both from the submodule and lists every manifest that lacks the live number; it exits 2 when one does. An agent can run it and rewrite the stale lines.

### Dependencies: manifest AND listing
A library must be named twice:
1. **In the manifest** (`## DependsOn`, or `## OptionalDependsOn` for one the add-on can run without): this is what the game's loader checks, and what orders loading.
2. **On the listing, as a required mod** (the library's Bethesda.net uuid): this is what makes the console **install** the library with your add-on. A console player cannot copy files into the add-ons folder, so a library missing from the listing is a library they do not have. `ADDON_ID=<uuid> python3 env/uploader/listing/listing_api.py deps <lib uuid> [<lib uuid> ...]`, then `publish` (a `deps` change on a published listing is staged until then). `deps` with no uuid clears the list.
- The two are kept in step by hand: the upload never copies one into the other, and a library left on the listing after the add-on stopped using it is installed on every player's console for nothing.
- Find a library's uuid with the public search: `curl -s "https://api.bethesda.net/ugcmods/v2/content?product=ESO&text=<words>&size=50"` with the headers above, field `content_id`. LibHarvensAddonSettings (settings pages on console) is `ff73a91e-28b3-476c-be2b-ac5e47d079eb`; LibConsoleLogger's is found the same way (`text=LibConsoleLogger`).
- Load order on a console follows the game's add-on list, with each add-on's dependencies and optional dependencies pulled just ahead of it (59 add-ons, 2026-11-24): an optional dependency is how to load ahead of another add-on ([console-facts.md](console/console-facts.md), Load order).

## 4. Next
Clone and set up the editor ([setup.md](setup.md)), copy the boilerplate ([projects/foobar-addon](../projects/foobar-addon/README.md)), read the console's rules ([console/console-facts.md](console/console-facts.md)), and upload ([releasing.md](releasing.md)).
