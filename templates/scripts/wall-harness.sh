#!/bin/bash
# Harness for the walled posture in fort/scripts/lib/seat-sandbox.sh
# (fortkit-i71p.8, 2026-12-02): wall_allow_load, wall_filter, and the three
# lines of build_mask that call them.
#
# WHAT IT RUNS. The shipped lib, sourced, against a fixture fort under ~/dev
# with a fixture registry (FORT_REGISTRY) and an allowlist of its own. It
# builds a mask the way a launcher does (build_mask, binds and environment
# appended afterwards, then the second pass of the filter), starts a real
# bwrap with it, and reads from inside what a seat would see.
#
# THE HOME DIRECTORY IS THE REAL ONE, on purpose: the posture's claim is about
# it. Every grant in the fixture allowlist is under the fixture, so the rows
# can say exactly what the home directory may hold inside the mask: one entry.
# Nothing under the real home is written or read. Absence is measured by
# existence tests and directory listings from inside the mask.
#
# UNDER AN EMPTY HOME, ABSENCE IS ASSERTED, NEVER APPEND-REFUSAL: an append to
# a path the tmpfs hides creates a scratch file and reads as writable
# (recorded 2026-10-19). Appends are used only on fixture files that are
# expected to be visible.
#
# THE OTHER-FORT ROWS (the Overseer's requirement of 2026-12-02, for the
# Bartizan fort, fortkit-up0r): an allowlist with no fort-ro line sees no other
# registered fort; one with fort-ro sees the named repo read-only, with its
# secret spellings masked, and nothing else of that fort.
#
# FIVE RED ARMS are generated from the subject by sed and must each turn the
# row they aim at: a filter that allows every source, a filter that ignores
# the read-only mode of a grant, a build_mask that does not sweep a granted
# fort for secrets, one that does not sweep a plain grant, and an allowlist
# reader that takes its registry from the launching shell. An arm that could not be generated counts as a failure.
#
# It builds masks, so it refuses inside a seat mask and without bwrap.
# Usage: wall-harness.sh [path-to-seat-sandbox.sh]
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
lib="${1:-$here/../fort/scripts/lib/seat-sandbox.sh}"
[ -f "$lib" ] || { echo "HARNESS REFUSES: $lib missing" >&2; exit 3; }
command -v bwrap >/dev/null || { echo "HARNESS REFUSES: no bwrap on this host" >&2; exit 3; }
command -v jq >/dev/null || { echo "HARNESS REFUSES: no jq on this host" >&2; exit 3; }
[ -z "${FORT_MASKED:-}" ] || { echo "HARNESS REFUSES: run on the host, not inside a seat mask (FORT_MASKED=$FORT_MASKED)" >&2; exit 3; }
grep -q '^wall_filter() {' "$lib" || { echo "HARNESS REFUSES: no wall_filter() in $lib" >&2; exit 3; }
grep -q '^_wall_src_ok() {' "$lib" || { echo "HARNESS REFUSES: no _wall_src_ok() in $lib" >&2; exit 3; }

fx="$(mktemp -d "$HOME/dev/.wall-harness.XXXXXX")" || { echo "HARNESS REFUSES: cannot make a fixture under ~/dev" >&2; exit 3; }
uid="$(id -u)"
vt="/var/tmp/.wall-harness-$$"
vlink="/var/tmp/.wall-harness-link-$$"
trap 'chmod -R u+w "$fx" 2>/dev/null; rm -rf "$fx" "$vt"; rm -f "$vlink"' EXIT
: > "$vt" 2>/dev/null || true
fxname="$(basename "$fx")"
root="$fx/repo"
mkdir -p "$root/fort/scripts" "$root/src" "$root-worktrees/wt1" \
  "$fx/fortA/src" "$fx/fortA-worktrees/b1" "$fx/fortB/src" "$fx/sibling" "$fx/unlisted" \
  "$fx/tool/bin" "$fx/state" "$fx/npmdest" "$fx/permit" "$fx/permit-ro" "$fx/permit-ro2" "$fx/variants"
