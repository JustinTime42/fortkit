#!/bin/bash
# THE FORGE WALL-CLOCK CAP (fortkit-i71p.1, 2026-11-27; this harness and the
# three functions it runs were brought from Scionhall, scionhall-7cl.120, and
# adapted: this fort has one session launch line, and its Forge is {{FORGE_ID}}).
# Runs the SHIPPED forge_wall_cap_s(), forge_wall_run() and forge_wall_killed(),
# extracted from the real launcher, and asserts in source that the session
# launch goes through the cap and that a cap kill is recorded. FORGE_SH
# overrides the launcher under test, so the file before the cap can be scored:
# its source cases FAIL first, then the harness REFUSES (exit 3) on the missing
# functions, because a function that is not there cannot be measured.
#
# The live case kills a TERM-ignoring child and grandchild at a 2 s cap and
# counts survivors from /proc by a tag unique to this run. Its positive control
# counts the same tag while they are alive: a counter that reads 0 either way
# would make "no survivors" mean nothing. It runs under bwrap WITH a pid
# namespace, as the lib builds the Forge's mask, and a second arm runs the same
# thing WITHOUT one and must find survivors: that arm is why the namespace is
# there (measured 2026-11-27: two of three outlived the kill). Nested bwrap
# with a pid namespace does start inside this fort's seat masks (the Warden
# ran it in hers), so the bwrap path runs there too. On a host where bwrap
# cannot start at all, the live case runs a plain child with no grandchild and
# says so: without a namespace a grandchild is exactly what survives.
# Every tagged process this harness starts is killed when it exits.
#
# Usage: bash scripts/forge-wallclock-harness.sh   (FORGE_SH=<path> optional)
# The source cases grep for literal shell text, $ signs included, on purpose.
# shellcheck disable=SC2016
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
launcher="${FORGE_SH:-$here/../fort/scripts/forge.sh}"
pass=0; fail=0
ok()  { echo "  PASS  $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL  $1${2:+ -- $2}"; fail=$((fail + 1)); }
[ -f "$launcher" ] || { echo "HARNESS REFUSES: no launcher at $launcher"; exit 3; }
work="$(mktemp -d)"
reap_tagged() {  # kill every process whose argv0 carries one of THIS run's three tags
  # The whole tag, letter included, and the dash after it: a bare pid prefix
  # (fwh123) would also match another run whose pid is 1234 (the Warden,
  # finding 2 on 521676d).
  python3 - "fwh$$x-" "fwh$$n-" "fwh$$k-" <<'PY'
import os, signal, sys
tag = tuple(sys.argv[1:])
for p in os.listdir('/proc'):
    if not p.isdigit():
        continue
    try:
        a = open('/proc/%s/cmdline' % p, 'rb').read().split(b'\0')[0].decode()
    except Exception:
        continue
    if a.startswith(tag):
        try:
            os.kill(int(p), signal.SIGKILL)
        except Exception:
            pass
PY
}
trap 'reap_tagged; rm -rf "$work"' EXIT
echo "FORGE WALL-CLOCK CAP (fortkit-i71p.1) -- subject: $launcher"

# --- source: the launch lines, the incident, the session.end field ----------
n_capped="$(grep -c 'forge_wall_run "\$wall_cap_s" 60 bwrap "\${mask\[@\]}" --' "$launcher")"
n_bare="$(grep -cE '\(cd "\$wt" && bwrap "\$\{mask\[@\]\}" --' "$launcher")"
if [ "$n_capped" = 1 ] && [ "$n_bare" = 0 ]; then ok "the session launch runs under the cap"
else bad "the session launch runs under the cap" "capped=$n_capped bare=$n_bare (want 1 and 0)"; fi
if grep -q 'incident "Forge session on \$bead was KILLED at the wall-clock cap' "$launcher" \
   && grep -q 'wall_killed\\":true' "$launcher"; then ok "a cap kill emits an incident naming the bead, elapsed time and cap"
else bad "a cap kill emits an incident naming the bead, elapsed time and cap"; fi
if grep 'session.end "the Forge.s smoke-test on \$bead ended INCOMPLETE' "$launcher" | grep -q 'wall_killed'; then ok "the smoke's INCOMPLETE session.end carries wall_killed"
else bad "the smoke's INCOMPLETE session.end carries wall_killed"; fi
if grep -q 'session.end "the Forge.s session on \$bead ended (exit \$rc)" -a {{FORGE_ID}} -s forge' "$launcher" \
   && grep 'session.end "the Forge.s session on \$bead ended (exit \$rc)"' "$launcher" | grep -q 'wall_killed'; then ok "session.end carries wall_killed"
else bad "session.end carries wall_killed"; fi
lib="$(dirname "$launcher")/lib/seat-sandbox.sh"
if [ -f "$lib" ] && grep -q '^  \[ "\$seat" = codex \] && mask+=(--unshare-pid --proc /proc)$' "$lib"; then ok "the lib gives the Forge's mask its own pid namespace (without it a cap kill leaves survivors)"
else bad "the lib gives the Forge's mask its own pid namespace" "no --unshare-pid line for the codex seat in $lib"; fi

