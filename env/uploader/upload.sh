#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UPLOADER_EXE="${SCRIPT_DIR}/ESOAddOnUploaderCli.exe"

usage() {
  cat <<'EOF'
Usage:
  ./upload.sh --src-dir <Path> [--addon-id <UUID>] [options] [-- <uploader-cli-args...>]

Required:
  --src-dir   Path to addon source folder to zip (must contain a .addon manifest)

Optional:
  --addon-id  Bethesda.net addon UUID (auto-read from manifest '## DevId:' or '## ProdId:')
  --prod      Use ProdId from manifest and show a safety countdown before upload
  --version   Override version (default: read from manifest '## Version:')
  --note      Override the release notes (default: the version, then what changed in the
              add-on's folder since its previous version, from git; see release_notes)
  --allow-dirty  Upload even when the add-on's folder has uncommitted changes (refused by
              default: an upload zips the folder as it stands, and the release should be the
              merged commit, not someone's work in progress)
  --label     Name the release goes under (default: the file release-label beside the src
              folder, else the manifest's filename). A hidden add-on keeps its own name off
              the public listing this way.
  -h, --help  Show this help

Any unknown args are forwarded to ESOAddOnUploaderCli.exe.
EOF
}

SRC_DIR=""
ADDON_ID=""
VERSION_OVERRIDE=""
NOTE_OVERRIDE=""
LABEL_OVERRIDE=""
ALLOW_DIRTY=0
USE_PROD=0
FORWARD_ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --src-dir)
      SRC_DIR="${2:-}"
      shift 2
      ;;
    --addon-id)
      ADDON_ID="${2:-}"
      shift 2
      ;;
    --version)
      VERSION_OVERRIDE="${2:-}"
      shift 2
      ;;
    --note)
      NOTE_OVERRIDE="${2:-}"
      shift 2
      ;;
    --label)
      LABEL_OVERRIDE="${2:-}"
      shift 2
      ;;
    --allow-dirty)
      ALLOW_DIRTY=1
      shift
      ;;
    --prod)
      USE_PROD=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    --)
      shift
      FORWARD_ARGS+=("$@")
      break
      ;;
    *)
      FORWARD_ARGS+=("$1")
      shift
      ;;
  esac
done

if [[ -z "${SRC_DIR}" ]]; then
  echo "Error: missing required arg --src-dir." >&2
  usage >&2
  exit 1
fi

# Expand a leading "~" in paths (common when users quote the argument, which disables shell tilde expansion).
# Supports "~" and "~/" only; does not attempt to resolve "~user/".
if [[ "${SRC_DIR}" == "~" ]]; then
  SRC_DIR="${HOME}"
elif [[ "${SRC_DIR}" == "~/"* ]]; then
  SRC_DIR="${HOME}/${SRC_DIR:2}"
fi

# Validate paths
if [[ ! -d "${SRC_DIR}" ]]; then
  echo "Error: src folder not found: ${SRC_DIR}" >&2
  exit 1
fi

if [[ ! -f "${UPLOADER_EXE}" ]]; then
  echo "Error: uploader CLI not found: ${UPLOADER_EXE}" >&2
  echo "Download from: https://www.esoui.com/downloads/info4288-Bethesda.netESOAddOnUploaderCLI.html" >&2
  exit 1
fi

# Find the .addon manifest file
MANIFEST_FILE=""
for file in "${SRC_DIR}"/*.addon; do
  if [[ -f "${file}" ]]; then
    MANIFEST_FILE="${file}"
    break
  fi
done

if [[ -z "${MANIFEST_FILE}" ]]; then
  echo "Error: no .addon manifest file found in ${SRC_DIR}" >&2
  exit 1
fi

# Resolve version from manifest
if [[ -n "${VERSION_OVERRIDE}" ]]; then
  VERSION="${VERSION_OVERRIDE}"
else
  VERSION="$(grep -E '^## Version:' "${MANIFEST_FILE}" | sed -E 's/^## Version:[[:space:]]*//' | tr -d '\r')"
  if [[ -z "${VERSION}" ]]; then
    echo "Error: could not extract version from ${MANIFEST_FILE}" >&2
    exit 1
  fi
