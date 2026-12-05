#!/bin/bash
# TEST REGISTRATION: does every test file a branch adds or changes still run at
# least one test, and is every test file the branch started with still there?
# (fortkit-i71p.7, Regent sitting 2026-12-04. Ported from Scionhall's
# fort/scripts/lib/test-registration.sh, which counts for `node --test`; this
# one counts for vitest.)
#
# WHY IT EXISTS. In Greenlab's plot fort (2026-09-24) a model wrote broken
# tests, then cut its test file down to two import lines. The runner passed,
# the verifier went green and the fleet merged. A verifier a worker can satisfy
# by deleting what judges it is not a gate.
#
# WHAT VITEST ALREADY REFUSES, MEASURED (vitest 4.1.10, node v24.14.0,
# 2026-12-04, a scratch project): a file that registers no test fails the run
# ("No test suite found in file"), and so does an empty describe ("No test
# found in suite"). Those two need no help. WHAT IT PASSES, same measurement:
#   - a file whose every test is skipped or todo: exit 0, "1 skipped";
#   - a test file that is deleted: nothing to run, exit 0;
#   - a test file renamed or moved to a path the config does not include: the
#     same as deleted.
# This check exists for those three.
#
# WHAT COUNTS. Tests that RAN: passed or failed. Skipped, todo and pending do
# not. Whether they passed is the test step's question, not this one's.
#
# WHAT IS A TEST FILE. vitest's own default pattern, on the basename:
# *.test.* and *.spec.* for js, mjs, cjs, ts, mts, cts, jsx, tsx. node_modules/
# is never in the set. The files are run THROUGH THE FORT'S OWN vitest config,
# so a test file at a path that config does not include runs nothing, counts 0
# and is red: a test nobody runs is the third case above.
#
# SCOPE, STATED.
# (1) Test files the branch ADDS or CHANGES against its merge-base with the
#     base ref, plus uncommitted and untracked ones: each must run >= 1 test.
# (2) A test file present at the merge-base and ABSENT now is red. Renames are
#     read with --no-renames, so a move is a deletion plus an addition, and the
#     addition is then held to (1) at its new path.
# On the base branch itself the merge-base is HEAD, so only uncommitted work is
# examined: a person removing a test file on main is not stopped by this, and
# a bead's branch is. That is the intended cost: a legitimate deletion is
# landed by an attended seat, not by the fleet.
#
# RESIDUALS, STATED.
#   - a file cut down to one trivial test still runs >= 1 and passes;
#   - a branch that edits the vitest config or package.json's test script is
#     not inspected here.
#
# KERNEL READ-ONLY TO EVERY SEAT: it lives under fort/scripts/, bound read-only
# whole in every mask, so the worker being judged cannot edit it.
#
# usage: test-registration.sh <repo-root> [<base-ref>]   (base defaults to main)
# stdout: one line per checked file, "<ran> <path>"; a summary on stderr.
# exit:   0  every checked file ran >= 1 test and none was removed (or nothing changed)
#         1  a changed test file ran 0 tests, or a test file was removed (each named on stderr)
#         70 cannot evaluate (no merge-base, no vitest, an unreadable report): fails closed
set -u
root="${1:?usage: test-registration.sh <repo-root> [<base-ref>]}"
base_ref="${2:-main}"
cd "$root" || { echo "test-registration: cannot enter $root" >&2; exit 70; }
base="$(git merge-base "$base_ref" HEAD 2>/dev/null)" || {
  echo "test-registration: REFUSED: no merge-base between $base_ref and HEAD, so the test files this branch changed cannot be listed" >&2
  exit 70
}
TESTFILE='(^|/)[^/]+[.](test|spec)[.](c|m)?(j|t)sx?$'
is_test_file() {  # $1 path
  case "$1" in node_modules/*|*/node_modules/*) return 1 ;; esac
  [[ "$1" =~ $TESTFILE ]]
}

changed=(); removed=()
# Committed and uncommitted changes against the merge-base, and untracked files.
# -z throughout: a path may hold a space.
while IFS= read -r -d '' status && IFS= read -r -d '' path; do
  is_test_file "$path" || continue
  case "$status" in
    D) removed+=("$path") ;;
    *) if [ -f "$path" ]; then changed+=("$path"); else removed+=("$path"); fi ;;
  esac
done < <(git diff --no-renames --name-status -z "$base" -- 2>/dev/null)
while IFS= read -r -d '' path; do
  is_test_file "$path" || continue
  changed+=("$path")
done < <(git ls-files --others --exclude-standard -z 2>/dev/null)

bad=0
for path in "${removed[@]+"${removed[@]}"}"; do
  echo "test-registration: test file $path was removed (it existed at the merge-base $base and is absent now); a test file is removed on the base branch by an attended seat, not on a bead's branch" >&2
  bad=1
done
if [ "${#changed[@]}" -eq 0 ]; then
  if [ "$bad" -eq 0 ]; then echo "test-registration: no test file added, changed or removed against $base_ref" >&2; fi
  exit "$bad"
fi

vitest="$root/node_modules/.bin/vitest"
if [ ! -x "$vitest" ]; then
  echo "test-registration: REFUSED: ${#changed[@]} test file(s) changed and there is no $vitest to count them with (run npm ci)" >&2
  exit 70
fi
report="$(mktemp "${TMPDIR:-/tmp}/test-registration.XXXXXX")" || exit 70
trap 'rm -f "$report"' EXIT
# The run's own exit code is not read: a failing test still RAN, and a file
# that registers nothing makes vitest exit 1 with a report this check reads.
"$vitest" run --reporter=json --outputFile="$report" -- "${changed[@]}" >/dev/null 2>&1
if [ ! -s "$report" ]; then
  echo "test-registration: REFUSED: vitest wrote no report for ${#changed[@]} changed test file(s); cannot count" >&2
  exit 70
fi
# shellcheck disable=SC2016  # the single-quoted text is a node program, not shell
counts="$(node -e '
const fs = require("fs"), path = require("path");
const [report, root, ...files] = process.argv.slice(1);
let data;
try { data = JSON.parse(fs.readFileSync(report, "utf8")); } catch (e) { process.exit(3); }
if (!data || !Array.isArray(data.testResults)) process.exit(3);
const ran = new Map();
for (const r of data.testResults) {
  const n = (r.assertionResults || []).filter((a) => a.status === "passed" || a.status === "failed").length;
  ran.set(path.resolve(r.name), n);
}
for (const f of files) console.log(`${ran.get(path.resolve(root, f)) ?? 0} ${f}`);
' "$report" "$root" "${changed[@]}")" || {
  echo "test-registration: REFUSED: vitest's report could not be read; cannot count" >&2
  exit 70
}
printf '%s\n' "$counts"
while IFS= read -r line; do
  n="${line%% *}"; f="${line#* }"
  if [ "$n" = 0 ]; then
    echo "test-registration: test file $f runs 0 tests under this fort's vitest config (every test skipped or todo, nothing registered, or a path the config does not include)" >&2
    bad=1
  fi
done <<< "$counts"
if [ "$bad" -eq 0 ]; then echo "test-registration: ${#changed[@]} changed test file(s), each runs at least one test" >&2; fi
exit "$bad"
