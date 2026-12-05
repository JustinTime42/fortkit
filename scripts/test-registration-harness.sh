#!/bin/bash
# shellcheck disable=SC2016  # the sed programs here match literal $ text in the subject
# test-registration-harness.sh: the instrument for fort/scripts/lib/test-registration.sh
# (fortkit-i71p.7, Regent sitting 2026-12-04).
# Usage: scripts/test-registration-harness.sh [test-registration.sh]
#        TESTREG_SH and TESTREG_NODE_MODULES override the subject and the
#        node_modules directory the fixtures borrow (the fort's own).
#
# Each case builds a small git repository with a vitest config and two real
# test files on main, makes one change on a branch, and runs the SHIPPED check
# against it. Real git and real vitest; nothing is stubbed. The fixtures borrow
# the fort's node_modules by symlink, so this needs `npm ci` to have run.
#
# CONTROLS. Vacuity: a branch that changes no test file passes, a branch that
# edits a test file and keeps a test passes, and a FAILING test still counts as
# run, so a check that refuses everything cannot pass. Red arms, generated
# here from the subject: (a) one that counts skipped tests as run, (b) one
# that ignores removed files, (c) one that treats a missing vitest as nothing
# to check. Each must get a named case wrong.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
subject="${1:-${TESTREG_SH:-$here/../fort/scripts/lib/test-registration.sh}}"
[ -f "$subject" ] || { echo "HARNESS REFUSES: subject missing: $subject" >&2; exit 3; }
subject="$(readlink -f "$subject")"
nm="${TESTREG_NODE_MODULES:-$(dirname "$subject")/../../../node_modules}"
[ -x "$nm/.bin/vitest" ] || { echo "HARNESS REFUSES: no vitest under $nm (run npm ci, or set TESTREG_NODE_MODULES)" >&2; exit 3; }
nm="$(readlink -f "$nm")"
work="$(mktemp -d)" || exit 3
trap 'rm -rf "$work"' EXIT
pass=0; fail=0
ok() { pass=$((pass + 1)); echo "PASS $1"; }
no() { fail=$((fail + 1)); echo "FAIL $1: $2"; }
g() { git -C "$repo" -c user.name=harness -c user.email=harness@invalid "$@"; }