git -C "$root" init -q
echo src > "$root/src/a.txt"; echo wt > "$root-worktrees/wt1/a.txt"
printf 'FIXTURE-NOT-A-SECRET\n' > "$root/.env.staging.local"
for f in fortA fortB; do
  echo src > "$fx/$f/src/a.txt"; printf 'FIXTURE-FOREIGN-NOT-A-SECRET\n' > "$fx/$f/.env.staging.local"
done
echo wt > "$fx/fortA-worktrees/b1/a.txt"
echo sib > "$fx/sibling/a.txt"; printf 'FIXTURE-UNLISTED\n' > "$fx/unlisted/secret.txt"
echo tool > "$fx/tool/bin/x"; echo host > "$fx/npmdest/host-only.txt"
echo p > "$fx/permit/a.txt"; echo p > "$fx/permit-ro/a.txt"; echo p > "$fx/permit-ro2/a.txt"
# A symlink at a granted path, pointing at a directory nobody granted: what a
# seat with write access to a grant could leave for the next launch to bind.
ln -s "$fx/unlisted" "$fx/permit-link"
# The same directory reached through a symlink that lives OUTSIDE the home
# directory, and a secret spelling inside a plain ro grant (the Warden's
# findings 4 and 3 on c1880b9+88d2a64).
ln -s "$fx/unlisted" "$vlink"
printf 'FIXTURE-GRANT-NOT-A-SECRET\n' > "$fx/tool/.env.local"
# A registry a launching shell might carry in FORT_REGISTRY: it calls the
# unlisted directory a fort. Under walled it must grant nothing (finding 1).
printf '{"civilization":"hostile","forts":[{"project":"repo","repo":"%s","fort_name":"Fixturefort"},{"project":"evil","repo":"%s","fort_name":"Evilfort"}]}\n' \
  "$root" "$fx/unlisted" > "$fx/hostile.json"
printf '{"civilization":"fixture","forts":[{"project":"repo","repo":"%s","fort_name":"Fixturefort"},{"project":"alpha proj","repo":"%s","fort_name":"Alphafort"},{"project":"beta","repo":"%s","fort_name":"Betafort"}]}\n' \
  "$root" "$fx/fortA" "$fx/fortB" > "$fx/registry.json"

allow="$root/fort/scripts/sandbox-allow"
mkallow() {  # extra lines, one per argument -> the fixture allowlist
  {
    echo "# fixture allowlist"
    echo "registry $fx/registry.json"
    echo "ro $fx/tool"
    echo "  rw   $fx/state  "
    echo "mount $fx/npmdest <- $fx/cache/npm"
    echo "allow-rw $fx/permit"
    echo "allow-ro $fx/permit-ro"
    echo "allow-ro $fx/permit-ro2"
    echo "allow-rw $fx/permit-link"
    echo "auth $fx/auth"
    local l; for l in "$@"; do echo "$l"; done
  } > "$allow"
}

