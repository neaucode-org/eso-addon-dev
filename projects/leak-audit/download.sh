#!/usr/bin/env bash
# Download every published entry in manifest.json into orig/<uuid>.zip and extract to orig/<uuid>/
# Needs BNET_USERNAME and BNET_PASSWORD (exported, or in env/.env: SECRETS.md) and the uploader CLI (SOURCES.md).
set -u
cd "$(dirname "$0")"
ROOT="$(cd ../.. && pwd)"
ENV_FILE="${ENV_FILE:-${ROOT}/env/.env}"
if [[ -r "${ENV_FILE}" ]]; then
  BNET_USERNAME="${BNET_USERNAME:-$(sed -n 's/^BNET_USERNAME=//p' "${ENV_FILE}" | tail -1)}"
  BNET_PASSWORD="${BNET_PASSWORD:-$(sed -n 's/^BNET_PASSWORD=//p' "${ENV_FILE}" | tail -1)}"
fi
: "${BNET_USERNAME:?set BNET_USERNAME}"
: "${BNET_PASSWORD:?set BNET_PASSWORD}"
export WINEDEBUG=-all NO_COLOR=1 BNET_USERNAME BNET_PASSWORD
mkdir -p orig
UP="${ROOT}/env/uploader"
# The CLI runs under Wine and takes a Windows path: Z: is the Unix root.
WINORIG="Z:$(pwd | tr '/' '\\')\\orig"
for u in $(python3 -c "import json;d=json.load(open('manifest.json'))['resolved'];print(' '.join(k for k,v in d.items() if 'error' not in v))"); do
  if [ -s "orig/$u.zip" ]; then echo "skip $u"; continue; fi
  ( cd "$UP" && wine ESOAddOnUploaderCli.exe download "$u" --no-progress -o "${WINORIG}\\$u.zip" </dev/null 2>&1 | tr -d '\r' | grep -iE 'error|saved|download' | tail -2 )
  [ -s "orig/$u.zip" ] && echo "ok $u $(wc -c < "orig/$u.zip")B" || echo "FAIL $u"
done
for z in orig/*.zip; do d="${z%.zip}"; [ -d "$d" ] || (mkdir -p "$d" && unzip -oq "$z" -d "$d"); done
ls orig/*/ | head -80
