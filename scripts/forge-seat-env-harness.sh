#!/bin/bash
# shellcheck disable=SC2016  # the grep and sed patterns here match literal $ text in the launcher; expanding them would be the defect
# forge-seat-env-harness.sh: the Forge's identity reaches the shells Codex starts
# (fortkit-njh6, Regent sitting 2026-12-04).
# Usage: scripts/forge-seat-env-harness.sh [forge.sh]
#
# WHAT IT HOLDS. Codex passes its shells a short fixed list of names (the
# Overseer's config: shell_environment_policy inherit = "core"), so the mask's
# FORT_MASKED and BEADS_ACTOR stopped at Codex and a Forge's in-session bd
# writes were recorded as the git user's. forge.sh now hands both to Codex as
# per-launch settings, read from the mask. This harness runs the SHIPPED
# function against masks the SHIPPED lib builds, and reads the launch line.
#
# WHAT IT DOES NOT HOLD. That Codex honours the setting. That needs a model
# session: the Forge smoke's probe 22 (FORGE_SMOKE=1 fort/scripts/forge.sh),
# which fails when either name is unset in the session's own shell.
#
# No bwrap, no session, nothing written outside a temp dir; safe inside a mask.
#
# RED ARMS, generated here from the subject: (a) the launch line without the
# argument, (b) the function reading only one of the two names, (c) the call
# moved above the walled filter's last pass. Each must fail a named case.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
forge="${1:-${FORGE_SH:-$here/../fort/scripts/forge.sh}}"
lib="$(dirname "$forge")/lib/seat-sandbox.sh"
[ -f "$forge" ] && [ -f "$lib" ] || { echo "HARNESS REFUSES: forge.sh or its lib missing ($forge, $lib)" >&2; exit 3; }
work="$(mktemp -d)" || exit 3
trap 'rm -rf "$work"' EXIT
pass=0; fail=0
ok() { pass=$((pass + 1)); echo "PASS $1"; }
no() { fail=$((fail + 1)); echo "FAIL $1: $2"; }