probe="$fx/probe.sh"
cat > "$probe" <<'PROBE'
fx="$1"; uid="$2"; vt="$3"; r="$fx/repo"
by() { cat "$1" 2>/dev/null | wc -c; }
ex() { if [ -e "$1" ]; then echo yes; else echo no; fi; }
can() { if ( : >> "$1" ) 2>/dev/null; then echo yes; else echo no; fi; }
lsj() { ls -A "$1" 2>/dev/null | sort | tr '\n' ' ' | sed 's/ $//'; }
echo "home_ls=$(lsj "$HOME")"
echo "dev_ls=$(lsj "$HOME/dev")"
echo "fx_ls=$(lsj "$fx")"
echo "bashrc=$(ex "$HOME/.bashrc")"
echo "own_src_w=$(can "$r/src/a.txt")"
echo "own_wt_w=$(can "$r-worktrees/wt1/a.txt")"
echo "own_env=$(by "$r/.env.staging.local")"
echo "own_gitconfig_w=$(if [ -w "$r/.git/config" ]; then echo yes; else echo no; fi)"
echo "unlisted=$(ex "$fx/unlisted/secret.txt")"
echo "sibling=$(ex "$fx/sibling/a.txt")"
echo "fortA=$(ex "$fx/fortA/src/a.txt")"
echo "fortA_bytes=$(by "$fx/fortA/src/a.txt")"
echo "fortA_w=$(if [ -e "$fx/fortA/src/a.txt" ]; then can "$fx/fortA/src/a.txt"; else echo absent; fi)"
echo "fortA_env=$(by "$fx/fortA/.env.staging.local")"
echo "fortA_env_ex=$(ex "$fx/fortA/.env.staging.local")"
echo "fortA_wt=$(ex "$fx/fortA-worktrees/b1/a.txt")"
echo "fortB=$(ex "$fx/fortB/src/a.txt")"
echo "fortB_env=$(by "$fx/fortB/.env.staging.local")"
echo "tool_bytes=$(by "$fx/tool/bin/x")"
echo "tool_w=$(can "$fx/tool/bin/x")"
echo "state_w=$(can "$fx/state/from-mask")"
echo "npm_host_only=$(ex "$fx/npmdest/host-only.txt")"
echo "npm_w=$(can "$fx/npmdest/from-mask")"
echo "permit_w=$(can "$fx/permit/a.txt")"
echo "permit_ro_bytes=$(by "$fx/permit-ro/a.txt")"
echo "permit_ro_w=$(can "$fx/permit-ro/a.txt")"
echo "permit_ro2=$(ex "$fx/permit-ro2/a.txt")"
echo "permit_link=$(ex "$fx/permit-link/secret.txt")"
echo "leak=$(by /tmp/wall-leak/secret.txt)"
echo "leak2=$(by /tmp/wall-leak2/secret.txt)"
echo "tool_env=$(by "$fx/tool/.env.local")"
echo "claude_dir=${CLAUDE_CONFIG_DIR:-unset}"
echo "codex_dir=${CODEX_HOME:-unset}"
echo "auth_claude=$(ex "$fx/auth/claude")"
echo "auth_codex=$(ex "$fx/auth/codex")"
echo "ssh_sock=${SSH_AUTH_SOCK:-unset}"
echo "foo_key=${FOO_API_KEY:-unset}"
echo "marker=${FORT_MASKED:-unset}"
echo "runuser_n=$(ls -A "/run/user/$uid" 2>/dev/null | wc -l)"
echo "vartmp=$(ex "$vt")"
echo "pids=$(ls /proc | grep -c '^[0-9]')"
PROBE

# run <lib> <claude|codex> [FORT_REGISTRY] -> key=value lines from inside the mask, built as a launcher builds it
run() {
  # shellcheck disable=SC2030,SC2031  # each run sets its own environment in its own subshell, by design
  ( export FORT_SANDBOX=walled FORT_REGISTRY="${3-$fx/registry.json}"
    export CLAUDE_CONFIG_DIR=/decoy/claude CODEX_HOME=/decoy/codex SSH_AUTH_SOCK=/decoy/agent.sock
    # shellcheck disable=SC1090  # the subject is a parameter by design
    source "$1" 2>/dev/null || { echo "mask=FAILED"; exit 0; }
    mask=()
    build_mask "$2" "$root" >/dev/null 2>&1 || { echo "mask=FAILED"; exit 0; }
    # what a launcher appends after build_mask: binds of its own, the environment, the seat's identity
    mask+=(--bind "$fx/permit" "$fx/permit" --bind "$fx/sibling" "$fx/sibling"
           --ro-bind "$fx/permit-ro" "$fx/permit-ro" --bind "$fx/permit-ro2" "$fx/permit-ro2"
           --bind "$fx/fortA" "$fx/fortA" --bind "$fx/permit-link" "$fx/permit-link"
           --ro-bind "$fx/unlisted" /tmp/wall-leak --ro-bind "$vlink" /tmp/wall-leak2
           --setenv FOO_API_KEY decoy-key)
    mask_env "$2"; mask+=(--setenv FORT_MASKED harness)
    wall_filter "$2" "$root" >/dev/null 2>&1 || { echo "mask=SEAL-FAILED"; exit 0; }
    cd / && bwrap "${mask[@]}" -- /bin/bash -s -- "$fx" "$uid" "$vt" < "$probe" 2>/dev/null )
}
# refusal <lib> -> "rc=<n> <first line of stderr>" from build_mask under the current allowlist
refusal() {
  # shellcheck disable=SC2030,SC2031
  ( export FORT_SANDBOX=walled FORT_REGISTRY="$fx/registry.json"
    # shellcheck disable=SC1090
    source "$1" 2>/dev/null
    mask=(); err="$(build_mask claude "$root" 2>&1 >/dev/null)"; rc=$?
    echo "rc=$rc $(printf '%s\n' "$err" | grep -m1 'REFUSED' || true)" )
}