# The call site (the Warden, finding 3): the launcher must READ the cap from
# fleet.conf through the function. A launcher that set wall_cap_s to a constant
# passed every other case here.
if grep -q '^wall_cap_s="\$(forge_wall_cap_s "\$root/fort/scripts/fleet.conf")"$' "$launcher"; then ok "the launcher reads the cap from fleet.conf through forge_wall_cap_s"
else bad "the launcher reads the cap from fleet.conf through forge_wall_cap_s" "no such assignment at column one"; fi

# --- extraction ---------------------------------------------------------------
fns="$work/fns.sh"
awk '/^forge_wall_(cap_s|run|killed)\(\)[[:space:]]*\{/{f=1} f{print} f && /^\}$/{f=0}' "$launcher" > "$fns"
for s in forge_wall_cap_s forge_wall_run forge_wall_killed; do
  grep -qE "^$s\(\)" "$fns" || { echo "HARNESS REFUSES: $s() is not in $launcher (score so far: $pass pass / $fail fail)"; echo "RESULT $launcher : $pass pass / $((fail + 1)) fail"; exit 3; }
done
bash -n "$fns" || { echo "HARNESS REFUSES: the extracted functions do not parse"; exit 3; }
# shellcheck source=/dev/null
. "$fns"

# --- the cap value ------------------------------------------------------------
cap_case() {  # $1 name, $2 conf content or "-" for no file, $3 want seconds, $4 want a warning (0/1)
  local conf="$work/conf-$1" got warned=0
  [ "$2" = - ] || printf '%s\n' "$2" > "$conf"
  got="$(forge_wall_cap_s "$conf" 2>"$work/err-$1")"
  grep -q 'WARNING FLEET_FORGE_WALL_MIN' "$work/err-$1" && warned=1
  if [ "$got" = "$3" ] && [ "$warned" = "$4" ]; then ok "cap: $1 -> $got s"
  else bad "cap: $1" "got '$got' warned=$warned (want $3, warned=$4)"; fi
}
cap_case default-when-conf-absent - 3600 0
cap_case default-when-unset 'FLEET_POLL=30' 3600 0
cap_case configured-45 'FLEET_FORGE_WALL_MIN=45' 2700 0
cap_case garbage-is-not-no-cap 'FLEET_FORGE_WALL_MIN=abc' 3600 1
cap_case zero-is-not-no-cap 'FLEET_FORGE_WALL_MIN=0' 3600 1
cap_case conf-that-fails-warns 'FLEET_FORGE_WALL_MIN=45; false' 3600 1
# Leading zeros (the Warden, finding 1): base ten, never octal, never empty.
cap_case leading-zero-08-is-eight 'FLEET_FORGE_WALL_MIN=08' 480 0
cap_case leading-zero-010-is-ten 'FLEET_FORGE_WALL_MIN=010' 600 0
cap_case double-zero-is-not-no-cap 'FLEET_FORGE_WALL_MIN=00' 3600 1
# A value too long for 64-bit arithmetic (the Warden, finding 1 on 521676d):
# 19 digits wrapped to zero, which removed the cap.
cap_case nineteen-digits-is-not-no-cap 'FLEET_FORGE_WALL_MIN=9223372036854775808' 3600 1
cap_case seven-digits-is-refused 'FLEET_FORGE_WALL_MIN=1000000' 3600 1
cap_case six-digits-is-taken 'FLEET_FORGE_WALL_MIN=000090' 5400 0

# --- the predicate ------------------------------------------------------------
pred() {  # $1 rc $2 elapsed $3 cap $4 want (killed|not)
  local got=not; forge_wall_killed "$1" "$2" "$3" && got=killed
  if [ "$got" = "$4" ]; then ok "killed? rc=$1 elapsed=$2 cap=$3 -> $got"
  else bad "killed? rc=$1 elapsed=$2 cap=$3" "got $got, want $4"; fi
}
pred 124 3600 3600 killed
pred 137 3661 3600 killed
pred 124 30 3600 not      # the session's own 124 before the cap is not a cap kill
pred 0 9999 3600 not
pred 1 9999 3600 not

# --- the live kill ------------------------------------------------------------
count_tag() {  # $1 tag -> number of live processes whose argv0 starts with it
  python3 - "$1" <<'PY'
import os, sys
tag = sys.argv[1]; n = 0
for p in os.listdir('/proc'):
    if not p.isdigit():
        continue
    try:
        a = open('/proc/%s/cmdline' % p, 'rb').read().split(b'\0')[0].decode()
    except Exception:
        continue
    if a.startswith(tag):
        n += 1
print(n)
PY
}
tag="fwh$$x"
inner="trap '' TERM; (trap '' TERM; exec -a ${tag}-gc sleep 300) & exec -a ${tag}-c sleep 300"
if bwrap --bind / / --dev /dev --die-with-parent --unshare-pid --proc /proc -- true 2>/dev/null; then
  how="bwrap with a pid namespace, as the Forge's mask"
  cmd=(bwrap --bind / / --dev /dev --die-with-parent --unshare-pid --proc /proc -- bash -c "$inner")
