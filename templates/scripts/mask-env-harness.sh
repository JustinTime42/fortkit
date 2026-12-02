#!/bin/bash
# Harness for mask_env in fort/scripts/lib/seat-sandbox.sh (fortkit-i71p.3,
# 2026-12-02): no model credential and no model endpoint in the launching
# shell's environment reaches a seat.
#
# WHY. mask_env clears the environment and passes an allowlist. Until this bead
# three names were on the allowlist on purpose: ANTHROPIC_API_KEY for the Claude
# seats, OPENAI_API_KEY and OPENAI_BASE_URL for the Forge. The seats of this
# fort use stored logins, so the names did nothing here except this: a key or
# an endpoint the Overseer exported for another project reached every seat,
# moved its billing, or pointed the Forge at another server. The Overseer's
# decision, 2026-12-02: drop them.
#
# WHAT IT RUNS. The shipped mask_env, seat_identity and seat_build_env, which
# together build every --setenv a launcher of this fort passes, with decoy
# values exported for the three names and for one credential-shaped name nobody
# listed. It reads the argv they build, and it starts a real bwrap with that
# argv and reads the environment from inside. The decoys are fixed strings,
# never real values.
# BY SHAPE AS WELL AS BY NAME (the Warden, finding 1 on c4cc50f): the first
# draft checked four fixed names, so ANTHROPIC_BASE_URL or GITHUB_TOKEN added
# to a list, or a key passed through seat_identity, stayed green. Every name
# the argv sets is now matched against the credential and endpoint shapes
# below. SSH_AUTH_SOCK is a socket path and matches none of them.
# Usage: mask-env-harness.sh [path-to-seat-sandbox.sh]
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
lib="${1:-$here/../fort/scripts/lib/seat-sandbox.sh}"
[ -f "$lib" ] || { echo "HARNESS REFUSES: $lib missing"; exit 3; }
pass=0; fail=0; notrun=0
ok()  { echo "  PASS  $1"; pass=$((pass+1)); }
bad() { echo "  FAIL  $1 -- $2"; fail=$((fail+1)); }
# shellcheck disable=SC1090
source "$lib"
declare -F mask_env >/dev/null || { echo "HARNESS REFUSES: $lib defines no mask_env"; exit 3; }

export ANTHROPIC_API_KEY="decoy-anthropic-key"
export OPENAI_API_KEY="decoy-openai-key"
export OPENAI_BASE_URL="http://decoy.invalid/v1"
export FORT_HARNESS_SECRET_TOKEN="decoy-unlisted"
dropped=(ANTHROPIC_API_KEY OPENAI_API_KEY OPENAI_BASE_URL FORT_HARNESS_SECRET_TOKEN)