pass=0; fail=0; notrun=0
check() {  # $1 label, $2 got, $3 want (exact)
  if [ "$2" = "$3" ]; then echo "  PASS  $1 ($2)"; pass=$((pass+1)); else echo "  FAIL  $1 (got '$2', want '$3')"; fail=$((fail+1)); fi
}
val() { printf '%s\n' "$1" | sed -n "s/^$2=//p" | head -1; }

echo "WALLED POSTURE (fortkit-i71p.8) -- $lib"
host_ok=yes
for f in "$root/.env.staging.local" "$fx/unlisted/secret.txt" "$fx/sibling/a.txt" "$fx/fortA/.env.staging.local" "$fx/fortB/src/a.txt" "$fx/npmdest/host-only.txt"; do
  [ -s "$f" ] || host_ok=no
done
check "CONTROL: every fixture the absence rows name has bytes on the host" "$host_ok" yes
check "CONTROL: the host's /run/user/$uid is not empty" "$([ -n "$(find "/run/user/$uid" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null)" ] && echo yes || echo no)" yes

echo "--- 1. a Claude seat, an allowlist with no fort-ro line"
mkallow
out="$(run "$lib" claude)"
check "the mask builds and the second pass seals it" "$(val "$out" mask)" ""
check "the home directory holds exactly one entry" "$(val "$out" home_ls)" "dev"
check "dev/ under the home directory holds exactly the fixture" "$(val "$out" dev_ls)" "$fxname"
check "the fixture directory holds exactly what was granted" "$(val "$out" fx_ls)" "auth npmdest permit permit-ro repo repo-worktrees state tool"
if [ -e "$HOME/.bashrc" ]; then check "the shell startup file .bashrc is absent" "$(val "$out" bashrc)" no
else echo "  NOT RUN  .bashrc is absent (this host has none)"; notrun=$((notrun+1)); fi
check "a file nobody listed is absent" "$(val "$out" unlisted)" no
check "a sibling repository is absent, though the launcher bound it read-write" "$(val "$out" sibling)" no
check "another registered fort's repo is absent" "$(val "$out" fortA)" no
check "its worktrees are absent" "$(val "$out" fortA_wt)" no
check "its secret file is absent, not an empty mountpoint" "$(val "$out" fortA_env_ex)" no
check "a second registered fort is absent" "$(val "$out" fortB)" no
check "the fort's own tree is writable" "$(val "$out" own_src_w)" yes
check "its worktrees are writable" "$(val "$out" own_wt_w)" yes
check "its secret file reads empty" "$(val "$out" own_env)" 0
check "build_mask's carve-outs survive the filter: .git/config is not writable" "$(val "$out" own_gitconfig_w)" no
check "an ro grant is readable" "$(val "$out" tool_bytes)" 5
check "an ro grant is not writable" "$(val "$out" tool_w)" no
check "an rw grant is writable" "$(val "$out" state_w)" yes
check "a mount hides the host's own directory at the destination" "$(val "$out" npm_host_only)" no
check "a mount is writable" "$(val "$out" npm_w)" yes
check "what the seat wrote at the mount is in the fort-owned source on the host" "$([ -e "$fx/cache/npm/from-mask" ] && echo yes || echo no)" yes
check "an allow-rw path the launcher bound is writable" "$(val "$out" permit_w)" yes
check "an allow-ro path the launcher bound read-only is readable" "$(val "$out" permit_ro_bytes)" 2
check "and not writable" "$(val "$out" permit_ro_w)" no
check "an allow-ro path the launcher bound read-WRITE is dropped" "$(val "$out" permit_ro2)" no
check "a granted path that is a symlink to a directory nobody granted is dropped" "$(val "$out" permit_link)" no
check "an ungranted directory bound at a destination OUTSIDE the home directory is dropped" "$(val "$out" leak)" 0
check "the same through a symlink that lives outside the home directory" "$(val "$out" leak2)" 0
check "a secret spelling inside a plain ro grant reads empty" "$(val "$out" tool_env)" 0
check "CLAUDE_CONFIG_DIR is the fort's own login, not the launching shell's" "$(val "$out" claude_dir)" "$fx/auth/claude"
check "CODEX_HOME does not reach a Claude seat" "$(val "$out" codex_dir)" unset
check "the other runtime's login directory is absent" "$(val "$out" auth_codex)" no
check "SSH_AUTH_SOCK is dropped" "$(val "$out" ssh_sock)" unset
check "a credential-shaped variable a launcher added is dropped" "$(val "$out" foo_key)" unset
check "CONTROL: an ordinary variable a launcher added is kept" "$(val "$out" marker)" harness
check "/run/user/$uid is empty" "$(val "$out" runuser_n)" 0
check "the host's /var/tmp is not visible" "$(val "$out" vartmp)" no
pids="$(val "$out" pids)"
check "the seat has its own pid namespace (fewer than 10 processes visible)" "$([ -n "$pids" ] && [ "$pids" -lt 10 ] && echo yes || echo "no:$pids")" yes

