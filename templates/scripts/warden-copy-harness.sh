#!/bin/bash
# shellcheck disable=SC2016  # the sed and grep patterns here match literal $ text in the launcher
# warden-copy-harness.sh: the Warden's scratch copy is the reviewed commit's tree
# (fortkit-i71p.6, Regent sitting 2026-12-04).
# Usage: scripts/warden-copy-harness.sh [warden.sh]     (WARDEN_SH overrides)
#
# It cuts two blocks out of the SHIPPED launcher by anchor, the one that
# resolves the range's tip and the one that makes the copy, and runs them
# against a small git repository whose working tree DIFFERS from its commits:
# an uncommitted edit, an untracked file, and a HEAD that is newer than the
# range's tip. Real git and tar. No mask, no session, no lock; the emitter is a
# stub that logs. Safe inside a seat mask.
#
# CONTROLS. Vacuity: the copy holds every tracked file of the tip, so a block
# that copies nothing cannot pass. Red arm, generated here: the same blocks
# with the copy line replaced by the rsync of the working tree this change
# retired; it must get the three working-tree cases wrong.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
warden="${1:-${WARDEN_SH:-$here/../fort/scripts/warden.sh}}"
[ -f "$warden" ] || { echo "HARNESS REFUSES: launcher missing: $warden" >&2; exit 3; }
work="$(mktemp -d)" || exit 3
trap 'rm -rf "$work"' EXIT
pass=0; fail=0
ok() { pass=$((pass + 1)); echo "PASS $1"; }
no() { fail=$((fail + 1)); echo "FAIL $1: $2"; }

resolve_of() { grep -m1 '^review_tip="\$(git -C "\$src" rev-parse' "$1"; sed -n '/^warden_review_tip_check() {/,/^}/p' "$1"; }
copy_of() { sed -n '/^  copy_rc=0$/,/^  fi$/p' "$1"; }
[ "$(resolve_of "$warden" | grep -c '^review_tip=\|^warden_review_tip_check() {')" = 2 ] || { echo "HARNESS REFUSES: $warden lacks the review_tip line or the warden_review_tip_check function" >&2; exit 3; }
[ -n "$(copy_of "$warden")" ] || { echo "HARNESS REFUSES: no copy block in $warden (anchor: '  copy_rc=0' down to the next '  fi')" >&2; exit 3; }
grep -q 'archive' <<< "$(copy_of "$warden")" || { echo "HARNESS REFUSES: the copy block of $warden does not mention archive; the anchors caught something else" >&2; exit 3; }

g() { git -C "$repo" -c user.name=harness -c user.email=harness@invalid "$@"; }
mkrepo() {  # sets repo, tip (the first branch commit), head (a later one)
  repo="$(mktemp -d "$work/repo.XXXXXX")"
  git -C "$repo" init -q -b main
  mkdir -p "$repo/src" "$repo/.beads" "$repo/test/fixtures/f/.beads" "$repo/scripts"
  printf 'base\n' > "$repo/src/a.txt"
  printf 'tracker\n' > "$repo/.beads/issues.jsonl"
  printf 'fixture\n' > "$repo/test/fixtures/f/.beads/issues.jsonl"
  printf '#!/bin/bash\necho hi\n' > "$repo/scripts/run.sh"; chmod +x "$repo/scripts/run.sh"
  g add -A >/dev/null 2>&1; g commit -qm base
  g checkout -q -b bead/x
  printf 'tip\n' > "$repo/src/a.txt"; printf 'new at tip\n' > "$repo/src/b.txt"
  g add -A >/dev/null 2>&1; g commit -qm tip; tip="$(g rev-parse HEAD)"
  printf 'later\n' > "$repo/src/a.txt"; g commit -qam later; head="$(g rev-parse HEAD)"
  printf 'uncommitted edit\n' > "$repo/src/b.txt"
  printf 'never committed\n' > "$repo/src/untracked.txt"
}
# Run the launcher's two blocks. $1 launcher, $2 range, $3 brief(0/1). Sets rc; fills $scratch; stderr in $work/err; emits in $work/emits.
run_blocks() {
  local subject="$1" range="$2" brief="$3"
  scratch="$(mktemp -d "$work/scratch.XXXXXX")"; : > "$work/emits"
  { echo 'set -euo pipefail'
    printf '%s\n' 'emit() { echo "$*" >> "$EMITS"; }; emit="emit"'
    resolve_of "$subject"
    echo 'echo "TIP=$review_tip"'
    echo 'if [ "${WARDEN_BRIEF_ONLY:-0}" != "1" ]; then'
    echo '  warden_review_tip_check || exit $?'
    copy_of "$subject"
    echo 'fi'
  } > "$work/run.sh"
  out="$(src="$repo" range="$range" scratch="$scratch" bead=fixture-1 EMITS="$work/emits" WARDEN_BRIEF_ONLY="$brief" bash "$work/run.sh" 2>"$work/err")"; rc=$?
}
listing() { ( cd "$1" && find . \( -type f -o -type l \) | sed 's|^\./||' | sort ); }