fi

# Try to read DevId/ProdId from manifest if not provided
if [[ -z "${ADDON_ID}" ]]; then
  if [[ "${USE_PROD}" -eq 1 ]]; then
    ID_FIELD="ProdId"
  else
    ID_FIELD="DevId"
  fi
  ADDON_ID="$(grep -E "^## ${ID_FIELD}:" "${MANIFEST_FILE}" | sed -E "s/^## ${ID_FIELD}:[[:space:]]*//" | tr -d '\r')"
  if [[ -z "${ADDON_ID}" ]]; then
    echo "Error: --addon-id not provided and '## ${ID_FIELD}:' not found in ${MANIFEST_FILE}" >&2
    exit 1
  fi
fi

# The add-on's name is its manifest's filename (e.g., SmartTrader.addon -> SmartTrader): the zip's
# top folder must carry it, since the game loads an add-on only from a folder named as its manifest.
ADDON_NAME="$(basename "${MANIFEST_FILE}" .addon)"
# The label names the release on the public listing, and nothing else: --label, else a
# release-label file beside the src folder (it never ships in the zip), else the add-on's name.
RELEASE_LABEL="${ADDON_NAME}"
LABEL_FILE="$(cd "${SRC_DIR}/.." && pwd)/release-label"
if [[ -n "${LABEL_OVERRIDE}" ]]; then
  RELEASE_LABEL="${LABEL_OVERRIDE}"
elif [[ -f "${LABEL_FILE}" ]]; then
  RELEASE_LABEL="$(head -n 1 "${LABEL_FILE}" | tr -d '\r[:space:]')"
fi

# Prefix version with the release label and timestamp for unique version strings
TIMESTAMP="$(date +%Y-%m-%dT%H%M%S)"
VERSION="${RELEASE_LABEL}-${VERSION}-${TIMESTAMP}"

# The add-on's project folder (the one holding src/): what is checked and what the notes read.
PROJECT_DIR="$(cd "${SRC_DIR}/.." && pwd)"
MANIFEST_REL="$(basename "${SRC_DIR}")/$(basename "${MANIFEST_FILE}")"
IN_GIT=0
git -C "${PROJECT_DIR}" rev-parse --is-inside-work-tree >/dev/null 2>&1 && IN_GIT=1

# Refuse a folder with uncommitted changes: they would ship without a commit to say what they are.
if [[ "${IN_GIT}" -eq 1 && "${ALLOW_DIRTY}" -eq 0 ]]; then
  DIRTY="$(git -C "${PROJECT_DIR}" status --porcelain --untracked-files=no -- . )"
  if [[ -n "${DIRTY}" ]]; then
    echo "Error: uncommitted changes in ${PROJECT_DIR}:" >&2
    echo "${DIRTY}" >&2
    echo "Release the merged commit from a clean checkout (or pass --allow-dirty)." >&2
    exit 1
  fi
fi

# Release notes: the subjects of the commits that touched the project folder since the commit
# that set its previous '## Version:', version bumps and merges left out, each without its
# conventional-commit scope ("fix(x): y" reads "fix: y"). Capped at 40 lines.
release_notes() {
  [[ "${IN_GIT}" -eq 1 ]] || return 0
  local previous range lines count
  previous="$(git -C "${PROJECT_DIR}" log --format=%H -G'^## Version:' -- "${MANIFEST_REL}" | sed -n 2p)"
  range="HEAD"
  [[ -n "${previous}" ]] && range="${previous}..HEAD"
  lines="$(git -C "${PROJECT_DIR}" log --no-merges --format=%s "${range}" -- . \
    | grep -Ev '^chore(\([^)]*\))?: version' \
    | sed -E 's/^([a-z]+)\([^)]*\)(!?): /\1\2: /; s/^/- /')"
  count="$(printf '%s\n' "${lines}" | grep -c '^- ' || true)"
  printf '%s\n' "${lines}" | head -n 40
  if [[ "${count}" -gt 40 ]]; then
    echo "- and $((count - 40)) more"
  fi
}

