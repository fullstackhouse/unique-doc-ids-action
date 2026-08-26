#!/usr/bin/env bash
# Warn when the id this PR claims is also claimed by another open PR.
#
# This is an EARLY WARNING, not a gate, and it is off by default. An open PR may never merge, so an
# id it holds is not really taken — enforcing it would burn ids on abandoned branches. What it buys
# is timing: it fires before the id is written into the document body, the PR description, the
# tracker task and forty code comments, which is the only moment the fix is free. Everything else
# in this action fires after that.
set -euo pipefail

dir=""; prefix="SPEC-"; mode="warn"; pr=""; repo=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir) dir="$2"; shift 2 ;;
    --prefix) prefix="$2"; shift 2 ;;
    --mode) mode="$2"; shift 2 ;;
    --pr) pr="$2"; shift 2 ;;
    --repo) repo="$2"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

[[ "$mode" == "off" ]] && exit 0
[[ -n "$pr" ]] || { echo "not a pull request — skipping open-PR check"; exit 0; }

annotate() {
  if [[ "${GITHUB_ACTIONS:-}" == "true" ]]; then echo "::$1::$2"; else echo "[$1] $2" >&2; fi
}

# ids added by THIS pr, under $dir
ids_of() { # pr number
  gh pr view "$1" --repo "$repo" --json files --jq '.files[].path' 2>/dev/null \
    | grep -E "^${dir}/${prefix}[0-9]+[a-z]*-.+\.md$" \
    | sed -E "s|^${dir}/${prefix}([0-9]+[a-z]*)-.*|\1|" | sort -u
}

mine="$(ids_of "$pr")"
[[ -n "$mine" ]] || { echo "this PR claims no new ${prefix}id — nothing to compare."; exit 0; }

others="$(gh pr list --repo "$repo" --state open --limit 200 --json number --jq '.[].number' | grep -vx "$pr" || true)"

status=0
for other in $others; do
  overlap="$(comm -12 <(printf '%s\n' "$mine") <(ids_of "$other"))"
  [[ -n "$overlap" ]] || continue
  for id in $overlap; do
    annotate "$([[ "$mode" == "error" ]] && echo error || echo warning)" \
      "${prefix}${id} is also claimed by open PR #${other}. Neither is on the base branch yet, so nothing will fail until both merge. If #${other} lands first, change yours now — while the id has not yet reached the document body, the tracker task or any citation."
    [[ "$mode" == "error" ]] && status=1
  done
done

[[ $status -eq 0 ]] && echo "no id overlap with the $(printf '%s\n' "$others" | grep -c . || echo 0) other open PRs."
exit $status
