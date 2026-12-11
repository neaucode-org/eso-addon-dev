# Secrets: what exists, where it goes, how to obtain it

No secret is tracked in this repository. Every one lives in an ignored file or in your shell. `.gitignore` covers `env/.env`, `env/uploader/session.json`, `env/uploader/credentials.json` and every `logs/` folder; check before committing with `python3 env/tools/pii_scan.py tree .` (it prints `path:line: rule` for anything that looks like a token, key, e-mail, private IP or account name, and nothing when clean). It reads only what git tracks or would track, so submodules and ignored folders (your add-ons under `projects/`, `examples/`, `logs/`) are left out; it also passes over the public or invented values listed, each with its reason, in `env/tools/pii-allow.txt`.

| Secret | Used by | Where it goes | How you obtain it |
|---|---|---|---|
| `BNET_USERNAME`, `BNET_PASSWORD`: your Bethesda.net login | `env/uploader/upload.sh` (passes them to the CLI, which logs in when the session is missing or expired); `env/uploader/listing/*.py` (log in on every run); `projects/leak-audit/download.sh` | `env/.env` (copy `env/env.example`; `chmod 600 env/.env`), or a symbolic link there to an env file you keep outside the repository (both are ignored and read the same way), or exported in your shell, which wins | the account you create at https://mods.bethesda.net (docs/getting-started.md). Use a password used nowhere else |
| `env/uploader/session.json`: the CLI's saved session | `ESOAddOnUploaderCli.exe` reads and writes it in the folder it runs from (`upload.sh` runs it from `env/uploader/`) | stays in `env/uploader/`, ignored by git | written by `cd env/uploader && wine ESOAddOnUploaderCli.exe login` (asks for the login), or by any CLI command run with `BNET_USERNAME`/`BNET_PASSWORD` set. It expires (about a day in use here); with the two variables set the CLI logs in again by itself. Treat it as a password: it acts as your account until it expires |
| `env/uploader/credentials.json` | listed in `env/uploader/.gitignore` beside `session.json` | ignored | whether the CLI writes this file: to confirm (none is present in the workspace this was built from) |
| A session token for the web API (`x-session-token`) | `env/uploader/listing/*.py` | never stored: each run logs in | `POST https://api.bethesda.net/session/login` with `{"username", "password", "language": "en"}` returns it in `platform.response.session_token`; the scripts do this themselves |

Not secrets, but kept out of tracked files all the same:

| Value | Used by | Where it goes | How you obtain it |
|---|---|---|---|
| `BNET_CLI_KEY`: the `x-bnet-key` header of the uploader CLI | `env/uploader/listing/*.py` | `env/.env` | it is a fixed application key inside the public `ESOAddOnUploaderCli.exe` (the same for every user): `python3 env/uploader/listing/find_cli_key.py env/uploader/ESOAddOnUploaderCli.exe` prints it |
| `BNET_SITE_KEY`: the `x-bnet-key` header of the mods.bethesda.net web site | `projects/leak-audit/resolve.py` (public search, no login) | `env/.env` | open https://mods.bethesda.net in a desktop browser, open the developer tools' Network tab, click any request to `api.bethesda.net/ugcmods/v2/...`, copy the `x-bnet-key` request header. If the public API answers 403, capture it again |
| `## DevId` / `## ProdId` listing ids | `upload.sh` reads them from the manifest | the manifest (tracked) | the id is the uuid at the end of your listing's address on mods.bethesda.net, or the `created <uuid>` line of `create_api.py`. They are public; anyone can find the listing by them |
| The export address of the log receiver (your computer's LAN IP and port) | LibConsoleLogger's "Export URL" setting, typed on the console | the console only | your computer's address on the network the console is on (`ipconfig getifaddr en0` on macOS) and the receiver's port (7878 by default). The receiver listens on every interface: run it on a home network only |

Console logs and saved variables carry other players' account names (`@Name`) and guild names: `logs/` folders are ignored for that reason. A test fixture cut from a real log has its names replaced by invented ones before it is committed.