# 1. vacuity and exactness: the copy is the tip's tracked files, less the top-level .beads
mkrepo; run_blocks "$warden" "main...$tip" 0
want="$(g ls-tree -r --name-only "$tip" | grep -v '^\.beads/' | sort)"
if [ "$rc" = 0 ] && [ "$(listing "$scratch")" = "$want" ] && [ -n "$want" ]; then ok "1: the copy holds exactly the tip's tracked files, less the top-level .beads ($(wc -l <<< "$want") files)"
else no "1: the copy holds exactly the tip's tracked files, less the top-level .beads" "rc=$rc got=[$(listing "$scratch" | tr '\n' ' ')] err=$(head -2 "$work/err")"; fi
# 2-4: the working tree does not leak in
if [ "$(cat "$scratch/src/b.txt" 2>/dev/null)" = "new at tip" ]; then ok "2: an uncommitted edit in the source tree is not in the copy (the committed content is)"
else no "2: an uncommitted edit in the source tree is not in the copy" "src/b.txt reads '$(cat "$scratch/src/b.txt" 2>/dev/null)'"; fi
if [ ! -e "$scratch/src/untracked.txt" ]; then ok "3: an untracked file in the source tree is not in the copy"
else no "3: an untracked file in the source tree is not in the copy" "src/untracked.txt is there"; fi
if [ "$(cat "$scratch/src/a.txt" 2>/dev/null)" = "tip" ]; then ok "4: a tip older than the checkout's HEAD is copied as it was at the tip"
else no "4: a tip older than the checkout's HEAD is copied as it was at the tip" "src/a.txt reads '$(cat "$scratch/src/a.txt" 2>/dev/null)'"; fi
# 5-6: what must survive
if [ -f "$scratch/test/fixtures/f/.beads/issues.jsonl" ] && [ ! -e "$scratch/.beads" ]; then ok "5: a nested fixture .beads arrives; the root's own does not"
else no "5: a nested fixture .beads arrives; the root's own does not" "nested=$([ -f "$scratch/test/fixtures/f/.beads/issues.jsonl" ] && echo yes || echo no) root=$([ -e "$scratch/.beads" ] && echo present || echo absent)"; fi
if [ -x "$scratch/scripts/run.sh" ]; then ok "6: the executable bit survives the copy"
else no "6: the executable bit survives the copy" "scripts/run.sh is not executable"; fi
# 7. two-dot range, tip named by branch
mkrepo; run_blocks "$warden" "main..bead/x" 0
if [ "$rc" = 0 ] && grep -qx "TIP=$head" <<< "$out" && [ "$(cat "$scratch/src/a.txt")" = "later" ]; then ok "7: a two-dot range naming a branch resolves to that branch's commit"
else no "7: a two-dot range naming a branch resolves to that branch's commit" "rc=$rc out=$out"; fi
# 8-9: a range with no commit at its tip
mkrepo; run_blocks "$warden" "main..no-such-ref" 0
if [ "$rc" = 64 ] && grep -q 'does not resolve to a commit' "$work/err" && [ -z "$(ls -A "$scratch")" ]; then ok "8: a range whose tip is no commit refuses (64) and copies nothing"
else no "8: a range whose tip is no commit refuses (64) and copies nothing" "rc=$rc err=$(head -1 "$work/err")"; fi
run_blocks "$warden" "main..no-such-ref" 1
if [ "$rc" = 0 ] && [ -z "$(ls -A "$scratch")" ]; then ok "9: a brief-only launch does not refuse on it and copies nothing"
else no "9: a brief-only launch does not refuse on it and copies nothing" "rc=$rc err=$(head -1 "$work/err")"; fi
# 10-11: attributes that would alter the archive
mkrepo; printf 'src/b.txt export-ignore\n' > "$repo/.gitattributes"; g add .gitattributes; g commit -qm attrs
run_blocks "$warden" "main..bead/x" 0
if [ "$rc" = 64 ] && grep -q 'export-ignore or export-subst' "$work/err" && [ -z "$(ls -A "$scratch")" ]; then ok "10: a committed export-ignore refuses (64): the copy would not be the commit"
else no "10: a committed export-ignore refuses (64)" "rc=$rc err=$(head -1 "$work/err")"; fi
mkrepo; mkdir -p "$repo/.git/info"; printf 'src/b.txt export-ignore\n' > "$repo/.git/info/attributes"
run_blocks "$warden" "main..bead/x" 0
if [ "$rc" = 64 ] && grep -q 'info/attributes' "$work/err"; then ok "11: the repository's own info/attributes refuses the same way"
else no "11: the repository's own info/attributes refuses the same way" "rc=$rc err=$(head -1 "$work/err")"; fi
# 12. a copy that cannot be made is refused, with an incident
mkrepo; run_blocks "$warden" "main..bead/x" 0   # a good run first, to have a scratch path
rm -rf "$scratch"; s2="$work/not-a-dir"; : > "$s2"
{ echo 'set -euo pipefail'; printf '%s\n' 'emit() { echo "$*" >> "$EMITS"; }; emit="emit"'; resolve_of "$warden"; copy_of "$warden"; } > "$work/run.sh"
: > "$work/emits"
src="$repo" range="main..bead/x" scratch="$s2" bead=fixture-1 EMITS="$work/emits" WARDEN_BRIEF_ONLY=0 bash "$work/run.sh" >/dev/null 2>"$work/err"; rc=$?
if [ "$rc" = 70 ] && grep -q '^incident ' "$work/emits"; then ok "12: a copy that cannot be made refuses (70) and emits an incident"
else no "12: a copy that cannot be made refuses (70) and emits an incident" "rc=$rc emits=$(cat "$work/emits") err=$(head -1 "$work/err")"; fi

