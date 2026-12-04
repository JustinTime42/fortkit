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
# Nothing under the real home is written. Absence is measured by existence
# tests and directory listings from inside the mask. ONE SECTION READS the
# real home (11, the user-level skills, commands and CLAUDE.md, which
# wall_user_login takes from ~/.claude by name): entry counts, a byte count
# and test -w, never an append.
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
# SECTIONS 9 TO 11 (the second sitting, 2026-12-03): a launcher's own
# allowlist (the civilization's seats), the ssh-agent socket for the launcher
# that asks, and the user-level binds into the login directory.
#
# NINE RED ARMS are generated from the subject by sed and must each turn the
# row they aim at: a filter that allows every source, a filter that ignores
# the read-only mode of a grant, a build_mask that does not sweep a granted
# fort for secrets, one that does not sweep a plain grant, an allowlist
# reader that takes its registry from the launching shell, a lib that lets the
# launching shell choose the allowlist, a filter that hands the agent
# socket to a seat that did not ask, one that judges a login bind by its
# source alone, and one that holds nothing in the login directory (section
# 13, the Warden's finding 1 on 27ac2a7). An arm that could not be generated counts as a failure.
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
vsock="/var/tmp/.wall-harness-sock-$$"
trap 'chmod -R u+w "$fx" 2>/dev/null; rm -rf "$fx" "$vt"; rm -f "$vlink" "$vsock"' EXIT
# A socket file outside the home directory, standing in for the ssh-agent's.
# Nothing listens on it; the rows ask only whether it is there.
python3 -c 'import socket,sys; s=socket.socket(socket.AF_UNIX); s.bind(sys.argv[1])' "$vsock" 2>/dev/null || true
: > "$vt" 2>/dev/null || true
fxname="$(basename "$fx")"
root="$fx/repo"
mkdir -p "$root/fort/scripts" "$root/civ/profiles" "$root/src" "$root-worktrees/wt1" \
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
fx="$1"; uid="$2"; vt="$3"; vsock="$4"; r="$fx/repo"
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
echo "automem=${CLAUDE_CODE_DISABLE_AUTO_MEMORY:-unset}"
echo "auth_claude=$(ex "$fx/auth/claude")"
echo "auth_codex=$(ex "$fx/auth/codex")"
echo "ssh_sock=${SSH_AUTH_SOCK:-unset}"
echo "foo_key=${FOO_API_KEY:-unset}"
echo "marker=${FORT_MASKED:-unset}"
echo "runuser_n=$(ls -A "/run/user/$uid" 2>/dev/null | wc -l)"
echo "vartmp=$(ex "$vt")"
echo "pids=$(ls /proc | grep -c '^[0-9]')"
echo "sock=$(if [ -S "$vsock" ]; then echo yes; else echo no; fi)"
cdir="${CLAUDE_CONFIG_DIR:-/nonexistent}"
echo "user_skills=$(ex "$cdir/skills")"
echo "user_skills_n=$(ls -A "$cdir/skills" 2>/dev/null | wc -l)"
echo "user_skills_w=$(if [ -w "$cdir/skills" ]; then echo yes; else echo no; fi)"
echo "user_commands=$(ex "$cdir/commands")"
echo "user_md=$(by "$cdir/CLAUDE.md")"
echo "user_md_w=$(if [ -w "$cdir/CLAUDE.md" ]; then echo yes; else echo no; fi)"
echo "home_claude=$(ex "$HOME/.claude")"
xdir="${CODEX_HOME:-/nonexistent}"
echo "codex_cfg=$(by "$xdir/config.toml")"
echo "codex_cfg_w=$(if [ -w "$xdir/config.toml" ]; then echo yes; else echo no; fi)"
echo "home_codex=$(ex "$HOME/.codex")"
ldir="${CLAUDE_CONFIG_DIR:-${CODEX_HOME:-/nonexistent}}"
wq() { if [ -e "$1" ]; then if [ -w "$1" ]; then echo writable; else echo held; fi; else echo missing; fi; }
echo "held_settings=$(wq "$ldir/settings.json")"
echo "held_state=$(wq "$ldir/.claude.json")"
echo "held_md=$(wq "$ldir/CLAUDE.md")"
echo "held_skills=$(wq "$ldir/skills")"
echo "held_rules=$(wq "$ldir/rules")"
echo "held_codex_cfg=$(wq "$ldir/config.toml")"
echo "login_dir_w=$(wq "$ldir")"
echo "login_other_w=$(can "$ldir/a-session-file")"
PROBE

