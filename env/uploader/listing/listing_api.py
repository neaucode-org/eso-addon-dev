"""Edit an addon listing (overview / description) without the GUI.
Usage: ADDON_ID=<uuid> (BNET_* in env/.env or exported) python3 listing_api.py get|update "<overview>" ["<description>"]|title "<Title>"|deps [<uuid>…]|publish|unpublish "<exact title>"|delete "<exact title>"
update = PUT /ugcmods/v2/content/<id> (stages a draft change); publish = PUT .../publish (pushes it live).
overview: short blurb, ~150 char cap (400 Invalid Parameter Values beyond). description: long body, newlines OK."""
import json, os, secrets, sys, urllib.request, urllib.error


def _load_env_file():
    """BNET_* from env/.env when not exported (SECRETS.md)."""
    path = os.environ.get("ENV_FILE") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".env")
    if os.path.exists(path):
        for line in open(path):
            k, sep, v = line.strip().partition("=")
            if sep and not k.startswith("#") and v and k not in os.environ:
                os.environ[k] = v


def need(name):
    """The value of a variable from env/.env or the environment, or a clear exit naming it (SECRETS.md)."""
    value = os.environ.get(name)
    if not value:
        sys.exit(f"set {name} in env/.env or the environment (SECRETS.md)")
    return value


_load_env_file()

MODES = ("get", "update", "title", "deps", "publish", "unpublish", "delete")
if len(sys.argv) < 2 or sys.argv[1] not in MODES:
    sys.exit('usage: ADDON_ID=<uuid> python3 listing_api.py get|update "<overview>" ["<description>"]|title "<Title>"|deps [<uuid>...]|publish|unpublish "<exact title>"|delete "<exact title>"')
KEY = need("BNET_CLI_KEY")  # SECRETS.md: env/.env, or exported
ID = need("ADDON_ID")
UA = "eso-addon-uploader-cli/1.4.0"
FP = secrets.token_hex(16)


def req(method, url, body=None, tok=None):
    h = {"x-bnet-key": KEY, "User-Agent": UA, "Content-Type": "application/json", "x-src-fp": FP}
    if tok:
        h["x-session-token"] = tok
    data = json.dumps(body).encode() if body is not None else None
    r = urllib.request.Request(url, data=data, method=method, headers=h)
    try:
        with urllib.request.urlopen(r) as resp:
            return resp.status, json.loads(resp.read() or b"{}")
    except urllib.error.HTTPError as e:
        txt = e.read()
        try:
            return e.code, json.loads(txt)
        except Exception:
            return e.code, txt[:300]


s, d = req("POST", "https://api.bethesda.net/session/login",
           {"username": need("BNET_USERNAME"), "password": need("BNET_PASSWORD"), "language": "en"})
tok = d["platform"]["response"]["session_token"]
print("login", s)

mode = sys.argv[1]
base = f"https://api.bethesda.net/ugcmods/v2/content/{ID}"
if mode == "get":
    for q in ("?product=ESO", "?product=ESO&draft=true"):
        s, d = req("GET", base + q, tok=tok)
        r = (d.get("platform") or {}).get("response") if isinstance(d, dict) else None
        if not isinstance(r, dict):
            print(q, s, str(d)[:200])  # draft=true 404s when nothing is staged
            continue
        print(q, s, r.get("status"), r.get("published"))
        print("  overview:", repr(r.get("overview")))
        print("  description:", repr(r.get("description")))
elif mode == "update":
    body = {"overview": sys.argv[2]}
    if len(sys.argv) > 3:
        body["description"] = sys.argv[3]
    s, d = req("PUT", base, body, tok=tok)
    print("PUT", s, str(d)[:400])
elif mode == "deps":
    # required_mods = list of content_ids the game auto-installs with this addon; "deps" alone clears it
    body = {"required_mods": [a for a in sys.argv[2:] if a]}
    s, d = req("PUT", base, body, tok=tok)
    print("PUT required_mods", s, str(d)[:400])
elif mode == "title":
    # the listing's name as players see it; stages a draft like update
    s, d = req("PUT", base, {"title": sys.argv[2]}, tok=tok)
    r = (d.get("platform") or {}).get("response") if isinstance(d, dict) else None
    print("PUT title", s, repr(r.get("title")) if isinstance(r, dict) else str(d)[:400])
elif mode == "publish":
    s, d = req("PUT", base + "/publish", tok=tok)
    print("publish", s, str(d)[:400])
elif mode in ("unpublish", "delete"):
    # Both name the listing's exact title as a second argument: a delete cannot be undone, so the
    # title read back from the listing has to equal the one the caller meant.
    s, d = req("GET", base + "?product=ESO", tok=tok)
    r = (d.get("platform") or {}).get("response") if isinstance(d, dict) else None
    title = r.get("title") if isinstance(r, dict) else None
    if len(sys.argv) < 3 or title != sys.argv[2]:
        sys.exit(f"{mode} refused: the listing's title is {title!r}, the title given is {sys.argv[2:3]}")
    if r.get("published"):
        s, d = req("DELETE", base + "/publish", tok=tok)  # a published listing is unpublished first
        print("unpublish", s, str(d)[:200])
    if mode == "delete":
        s, d = req("DELETE", base, tok=tok)
        print("delete", s, str(d)[:200])