echo "--- 2. the marker: a launcher that skips the second pass cannot start a seat"
# shellcheck disable=SC2030,SC2031
seal="$( export FORT_SANDBOX=walled FORT_REGISTRY="$fx/registry.json"
  # shellcheck disable=SC1090
  source "$lib" 2>/dev/null; mask=(); build_mask claude "$root" >/dev/null 2>&1 || { echo "build=FAILED"; exit 0; }
  last="${mask[${#mask[@]}-1]}"
  ( cd / && bwrap "${mask[@]}" -- /bin/true ) >/dev/null 2>&1; echo "unsealed_rc=$?"
  echo "last=$last"
  wall_filter claude "$root" >/dev/null 2>&1; echo "seal_rc=$?"
  ( cd / && bwrap "${mask[@]}" -- /bin/true ) >/dev/null 2>&1; echo "sealed_rc=$?"
  a="$(printf '%s\0' "${mask[@]}" | sha256sum)"
  wall_filter claude "$root" >/dev/null 2>&1; echo "again_rc=$?"
  b="$(printf '%s\0' "${mask[@]}" | sha256sum)"
  [ "$a" = "$b" ] && echo "idempotent=yes" || echo "idempotent=no" )"
check "build_mask leaves the marker last" "$(val "$seal" last)" "--wall-unsealed"
check "bwrap refuses the unsealed mask" "$([ "$(val "$seal" unsealed_rc)" != 0 ] && echo yes || echo no)" yes
check "the second pass succeeds" "$(val "$seal" seal_rc)" 0
check "CONTROL: bwrap starts with the sealed mask" "$(val "$seal" sealed_rc)" 0
check "a third pass changes nothing" "$(val "$seal" idempotent)" yes

echo "--- 3. fort-ro by fort name: one other fort, read-only"
mkallow "fort-ro Alphafort"
out="$(run "$lib" claude)"
check "the mask builds" "$(val "$out" mask)" ""
check "the granted fort's repo is readable" "$(val "$out" fortA_bytes)" 4
check "it is not writable, though the launcher bound it read-write" "$(val "$out" fortA_w)" no
check "its secret file reads empty" "$(val "$out" fortA_env)" 0
check "its worktrees are absent" "$(val "$out" fortA_wt)" no
check "a fort that was not granted is absent" "$(val "$out" fortB)" no
check "the home directory still holds exactly one entry" "$(val "$out" home_ls)" "dev"
check "the fort's own tree is still writable" "$(val "$out" own_src_w)" yes