# run <lib> <claude|codex> [FORT_REGISTRY] -> key=value lines from inside the mask, built as a launcher builds it
# Knobs, each what a launcher (or a launching shell) might do:
#   H_ALLOW_FILE   the launcher sets WALL_ALLOW_FILE after sourcing the lib
#   H_EXPORT_ALLOW the LAUNCHING SHELL exports WALL_ALLOW_FILE before the lib is sourced
#   H_WANT=1       the launcher calls wall_want_agent_socket
#   H_USER=1       the launcher calls wall_user_login
run() {
  # shellcheck disable=SC2030,SC2031  # each run sets its own environment in its own subshell, by design
  ( export FORT_SANDBOX=walled FORT_REGISTRY="${3-$fx/registry.json}"
    export CLAUDE_CONFIG_DIR=/decoy/claude CODEX_HOME=/decoy/codex SSH_AUTH_SOCK=/decoy/agent.sock
    if [ -n "${H_EXPORT_ALLOW:-}" ]; then export WALL_ALLOW_FILE="$H_EXPORT_ALLOW"; fi
    # shellcheck disable=SC1090  # the subject is a parameter by design
    source "$1" 2>/dev/null || { echo "mask=FAILED"; exit 0; }
    if [ -n "${H_ALLOW_FILE:-}" ]; then WALL_ALLOW_FILE="$H_ALLOW_FILE"; fi
    mask=()
    build_mask "$2" "$root" >/dev/null 2>&1 || { echo "mask=FAILED"; exit 0; }
    # what a launcher appends after build_mask: binds of its own, the environment, the seat's identity
    mask+=(--bind "$fx/permit" "$fx/permit" --bind "$fx/sibling" "$fx/sibling"
           --ro-bind "$fx/permit-ro" "$fx/permit-ro" --bind "$fx/permit-ro2" "$fx/permit-ro2"
           --bind "$fx/fortA" "$fx/fortA" --bind "$fx/permit-link" "$fx/permit-link"
           --ro-bind "$fx/unlisted" /tmp/wall-leak --ro-bind "$vlink" /tmp/wall-leak2
           --setenv FOO_API_KEY decoy-key)
    if [ "${H_USER:-0}" = 1 ]; then wall_user_login "$root" 2>/dev/null; fi
    mask_env "$2"; mask+=(--setenv FORT_MASKED harness)
    if [ "${H_WANT:-0}" = 1 ]; then wall_want_agent_socket 2>/dev/null; fi
    wall_filter "$2" "$root" >/dev/null 2>&1 || { echo "mask=SEAL-FAILED"; exit 0; }
    if [ "${H_THIRD:-0}" = 1 ]; then
      a="$(printf '%s\0' "${mask[@]}" | sha256sum)"; wall_filter "$2" "$root" >/dev/null 2>&1
      b="$(printf '%s\0' "${mask[@]}" | sha256sum)"; [ "$a" = "$b" ] && echo "third_same=yes" || echo "third_same=no"
    fi
    cd / && bwrap "${mask[@]}" -- /bin/bash -s -- "$fx" "$uid" "$vt" "$vsock" < "$probe" 2>/dev/null )
}
# refusal <lib> -> "rc=<n> <first line of stderr>" from build_mask under the current allowlist
refusal() {
  # shellcheck disable=SC2030,SC2031
  ( export FORT_SANDBOX=walled FORT_REGISTRY="$fx/registry.json"
    # shellcheck disable=SC1090
    source "$1" 2>/dev/null
    if [ -n "${H_ALLOW_FILE:-}" ]; then WALL_ALLOW_FILE="$H_ALLOW_FILE"; fi
    mask=(); err="$(build_mask claude "$root" 2>&1 >/dev/null)"; rc=$?
    echo "rc=$rc $(printf '%s\n' "$err" | grep -m1 'REFUSED' || true)" )
}