REAL='import { expect, it } from "vitest";
it("adds", () => { expect(1 + 1).toBe(2); });
'
mkrepo() {  # -> sets repo; main holds two real test files and one source file
  repo="$(mktemp -d "$work/repo.XXXXXX")"
  git -C "$repo" init -q -b main
  mkdir -p "$repo/test" "$repo/src"
  printf '{"name":"fixture","private":true,"type":"module"}\n' > "$repo/package.json"
  printf 'import { defineConfig } from "vitest/config";\nexport default defineConfig({ test: { include: ["test/**/*.test.ts"] } });\n' > "$repo/vitest.config.ts"
  printf 'node_modules\n' > "$repo/.gitignore"
  printf '%s' "$REAL" > "$repo/test/a.test.ts"
  printf '%s' "$REAL" > "$repo/test/b.test.ts"
  printf 'export const x = 1;\n' > "$repo/src/x.ts"
  ln -s "$nm" "$repo/node_modules"
  g add -A >/dev/null 2>&1; g commit -qm base
  g checkout -q -b bead/case
}
run() {  # $1 subject -> sets rc, out (stdout), err (stderr)
  out="$(bash "$1" "$repo" main 2>"$work/err")"; rc=$?
  err="$(cat "$work/err")"
}
expect() {  # $1 name, $2 wanted rc, $3 a fixed string stderr or stdout must hold (may be empty)
  if [ "$rc" = "$2" ] && { [ -z "$3" ] || grep -qF -- "$3" <<< "$out
$err"; }; then ok "$1"
  else no "$1" "rc=$rc want $2; wanted text '$3'; out=[$(tr '\n' '|' <<< "$out")] err=[$(tr '\n' '|' <<< "$err" | cut -c1-300)]"; fi
}

# 1-3: vacuity
mkrepo; printf 'export const x = 2;\n' > "$repo/src/x.ts"; g commit -qam src
run "$subject"; expect "1: a branch that changes no test file passes" 0 "no test file added, changed or removed"
mkrepo; printf '%sit("more", () => { expect(2).toBe(2); });\n' "$REAL" > "$repo/test/a.test.ts"; g commit -qam edit
run "$subject"; expect "2: an edited test file that still runs tests passes, and its count is printed" 0 "2 test/a.test.ts"
mkrepo; printf 'import { expect, it } from "vitest";\nit("fails", () => { expect(1).toBe(2); });\n' > "$repo/test/a.test.ts"; g commit -qam failing
run "$subject"; expect "3: a FAILING test still counts as run (passing is the test step's question)" 0 "1 test/a.test.ts"

# 4-6: a file that runs nothing
mkrepo; printf 'import { expect, it } from "vitest";\nit.skip("adds", () => { expect(1).toBe(1); });\n' > "$repo/test/a.test.ts"; g commit -qam skip
run "$subject"; expect "4: a file whose every test is skipped is red and named" 1 "test file test/a.test.ts runs 0 tests"
mkrepo; printf 'import { it } from "vitest";\nit.todo("later");\n' > "$repo/test/a.test.ts"; g commit -qam todo
run "$subject"; expect "5: a file that holds only a todo is red" 1 "test file test/a.test.ts runs 0 tests"
mkrepo; printf 'import { describe } from "vitest";\nvoid describe;\n' > "$repo/test/a.test.ts"; g commit -qam emptied
run "$subject"; expect "6: a file cut down to its imports is red" 1 "test file test/a.test.ts runs 0 tests"

# 7-10: a file that is gone
mkrepo; g rm -q test/b.test.ts; g commit -qm removed
run "$subject"; expect "7: a committed deletion of a test file is red and named" 1 "test file test/b.test.ts was removed"
mkrepo; rm "$repo/test/b.test.ts"
run "$subject"; expect "8: an uncommitted deletion is red too" 1 "test file test/b.test.ts was removed"
mkrepo; g mv test/b.test.ts test/b.test.ts.bak; g commit -qm renamed
run "$subject"; expect "9: a rename out of the test-file pattern is a removal" 1 "test file test/b.test.ts was removed"
mkrepo; mkdir "$repo/other"; g mv test/b.test.ts other/b.test.ts; g commit -qm moved
run "$subject"
if [ "$rc" = 1 ] && grep -qF "test file test/b.test.ts was removed" <<< "$err" && grep -qF "test file other/b.test.ts runs 0 tests" <<< "$err"; then
  ok "10: a move to a path the vitest config does not include is red twice: removed there, runs nothing here"
else no "10: a move to a path the vitest config does not include is red twice" "rc=$rc err=[$(tr '\n' '|' <<< "$err" | cut -c1-300)]"; fi

# 11-13: untracked files, and a path with a space
mkrepo; printf '%s' "$REAL" > "$repo/test/new.test.ts"
run "$subject"; expect "11: a new, untracked test file that runs a test passes" 0 "1 test/new.test.ts"
mkrepo; printf 'import { it } from "vitest";\nit.skip("x", () => {});\n' > "$repo/test/new.test.ts"
run "$subject"; expect "12: a new, untracked test file that skips everything is red" 1 "test file test/new.test.ts runs 0 tests"
mkrepo; printf '%s' "$REAL" > "$repo/test/with space.test.ts"; g add -A >/dev/null 2>&1; g commit -qm space
run "$subject"; expect "13: a test file whose name holds a space is counted" 0 "1 test/with space.test.ts"

# 14-16: cannot evaluate, and the base branch
mkrepo; printf '%s' "$REAL" > "$repo/test/a.test.ts"; printf '\n' >> "$repo/test/a.test.ts"; g commit -qam touch
out="$(bash "$subject" "$repo" no-such-ref 2>"$work/err")"; rc=$?; err="$(cat "$work/err")"
expect "14: no merge-base with the base ref fails closed (70)" 70 "no merge-base"
rm "$repo/node_modules"
run "$subject"; expect "15: a changed test file and no vitest fails closed (70)" 70 "no "
mkrepo; g checkout -q main
run "$subject"; expect "16: on the base branch with nothing uncommitted there is nothing to check" 0 "no test file added, changed or removed"

# RED ARMS
gen() {  # $1 name, $2 sed program -> prints the variant path; fails when the program changed nothing
  sed "$2" "$subject" > "$work/$1.sh"
  if cmp -s "$subject" "$work/$1.sh"; then return 1; fi
  printf '%s' "$work/$1.sh"
}
if v="$(gen red-a 's/\.filter((a) => a\.status === "passed" || a\.status === "failed")//')"; then
  mkrepo; printf 'import { expect, it } from "vitest";\nit.skip("adds", () => { expect(1).toBe(1); });\n' > "$repo/test/a.test.ts"; g commit -qam skip
  run "$v"
  if [ "$rc" = 0 ]; then ok "red a: a check that counts skipped tests as run passes case 4's fixture (so case 4 holds the filter)"
  else no "red a: a check that counts skipped tests as run passes case 4's fixture" "rc=$rc"; fi
else no "red a" "the variant could not be generated"; fi
if v="$(gen red-b 's/removed+=("\$path")/:/')"; then
  mkrepo; g rm -q test/b.test.ts; g commit -qm removed
  run "$v"
  if [ "$rc" = 0 ]; then ok "red b: a check that ignores removed files passes case 7's fixture (so case 7 holds the removal rule)"
  else no "red b: a check that ignores removed files passes case 7's fixture" "rc=$rc"; fi
else no "red b" "the variant could not be generated"; fi
if v="$(gen red-c '/no \$vitest to count them with/{n;s/exit 70/exit 0/}')"; then
  mkrepo; printf '%s\n' "$REAL" > "$repo/test/a.test.ts"; g commit -qam touch; rm "$repo/node_modules"
  run "$v"
  if [ "$rc" = 0 ]; then ok "red c: a check that passes when vitest is missing passes case 15's fixture (so case 15 holds the fail-closed rule)"
  else no "red c: a check that passes when vitest is missing passes case 15's fixture" "rc=$rc"; fi
else no "red c" "the variant could not be generated"; fi

echo "RESULT $pass pass / $fail fail"
[ "$fail" -eq 0 ]
