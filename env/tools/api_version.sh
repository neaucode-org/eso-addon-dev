#!/usr/bin/env bash
# Print the live and the next (PTS) API version from the esoui submodule's branches, then list every manifest under
# projects/ and docs/ whose "## APIVersion:" line lacks the live one. Run from the repository root.
#   ./env/tools/api_version.sh            read what the submodule has fetched
#   ./env/tools/api_version.sh --fetch    fetch the live and pts branches first
set -euo pipefail
if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  sed -n '2,5s/^# \{0,1\}//p' "$0"
  exit 0
fi
ESOUI="${ESOUI:-env/reference/esoui}"
if [[ "${1:-}" == "--fetch" ]]; then
  git -C "$ESOUI" fetch -q origin live pts
fi
api_of() {   # the first line of ESOUIDocumentation.txt names the API version
  git -C "$ESOUI" show "origin/$1:ESOUIDocumentation.txt" 2>/dev/null | head -c 200 | tr -d '\r' | grep -oE '[0-9]{6}' | head -1 || true
}
LIVE="$(api_of live)"
NEXT="$(api_of pts)"
if [[ -z "$LIVE" ]]; then
  echo "no origin/live in $ESOUI: run with --fetch" >&2
  exit 1
fi
echo "live API: $LIVE   next (pts): ${NEXT:-unknown}"
echo "suggested line: ## APIVersion: $LIVE${NEXT:+ $NEXT}"
status=0
while IFS= read -r m; do
  line="$(grep -m1 -E '^## APIVersion:' "$m" | tr -d '\r' || true)"
  if [[ " ${line#*:} " != *" $LIVE "* ]]; then
    echo "behind: $m (${line:-no APIVersion line})"
    status=2
  fi
done < <(find projects docs -path '*/src/*' \( -name '*.addon' -o -name '*.txt' \) -not -path '*/test/*' -exec grep -l -E '^## Title:' {} +)
exit $status
