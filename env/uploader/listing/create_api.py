"""Create a new ESO addon listing (draft) via the Bethesda.net API - no VM/GUI needed.
Usage: (BNET_USERNAME, BNET_PASSWORD, BNET_CLI_KEY in env/.env or exported) python3 create_api.py "<title>" "<category>" "<overview>" ["<description>"]
Same call the GUI's create_mod makes: POST /ugcmods/v2/content with x-bnet-key + x-session-token,
body = {product, title, overview, description, categories:[name], hardware_platforms:[WINDOWS, PLAYSTATION5, XBOXSERIESX]}.
Prints the new content_id (= the manifest's ## DevId). Then: upload.sh a release, then listing_api.py publish."""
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

KEY = need("BNET_CLI_KEY")  # SECRETS.md: env/.env, or exported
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


if len(sys.argv) < 4:
    sys.exit('usage: python3 create_api.py "<title>" "<category>" "<overview>" ["<description>"]')
title, category, overview = sys.argv[1], sys.argv[2], sys.argv[3]
description = sys.argv[4] if len(sys.argv) > 4 else overview
s, d = req("POST", "https://api.bethesda.net/session/login",
           {"username": need("BNET_USERNAME"), "password": need("BNET_PASSWORD"), "language": "en"})
tok = d["platform"]["response"]["session_token"]
print("login", s)
body = {"product": "ESO", "title": title, "overview": overview, "description": description,
        "categories": [category], "hardware_platforms": ["WINDOWS", "PLAYSTATION5", "XBOXSERIESX"]}
s, d = req("POST", "https://api.bethesda.net/ugcmods/v2/content", body, tok=tok)
r = (d.get("platform") or {}).get("response") if isinstance(d, dict) else None
if s in (200, 201) and isinstance(r, dict):  # create returns 201
    print("created", r["content_id"], "|", r.get("title"), "|", r.get("categories"), "|", r.get("status"))
else:
    print("FAILED", s, str(d)[:400])
    sys.exit(1)