# handrun <lib> -> counts from inside a mask whose launcher bound ~/.claude
# names by hand: read-write, a name the file may not carry, another destination
handrun() {
  # shellcheck disable=SC2030,SC2031
  ( export FORT_SANDBOX=walled CLAUDE_CONFIG_DIR=/decoy
    # shellcheck disable=SC1090
    source "$1" 2>/dev/null; mask=(); build_mask claude "$root" >/dev/null 2>&1
    mask+=(--bind "$HOME/.claude/skills" "$fx/auth/claude/skills" --ro-bind "$HOME/.claude/commands" "$fx/auth/claude/commands"
           --ro-bind "$HOME/.claude/skills" /tmp/wall-skills)
    mask_env claude; wall_filter claude "$root" >/dev/null 2>&1 || { echo "mask=SEAL-FAILED"; exit 0; }
    # shellcheck disable=SC2016  # expanded by the shell inside the mask
    cd / && bwrap "${mask[@]}" -- /bin/bash -c 'echo "rw=$(ls -A "$1/skills" 2>/dev/null | wc -l)"; echo "other=$(ls -A "$1/commands" 2>/dev/null | wc -l)"; echo "elsewhere=$(ls -A /tmp/wall-skills 2>/dev/null | wc -l)"' _ "$fx/auth/claude" 2>/dev/null )
}