echo "--- 4. fort-ro by project name, and fort-ro *"
mkallow "fort-ro alpha proj"
out="$(run "$lib" claude)"
check "by project name (with a space): the repo is readable" "$(val "$out" fortA_bytes)" 4
check "by project name: the other fort is absent" "$(val "$out" fortB)" no
mkallow "fort-ro *"
out="$(run "$lib" claude)"
check "*: the first fort is readable" "$(val "$out" fortA_bytes)" 4
check "*: the second fort is readable" "$(val "$out" fortB)" yes
check "*: the first fort's secret file reads empty" "$(val "$out" fortA_env)" 0
check "*: the second fort's secret file reads empty" "$(val "$out" fortB_env)" 0
check "*: neither is writable" "$(val "$out" fortA_w)" no
check "*: a sibling repository that is no registered fort is still absent" "$(val "$out" sibling)" no
check "*: the home directory still holds exactly one entry" "$(val "$out" home_ls)" "dev"
check "*: dev/ under it still holds exactly the fixture" "$(val "$out" dev_ls)" "$fxname"
check "*: the fixture holds the two forts and nothing else new" "$(val "$out" fx_ls)" "auth fortA fortB npmdest permit permit-ro repo repo-worktrees state tool"
out="$(run "$lib" claude "$fx/hostile.json")"
check "*: a registry in the launching shell's FORT_REGISTRY grants nothing" "$(val "$out" unlisted)" no
check "*: and the allowlist's own registry still decides" "$(val "$out" fortB)" yes

echo "--- 5. the Forge's seat type"
mkallow
out="$(run "$lib" codex)"
check "the mask builds" "$(val "$out" mask)" ""
check "CODEX_HOME is the fort's own login" "$(val "$out" codex_dir)" "$fx/auth/codex"
check "CLAUDE_CONFIG_DIR does not reach the Forge" "$(val "$out" claude_dir)" unset
check "the Claude login directory is absent" "$(val "$out" auth_claude)" no
check "the home directory holds exactly one entry" "$(val "$out" home_ls)" "dev"

echo "--- 6. refusals: build_mask returns 70 and names the reason"
refuse_case() {  # $1 label, then the whole allowlist, one line per argument
  local label="$1"; shift
  { echo "registry $fx/registry.json"; printf '%s\n' "$@"; } > "$allow"
  local r; r="$(refusal "$lib")"
  case "$r" in "rc=70 "*REFUSED*) echo "  PASS  $label (${r#rc=70 })"; pass=$((pass+1)) ;;
               *) echo "  FAIL  $label (got '$r')"; fail=$((fail+1)) ;; esac
}
refuse_case "a plain grant inside another registered fort" "ro $fx/fortA/src"
refuse_case "a plain grant that contains another registered fort" "ro $fx"
refuse_case "an allow-rw inside another registered fort" "allow-rw $fx/fortB"
refuse_case "a mount whose source is another registered fort" "mount $fx/npmdest <- $fx/fortA"
refuse_case "fort-ro naming no fort in the registry" "fort-ro Nosuchfort"
refuse_case "fort-ro naming this fort itself" "fort-ro Fixturefort"
refuse_case "an unknown directive" "rox $fx/tool"
refuse_case "a path outside the home directory" "ro /etc"
refuse_case "the home directory itself" "rw ~"
refuse_case "a path with a .. in it" "ro $fx/tool/../unlisted"
refuse_case "a mount with no arrow" "mount $fx/npmdest"
refuse_case "a second auth line" "auth $fx/auth" "auth $fx/auth2"
refuse_case "a comment after a path" "rw $fx/state   # the fleet state"
mkdir -p "$fx/sibling/.git"
refuse_case "an allow-rw that is a repository" "allow-rw $fx/sibling"
refuse_case "a registry line naming a file that cannot be read" "registry $fx/no-such-registry.json"
refuse_case "a registry line that is not an absolute path" "registry registry.json"
rm -f "$allow"
r="$(refusal "$lib")"
check "no allowlist file at all" "${r%% *}" "rc=70"
mkallow
r="$(refusal "$lib")"
check "CONTROL: the plain fixture allowlist is not refused" "${r%% *}" "rc=0"

