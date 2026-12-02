#!/bin/bash
# Harness for fort/scripts/emit.sh (fortkit-i71p.2, 2026-12-02; brought from
# Scionhall, scionhall-7cl.60 item 6): an event lands in the stream of the fort
# the emitter BELONGS to, whatever directory the caller stands in.
#
# WHY. Until this bead the emitter resolved its stream from the caller's working
# directory. That is this civilization's oldest recorded incident (fortkit-nvk,
# 2026-08-04: the Regent's launcher announced every edict into the wrong fort
# for two days) and it recurred on 2026-08-13 and 2026-10-02: a launcher run
# from another fort's tree wrote a citizen's events into that fort's record.
#
# THE FIXTURE CANNOT REACH A LIVE STREAM. The emitter's last-resort fallback
# names a real fort's .git. Each fixture copy has that one line repointed into
# a sink inside the fixture, and the harness refuses unless exactly one such
# line was rewritten (Scionhall's first draft of this harness wrote a probe
# event into its live stream). A write to the sink is counted as a failure.
# Usage: emit-harness.sh [path-to-emit.sh]   (default: the copy beside this harness's fort)
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
target="${1:-$here/../fort/scripts/emit.sh}"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
pass=0; fail=0
[ -f "$target" ] || { echo "HARNESS REFUSES: $target missing"; exit 3; }
mkrepo() {  # $1 dir: a git repo carrying the emitter under test
  mkdir -p "$1/fort/scripts" "$1/fort/events"
  # Repoint the fallback (see the header). The fallback is the one line that
  # ends `|| echo "<absolute path>/.git")`, whichever fort or template it is.
  local n; n="$(grep -cE '\|\| echo "[^"]*/\.git"\)' "$target")"
  [ "$n" = 1 ] || { echo "HARNESS REFUSES: expected one fallback path in $target, found $n"; exit 3; }
  mkdir -p "$work/sink/fort/events"
  sed -E "s#\|\| echo \"[^\"]*/\.git\"\)#|| echo \"$work/sink/.git\")#" "$target" > "$1/fort/scripts/emit.sh"
  grep -q "$work/sink/.git" "$1/fort/scripts/emit.sh" || { echo "HARNESS REFUSES: the fallback was not repointed"; exit 3; }
  chmod +x "$1/fort/scripts/emit.sh"
  ( cd "$1" && git init -q -b main && git config user.email h@h && git config user.name h \
    && git add fort && git commit -qm init ) >/dev/null 2>&1
}
mkrepo "$work/A"; mkrepo "$work/B"
git -C "$work/A" worktree add -q --detach "$work/A-wt" >/dev/null 2>&1
count() { cat "$1"/fort/events/*.jsonl 2>/dev/null | grep -c "\"detail\":\"$2\"" ; }
case_() {  # $1 name, $2 cwd, $3 emitter path, $4 tag, $5 repo that must hold it, $6 repo that must not, $7.. env assignments
  local c_name="$1" c_cwd="$2" c_emit="$3" c_tag="$4" c_in="$5" c_out="$6"; shift 6
  ( cd "$c_cwd" && env "$@" "$c_emit" probe.harness "$c_tag" -a harness-test >/dev/null 2>&1 )
  set -- "$c_name" "$c_cwd" "$c_emit" "$c_tag" "$c_in" "$c_out"
  local in out; in="$(count "$5" "$4")"; out="$(count "$6" "$4")"
  local sunk; sunk="$(count "$work/sink" "$4")"
  [ "$sunk" = 0 ] || out="$out (and $sunk in the fallback sink)"
  if [ "$in" = 1 ] && [ "$out" = 0 ]; then echo "  PASS  $1"; pass=$((pass+1))
  else echo "  FAIL  $1 -- in its own stream: $in, in the caller's: $out"; fail=$((fail+1)); fi
}
echo "EMIT STREAM RESOLUTION (fortkit-i71p.2)"
case_ "A's emitter called from inside B writes A's stream, not B's" "$work/B" "$work/A/fort/scripts/emit.sh" t1 "$work/A" "$work/B"
case_ "A's worktree copy called from inside B writes A's MAIN stream" "$work/B" "$work/A-wt/fort/scripts/emit.sh" t2 "$work/A" "$work/B"
case_ "A's emitter called from a non-repo directory writes A's stream" "$work" "$work/A/fort/scripts/emit.sh" t3 "$work/A" "$work/B"
case_ "A's emitter called from inside A writes A's stream (vacuity control)" "$work/A" "$work/A/fort/scripts/emit.sh" t4 "$work/A" "$work/B"
# Through a symlink that sits outside any repository (the Warden, finding 2 on
# 2b10f27): the one case readlink -f is there for. Without it the emitter asks
# git about the link's directory, finds no repository and takes the fallback.
mkdir -p "$work/links"; ln -s "$work/A/fort/scripts/emit.sh" "$work/links/emit.sh"
case_ "a symlink to A's emitter, outside any repository, called from inside B writes A's stream" "$work/B" "$work/links/emit.sh" t5 "$work/A" "$work/B"
# The caller's git variables (the Warden, finding 3): GIT_DIR naming B must not
# send A's line to B, and a relative one must not send it to the fallback.
case_ "GIT_DIR naming B's repository does not send A's line to B" "$work/A" "$work/A/fort/scripts/emit.sh" t6 "$work/A" "$work/B" "GIT_DIR=$work/B/.git"
case_ "a relative GIT_DIR does not send A's line to the fallback" "$work/A" "$work/A/fort/scripts/emit.sh" t7 "$work/A" "$work/B" "GIT_DIR=.git"
# GIT_COMMON_DIR on its own redirects too (the Warden, finding 1 on 935d742: an
# emitter that kept it passed every case above and wrote into B).
case_ "GIT_COMMON_DIR naming B's repository does not send A's line to B" "$work/A" "$work/A/fort/scripts/emit.sh" t8 "$work/A" "$work/B" "GIT_COMMON_DIR=$work/B/.git"
if [ -z "$(ls -A "$work/A-wt/fort/events" 2>/dev/null)" ]; then echo "  PASS  the worktree's own events dir stays empty"; pass=$((pass+1))
else echo "  FAIL  an event landed in the worktree's own events dir"; fail=$((fail+1)); fi
echo "RESULT $target : $pass pass / $fail fail"
[ "$fail" -eq 0 ]
