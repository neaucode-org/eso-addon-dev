# Leak audit: read published add-ons for memory growth

Downloads the add-ons you name, with the libraries they require, and gives a reviewer (a person or an AI agent) the brief for a static read of their code. Nothing is run in the game. What it downloads and writes stays out of git.

1. **Name the add-ons**: `cp wanted.example.json wanted.json` and list them, by search words with an author or a title, or by listing uuid.
2. **Resolve** them to listings and their required mods: `python3 projects/leak-audit/resolve.py` writes `manifest.json`. It needs `BNET_SITE_KEY` ([SECRETS.md](../../SECRETS.md)).
3. **Download**: `./projects/leak-audit/download.sh` fetches each into `orig/<uuid>/`. It needs your Bethesda.net login and the uploader CLI ([SECRETS.md](../../SECRETS.md), [SOURCES.md](../../SOURCES.md)).
4. **Audit**: split the add-ons into slices of a size one reviewer can read, and give each reviewer [AUDIT_BRIEF.md](AUDIT_BRIEF.md) with its slice. The brief lists the leak patterns to hunt, the method, and the shape of the report, written to `reports/<slice>.md`.

What a leak is on a console, and how to tell one from memory the console simply does not hand back: [docs/memory.md](../../docs/memory.md).