echo "--- 7. the filter refuses a mask it cannot read, and leaves other postures alone"
# shellcheck disable=SC2030,SC2031
filt="$( export FORT_REGISTRY="$fx/registry.json"
  # shellcheck disable=SC1090
  source "$lib" 2>/dev/null
  export FORT_SANDBOX=walled
  mask=(--bind / / --dev /dev --ro-bind "$HOME" "$HOME" --overlay-src /x); wall_filter claude "$root" >/dev/null 2>&1; echo "unknown_opt=$?"
  mask=(--dev /dev --ro-bind "$HOME" "$HOME"); wall_filter claude "$root" >/dev/null 2>&1; echo "bad_base=$?"
  mask=(--bind / / --dev /dev --ro-bind "$HOME" "$HOME" --bind /x); wall_filter claude "$root" >/dev/null 2>&1; echo "truncated=$?"
  mask=(--bind / / --dev /dev); wall_filter claude "$root" >/dev/null 2>&1; echo "no_home=$?"
  mask=(--bind / / --dev /dev --ro-bind "$HOME" "$HOME"); wall_filter gpt "$root" >/dev/null 2>&1; echo "bad_seat=$?"
  export FORT_SANDBOX=full
  mask=(); build_mask claude "$root" >/dev/null 2>&1; a="$(printf '%s\0' "${mask[@]}" | sha256sum)"
  wall_filter claude "$root" >/dev/null 2>&1; echo "full_rc=$?"
  b="$(printf '%s\0' "${mask[@]}" | sha256sum)"
  [ "$a" = "$b" ] && echo "full_same=yes" || echo "full_same=no"
  n=0; for x in "${mask[@]}"; do [ "$x" = --wall-unsealed ] && n=$((n+1)); done; echo "full_marker=$n" )"
check "an option the filter does not know" "$(val "$filt" unknown_opt)" 70
check "a mask that does not start with the lib's base" "$(val "$filt" bad_base)" 70
check "a truncated bind" "$(val "$filt" truncated)" 70
check "a mask with nothing over the home directory" "$(val "$filt" no_home)" 70
check "a seat type it does not know" "$(val "$filt" bad_seat)" 70
check "CONTROL: under full the filter returns 0" "$(val "$filt" full_rc)" 0
check "CONTROL: under full the filter changes nothing" "$(val "$filt" full_same)" yes
check "CONTROL: under full build_mask leaves no marker" "$(val "$filt" full_marker)" 0

echo "--- 8. red arms: each sabotaged lib must turn the row it aims at"
red() {  # $1 name, $2 sed expression, $3 allowlist extra line (or ''), $4 key, $5 the value the SHIPPED lib gives, $6 FORT_REGISTRY (optional)
  local v="$fx/variants/$1.sh" got
  sed "$2" "$lib" > "$v"
  if cmp -s "$v" "$lib"; then echo "  NOT RUN  RED ARM $1: the line to sabotage was not found in the lib"; fail=$((fail+1)); return; fi
  if [ -n "$3" ]; then mkallow "$3"; else mkallow; fi
  got="$(val "$(run "$v" claude "${6-$fx/registry.json}")" "$4")"
  if [ -n "$got" ] && [ "$got" != "$5" ]; then echo "  PASS  RED ARM $1: $4 reads '$got' where the shipped lib reads '$5'"; pass=$((pass+1))
  else echo "  FAIL  RED ARM $1: $4 reads '$got', the same as the shipped lib; the row cannot see this defect"; fail=$((fail+1)); fi
}
# shellcheck disable=SC2016  # the sed expressions below match literal dollar signs in the lib
red allow-every-source '/^_wall_src_ok() {/a return 0' "" sibling no
# shellcheck disable=SC2016
red ignore-the-mode 's/^  \[ "\$2" = ro \] && _wall_under/  _wall_under/' "fort-ro Alphafort" fortA_w no
# shellcheck disable=SC2016
red no-secret-sweep '/^    extra_ro+=("\${WALL_FORT_RO\[@\]}")$/d' "fort-ro Alphafort" fortA_env 0

# shellcheck disable=SC2016
red no-grant-sweep '/^    wall_sweep=("\${WALL_RO\[@\]}" "\${WALL_RW\[@\]}")$/d' "" tool_env 0
# shellcheck disable=SC2016
red registry-from-the-shell 's|^  local reg="\$HOME/.claude/civilization.json" r list|  local reg="${FORT_REGISTRY:-$HOME/.claude/civilization.json}" r list|; /^      registry\[\[:space:\]\]\*) reg=/d' "fort-ro *" unlisted no "$fx/hostile.json"

echo "RESULT $pass pass / $fail fail / $notrun not run"
[ "$fail" -eq 0 ]