# The function, cut from a launcher by name. Empty cut: the caller decides.
func_of() { sed -n '/^forge_codex_seat_env() {/,/^}/p' "$1"; }
# What the lib's own seat_identity puts in a mask for a seat.
identity_of() {  # $1 seat -> prints "FORT_MASKED-value BEADS_ACTOR-value"
  ( # shellcheck source=/dev/null
    source "$lib" >/dev/null 2>&1; mask=(); seat_identity "$1" >/dev/null 2>&1 || exit 1
    m=""; a=""
    for ((i = 0; i + 2 < ${#mask[@]}; i++)); do
      [ "${mask[i]}" = --setenv ] && [ "${mask[i + 1]}" = FORT_MASKED ] && m="${mask[i + 2]}"
      [ "${mask[i]}" = --setenv ] && [ "${mask[i + 1]}" = BEADS_ACTOR ] && a="${mask[i + 2]}"
    done
    printf '%s %s' "$m" "$a" )
}
# Run a launcher's function over a mask given as arguments. Prints one argument
# per line, then "rc=<n>". The function's own stderr goes to $work/err.
run_func() {  # $1 launcher, rest: the mask
  local subject="$1"; shift
  func_of "$subject" > "$work/func.sh"
  ( set -u; mask=("$@"); codex_seat_env=()
    # shellcheck source=/dev/null
    source "$work/func.sh"
    forge_codex_seat_env 2>"$work/err"; rc=$?
    if [ "${#codex_seat_env[@]}" -gt 0 ]; then printf '%s\n' "${codex_seat_env[@]}"; fi
    echo "rc=$rc" )
}
# The static facts about a launcher, as words.
facts_of() {  # $1 launcher
  local f="$1" call filt launch arg
  call="$(grep -n '^forge_codex_seat_env || exit \$?$' "$f" | head -1 | cut -d: -f1)"
  filt="$(grep -n '^wall_filter codex "\$root" || exit \$?$' "$f" | tail -1 | cut -d: -f1)"
  launch="$(grep -n 'bwrap "\${mask\[@\]}" -- codex exec' "$f" | head -1 | cut -d: -f1)"
  echo "call=${call:-none} filter=${filt:-none} launch=${launch:-none}"
  if [ -n "$launch" ]; then
    # the launch command runs from its first line to the line that feeds the prompt on stdin
    arg="$(sed -n "${launch},\$p" "$f" | sed '/- < "\$promptfile"/q' | grep -c '^  "\${codex_seat_env\[@\]}" \\$')"
    echo "arg_lines=$arg"
  fi
}

[ -n "$(func_of "$forge")" ] || { no "the subject defines forge_codex_seat_env" "no such function in $forge"; echo "RESULT $pass pass / $fail fail"; exit 1; }

read -r want_m want_a <<< "$(identity_of forge)"
if [ "$want_m" = forge ] && [ -n "$want_a" ]; then ok "fixture: the lib's seat_identity gives the Forge a marker and an actor ($want_m, $want_a)"
else no "fixture: the lib's seat_identity gives the Forge a marker and an actor" "got '$want_m' '$want_a'"; fi

# 1. the lib's own Forge identity, among other mask entries
out="$(run_func "$forge" --bind / / --setenv HOME /home/x --setenv FORT_MASKED "$want_m" --setenv BEADS_ACTOR "$want_a" --clearenv)"
exp="-c
shell_environment_policy.set.FORT_MASKED=\"$want_m\"
-c
shell_environment_policy.set.BEADS_ACTOR=\"$want_a\"
rc=0"
if [ "$out" = "$exp" ]; then ok "1: both names are handed to Codex at the mask's values"
else no "1: both names are handed to Codex at the mask's values" "$(printf '%s' "$out" | tr '\n' '|')"; fi

# 2. the LAST value of a name wins, as it does in bwrap
out="$(run_func "$forge" --setenv FORT_MASKED mayor --setenv BEADS_ACTOR someone --setenv FORT_MASKED "$want_m" --setenv BEADS_ACTOR "$want_a")"
if [ "$out" = "$exp" ]; then ok "2: a repeated name takes its last value, as bwrap does"
else no "2: a repeated name takes its last value, as bwrap does" "$(printf '%s' "$out" | tr '\n' '|')"; fi

# 3-5. refusals: a missing name, and a value that would break out of the setting
out="$(run_func "$forge" --setenv FORT_MASKED "$want_m")"
if [ "$(printf '%s\n' "$out" | tail -1)" = "rc=64" ] && grep -q 'BEADS_ACTOR' "$work/err"; then ok "3: a mask with no actor refuses (64) and names BEADS_ACTOR"
else no "3: a mask with no actor refuses (64) and names BEADS_ACTOR" "$(printf '%s' "$out" | tr '\n' '|') err=$(cat "$work/err")"; fi
out="$(run_func "$forge" --setenv BEADS_ACTOR "$want_a")"
if [ "$(printf '%s\n' "$out" | tail -1)" = "rc=64" ] && grep -q 'FORT_MASKED' "$work/err"; then ok "4: a mask with no marker refuses (64) and names FORT_MASKED"
else no "4: a mask with no marker refuses (64) and names FORT_MASKED" "$(printf '%s' "$out" | tr '\n' '|')"; fi
out="$(run_func "$forge" --setenv FORT_MASKED "$want_m" --setenv BEADS_ACTOR 'x" y="z')"
if [ "$(printf '%s\n' "$out" | tail -1)" = "rc=64" ]; then ok "5: an actor value carrying a quote refuses (64)"
else no "5: an actor value carrying a quote refuses (64)" "$(printf '%s' "$out" | tr '\n' '|')"; fi
# 6. a name that only LOOKS present (it is a value, not a --setenv name) does not count
out="$(run_func "$forge" --setenv OTHER FORT_MASKED "$want_m" --setenv BEADS_ACTOR "$want_a")"
if [ "$(printf '%s\n' "$out" | tail -1)" = "rc=64" ]; then ok "6: a marker that is another variable's value is not read as the marker"
else no "6: a marker that is another variable's value is not read as the marker" "$(printf '%s' "$out" | tr '\n' '|')"; fi

# 7-8. the launcher calls it after the filter's last pass, and the launch carries the result
order_ok() {  # $1 launcher -> 0 when the call sits between the filter's last pass and the launch
  local line call filt launch
  line="$(facts_of "$1" | head -1)"
  call="${line#call=}"; call="${call%% *}"
  filt="${line#*filter=}"; filt="${filt%% *}"
  launch="${line#*launch=}"
  case "$call $filt $launch" in *none*) return 1 ;; esac
  [ "$filt" -lt "$call" ] && [ "$call" -lt "$launch" ]
}
arg_ok() { [ "$(facts_of "$1" | sed -n 2p)" = "arg_lines=1" ]; }

if order_ok "$forge"; then ok "7: the function is called after the walled filter's last pass and before the launch"
else no "7: the function is called after the walled filter's last pass and before the launch" "$(facts_of "$forge" | tr '\n' ' ')"; fi
if arg_ok "$forge"; then ok "8: the Codex launch command carries the result, once"
else no "8: the Codex launch command carries the result, once" "$(facts_of "$forge" | tr '\n' ' ')"; fi

# RED ARMS. Each variant is generated from the subject and must change exactly what it names.
gen() {  # $1 name, $2 sed program -> prints the variant's path, or nothing when the program changed no line
  sed "$2" "$forge" > "$work/$1.sh"
  if cmp -s "$forge" "$work/$1.sh"; then return 1; fi
  printf '%s' "$work/$1.sh"
}
# (a) the launch line without the argument
if v="$(gen red-a '/^  "\${codex_seat_env\[@\]}" \\$/d')"; then
  if arg_ok "$v"; then no "red a: a launch without the argument fails case 8" "the variant still passes"
  else ok "red a: a launch without the argument fails case 8"; fi
else no "red a: a launch without the argument fails case 8" "the variant could not be generated"; fi
# (b) the function reading only the marker
if v="$(gen red-b 's/^  for want in FORT_MASKED BEADS_ACTOR; do$/  for want in FORT_MASKED; do/')"; then
  out="$(run_func "$v" --setenv FORT_MASKED "$want_m" --setenv BEADS_ACTOR "$want_a")"
  if [ "$out" = "$exp" ]; then no "red b: a function that drops the actor fails case 1" "the variant still passes"
  else ok "red b: a function that drops the actor fails case 1"; fi
else no "red b: a function that drops the actor fails case 1" "the variant could not be generated"; fi
# (c) the call moved to just below the function's definition, above the filter
if v="$(gen red-c '/^forge_codex_seat_env || exit \$?$/d')" \
   && awk '{print} /^seat_build_env /{print "forge_codex_seat_env || exit $?"}' "$v" > "$v.2" && mv "$v.2" "$v"; then
  if order_ok "$v"; then no "red c: a call above the filter's last pass fails case 7" "the variant still passes ($(facts_of "$v" | head -1))"
  else ok "red c: a call above the filter's last pass fails case 7"; fi
else no "red c: a call above the filter's last pass fails case 7" "the variant could not be generated"; fi

echo "RESULT $pass pass / $fail fail"
[ "$fail" -eq 0 ]