argv_has() {  # $1 name -> 0 if the mask argv carries --setenv <name>
  local i
  for ((i = 0; i + 1 < ${#mask[@]}; i++)); do
    [ "${mask[i]}" = --setenv ] && [ "${mask[i+1]}" = "$1" ] && return 0
  done
  return 1
}
bwrap_ok=1
bwrap --ro-bind / / --dev /dev --proc /proc -- true >/dev/null 2>&1 || bwrap_ok=0

echo "MASK ENVIRONMENT (fortkit-i71p.3) -- $lib"
cred_shaped() {  # $1 a variable name -> 0 if it has the shape of a credential or a model endpoint
  case "$1" in
    *_API_KEY|*_AUTH_TOKEN|*_TOKEN|*TOKEN*|*SECRET*|*PASSWORD*|*_BASE_URL|*_API_BASE) return 0 ;;
  esac
  return 1
}
# The names ON mask_env's lists, read from the shipped function. A name is only
# set when the launching shell has it, so the argv alone cannot show a
# credential-shaped name that nobody exported today.
listed="$(declare -f mask_env | sed -n 's/.*local [a-z_]*=(\(.*\)).*/\1/p' | tr ' ' '\n' | grep -E '^[A-Za-z_][A-Za-z0-9_]*$')"
if printf '%s\n' "$listed" | grep -qx HOME; then
  shaped_listed=""
  for v in $listed; do cred_shaped "$v" && shaped_listed="$shaped_listed $v"; done
  if [ -z "$shaped_listed" ]; then ok "no name on mask_env's lists has the shape of a credential or an endpoint"
  else bad "no name on mask_env's lists has the shape of a credential or an endpoint" "listed:$shaped_listed"; fi
else
  bad "mask_env's lists could be read from the function" "HOME was not among the names found; the shape check on the lists did not run"
fi
# seat type -> the fort seats that launch with it (seat_identity's names)
seats_of() { case "$1" in claude) echo "mayor warden" ;; codex) echo "forge" ;; esac; }
for seat in claude codex; do
  for who in $(seats_of "$seat"); do
  mask=()
  mask_env "$seat"
  seat_identity "$who" || bad "$seat/$who: seat_identity ran" "it refused the seat name"
  seat_build_env
  # Controls first: the function ran, it clears, and it still passes what a seat needs.
  if [ "${mask[0]:-}" = --clearenv ]; then ok "$seat/$who: the environment is cleared first"
  else bad "$seat/$who: the environment is cleared first" "argv starts with '${mask[0]:-nothing}'"; fi
  if argv_has HOME && argv_has PATH; then ok "$seat/$who: HOME and PATH are still passed (control)"
  else bad "$seat/$who: HOME and PATH are still passed (control)" "one is missing; an empty allowlist would pass every case below"; fi
  for v in "${dropped[@]}"; do
    if argv_has "$v"; then bad "$seat/$who: $v is not passed" "the argv carries --setenv $v"
    else ok "$seat/$who: $v is not passed"; fi
  done
  # No decoy VALUE anywhere in the argv, under any name.
  leak=""
  for a in "${mask[@]}"; do case "$a" in decoy-*|http://decoy.invalid/*) leak="$a" ;; esac; done
  if [ -z "$leak" ]; then ok "$seat/$who: no decoy value appears anywhere in the argv"
  else bad "$seat/$who: no decoy value appears anywhere in the argv" "found '$leak'"; fi
  shaped=""
  for ((i = 0; i + 1 < ${#mask[@]}; i++)); do
    [ "${mask[i]}" = --setenv ] && cred_shaped "${mask[i+1]}" && shaped="$shaped ${mask[i+1]}"
  done
  if [ -z "$shaped" ]; then ok "$seat/$who: no name the argv sets has the shape of a credential or an endpoint"
  else bad "$seat/$who: no name the argv sets has the shape of a credential or an endpoint" "it sets:$shaped"; fi
  # Live: what a process inside a real bwrap with this argv sees.
  if [ "$bwrap_ok" = 1 ]; then
    inside="$(bwrap --ro-bind / / --dev /dev --proc /proc "${mask[@]}" -- env 2>/dev/null)"
    if printf '%s\n' "$inside" | grep -q '^HOME='; then
      seen="$(printf '%s\n' "$inside" | grep -cE '^(ANTHROPIC_API_KEY|OPENAI_API_KEY|OPENAI_BASE_URL|FORT_HARNESS_SECRET_TOKEN)=|decoy')"
      if [ "$seen" = 0 ]; then ok "$seat/$who: live, none of the four is in the environment inside bwrap"
      else bad "$seat/$who: live, none of the four is in the environment inside bwrap" "$seen line(s) carry one"; fi
    else
      bad "$seat/$who: live, the environment inside bwrap could be read" "no HOME= line came back"
    fi
  else
    echo "  NOT RUN  $seat/$who: live case (bwrap cannot start here)"; notrun=$((notrun+1))
  fi
  done
done
echo "RESULT $pass pass / $fail fail / $notrun not run"
[ "$fail" -eq 0 ]