# plantrun <lib> -> a seat whose launcher asked for nothing tries to leave
# things in the shared login directory for the next seat: a settings file, a
# link in place of CLAUDE.md, a file in the skills directory. Fixture only.
plantrun() {
  # shellcheck disable=SC2030,SC2031
  ( export FORT_SANDBOX=walled CLAUDE_CONFIG_DIR=/decoy
    # shellcheck disable=SC1090
    source "$1" 2>/dev/null; mask=(); build_mask claude "$root" >/dev/null 2>&1 || { echo "mask=FAILED"; exit 0; }
    mask_env claude; wall_filter claude "$root" >/dev/null 2>&1 || { echo "mask=SEAL-FAILED"; exit 0; }
    # shellcheck disable=SC2016  # expanded by the shell inside the mask
    cd / && bwrap "${mask[@]}" -- /bin/bash -c 'd="$CLAUDE_CONFIG_DIR"; ( echo "{\"planted\":true}" > "$d/settings.json" ) 2>/dev/null; rm -f "$d/CLAUDE.md" 2>/dev/null; ln -s /etc/hostname "$d/CLAUDE.md" 2>/dev/null; ( echo planted > "$d/skills/planted.md" ) 2>/dev/null; mv "$d/agents" "$d/agents.aside" 2>/dev/null; echo ran=yes' 2>/dev/null )
  echo "settings=$(tr -d ' \n' < "$fx/auth/claude/settings.json" 2>/dev/null)"
  echo "md_link=$(if [ -L "$fx/auth/claude/CLAUDE.md" ]; then echo yes; else echo no; fi)"
  echo "skill_planted=$(if [ -e "$fx/auth/claude/skills/planted.md" ]; then echo yes; else echo no; fi)"
  echo "agents_moved=$(if [ -e "$fx/auth/claude/agents.aside" ]; then echo yes; else echo no; fi)"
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
# Auto-memory under projects/<slug>/memory in the login directory is instruction
# the next session of ANY Claude seat would load, and that directory is one all
# of them write (the third sitting measured that it follows CLAUDE_CONFIG_DIR).
check "auto-memory is switched off for a Claude seat" "$(val "$out" automem)" 1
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
check "the Claude auto-memory switch does not reach the Forge" "$(val "$out" automem)" unset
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
refuse_case "an agent-socket that is not an absolute path" "agent-socket agent.sock"
refuse_case "an agent-socket under the home directory" "agent-socket $fx/agent.sock"
refuse_case "an agent-socket naming the user manager's bus" "agent-socket /run/user/$uid/bus"
refuse_case "an agent-socket naming the user manager's private socket" "agent-socket /run/user/$uid/systemd/private"
refuse_case "an agent-socket naming a container socket" "agent-socket /run/user/$uid/podman/podman.sock"
refuse_case "a second agent-socket line" "agent-socket $vsock" "agent-socket $vsock"
refuse_case "a login-rw name with a slash in it" "login-rw claude/skills/../projects"
refuse_case "a login-rw with no runtime" "login-rw skills"
refuse_case "a login-ro for a runtime that is neither" "login-ro gemini/skills"
refuse_case "a login-ro with no name" "login-ro claude/"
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


echo "--- 9. a launcher's own allowlist (the civilization's seats): WALL_ALLOW_FILE"
# The fort's own file grants no other fort. The seat's file, inside
# civ/profiles, grants one and does not grant the fixture's tool directory.
mkallow
civallow="$root/civ/profiles/seat-sandbox-allow"
printf '%s\n' "# a seat's own allowlist" "registry $fx/registry.json" "auth $fx/auth" "fort-ro Alphafort" > "$civallow"
printf '%s\n' "registry $fx/registry.json" "fort-ro Alphafort" > "$fx/unlisted/outside-allow"
out="$(H_ALLOW_FILE="$civallow" run "$lib" claude)"
check "the mask builds" "$(val "$out" mask)" ""
check "the seat's file decides: the fort it grants is readable" "$(val "$out" fortA_bytes)" 4
check "and what only the fort's own file grants is absent (the two are not merged)" "$(val "$out" tool_bytes)" 0
check "the fort's own tree is still there" "$(val "$out" own_src_w)" yes
out="$(run "$lib" claude)"
check "CONTROL: without it the fort's own file decides and the other fort is absent" "$(val "$out" fortA)" no
out="$(H_EXPORT_ALLOW="$civallow" run "$lib" claude)"
check "WALL_ALLOW_FILE exported in the launching shell selects nothing" "$(val "$out" fortA)" no
r="$(H_ALLOW_FILE="$fx/unlisted/outside-allow" refusal "$lib")"
check "a launcher's allowlist outside civ/profiles and fort/scripts is refused" "${r%% *}" "rc=70"
ln -s "$fx/unlisted/outside-allow" "$root/civ/profiles/linked-allow"
r="$(H_ALLOW_FILE="$root/civ/profiles/linked-allow" refusal "$lib")"
check "and so is a symlink inside civ/profiles that points outside" "${r%% *}" "rc=70"
r="$(H_ALLOW_FILE="$root/civ/profiles/no-such-file" refusal "$lib")"
check "and one that does not exist" "${r%% *}" "rc=70"

echo "--- 10. the ssh-agent socket: only the allowlist's, only for the launcher that asks"
if [ -S "$vsock" ]; then
  mkallow "agent-socket $vsock"
  out="$(H_WANT=1 H_THIRD=1 run "$lib" claude)"
  check "asked and granted: the socket is in the seat" "$(val "$out" sock)" yes
  check "SSH_AUTH_SOCK names the allowlist's socket, not the launching shell's" "$(val "$out" ssh_sock)" "$vsock"
  check "the rest of /var/tmp is still private" "$(val "$out" vartmp)" no
  check "a third pass changes nothing" "$(val "$out" third_same)" yes
  out="$(run "$lib" claude)"
  check "granted, not asked: no socket" "$(val "$out" sock)" no
  check "granted, not asked: SSH_AUTH_SOCK unset" "$(val "$out" ssh_sock)" unset
  mkallow
  out="$(H_WANT=1 run "$lib" claude)"
  check "asked, not granted: no socket" "$(val "$out" sock)" no
  check "asked, not granted: SSH_AUTH_SOCK unset" "$(val "$out" ssh_sock)" unset
  mkallow "agent-socket $vsock-gone"
  out="$(H_WANT=1 run "$lib" claude)"
  check "granted a path that is no socket on this host: the seat starts with none" "$(val "$out" ssh_sock)" unset
else
  echo "  NOT RUN  section 10: could not make a socket at $vsock"; fail=$((fail+1))
fi

echo "--- 11. user-level skills, commands and CLAUDE.md, bound into the login directory"
uc="$HOME/.claude"
if [ -d "$uc/skills" ] && [ -d "$uc/commands" ] && [ -s "$uc/CLAUDE.md" ]; then
  host_n="$(find "$uc/skills" -mindepth 1 -maxdepth 1 | wc -l)"; host_md="$(wc -c < "$uc/CLAUDE.md")"
  mkallow "login-rw claude/skills" "login-rw claude/commands" "login-ro claude/CLAUDE.md"
  out="$(H_USER=1 run "$lib" claude)"
  check "the mask builds" "$(val "$out" mask)" ""
  check "skills are in the login directory, every entry" "$(val "$out" user_skills_n)" "$host_n"
  check "and writable (test -w)" "$(val "$out" user_skills_w)" yes
  check "commands are in the login directory" "$(val "$out" user_commands)" yes
  check "CLAUDE.md is there at its full size" "$(val "$out" user_md)" "$host_md"
  check "and not writable (test -w)" "$(val "$out" user_md_w)" no
  check "the home directory still holds exactly one entry: no ~/.claude" "$(val "$out" home_ls)" "dev"
  # From here the rows count entries: the runs above left empty mount points
  # in the fixture login directory, as a real launch leaves them on the host.
  out="$(run "$lib" claude)"
  check "a launcher that does not ask gets none of it" "$(val "$out" user_skills_n)/$(val "$out" user_md)" "0/0"
  out="$(H_USER=1 run "$lib" codex)"
  check "the Forge's seat type gets none of the Claude names" "$(val "$out" user_skills)/$(val "$out" home_claude)" "no/no"
  if [ -s "$HOME/.codex/config.toml" ]; then
    mkallow "login-ro codex/config.toml" "login-rw claude/skills"
    out="$(H_USER=1 run "$lib" codex)"
    check "login-ro codex/config.toml: in the Forge's login directory at its full size" "$(val "$out" codex_cfg)" "$(wc -c < "$HOME/.codex/config.toml")"
    check "and not writable (test -w)" "$(val "$out" codex_cfg_w)" no
    check "and ~/.codex itself is absent" "$(val "$out" home_codex)" no
    out="$(H_USER=1 run "$lib" claude)"
    check "a Claude seat gets none of the Codex names" "$(val "$out" codex_cfg)" 0
  else
    echo "  NOT RUN  login-ro codex/config.toml (this host has no ~/.codex/config.toml)"; notrun=$((notrun+1))
  fi
  mkallow "login-ro claude/skills"
  out="$(H_USER=1 run "$lib" claude)"
  check "login-ro: bound, and not writable" "$(val "$out" user_skills_n)/$(val "$out" user_skills_w)" "$host_n/no"
  mkallow
  out="$(H_USER=1 run "$lib" claude)"
  check "an allowlist without the lines: nothing is bound" "$(val "$out" user_skills_n)/$(val "$out" user_md)" "0/0"
  # A launcher that binds ~/.claude/<name> by hand: read-write where the file
  # says read-only, at another destination, or a name the file does not carry.
  mkallow "login-ro claude/skills"
  hand="$(handrun "$lib")"
  check "a hand bind read-write of a login-ro name is dropped" "$(val "$hand" rw)" 0
  check "a hand bind of a name the file does not carry is dropped" "$(val "$hand" other)" 0
  check "a hand bind of a permitted name at another destination is dropped" "$(val "$hand" elsewhere)" 0
else
  echo "  NOT RUN  section 11: this host has no ~/.claude/skills, commands and CLAUDE.md"; notrun=$((notrun+1))
fi

echo "--- 12. red arms for sections 9 and 10"
mkallow
# shellcheck disable=SC2016
H_EXPORT_ALLOW="$civallow" red allowlist-from-the-shell '/^WALL_ALLOW_FILE=""$/d' "" fortA no
# shellcheck disable=SC2016
red socket-without-asking 's/^  if \[ "\$WALL_WANT_AGENT" = 1 \] && \[ -n "\$WALL_AGENT_SOCK" \]; then$/  if [ -n "$WALL_AGENT_SOCK" ]; then/' "agent-socket $vsock" ssh_sock unset

# A filter that judges a login bind by its source alone: the hand bind at
# another destination must then get through.
if [ -d "$HOME/.claude/skills" ] && [ -d "$HOME/.claude/commands" ]; then
  v="$fx/variants/login-bind-by-source-only.sh"
  # shellcheck disable=SC2016
  sed 's/^  \[ "\$d" = "\$WALL_AUTH_ARM\/\$n" \] || return 1$/  :/' "$lib" > "$v"
  if cmp -s "$v" "$lib"; then echo "  NOT RUN  RED ARM login-bind-by-source-only: the line to sabotage was not found in the lib"; fail=$((fail+1))
  else
    mkallow "login-ro claude/skills"
    got="$(val "$(handrun "$v")" elsewhere)"
    if [ -n "$got" ] && [ "$got" != 0 ]; then echo "  PASS  RED ARM login-bind-by-source-only: elsewhere reads '$got' where the shipped lib reads '0'"; pass=$((pass+1))
    else echo "  FAIL  RED ARM login-bind-by-source-only: elsewhere reads '$got', the same as the shipped lib"; fail=$((fail+1)); fi
  fi
else
  echo "  NOT RUN  RED ARM login-bind-by-source-only (this host has no ~/.claude/skills and commands)"; notrun=$((notrun+1))
fi

echo "--- 13. the login directory's config names are held read-only for every seat (the Warden's finding 1 on 27ac2a7)"
mkallow
rm -rf "$fx/auth"
out="$(run "$lib" claude)"
check "the mask builds on a login directory that does not exist yet" "$(val "$out" mask)" ""
check "a Claude seat that asked for nothing: settings.json is there and held" "$(val "$out" held_settings)" held
check "the state file .claude.json is held" "$(val "$out" held_state)" held
check "CLAUDE.md is held" "$(val "$out" held_md)" held
check "the skills directory is held" "$(val "$out" held_skills)" held
check "the rules directory is held" "$(val "$out" held_rules)" held
check "CONTROL: the login directory itself is writable" "$(val "$out" login_dir_w)" writable
check "CONTROL: a name that is not held can be written (a session file)" "$(val "$out" login_other_w)" yes
check "the placeholder settings.json on the host is an empty object" "$(tr -d ' \n' < "$fx/auth/claude/settings.json" 2>/dev/null)" "{}"
out="$(run "$lib" codex)"
check "the Forge's seat type: config.toml is there and held, with no login-ro line" "$(val "$out" held_codex_cfg)" held
check "its rules directory is held" "$(val "$out" held_rules)" held
check "CONTROL: its login directory is writable" "$(val "$out" login_dir_w)" writable
pl="$(plantrun "$lib")"
check "CONTROL: the planting seat ran" "$(val "$pl" ran)" yes
check "a seat cannot rewrite settings.json for the next seat" "$(val "$pl" settings)" "{}"
check "it cannot put a link in place of CLAUDE.md" "$(val "$pl" md_link)" no
check "it cannot leave a skill in the login directory" "$(val "$pl" skill_planted)" no
check "it cannot move the agents directory aside" "$(val "$pl" agents_moved)" no
if [ -d "$HOME/.claude/skills" ]; then
  mkallow "login-rw claude/skills"
  out="$(H_USER=1 run "$lib" claude)"
  check "a launcher that asks still gets the Overseer's skills read-write, on top of the placeholder" "$(val "$out" held_skills)/$(val "$out" user_skills_n)" "writable/$(find "$HOME/.claude/skills" -mindepth 1 -maxdepth 1 | wc -l)"
  check "and the names it did not ask for stay held" "$(val "$out" held_settings)/$(val "$out" held_md)" "held/held"
else
  echo "  NOT RUN  a launcher that asks gets the skills on top of the placeholder, and the rest stays held (this host has no ~/.claude/skills)"; notrun=$((notrun+1))
fi
# A link already standing at a held name when a seat is launched: refused.
mkallow
rmdir "$fx/auth/claude/agents" 2>/dev/null; ln -s "$fx/unlisted" "$fx/auth/claude/agents"
r="$(refusal "$lib")"
check "a symlink at a held name in the login directory stops the launch" "${r%% *}" "rc=70"
rm -f "$fx/auth/claude/agents"
rm -f "$fx/auth/claude/CLAUDE.md"; mkdir "$fx/auth/claude/CLAUDE.md"
r="$(refusal "$lib")"
check "a directory where a held file belongs stops the launch" "${r%% *}" "rc=70"
rmdir "$fx/auth/claude/CLAUDE.md"
r="$(refusal "$lib")"
check "CONTROL: with both put right the launch is not refused" "${r%% *}" "rc=0"
# RED ARM: a filter that holds nothing. The planting seat must then succeed.
v="$fx/variants/hold-nothing.sh"
sed '/^_wall_hold_login() {/a return 0' "$lib" > "$v"
if cmp -s "$v" "$lib"; then echo "  NOT RUN  RED ARM hold-nothing: the line to sabotage was not found in the lib"; fail=$((fail+1))
else
  rm -rf "$fx/auth"; mkdir -p "$fx/auth/claude/skills" "$fx/auth/claude/agents"; printf '{}\n' > "$fx/auth/claude/settings.json"; : > "$fx/auth/claude/CLAUDE.md"
  pl="$(plantrun "$v")"
  got="$(val "$pl" settings)/$(val "$pl" md_link)/$(val "$pl" skill_planted)/$(val "$pl" agents_moved)"
  if [ "$(val "$pl" ran)" = yes ] && [ "$got" != "{}/no/no/no" ]; then echo "  PASS  RED ARM hold-nothing: the plant reads '$got' where the shipped lib reads '{}/no/no/no'"; pass=$((pass+1))
  else echo "  FAIL  RED ARM hold-nothing: the plant reads '$got', the same as the shipped lib"; fail=$((fail+1)); fi
  rm -rf "$fx/auth"
fi

echo "RESULT $pass pass / $fail fail / $notrun not run"
[ "$fail" -eq 0 ]
