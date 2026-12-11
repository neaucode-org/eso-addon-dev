"""Print the x-bnet-key embedded in Bethesda's ESOAddOnUploaderCli.exe (the same for every copy of the CLI).

Usage: python3 find_cli_key.py env/uploader/ESOAddOnUploaderCli.exe
It is the first 128-character run of [A-Za-z0-9_-] after the header name "x-bnet-key" in the binary (true of the
CLI dated 2025-09-22, 90,337,254 bytes: 6,325 bytes after it). Exits 1 when the layout differs; then read the key
from a request the graphical uploader or the web site makes instead (SECRETS.md).
"""
import re
import sys

if len(sys.argv) != 2:
    sys.exit("usage: python3 find_cli_key.py env/uploader/ESOAddOnUploaderCli.exe")
data = open(sys.argv[1], "rb").read()
at = data.find(b"x-bnet-key")
if at < 0:
    sys.exit("no x-bnet-key in that file")
m = re.compile(rb"(?<![A-Za-z0-9_\-])[A-Za-z0-9_\-]{128}(?![A-Za-z0-9_\-])").search(data, at, at + 65536)
if not m:
    sys.exit("no 128-character key within 64 KB after x-bnet-key")
print(m.group(0).decode())
