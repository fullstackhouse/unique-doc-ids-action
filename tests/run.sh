#!/usr/bin/env bash
# Fixture-driven tests for scripts/check.sh. No dependencies beyond bash + coreutils.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
check=./scripts/check.sh
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0

fixture() { # name, files...
  local d="$tmp/$1"; mkdir -p "$d"; shift
  for f in "$@"; do : > "$d/$f"; done
  echo "$d"
}

expect() { # description, expected_exit, args...
  local desc="$1" want="$2"; shift 2
  "$@" >/dev/null 2>&1; local got=$?
  if [[ "$got" == "$want" ]]; then pass=$((pass+1)); echo "  ok   $desc"
  else fail=$((fail+1)); echo "  FAIL $desc (want exit $want, got $got)"; fi
}

d="$(fixture clean SPEC-001-a.md SPEC-002-b.md README.md)"
expect "clean directory passes" 0 $check --dir "$d"

d="$(fixture dup SPEC-001-a.md SPEC-001-b.md)"
expect "same id twice fails" 1 $check --dir "$d"
expect "…and passes when grandfathered" 0 $check --dir "$d" --known "001"

d="$(fixture dup2 SPEC-001-a.md SPEC-001-b.md SPEC-002-c.md SPEC-002-d.md)"
expect "a NEW collision still fails past a baseline" 1 $check --dir "$d" --known "001"

d="$(fixture stale SPEC-001-a.md SPEC-002-b.md)"
expect "stale baseline entry fails on push" 1 env GITHUB_EVENT_NAME=push $check --dir "$d" --known "001"
expect "…but only warns on a pull_request tree" 0 env GITHUB_EVENT_NAME=pull_request $check --dir "$d" --known "001"

d="$(fixture width SPEC-001-a.md SPEC-31-b.md)"
expect "off-width id fails as malformed" 1 $check --dir "$d"

d="$(fixture suffix SPEC-003-a.md SPEC-003a-b.md)"
expect "letter suffix is its own id, not a clash" 0 $check --dir "$d"

d="$(fixture suffixdup SPEC-003a-a.md SPEC-003a-b.md)"
expect "…but two of the same suffixed id do clash" 1 $check --dir "$d"

d="$(fixture template SPEC-000-template.md SPEC-001-a.md)"
expect "template is ignored" 0 $check --dir "$d"

d="$(fixture prefix ADR-001-a.md ADR-001-b.md)"
expect "custom prefix works" 1 $check --dir "$d" --prefix "ADR-" --ignore ""

mkdir -p "$tmp/dirs/SPEC-009-plans"; : > "$tmp/dirs/SPEC-001-a.md"
expect "a directory named like a doc is skipped" 0 $check --dir "$tmp/dirs"


# --- open-prs.sh ------------------------------------------------------------------------------
# `gh` is stubbed; these cover the wiring and the failure modes, not GitHub itself.
openprs=./scripts/open-prs.sh
export PATH="$PWD/tests/stub:$PATH"

echo
export GH_STUB_OPEN="2"
GH_STUB_FILES_1="" GH_STUB_FILES_2="docs/specs/SPEC-001-a.md" \
  expect "a PR touching no specs exits clean (grep matched nothing)" 0 \
  $openprs --dir docs/specs --pr 1 --repo o/r --mode warning

GH_STUB_FILES_1="docs/specs/SPEC-001-a.md" GH_STUB_FILES_2="docs/specs/SPEC-002-b.md" \
  expect "no overlap exits clean" 0 \
  $openprs --dir docs/specs --pr 1 --repo o/r --mode warning

GH_STUB_FILES_1="docs/specs/SPEC-001-a.md" GH_STUB_FILES_2="docs/specs/SPEC-001-b.md" \
  expect "overlap in warning mode still exits 0" 0 \
  $openprs --dir docs/specs --pr 1 --repo o/r --mode warning

GH_STUB_FILES_1="docs/specs/SPEC-001-a.md" GH_STUB_FILES_2="docs/specs/SPEC-001-b.md" \
  expect "overlap in error mode exits 1" 1 \
  $openprs --dir docs/specs --pr 1 --repo o/r --mode error

expect "mode=off is a no-op" 0 $openprs --dir docs/specs --pr 1 --repo o/r --mode off
expect "no PR number is a no-op" 0 $openprs --dir docs/specs --repo o/r --mode warning

echo
echo "$pass passed, $fail failed"
[[ $fail -eq 0 ]]
