#!/usr/bin/env python3
"""Scan text for the credentials ESO add-on tooling uses and for personal data; print locators, never values.

Usage:
  pii_scan.py tree <dir> [--allow NAME ...]        one line per hit: path:line: rule  (nothing when clean)

Inside a git repository only the files git tracks, or would track, are read: submodules and ignored folders
(`projects/<your add-on>`, `examples/`, `logs/`) are skipped. A value listed in <dir>/env/tools/pii-allow.txt (public or
invented, each with its reason) is not reported; --allow NAME allows an account name for one run.
  git log --all -p --format='commit %H' | pii_scan.py history   counts per rule and file (no values)
"""
import os
import re
import sys
from collections import Counter, defaultdict

LUA_TAGS = {
    "name",  # the generic "@Name" in prose
    "param", "return", "returns", "type", "class", "field", "alias", "meta", "see", "overload", "generic",
    "vararg", "deprecated", "diagnostic", "module", "private", "protected", "public", "package", "async",
    "cast", "enum", "operator", "nodiscard", "version", "source", "author", "usage", "example", "todo",
    "brief", "since", "note", "license", "event", "callback", "tparam", "treturn", "local", "function",
}

RULES = [
    ("jwt", re.compile(r"eyJ[A-Za-z0-9_\-]{8,}\.[A-Za-z0-9_\-]{8,}\.[A-Za-z0-9_\-]{4,}")),
    ("session-token-value", re.compile(r"(?i)session[_-]?token\"?\s*[:=]\s*\"?[A-Za-z0-9_\-\.]{16,}")),
    ("x-session-token-header", re.compile(r"(?i)x-session-token\s*:\s*[A-Za-z0-9_\-\.]{16,}")),
    ("bearer", re.compile(r"(?i)bearer\s+[A-Za-z0-9_\-\.=]{20,}")),
    ("cookie", re.compile(r"(?i)\b(set-)?cookie\s*:\s*[A-Za-z0-9_\-]+=\S{8,}")),
    ("bnet-credential-value", re.compile(r"(?i)\bBNET_(USERNAME|PASSWORD|KEY|CLI_KEY|SITE_KEY)\s*=\s*['\"]?[^\s'\"<$/][^\s'\"]{2,}")),
    ("password-value", re.compile(r"(?i)\"password\"\s*:\s*\"[^\"<]{3,}\"")),
    ("long-key-128", re.compile(r"(?<![A-Za-z0-9_\-])(?=[A-Za-z0-9_\-]*[A-Za-z])(?=[A-Za-z0-9_\-]*[0-9])[A-Za-z0-9_\-]{100,}")),
    ("email", re.compile(r"(?<![A-Za-z0-9._%+\-])[A-Za-z0-9._%+\-]{1,64}@[A-Za-z0-9.\-]{1,100}\.(com|net|org|io|dev|co|uk|de|fr|edu|me)\b")),
    ("ip-private", re.compile(r"\b(192\.168\.\d{1,3}\.\d{1,3}|10\.\d{1,3}\.\d{1,3}\.\d{1,3}|172\.(1[6-9]|2\d|3[01])\.\d{1,3}\.\d{1,3}|100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.\d{1,3}\.\d{1,3})\b")),
    ("tailnet-host", re.compile(r"(?i)(?<![a-z0-9\-])[a-z0-9\-]{1,63}\.(tail[0-9a-f]+\.)?ts\.net\b")),
    ("addon-listing-id", re.compile(r"(?i)^##\s*(DevId|ProdId)\s*:\s*(?!0{8})[0-9a-f]{8}-[0-9a-f]{4}")),
    ("home-path", re.compile(r"/Users/[a-z][a-z0-9_\-]+/")),
    ("account-name", re.compile(r"(?<![A-Za-z0-9_.\-/])@([A-Za-z][A-Za-z0-9._'\-]{2,})")),
]

QUICK = re.compile("|".join("(?:%s)" % rx.pattern.replace("(?i)", "").lstrip("^") for _, rx in RULES), re.I | re.M)