else
  # No grandchild here: --foreground makes timeout signal its direct child
  # only, so without a namespace a grandchild outlives the kill (that is the
  # control arm's whole point) and this arm could never pass with one.
  how="NO bwrap on this host: a plain TERM-ignoring child, the KILL path"
  cmd=(bash -c "trap '' TERM; exec -a ${tag}-c sleep 300")
fi
s=$(date +%s)
# Under an outer bound that sends KILL (the Warden, finding 3): a launcher whose
# forge_wall_run does not cap would otherwise hold this case for the child's
# whole 300 s before failing.
timeout -s KILL 30 bash -c ". '$fns'; forge_wall_run 2 2 \"\$@\"" _ "${cmd[@]}" & runner=$!
sleep 1
alive="$(count_tag "$tag")"
wait "$runner"; rc=$?
el=$(( $(date +%s) - s ))
sleep 1
left="$(count_tag "$tag")"
if [ "$alive" -ge 1 ]; then ok "live: the survivor counter sees the session while it runs ($alive alive; positive control)"
else bad "live: the survivor counter sees the session while it runs" "counted $alive: a 0 afterwards would mean nothing"; fi
if forge_wall_killed "$rc" "$el" 2 && [ "$el" -le 8 ] && [ "$left" = 0 ]; then ok "live ($how): killed at the cap, exit $rc after ${el}s, 0 survivors"
else bad "live ($how): killed at the cap" "exit $rc after ${el}s, $left survivors"; fi
# WHY THE NAMESPACE: the same kill on a bwrap WITHOUT one must leave something
# behind. If this arm ever reads 0, bwrap or the kernel changed and the lib's
# comment is stale; it is a control of the case above, not of the launcher.
if [ "${how#bwrap}" != "$how" ]; then
  tag3="fwh$$n"
  inner3="trap '' TERM; (trap '' TERM; exec -a ${tag3}-gc sleep 300) & exec -a ${tag3}-c sleep 300"
  # bounded like the case above, so a launcher that does not cap fails in seconds
  timeout -s KILL 30 bash -c ". '$fns'; forge_wall_run 2 2 \"\$@\"" _ bwrap --bind / / --dev /dev --die-with-parent -- bash -c "$inner3" >/dev/null 2>&1
  sleep 1; left3="$(count_tag "$tag3")"
  if [ "$left3" -ge 1 ]; then ok "control: WITHOUT a pid namespace the same kill leaves $left3 survivor(s), which is what the namespace prevents"
  else bad "control: without a pid namespace the same kill leaves survivors" "found 0: the namespace case above no longer discriminates"; fi
  python3 - "$tag3" <<'PY'
import os, signal, sys
tag = sys.argv[1]
for p in os.listdir('/proc'):
    if not p.isdigit():
        continue
    try:
        a = open('/proc/%s/cmdline' % p, 'rb').read().split(b'\0')[0].decode()
    except Exception:
        continue
    if a.startswith(tag):
        try: os.kill(int(p), signal.SIGKILL)
        except Exception: pass
PY
fi
# THE KILL PATH, everywhere (Scionhall's Warden, 3.2): a plain child that ignores TERM
# must be KILLed after the grace (137). Without --kill-after timeout would wait
# forever, so the case runs under an outer bound that sends KILL (a TERM would be
# passed on to the very child that ignores it, and the harness would hang).
tag2="fwh$$k"
s=$(date +%s)
timeout -s KILL 20 bash -c ". '$fns'; forge_wall_run 2 2 bash -c \"trap '' TERM; exec -a ${tag2}-c sleep 300\""; rc=$?
el=$(( $(date +%s) - s )); sleep 1; left="$(count_tag "$tag2")"
if [ "$rc" = 137 ] && [ "$el" -le 8 ] && [ "$left" = 0 ]; then ok "live (no namespace, the KILL path): a TERM-ignoring child is KILLed after the grace, exit 137 after ${el}s, 0 survivors"
else bad "live (no namespace, the KILL path): a TERM-ignoring child is KILLed after the grace" "exit $rc after ${el}s, $left survivors (a hang to the outer KILL bound reads 137 at ~20s, so the elapsed check is what fails it)"; fi
forge_wall_run 10 2 bash -c 'exit 7'; rc=$?
if [ "$rc" = 7 ] && ! forge_wall_killed "$rc" 0 10; then ok "live: a session that ends inside the cap keeps its own exit (7) and is not a cap kill"
else bad "live: a session that ends inside the cap keeps its own exit" "exit $rc"; fi

echo "RESULT $launcher : $pass pass / $fail fail"
[ "$fail" = 0 ]