# 13. where the launcher runs the check: inside the launch guard, above the lock, and the copy below the lock
call_line="$(grep -n '^  warden_review_tip_check || exit \$?' "$warden" | head -1 | cut -d: -f1)"
lock_line="$(grep -n '^  exec 9>"\$lock"' "$warden" | head -1 | cut -d: -f1)"
copy_line="$(grep -n '^  git -C "\$src" archive ' "$warden" | head -1 | cut -d: -f1)"
guard_line="$(grep -n '^if \[ "\${WARDEN_BRIEF_ONLY:-0}" != "1" \]; then' "$warden" | head -1 | cut -d: -f1)"
if [ -n "$call_line" ] && [ -n "$lock_line" ] && [ -n "$copy_line" ] && [ -n "$guard_line" ] \
   && [ "$guard_line" -lt "$call_line" ] && [ "$call_line" -lt "$lock_line" ] && [ "$lock_line" -lt "$copy_line" ]; then
  ok "13: the launcher checks the tip inside its launch guard (line $guard_line), above the lock ($call_line < $lock_line), and copies below it ($copy_line)"
else no "13: the launcher checks the tip inside its launch guard, above the lock, and copies below it" "guard=${guard_line:-absent} call=${call_line:-absent} lock=${lock_line:-absent} copy=${copy_line:-absent}"; fi

# RED ARM: the retired copy (rsync of the working tree) gets cases 2, 3 and 4 wrong.
sed 's|^  git -C "\$src" archive .*$|  rsync -a --exclude .git --exclude /.beads "$src/" "$scratch/" \|\| copy_rc=$?|' "$warden" > "$work/red.sh"
if cmp -s "$warden" "$work/red.sh"; then no "red: the retired working-tree copy fails cases 2, 3 and 4" "the variant could not be generated"
else
  mkrepo; run_blocks "$work/red.sh" "main...$tip" 0
  wrong=0
  [ "$(cat "$scratch/src/b.txt" 2>/dev/null)" = "new at tip" ] || wrong=$((wrong + 1))
  [ ! -e "$scratch/src/untracked.txt" ] || wrong=$((wrong + 1))
  [ "$(cat "$scratch/src/a.txt" 2>/dev/null)" = "tip" ] || wrong=$((wrong + 1))
  if [ "$rc" = 0 ] && [ "$wrong" = 3 ]; then ok "red: the retired working-tree copy fails cases 2, 3 and 4 (so those cases hold the change)"
  else no "red: the retired working-tree copy fails cases 2, 3 and 4" "rc=$rc wrong=$wrong of 3"; fi
fi

echo "RESULT $pass pass / $fail fail"
[ "$fail" -eq 0 ]