# Resolve note (default: the version, then the release notes)
if [[ -n "${NOTE_OVERRIDE}" ]]; then
  NOTE="${NOTE_OVERRIDE}"
else
  NOTES_BODY="$(release_notes)"
  NOTE="${VERSION}"
  [[ -n "${NOTES_BODY}" ]] && NOTE="${VERSION}"$'\n'"${NOTES_BODY}"
fi
echo "Release notes:"
echo "${NOTE}"
echo ""

# Get source directory name for display
SRC_BASENAME="$(basename "${SRC_DIR}")"

# Prod safety countdown
if [[ "${USE_PROD}" -eq 1 ]]; then
  echo ""
  echo "=========================================="
  echo "  PRODUCTION UPLOAD"
  echo "=========================================="
  echo "Source:   ${SRC_BASENAME}"
  echo "Version:  ${VERSION}"
  echo "Note:     ${NOTE}"
  echo "Addon ID: ${ADDON_ID}"
  echo "=========================================="
  echo ""
  for i in 5 4 3 2 1; do echo -n "${i}... "; sleep 1; done
  echo ""
fi

# Create temp zip with addon name as top-level folder
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TEMP_DIR}"' EXIT
ZIP_PATH="${TEMP_DIR}/addon.zip"

# Copy source to temp dir with addon name as folder, then zip
cp -r "${SRC_DIR}" "${TEMP_DIR}/${ADDON_NAME}"
(cd "${TEMP_DIR}" && zip -rq "${ZIP_PATH}" "${ADDON_NAME}" -x "*.idea*" "*/test/*" "*/.git*")

# Credentials: BNET_USERNAME/BNET_PASSWORD from the environment, else from env/.env (ignored by git, mode 600;
# SECRETS.md). ENV_FILE overrides the file's path. The CLI uses them to log in when session.json is missing or
# expired.
ENV_FILE="${ENV_FILE:-${SCRIPT_DIR}/../.env}"
if [[ -z "${BNET_USERNAME:-}" || -z "${BNET_PASSWORD:-}" ]] && [[ -r "${ENV_FILE}" ]]; then
  BNET_USERNAME="${BNET_USERNAME:-$(sed -n 's/^BNET_USERNAME=//p' "${ENV_FILE}" | tail -1)}"
  BNET_PASSWORD="${BNET_PASSWORD:-$(sed -n 's/^BNET_PASSWORD=//p' "${ENV_FILE}" | tail -1)}"
  export BNET_USERNAME BNET_PASSWORD
fi

# Run uploader (from SCRIPT_DIR so session.json/credentials.json are found)
CMD=(wine "${UPLOADER_EXE}" upload "${ZIP_PATH}" --addon-id "${ADDON_ID}" --version "${VERSION}" --note "${NOTE}")
[[ ${#FORWARD_ARGS[@]} -gt 0 ]] && CMD+=("${FORWARD_ARGS[@]}")

cd "${SCRIPT_DIR}"
TAG="${SRC_BASENAME} ${VERSION}"

set +e
"${CMD[@]}" 2>&1 | tr -d '\r' | awk -v tag="${TAG}" '
  /^Publishing release/ { print "Publishing release... (" tag ")"; next }
  /^Release published successfully/ { print "Release published successfully (" tag ")"; next }
  /^Done\./ { print "Done. (" tag ")"; next }
  { print }
'
EXIT_CODE=${PIPESTATUS[0]}
set -e

exit "${EXIT_CODE}"
