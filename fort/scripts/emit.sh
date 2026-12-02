#!/bin/bash
# Manyhalls event emitter — append-only stream for the future fortress visualizer.
# Usage: emit.sh <category> <detail> [-a actor] [-s seat] [-t target] [-p payload-json] [-T iso-timestamp]
# Works from the main checkout AND from any worktree (all append to the main repo's stream).
set -euo pipefail

usage() {
  echo "emit.sh: usage: emit.sh <category> <detail> [-a actor] [-s seat] [-t target] [-p payload-json] [-T iso-timestamp]" >&2
}

if [ "$#" -lt 2 ]; then
  usage
  exit 2
fi

category="$1"; detail="$2"; shift 2
if [[ -z "$category" || "$category" == -* ]]; then
  echo "emit.sh: category must not be empty or begin with '-'" >&2
  usage
  exit 2
fi
if [[ "$detail" == -* ]]; then
  echo "emit.sh: detail must not begin with '-'" >&2
  usage
  exit 2
fi

actor="harness"; seat=""; target=""; payload="null"; ts="$(date -Is)"
# Keep getopts' conventional `--` terminator: the residual-argument check below
# still rejects anything after it, so it cannot bypass this positional contract.
while getopts "a:s:t:p:T:" opt; do
  case $opt in
    a) actor="$OPTARG";; s) seat="$OPTARG";; t) target="$OPTARG";;
    p) payload="$OPTARG";; T) ts="$OPTARG";;
    *) echo "emit.sh: unknown flag" >&2; exit 2;;
  esac
done
shift "$((OPTIND - 1))"
if [ "$#" -ne 0 ]; then
  echo "emit.sh: unexpected argument: $1" >&2
  usage
  exit 2
fi
# WHICH STREAM: the one of the fort THIS FILE lives in, never the one the
# caller happens to be standing in (fortkit-i71p.2, 2026-12-02; brought from
# Scionhall, scionhall-7cl.60). Until this date the emitter asked git about the
# working directory, so a launcher of this fort started from another fort's
# directory wrote this fort's citizens into that fort's record. That is the
# oldest recorded incident in this civilization (fortkit-nvk) and it recurred
# on 2026-10-02. Asking git about this file's own directory still gives the
# MAIN repo root when the copy that runs is in a linked worktree.
# THE CALLER'S GIT VARIABLES ARE DROPPED for this one question (the Warden,
# finding 3 on 2b10f27): with GIT_DIR exported, git answers about that
# repository whatever -C says. Measured by her: an absolute GIT_DIR naming
# another fort sent this fort's line there, and a relative one sent it to the
# fallback. Nothing in this fort exports them; a git hook would.
# scripts/emit-harness.sh runs this file from another repository, from a
# directory that is no repository, from a worktree, through a symlink, and
# with GIT_DIR naming another repository.
here="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
gitcommon=$(env -u GIT_DIR -u GIT_WORK_TREE -u GIT_COMMON_DIR git -C "$here" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || echo "/home/justin/dev/fortkit/.git")
mainroot="$(cd "$(dirname "$gitcommon")" && pwd)"
dir="$mainroot/fort/events"
mkdir -p "$dir"
file="$dir/events-$(date -d "$ts" +%F 2>/dev/null || date +%F).jsonl"
line=$(jq -nc --arg ts "$ts" --arg actor "$actor" --arg seat "$seat" \
  --arg category "$category" --arg target "$target" --arg detail "$detail" \
  --argjson payload "$payload" \
  '{ts:$ts, actor:$actor, seat:(if $seat=="" then null else $seat end),
    category:$category, target:(if $target=="" then null else $target end),
    detail:$detail, payload:$payload}')
( flock -x 9; printf '%s\n' "$line" >&9 ) 9>>"$file"
