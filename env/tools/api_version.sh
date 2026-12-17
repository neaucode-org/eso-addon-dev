#!/usr/bin/env bash
# Print the live and the next (PTS) API version from the esoui submodule's branches, whether its checkout is live's tip,
# then list every manifest under projects/ and docs/ whose "## APIVersion:" line lacks the live one. Run from the
# repository root.
#   ./env/tools/api_version.sh            read what the submodule has fetched
#   ./env/tools/api_version.sh --fetch    fetch the live and pts branches first
set -euo pipefail
if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  sed -n '2,6s/^# \{0,1\}//p' "$0"
  exit 0
fi
ESOUI="${ESOUI:-env/reference/esoui}"
if [[ "${1:-}" == "--fetch" ]]; then
  # Named refspecs: the submodule's clone tracks only live, so a bare "fetch origin live pts" leaves origin/pts unset.
  git -C "$ESOUI" fetch -q origin '+refs/heads/live:refs/remotes/origin/live' '+refs/heads/pts:refs/remotes/origin/pts'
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
HEAD_API="$(head -c 200 "$ESOUI/ESOUIDocumentation.txt" 2>/dev/null | tr -d '\r' | grep -oE '[0-9]{6}' | head -1 || true)"
BEHIND="$(git -C "$ESOUI" rev-list --count HEAD..origin/live 2>/dev/null || echo '?')"
echo "checkout: $(git -C "$ESOUI" log -1 --format='%h %s' HEAD) (API ${HEAD_API:-unknown}), $BEHIND commit(s) behind origin/live"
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