def load_allow(root):
    """The values listed in env/tools/pii-allow.txt under root: one per line, the reason after " # "."""
    p = os.path.join(root, "env", "tools", "pii-allow.txt")
    if not os.path.exists(p):
        return set()
    return {ln.split(" # ")[0].strip() for ln in open(p) if ln.strip() and not ln.startswith("#")}


def candidate_files(root):
    """The files a commit could carry: tracked, or untracked and not ignored. None when root is outside git."""
    import subprocess
    r = subprocess.run(["git", "-C", root, "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
                       capture_output=True, text=True)
    if r.returncode != 0:
        return None
    return [os.path.join(root, p) for p in r.stdout.split("\0") if p]


ALLOWED = set()


def hits(line, allow):
    out = []
    for name, rx in RULES:
        for m in rx.finditer(line):
            if any(v in m.group(0) for v in ALLOWED):
                continue
            if name == "account-name":
                word = m.group(1)
                if word.lower() in LUA_TAGS or word in allow:
                    continue
                # an e-mail's domain part is caught by the e-mail rule
                if re.match(r"[A-Za-z0-9.\-]+\.(com|net|org|io)", word):
                    continue
            if name == "home-path" and "/Users/you/" in m.group(0):
                continue
            out.append(name)
            break
    return out


def scan_tree(root, allow):
    found = False
    paths = candidate_files(root)
    if paths is None:
        paths = []
        for base, dirs, files in os.walk(root):
            dirs[:] = [d for d in dirs if d != ".git"]
            paths += [os.path.join(base, f) for f in files]
    for p in paths:
        if os.path.isdir(p):  # a submodule: its files are its author's
            continue
        try:
            with open(p, encoding="utf-8", errors="strict") as fh:
                lines = fh.readlines()
        except (UnicodeDecodeError, OSError):
            continue
        for i, line in enumerate(lines, 1):
            for rule in hits(line, allow):
                print(f"{os.path.relpath(p, root)}:{i}: {rule}")
                found = True
    return 1 if found else 0


def scan_history(repo, allow, max_blob=2_000_000):
    """Every blob ever committed, read once each (git rev-list --objects --all), scanned line by line."""
    import subprocess
    counts = Counter()
    files = defaultdict(set)
    objs = subprocess.run(["git", "-C", repo, "rev-list", "--objects", "--all"], capture_output=True, text=True).stdout
    paths = {}
    for row in objs.splitlines():
        sha, _, p = row.partition(" ")
        if p:
            paths.setdefault(sha, p)
    batch = subprocess.Popen(["git", "-C", repo, "cat-file", "--batch"], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    excl = [e for e in os.environ.get("SCAN_EXCLUDE", "").split(",") if e]
    for sha, path in paths.items():
        if any(path.startswith(e) for e in excl):
            continue
        batch.stdin.write((sha + "\n").encode())
        batch.stdin.flush()
        header = batch.stdout.readline().decode().split()
        if len(header) < 3:
            continue
        kind, size = header[1], int(header[2])
        data = batch.stdout.read(size)
        batch.stdout.read(1)
        if kind != "blob" or size > max_blob or b"\0" in data[:8000]:
            continue
        text = data.decode("utf-8", "replace")
        if not QUICK.search(text):
            continue
        for line in text.splitlines():
            for rule in hits(line, allow):
                counts[rule] += 1
                files[rule].add(path)
    batch.stdin.close()
    batch.wait()
    for rule, n in sorted(counts.items()):
        fl = sorted(files[rule])
        print(f"{rule}: {n} added lines in {len(fl)} files")
        cap = 10**6 if os.environ.get("SCAN_FULL") else 12
        for p in fl[:cap]:
            print(f"    {p}")
        if len(fl) > cap:
            print(f"    ... and {len(fl) - cap} more")
    return 0


if __name__ == "__main__":
    args = sys.argv[1:]
    allow = set()
    if "--allow" in args:
        k = args.index("--allow")
        allow = set(args[k + 1:])
        args = args[:k]
    if args and args[0] in ("tree", "history") and len(args) > 1:
        ALLOWED.update(load_allow(args[1]))
    if args and args[0] == "tree":
        sys.exit(scan_tree(args[1], allow))
    if args and args[0] == "history":
        sys.exit(scan_history(args[1], allow))
    print(__doc__)
    sys.exit(2)
