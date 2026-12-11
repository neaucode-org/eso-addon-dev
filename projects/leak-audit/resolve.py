#!/usr/bin/env python3
"""Resolve ESO addon uuids from the Bethesda.net public API and expand required_mods transitively."""
import json, subprocess, sys, html, urllib.parse, os

def _load_env_file():
    """BNET_* from env/.env (or ENV_FILE) when not exported, as env/uploader/listing/*.py do (SECRETS.md)."""
    path = os.environ.get("ENV_FILE") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "env", ".env")
    if os.path.exists(path):
        for line in open(path):
            k, sep, v = line.strip().partition("=")
            if sep and not k.startswith("#") and v and k not in os.environ:
                os.environ[k] = v


_load_env_file()
KEY = os.environ.get("BNET_SITE_KEY") or sys.exit("set BNET_SITE_KEY in env/.env or the environment (SECRETS.md): the x-bnet-key of mods.bethesda.net")
# The headers the web site itself sends; signed out, its authorization header is the word "Bearer" alone.
H = ["-H", f"x-bnet-key: {KEY}", "-H", "x-bnet-product: ESO", "-H", "authorization: Bearer",
     "-H", "content-type: application/json", "-H", "referer: https://mods.bethesda.net/",
     "-H", "origin: https://mods.bethesda.net", "-A", "Mozilla/5.0"]
OUT = os.path.join(os.path.dirname(__file__), "manifest.json")

# What to resolve lives in wanted.json beside this script (ignored by git; copy wanted.example.json):
#   "wanted": [[search text, author substring or null, title substring or null], ...]
#   "direct": {"<listing uuid>": "<label>", ...}   for listings the fuzzy search misses
_WANTED_FILE = os.path.join(os.path.dirname(__file__), "wanted.json")
if not os.path.exists(_WANTED_FILE):
    sys.exit("copy wanted.example.json to wanted.json and list the add-ons to audit")
_wanted = json.load(open(_WANTED_FILE))
WANTED = [tuple(w) for w in _wanted.get("wanted", [])]
DIRECT = dict(_wanted.get("direct", {}))

def api(path, tries=5):
    import time
    r = None
    for i in range(tries):
        r = subprocess.run(["curl", "-s", f"https://api.bethesda.net/ugcmods/v2/{path}", *H], capture_output=True, text=True)
        try:
            return json.loads(r.stdout)["platform"]["response"]
        except Exception:
            time.sleep(2 * (i + 1))
    raise RuntimeError(f"API failed for {path}: {(r.stdout if r else '')[:300]}")

def search(text, size=50):
    return api(f"content?product=ESO&text={urllib.parse.quote(text)}&size={size}")["data"]

def get(uuid):
    return api(f"content/{uuid}?product=ESO")

def norm(s): return html.unescape(s or "").lower()

def version_of(r):
    try:
        rn = r.get("release_notes") or []
        return rn[0]["release_notes"][0]["version_name"]
    except Exception:
        return None

def summarize(r):
    return {"uuid": r["content_id"], "title": html.unescape(r["title"]), "author": r["author_displayname"],
            "version": version_of(r), "required_mods": list(r.get("required_mods") or [])}

resolved = {}
unresolved = []
for text, author, title in WANTED:
    hits = search(text)
    cands = [r for r in hits
             if (not author or author.lower() in norm(r["author_displayname"]).replace("@", "").replace(" ", "").replace("[pc-na]", ""))
             and (not title or title.lower() in norm(r["title"]))]
    if not cands and author:
        # fall back: exact author query
        hits = api(f"content?product=ESO&author_displayname={urllib.parse.quote(author)}&size=50")["data"]
        cands = [r for r in hits if not title or title.lower() in norm(r["title"])]
    if not cands:
        unresolved.append({"query": text, "author": author, "seen": [(r["content_id"], html.unescape(r["title"]), r["author_displayname"]) for r in hits[:8]]})
        continue
    cands.sort(key=lambda r: (r.get("stats") or {}).get("downloads", 0) if isinstance(r.get("stats"), dict) else 0, reverse=True)
    r = cands[0]
    resolved[r["content_id"]] = {**summarize(r), "role": "addon", "query": text,
                                 "alternates": [(c["content_id"], html.unescape(c["title"]), c["author_displayname"]) for c in cands[1:4]]}

# expand deps transitively
for u, q in DIRECT.items():
    r = get(u)
    resolved[u] = {**summarize(r), "role": "addon", "query": q, "alternates": []}
queue = [d for v in resolved.values() for d in v["required_mods"]]
while queue:
    u = queue.pop()
    if u in resolved:
        continue
    try:
        r = get(u)
    except RuntimeError as e:
        resolved[u] = {"uuid": u, "title": "<MISSING/UNPUBLISHED>", "author": None, "version": None, "required_mods": [], "role": "library", "error": str(e)[-120:]}
        continue
    resolved[u] = {**summarize(r), "role": "library"}
    queue.extend(d for d in r.get("required_mods") or [] if d not in resolved)

json.dump({"resolved": resolved, "unresolved": unresolved}, open(OUT, "w"), indent=2)
for u, v in resolved.items():
    print(f"{v['role']:7} {u}  {v['title']}  by {v['author']}  v{v['version']}  deps={len(v['required_mods'])}")
print("\nUNRESOLVED:")
for x in unresolved:
    print(json.dumps(x, indent=1))
