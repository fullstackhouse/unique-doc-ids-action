#!/usr/bin/env bash
# Fail when two documents in a directory claim the same id.
#
# The id is chosen when the document is written, on a branch, and the rest of the filename varies
# (a date, a slug) — so two branches each take the next free id they can see and the files do NOT
# collide on disk when both merge. Only the ID collides, which is what people and agents actually
# cite, and nothing notices.
#
# Runs anywhere: ./scripts/check.sh --dir docs/specs
set -euo pipefail

dir=""
prefix="SPEC-"
ignore="SPEC-000-template.md"
known=""
id_width=3
known_stale="auto"   # auto | error | warning

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir)     dir="$2"; shift 2 ;;
    --prefix)  prefix="$2"; shift 2 ;;
    --ignore)  ignore="$2"; shift 2 ;;
    --known)   known="$2"; shift 2 ;;
    --id-width) id_width="$2"; shift 2 ;;
    --known-stale) known_stale="$2"; shift 2 ;;
    -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

[[ -n "$dir" ]] || { echo "ERROR: --dir is required" >&2; exit 2; }
[[ -d "$dir" ]] || { echo "ERROR: --dir '$dir' is not a directory" >&2; exit 2; }

# GitHub Actions renders `::error::` / `::warning::` as annotations; elsewhere they are just noise,
# so emit a bare message when not running under Actions.
annotate() { # level, message
  if [[ "${GITHUB_ACTIONS:-}" == "true" ]]; then echo "::$1::$2"; else echo "[$1] $2" >&2; fi
}

# id = exactly `id_width` digits, optionally followed by a letter suffix (SPEC-003a is its own id,
# not a clash with SPEC-003). The width is fixed on purpose: with a variable-width digit run,
# `SPEC-31-x.md` parses as id "31" and is never compared against `SPEC-031-x.md` — a typo would
# silently buy itself a private id. Off-width names are reported as malformed instead.
id_re='^'"${prefix}"'([0-9]{'"$id_width"'}[a-z]*)-.+\.md$'

shopt -s nullglob
names=()
malformed=()
for path in "$dir"/*; do
  [[ -f "$path" ]] || continue                      # SPEC-059-plans/ is a directory
  name="$(basename "$path")"
  skip=false
  for pat in $ignore; do [[ "$name" == $pat ]] && skip=true; done
  $skip && continue
  [[ "$name" == "$prefix"* ]] || continue           # README.md and friends
  if [[ "$name" =~ $id_re ]]; then
    names+=("${BASH_REMATCH[1]}|$name")
  else
    malformed+=("$name")
  fi
done
shopt -u nullglob

status=0

# A file that starts with the prefix but does not parse is a hole in the guard, not a curiosity:
# `SPEC-31-foo.md` would never be compared against `SPEC-031-foo.md`.
if [[ ${#malformed[@]} -gt 0 ]]; then
  for name in "${malformed[@]}"; do
    annotate error "$dir/$name does not parse as ${prefix}<id>-<slug>.md, so its id is unguarded."
  done
  status=1
fi

ids="$(printf '%s\n' "${names[@]:-}" | cut -d'|' -f1 | grep -v '^$' || true)"
duplicated="$(printf '%s\n' "$ids" | sort | uniq -d | grep -v '^$' || true)"

is_known() { [[ " $known " == *" $1 "* ]]; }

claimants() { grep "^$1|" <<< "$(printf '%s\n' "${names[@]}")" | cut -d'|' -f2 | sed 's/^/    /'; }

new_dups=()
while IFS= read -r n; do
  [[ -n "$n" ]] || continue
  is_known "$n" && continue
  new_dups+=("$n")
done <<< "$duplicated"

if [[ ${#new_dups[@]} -gt 0 ]]; then
  status=1
  echo "ERROR: two or more documents share an id." >&2
  echo >&2
  for n in "${new_dups[@]}"; do
    annotate error "${prefix}${n} is claimed twice."
    echo "  ${prefix}${n} is claimed by:" >&2
    claimants "$n" >&2
  done
  cat >&2 <<EOF

Pick the next free id for the document that is NOT already cited from outside the repo (merged PR
bodies, tracker tasks, Slack), \`git mv\` it so history follows, then update every citation — reading
each one, because a bare "${prefix}NNN" only says which document it means from its surrounding
context. Check open PRs too: an id claimed on an unmerged branch is invisible here.
EOF
fi

# A known-duplicate that is no longer duplicated must leave the list, or it silently re-permits a
# future clash on that id. The list only ever shrinks.
#
# But only enforce that against the base branch. A pull_request build checks out `refs/pull/N/merge`,
# which GitHub computes lazily — it can be weeks behind the real base (measured: three weeks on a
# live PR). A tree that old can legitimately predate one of the grandfathered pairs, and failing it
# for that would be punishing the PR for its age. On `push` the tree IS the base branch, so there
# the rule is exact.
if [[ "$known_stale" == "auto" ]]; then
  [[ "${GITHUB_EVENT_NAME:-}" == "push" ]] && known_stale=error || known_stale=warning
fi
for n in $known; do
  if ! grep -qx "$n" <<< "$duplicated"; then
    annotate "$known_stale" "known-duplicates lists ${prefix}${n}, but it is no longer duplicated here. Remove it — leaving it there would silently allow the next clash on that id."
    [[ "$known_stale" == "error" ]] && status=1
  fi
done

total="$(printf '%s\n' "$ids" | grep -c . || true)"
unique="$(printf '%s\n' "$ids" | sort -u | grep -c . || true)"
grandfathered="$(printf '%s\n' "$known" | tr ' ' '\n' | grep -c . || true)"

if [[ $status -eq 0 ]]; then
  msg="OK — $total documents, $unique unique ids"
  [[ "$grandfathered" -gt 0 ]] && msg="$msg, $grandfathered grandfathered ($known)"
  echo "$msg."
fi

exit $status
