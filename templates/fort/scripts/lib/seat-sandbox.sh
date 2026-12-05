#!/bin/bash
# Shared kernel-mask builder for seat launchers. Source this, call build_mask,
# then run: bwrap "${mask[@]}" -- <your command>
#
# MODE IS 0644 AND THAT IS THE DECISION, NOT AN OVERSIGHT (fortkit-n3bk finding
# 7, decided by the E8 sitting 2026-08-13). This file is SOURCED, never executed:
# no caller invokes it as a program, so the executable bit would grant a way to
# run it that nothing needs. All three forts' copies measured -rw-r--r-- on
# 2026-08-13, so there is no single-file mode change to explain and the gate-1
# escalation class the finding invoked does not apply. The shebang is kept for
# editors and ShellCheck, which is why it looks executable and is not.
#
# WHY THIS EXISTS (Proofdelve 21f.3/21f.5/21f.8, civilization cycle 4):
# Permission rules in both harnesses match the TEXT of a command, so a deny
# rule binds a SPELLING, not a file — measured six-for-six against obfuscated
# path forms (.e"n"v, .[e]nv, .??v all reach the same inode, none bind a rule).
# bwrap masks the inode. Every spelling of a masked path, including ones nobody
# has thought of, reads empty. That is why the kernel layer is the boundary and
# the deny lists are convenience.
#
# A masked FILE reads as EMPTY-AND-SUCCESSFUL, not as an error; on SELinux hosts
# the /dev/null bind may instead yield EACCES. Probes must assert byte counts and
# accept either outcome — never trust an "access denied" narration from a model.
#
# Usage:  build_mask <seat-type> <repo-root> [--env-root <path>] [--rw-tree <path>]
#                    [--mask-file <path>] [--mask-ssh-auth-sock] [extra-ro-path ...]
#   seat-type: "codex" (Forge) or "claude" (Mayor, Warden)
#   --rw-tree: a SECOND writable checkout (a worktree). Grants it AND applies
#              every enforcement carve-out to it. See fortkit-1q9 below.
#   --mask-file: a caller-specific path to mask to /dev/null, joining MASK_FILES
#              so it is bound in the correct pass. For deltas the shared list
#              cannot know — Proofdelve's deploy scripts, which its charter gate 3
#              keeps out of every agent's hands, in both the root and the worktree
#              copy. An extra-ro-path would leave such a file READABLE; this makes
#              it read empty. Added by fortkit-52vf.10 for the forge.sh port,
#              deliberately as a parameter rather than a second copy of the logic.
#              TAKES A FILE, AND SILENTLY IGNORES A DIRECTORY (Warden finding 7
#              on fortkit-52vf.10): the bind site tests [ -e ] && [ ! -d ],
#              correctly — MASK_FILES also carries sockets, and `--ro-bind
#              /dev/null <dir>` ABORTS BWRAP so no seat launches anywhere — but
#              a caller passing a directory therefore gets no mask AND no
#              output. That is the same silent-gap class this file discloses at
#              length for the secret sweep below; pass directories as
#              extra-ro-paths, or add them to MASK_DIRS.
# Each seat type keeps its OWN runtime's credentials readable — masking them
# breaks the launch outright — and masks the other runtime's entirely.

# fort_posture <root> -- THE ONE RULE FOR WHICH POSTURE IS IN EFFECT
# (the Warden's finding 1 on fortkit-awlc 5e85d93+60b6a5e, 2026-11-24).
# FORT_SANDBOX, when set, overrides the one word in fort/scripts/sandbox-posture;
# with neither, the posture is full. Prints the word and judges nothing:
# build_mask refuses an unknown one.
#
# Until this function there were two rules. build_mask let the variable
# override the file. The launchers turned their secrets-only grants on when the
# file OR the variable said secrets-only. So FORT_SANDBOX=full over a
# secrets-only file built full masks while the Warden still ran with
# bypassPermissions and Codex still ran with its own sandbox off: a posture
# that is neither, and one the smokes and the probe would have mislabelled.
# Every launcher, both smokes and the boundary probe now ask here.
# seat_dolt_config: bd's embedded Dolt needs ~/.dolt/config_global.json TO
# EXIST (fortkit-i71p.5, Regent sitting 2026-12-04). Measured that day from the
# Forge's kernel mask under `full`, three arms: the host's own directory, which
# holds that one two-byte file, read-only: bd answers. An EMPTY read-only
# directory in its place: bd fails ("failed to load database configuration ...
# open ~/.dolt/config_global.json-<n>"), because Dolt tries to create the file
# and cannot. A read-only directory holding a file that says {}: bd answers.
# So a seat does not need the directory writable; it needs the file there.
# On this host it has been there since 2026-08-03, which is why bd works from
# every mask in every posture today. On a host where bd has never run outside
# a mask it is absent: under `full` the home is read-only, under `walled` the
# allowlist's `ro ~/.dolt` grants a path with nothing in it, and the first bd
# call in a seat fails with "database not found". The launcher runs on the
# host, so it makes the file Dolt would have made. An existing file is never
# touched. The bead asked for DOLT_ROOT_PATH pointed at a per-worktree
# directory (Scionhall's fix, written when its Forge's home was empty and no
# grant existed); this needs no new variable in any runtime's shell policy and
# covers every seat, not the Forge alone.
seat_dolt_config() {
  local dc="$HOME/.dolt/config_global.json"
  [ -e "$dc" ] && return 0
  if mkdir -p "$HOME/.dolt" 2>/dev/null && printf '{}' > "$dc" 2>/dev/null; then
    echo "seat-sandbox: created $dc ({}), which bd's embedded Dolt needs and this host did not have (fortkit-i71p.5)" >&2
  else
    echo "seat-sandbox: WARNING: $dc is absent and could not be created here; bd will fail inside this seat with 'database not found' until it exists (run any bd command once on the host)" >&2
  fi
  return 0
}

fort_posture() {
  local fp_root="$1" fp="${FORT_SANDBOX:-}"
  if [ -z "$fp" ] && [ -r "$fp_root/fort/scripts/sandbox-posture" ]; then
    fp="$(head -1 "$fp_root/fort/scripts/sandbox-posture" | tr -d '[:space:]')"
  fi
  printf '%s\n' "${fp:-full}"
}

# OUTPUT: sets the global array `mask` (consumers declare mask=() before sourcing).
# shellcheck disable=SC2034  # mask is consumed by the sourcing script
build_mask() {
  local seat="$1" root="$2"; shift 2
  # SANDBOX POSTURE (Overseer experiment, 2026-10-26, Regent docket
  # fort/annals/regent-docket-2026-10-26-secrets-only.txt). One switch, read
  # from fort/scripts/sandbox-posture (inside the kernel-read-only fort/scripts,
  # so no seat can flip its own posture) and overridable by FORT_SANDBOX in the
  # launching environment. Values:
  #   full          today's mask, byte for byte (the default).
  #   secrets-only  the seat gets the host: the Docker socket, a writable
  #                 $HOME and checkouts, the shared /tmp,
  #                 the network. STILL MASKED: the user manager's sockets
  #                 (systemd --user is a host escape, unneeded), every secret spelling
  #                 (SECRET_GLOBS), ~/.netrc ~/.npmrc ~/.git-credentials, the
  #                 credential dirs (MASK_DIRS: ~/.ssh ~/.aws ~/.azure
  #                 ~/.config/gh ~/.docker ~/.config/git), and every caller
  #                 --mask-file (the Keep signing token, the deploy scripts).
  #   walled        the mask of full, then wall_filter (below build_mask): the
  #                 home directory is an empty tmpfs and a seat sees only what
  #                 fort/scripts/sandbox-allow grants (fortkit-i71p.8).
  # Anything else is refused loudly: an unknown posture must not launch.
  local posture; posture="$(fort_posture "$root")"
  case "$posture" in
    full|secrets-only|walled) ;;
    *) echo "build_mask: unknown sandbox posture '$posture' (want full, secrets-only or walled)" >&2; return 2 ;;
  esac
  echo "seat-sandbox: posture=$posture seat=$seat" >&2
  local CODEX_DIR_RW=0
  local mask_ssh_auth_sock=0
  local extra_ro=() env_roots=("$root") rw_trees=("$root") mask_files_extra=() rw_tmp=()
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --env-root)
        [ "$#" -ge 2 ] || { echo "build_mask: --env-root requires a path" >&2; return 2; }
        env_roots+=("$2")
        shift 2
        ;;
      --rw-tree)
        # fortkit-1q9. A declared tree is BOTH granted and protected: it joins
        # RW_PATHS, every RO carve-out below is computed for it, and its secrets
        # are swept like the root's. Declaring one also NARROWS the caller —
        # see the $root-worktrees grant at RW_PATHS.
        [ "$#" -ge 2 ] || { echo "build_mask: --rw-tree requires a path" >&2; return 2; }
        rw_trees+=("$2")
        env_roots+=("$2")
        shift 2
        ;;
      --mask-file)
        [ "$#" -ge 2 ] || { echo "build_mask: --mask-file requires a path" >&2; return 2; }
        mask_files_extra+=("$2")
        shift 2
        ;;
      --rw-tmp)
        # Proofdelve ForgeOs-u65j.5. A path under /tmp that must survive the per-seat
        # tmpfs. /tmp is private per seat so build servers cannot be shared
        # across mount namespaces; anything a LAUNCHER puts in /tmp and the
        # SEAT must still see -- the Warden's scratch cwd -- is declared here.
        [ "$#" -ge 2 ] || { echo "build_mask: --rw-tmp requires a path" >&2; return 2; }
        rw_tmp+=("$2")
        shift 2
        ;;
      --mask-ssh-auth-sock)
        mask_ssh_auth_sock=1
        shift
        ;;
      *)
        extra_ro+=("$1")
        shift
        ;;
    esac
  done
  local uid; uid="$(id -u)"
  local wall_sweep=()
  # walled (fortkit-i71p.8): another fort that this fort's allowlist grants
  # read-only joins extra_ro here, so the secret sweep below covers it and it is
  # bound read-only exactly as a caller's extra tree is. An allowlist that
  # cannot be read stops the launch.
  if [ "$posture" = walled ]; then
    wall_allow_load "$root" || return 70
    extra_ro+=("${WALL_FORT_RO[@]}")
    # A plain ro or rw grant is swept for secret spellings as a tree is (the
    # Warden's finding 3): the filter binds it before the masks, so they hold.
    wall_sweep=("${WALL_RO[@]}" "${WALL_RW[@]}")
  fi

  local MASK_FILES=(
    "$HOME/.netrc" "$HOME/.npmrc" "$HOME/.git-credentials"
    /var/run/docker.sock /run/docker.sock "/run/user/$uid/docker.sock"
    "/run/user/$uid/podman/podman.sock"
    # THE USER MANAGER'S THREE DOORS (fortkit-y7no, ported here as
    # Proofdelve ForgeOs-tq8s, 2026-09-18). The lib binds `--bind / /` and inverts only
    # $HOME, so /run/user/$uid was never masked and mask_env forwards
    # XDG_RUNTIME_DIR: from inside every seat mask, `systemd-run --user`
    # started an UNMASKED host process that saw the host's mount table, read
    # the inode-masked secret at its full byte count and could write
    # fort/scripts (measured 2026-09-10, both arms). Every kernel guarantee
    # below is void for a seat that runs that one command. Three sockets, not
    # one: with `bus` alone masked, systemd-run is refused but `systemctl
    # --user` still reaches the manager through systemd/private (measured
    # 2026-09-18: "degraded" came back), and io.systemd.Manager is the varlink
    # door beside it. All three masked: systemd-run, systemctl and busctl fail
    # "Connection refused" by the kernel, and both runtimes still launch
    # (claude -p and codex exec each answered a one-word prompt, rc 0). The
    # tool-layer denies of Proofdelve ForgeOs-4778 (Bash(systemd-run*), the ~/.codex
    # rules file) are now belt over this boundary; they bind the command word
    # only, and /usr/bin/systemd-run or a compound shell line passed them.
    "/run/user/$uid/bus"
    "/run/user/$uid/systemd/private"
    "/run/user/$uid/systemd/io.systemd.Manager"
  )
  if [ "$posture" = secrets-only ]; then
    # The Docker sockets are granted on purpose (the experiment). The user
    # manager's three doors STAY masked: no workflow needs systemd --user, and
    # from inside a mask it starts an UNMASKED host process (measured
    # 2026-09-10), which would void every secret mask below. Docker carries the
    # same power (a bind mount reaches any path); that residual is accepted
    # for the experiment and held by prose (the launchers' posture paragraph).
    MASK_FILES=("$HOME/.netrc" "$HOME/.npmrc" "$HOME/.git-credentials"
                "/run/user/$uid/bus" "/run/user/$uid/systemd/private"
                "/run/user/$uid/systemd/io.systemd.Manager")
  fi
  # Secret files, by the BOTH-LISTS rule: anything added to a policy deny list
  # belongs here too.
  #
  # fortkit-2kub: masking by ENUMERATED SPELLING, and the spelling list is the
  # whole defect. The mask bound one path per secret; an editor's swap or backup
  # file is a DIFFERENT path holding the same buffer. Observed 2026-08-11 18:25
  # in the Proofdelve tree: ..env.staging.local.kate-swp, 768 bytes, readable —
  # it begins with TWO dots, so `.env*` never matched it. Ruled in scope by the
  # Overseer under threat 1 (agent accident), not the human-adversary exemption.
  # One pattern per line so each spelling is greppable and a new editor is a
  # one-line addition.
  #
  # TWO RESIDUALS, STATED RATHER THAN GLOSSED:
  #  1. THESE GLOBS EXPAND AT LAUNCH. A residue file created after the mask is
  #     built is NOT masked for that session's lifetime. (The comment here used
  #     to claim a fort acquiring a new .env* was covered "on arrival"; that is
  #     true only of the next launch, and it overstated the guarantee.)
  #  2. Enumeration cannot be complete against an editor nobody has enumerated.
  #     The complementary controls are fortkit-ks3t (gitignore every residue
  #     spelling) and not opening .env* in an editor inside a fort checkout.
  local SECRET_GLOBS=(
    '.env*'        # canonical
    '..env*'       # Kate swap for a dotfile: ..env.staging.local.kate-swp
    '.#*env*'      # Emacs lock file
    '#*env*#'      # Emacs autosave
    '.*env*.sw?'   # vim swap for a dotfile: ..env.staging.local.swp, .envrc.swp
    '*env*~'       # editor backup copies
  )
  # DEPTH (Proofdelve ForgeOs-k47, 2026-09-18). This used to be two shell globs, "$x"/$g
  # and "$x"/*/$g, so the guarantee was depth <= 2 from each root and a
  # web/src/.env.local was readable in every seat (Warden finding 5 on 01l;
  # probe-boundaries.sh's tier-3 decoys sit three deep for that reason). It is
  # now a bounded find: every regular file (symlinks to one included, as -f
  # followed them) at depth <= 4 below each of env_roots and extra_ro whose
  # NAME matches one of the spellings above, pruning only .git and
  # node_modules. Four from the fort root reaches src/<proj>/<dir>/.env* and
  # web/src/<dir>/.env*; from a $root-worktrees root it reaches three deep
  # inside each worktree. Measured cost on this host: 14 ms over the root plus
  # seventeen worktrees. Anything deeper than four is the stated residual and
  # is what fortkit-ks3t's gitignore control and "never open .env* in an editor
  # inside a fort checkout" are for. DEDUPED across roots (Warden finding 7 on
  # 01l): warden.sh passes $root as extra_ro as well as the env root, and the
  # old loop bound every secret under it to /dev/null twice.
  local f x g seen_key
  local -A secret_seen=()
  local -a name_args=()
  for g in "${SECRET_GLOBS[@]}"; do
    [ "${#name_args[@]}" -gt 0 ] && name_args+=(-o)
    name_args+=(-name "$g")
  done
  for x in "${env_roots[@]}" "${extra_ro[@]}" "${wall_sweep[@]}"; do
    [ -d "$x" ] || continue
    while IFS= read -r -d '' f; do
        # [ -f ], NOT [ -e ] (fortkit-faka finding 5, Warden Ilva Trueglass).
        # Two of the six spellings above — *env*~ and #*env*# — do NOT begin
        # with a dot, so they match ordinary names. A DIRECTORY called
        # environments~ satisfied [ -e ] and joined MASK_FILES, and
        # `--ro-bind /dev/null <directory>` ABORTS BWRAP: the failure mode was
        # NO SEAT LAUNCHES ANYWHERE, arriving through the 2kub fix rather than
        # through the mask it was fixing. Latent when found — no such path
        # existed in any fort — and one character class to close. A secret is a
        # regular file, and -f follows symlinks, so a symlinked secret is still
        # swept.
        # DISCLOSED RESIDUAL (fortkit-n3bk finding 6, E8 2026-08-13): -f trades
        # a loud abort for a SILENT GAP in one case. A DIRECTORY whose name
        # matches a secret glob is now skipped instead of aborting the launch —
        # which is the right trade, because the abort took down every seat in
        # the civilization — but it is then simply UNMASKED, and no line of
        # output says so. A directory called `environments~` or `.env.d` holding
        # secret files was therefore readable inside every mask. CLOSED TO DEPTH
        # FOUR by the find above (Proofdelve ForgeOs-k47): it descends into such a
        # directory and sweeps the files whose own names match, at the launch
        # cost measured there. A directory of secrets whose FILE names match no
        # spelling (`.env.d/staging`) is still the residual, stated here.
        [ -f "$f" ] || continue
        seen_key="$f"; [ -n "${secret_seen[$seen_key]:-}" ] && continue
        secret_seen[$seen_key]=1
        MASK_FILES+=("$f")
    done < <(find "$x" -maxdepth 4 \( -name .git -o -name node_modules \) -prune -o -xtype f \( "${name_args[@]}" \) -print0 2>/dev/null)
  done
  if [ "$mask_ssh_auth_sock" = "1" ]; then
    MASK_FILES+=("${SSH_AUTH_SOCK:-/nonexistent}")
    # AND THE AGENT SOCKETS THAT EXIST WHETHER OR NOT THE LAUNCHING SHELL NAMES ONE
    # (Regent sitting 2026-11-20, fortkit-awlc). The line above masks the path in
    # SSH_AUTH_SOCK. A launcher started from an environment without that
    # variable (cron, a login with no agent, a unit whose manager does not carry
    # it) masked nothing, and the agent's socket is a fixed, guessable path.
    # Measured from the Forge's mask on this host: launched with the variable,
    # the agent refuses; launched without it, /run/user/<uid>/ssh-agent.socket
    # answers and lists an identity, so the unattended seat could set the
    # variable itself and push. The well-known per-user sockets are masked by
    # path; each is existence-guarded like every other mask.
    local agent_sock agent_run="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
    for agent_sock in "$agent_run/ssh-agent.socket" "$agent_run/keyring/ssh" "$agent_run/gcr/ssh" \
                      "$agent_run/gnupg/S.gpg-agent.ssh" "$agent_run/openssh_agent"; do
      MASK_FILES+=("$agent_sock")
    done
  fi
  # Caller-declared masks (--mask-file). Joined here so they ride the same
  # existence-guarded bind pass as every other MASK_FILES entry, and are
  # therefore placed LAST per the ordering invariant — a caller appending its
  # own --ro-bind after build_mask returns would get that ordering by luck.
  MASK_FILES+=("${mask_files_extra[@]}")

  local MASK_DIRS=("$HOME/.ssh" "$HOME/.aws" "$HOME/.azure" "$HOME/.config/gh" "$HOME/.docker" "$HOME/.config/git")
  # ~/.azure joined this list under Regent edict 2026-10-15 (Proofdelve ForgeOs-mbv54 item
  # C, closes Proofdelve ForgeOs-89uq): it holds msal_token_cache.json, the live access and
  # refresh tokens for the subscription that owns staging, and was READABLE from
  # The Mayor, Forge and Warden while ~/.aws beside it was masked (measured with
  # test -r from all three postures that day). No seat needs it: a staging
  # deploy runs on the host through the airlock, and its deploy script
  # refuses under FORT_MASKED anyway. Masked the way ~/.aws is, an empty tmpfs:
  # the directory still resolves and nothing in it does.
  # Cycle 7 (Overseer edict 2026-08-08, Proofdelve ForgeOs-8c9 / fortkit-i4y): charter and
  # seat files moved OUT of the kernel mask to a prose gate — charter prose
  # binds a session only through its own reading of it, and amendments now ride
  # a bead with the Overseer's approval and a charter.amended event, with drift
  # made visible by events-in-git and routine push. The ENFORCEMENT layer
  # tightens instead: write access follows execution context. fort/scripts
  # executes on the HOST (launchers, emit.sh in its launcher role, the probe
  # suites, watch-push-drift.sh in cron), so a seat that can edit it is editing
  # code that runs unmasked at the next launch. Since cycle 13 (fortkit-52vf.9,
  # Shape B; the verify.sh re-grant this sentence once described was retired
  # there, Proofdelve ForgeOs-zi46): fort/scripts is a WHOLE-DIRECTORY read-only bind with
  # no exception, fort/scripts/verify.sh is a read-only shim, and the verifier
  # this fort evolves is scripts/verify-impl.sh -- writable to the Mayor,
  # read-only to the Forge by the codex carve-out below, read-only to the
  # Warden because she binds her whole checkout. .git/config and .git/hooks
  # are host-executed the same way —
  # hooks fire unmasked on the Overseer's next commit, and core.hooksPath
  # repoints them (fortkit-cqc, same class as the .beads hooks below). r2
  # correction (Warden 8c9 finding 3): forge.sh does NOT carry these binds —
  # its probe 20 passes because Landlock keeps the main .git outside the
  # Forge's writable scope; this lib had no guard at all until cycle 7.
  #
  # fortkit-1q9: these are computed PER WRITABLE TREE, not once for $root.
  # RW_PATHS grants more than one checkout, and until this every cycle-7
  # protection applied to exactly one of them — so a seat could obtain a
  # writable copy of the whole enforcement layer one directory sideways, edit a
  # launcher there, and let the Mayor's ordinary merge carry it to $root.
  # RESIDUAL, DELIBERATE: a tree created AFTER the mask is built cannot be
  # carved (same launch-time truth as the secret globs above), which is why the
  # answer is declared trees plus a narrowed $root-worktrees grant rather than
  # iterating whatever worktrees happen to exist.
  local RO_PATHS=() RW_CARVE=() t hostpath
  for t in "${rw_trees[@]}"; do
    RO_PATHS+=("$t/.claude" "$t/fort/profiles" "$t/.git/config" "$t/.git/hooks")
    # Proofdelve ForgeOs-72ot. The airlock operation TABLE, guarded on existence so a fort
    # without an airlock is unaffected. It belongs with the files above and was
    # measured WRITABLE from the Mayor mask on 2026-08-24, while its own header
    # said "Adding an operation is a constitution-tier change (charter gate 6)".
    # That claim was enforced by prose only, and the prose was load-bearing:
    # airlock.sh reads BOTH the script path and requires_approval out of this
    # file AT RUN TIME, then executes ( cd "$root" && bash "$root/$script" ) on
    # the HOST, outside every sandbox, with credentials in scope. So the table
    # deciding WHAT runs and WHETHER it needs the Overseer was writable by the
    # seat that requests operations. Threat 1 as it stands: a seat that
    # "helpfully" edits an operation changes what the host runs, silently.
    # SCOPED DELIBERATELY TO THE TABLE. requests/ stays writable — a seat must
    # be able to REQUEST — and that leaves the approval STATUS still seat-
    # writable, which is the other half of 72ot and is filed separately. Do not
    # read this line as closing 72ot whole; it closes the table, not the state.
    [ -e "$t/fort/airlock/operations.json" ] && RO_PATHS+=("$t/fort/airlock/operations.json")
    # Host-executed civilization surface. Guarded on the covenant, not bare
    # existence (Warden suti finding 6): an ordinary fort growing a bin/ of its
    # own must not find it silently read-only — only the capital, which hosts
    # bin/regent and the civ launchers, carries this surface.
    # ($t/.git/config is a no-op in a worktree, where .git is a FILE; the real
    # per-worktree config is $root/.git/worktrees/<n>/config.worktree and it
    # cannot be bound read-only because git must write the index beside it —
    # fortkit-8cq. The hook vector itself is closed: a worktree uses the main
    # .git/hooks, which IS bound above.)
    if [ -e "$t/civ/covenant.md" ]; then
      for hostpath in "$t/bin" "$t/civ/scripts" "$t/civ/profiles"; do
        [ -e "$hostpath" ] && RO_PATHS+=("$hostpath")
      done
    fi
  done

  # CODE THE HOST RUNS FROM THE ROOT CHECKOUT, OUTSIDE fort/scripts (fortkit-awlc,
  # the audit of 2026-11-24; the Overseer's decision recorded there: "3. yes").
  # The charter says every host-executed script is read-only to every seat.
  # Measured that day it was not: the Mayor's mask could write all of these and
  # the Forge's could write the scripts. Each is run UNMASKED by a unit or a
  # hook, so a seat that can write one gets host execution at its next run:
  #   civ/keep            civ-keep.service runs the Civ Keep from here, and the
  #                       Keep holds the signing token. The capital only, so it
  #                       is guarded on the covenant like bin/ above.
  #   scripts/consolidate-*.mjs   consolidate.timer runs them nightly and commits.
  #   scripts/digest-hook.sh and the three scripts it calls   the Stop hook in
  #                       .claude/settings.json, which fires in unmasked sessions.
  # ROOT CHECKOUT ONLY, on purpose, unlike the per-tree loop above: a bead that
  # changes one of these is built in a WORKTREE, whose copies stay writable, and
  # reaches the root by a landing the fleet makes on the host. THE COST, the same
  # one fort/scripts carries: a masked seat cannot edit these in the root
  # checkout, and cannot check out or merge a commit there that changes one (git
  # replaces a file by unlinking it, and a read-only bind refuses that).
  # WHAT THIS DOES NOT CLOSE, and no bind can: the host verifier runs the tests
  # and scripts of whatever tree it is given, so code a seat wrote still runs
  # unmasked there. That is what review before landing is for.
  # fort/scripts/probe-boundaries.sh measures this list from each posture (the
  # host-executed rows); keep the two lists the same.
  local hx
  if [ -e "$root/civ/covenant.md" ] && [ -e "$root/civ/keep" ]; then RO_PATHS+=("$root/civ/keep"); fi
  for hx in "$root/scripts/consolidate-memory.mjs" "$root/scripts/consolidate-laurels.mjs" \
            "$root/scripts/digest-hook.sh" "$root/scripts/quiescent.sh" "$root/scripts/digest.sh" "$root/scripts/digest-transcript.sh"; do
    if [ -e "$hx" ]; then RO_PATHS+=("$hx"); fi
  done

  case "$seat" in
    codex)
      # KNOWN EXCEPTION: ~/.codex is bound as a LIVE READ-WRITE DIRECTORY below
      # (CODEX_DIR_RW), for BOTH seat types. The reasoning is written out once,
      # at the claude branch's dispatch exception — the short version is that
      # codex rotates its token by RENAME, so a re-bound auth.json FILE pins the
      # inode and rotation fails. config.toml is bound read-only in the later
      # RO-path pass, closing the disarm-the-next-launch vector without breaking
      # the runtime. ~/.claude is masked entirely: the Forge has no business with
      # the other runtime's credentials or memory.
      CODEX_DIR_RW=1
      MASK_DIRS+=("$HOME/.claude")
      RO_PATHS+=("$HOME/.codex/config.toml")
      # The cycle-7 prose gate on charter and seats applies to ATTENDED seats
      # only — an unattended seat cannot ask first, so a prose gate on it
      # guards nothing (cycle 6 ruling). The Forge keeps the mechanical lock.
      # LIVE since fortkit-6jf's first half: this fort's forge.sh sources this
      # lib and calls `build_mask codex` (measured 2026-08-12). The note that
      # used to stand here — "no launcher currently calls build_mask codex" —
      # was true when Warden 8c9 finding 2 was written and is not true now.
      # THE WRINKLE SHAPE B WOULD OTHERWISE OPEN, closed here. With the
      # verifier's implementation living in repo scripts/, it sits inside $root,
      # which is read-write to the Forge apart from these carve-outs — so
      # without this line the unattended seat could edit the verifier that
      # judges its own work. Cycle 7's stated intent is the opposite: "verifier
      # changes are Mayor work; the Forge's and the Warden's masks keep it
      # read-only." The Warden needs nothing extra, because she passes her whole
      # checkout as extra_ro and gets it for free.
      # skills/ joins them (fortkit-4n8c): the installed ~/.claude/skills entries
      # are now SYMLINKS to this directory, so its contents are session-executed
      # instruction loaded by every seat and by the unmasked Regent. For attended
      # seats it is prose-gated exactly as charter.md and fort/seats are — prose
      # that binds only through a session's own reading of it, with drift visible
      # in git. The unattended seat cannot ask first, so it keeps the mechanical
      # lock (cycle 6 ruling).
      for t in "${rw_trees[@]}"; do
        RO_PATHS+=("$t/fort/charter.md" "$t/fort/seats" "$t/scripts/verify-impl.sh" "$t/skills")
      done
      ;;
    claude)
      # Mirror image. ~/.claude stays readable and writable: it holds this
      # runtime's credentials, this project's auto-memory, and the session
      # transcripts Claude Code writes as it runs. Its CONFIG is bound
      # read-only so a session cannot rewrite its own permission rules or the
      # global instructions for the next one (21f.5, applied to Claude seats).
      RO_PATHS+=("$HOME/.claude/settings.json" "$HOME/.claude/settings.local.json" \
                 "$HOME/.claude/CLAUDE.md" "$HOME/.claude/helpers")
      # fortkit-5sk, Overseer ruling 2026-08-12: the GLOBAL instruction surface
      # is session-executed context that runs at the NEXT launch, including the
      # unmasked Regent's — so a masked seat that writes it controls code
      # running outside the mask. Cycle 7 closed this class for the fort's own
      # config and missed the global one.
      #   civilization.json  the settlement registry every civ tool reads
      #   skills/            INSTALLED COPIES of fortkit/skills, executed as
      #                      instructions. Ruled read-only knowing it strands
      #                      the hand-copy install lane a masked Mayor used on
      #                      2026-08-12; installing a skill is now an unmasked
      #                      act until fortkit-4n8c symlinks these to the repo.
      #   commands/ plugins/ slash commands and plugin payloads, both executed
      # SECOND STRANDED LANE, disclosed here because the skills one was and this
      # one was not (fortkit-faka finding 4): bin/fort-init writes the settlement
      # registry at ${FORT_REGISTRY:-$HOME/.claude/civilization.json}, and in
      # THIS arm that path is kernel-RO, so FOUNDING A SETTLEMENT FROM INSIDE A
      # MASKED CLAUDE SEAT FAILS EBUSY AT THE RENAME — not EROFS at the write.
      # The bound file EXISTS, so fort-init's > redirect never fails; what fails
      # is the mv, because a rename cannot replace a mount point. The founder
      # sees:
      #   mv: cannot move '.../civilization.json.new' to
      #       '.../civilization.json': Device or resource busy
      # That matters beyond pedantry: grepping the terminal for EROFS or
      # "Read-only file system" after a failed founding finds NOTHING, and reads
      # as "the mask is not the cause". This comment said EROFS from cycle 7
      # until 2026-09-01 and contradicted bin/fort-init's own comment, which has
      # been right since fortkit-fg7s (fortkit-zadt; Ilva Trueglass, finding 3
      # on the covenant-4.5 review of the fortkit-2twy sitting, referred to the
      # Overseer during it and deferred by him to a bead).
      # AND IT IS SCOPED TO THIS ARM, WHICH IS THE HALF THAT BITES SILENTLY: the
      # codex) arm masks $HOME/.claude as a TMPFS, so a Forge founding does not
      # fail at all. It mints a registry inside the tmpfs, registers the fort,
      # exits 0, and the entry dies with the namespace — a founding reporting a
      # success it has not earned, which is bin/fort-init's own subject, in the
      # one posture its preflight cannot detect. Measured inside a real codex
      # mask 2026-08-31.
      # Founding is already Overseer or Regent work, so the decision stands; the
      # gap was in its record, and that kind of gap costs someone an afternoon.
      # Pass FORT_REGISTRY at a writable path to found a throwaway fort for
      # testing, which is what the factory's own verification does.
      # NOT MASKED, deliberately: ~/.claude/teams. It is harness session state,
      # not an instruction surface — Claude Code writes teams/session-<id>/
      # config.json at EVERY session start, so a read-only bind there would
      # break every masked launch. Do not "complete" this list with it.
      RO_PATHS+=("$HOME/.claude/civilization.json" "$HOME/.claude/plugins")
      # SKILLS ARE WRITABLE (Overseer 2026-10-27, Proofdelve ForgeOs-yhn44): "Seats should be able
      # to write user-level skills", with no carte blanche to .claude. ~/.claude/skills and
      # ~/.claude/commands leave the read-only list; settings.json, settings.local.json,
      # CLAUDE.md, helpers and plugins (which can carry hooks) stay read-only above.
      # ACCEPTED RISK, stated so it is not rediscovered: a skill is standing instruction,
      # and ~/.claude/skills is also read by the unmasked Regent at its next launch.
      # The project .claude/skills and .claude/commands are carved writable per tree
      # below, after the read-only pass, so the rest of the project .claude stays locked.
      # A caller that must not write skills passes them as extra_ro, which binds after
      # the carve: warden.sh does, for both the project and the user-level pair (the
      # Overseer's choice at the 2026-10-27 sitting: the Warden stays read-only).
      for t in "${rw_trees[@]}"; do
        RW_CARVE+=("$t/.claude/skills" "$t/.claude/commands")
      done
      # DISPATCH EXCEPTION, redesigned (longburn-1p9, measured 2026-08-05;
      # unified across the civilization 2026-08-13 by fortkit-52vf.10 with the
      # Overseer present): the Mayor launches the Forge, and a child codex
      # inherits this mount namespace, so ~/.codex must be reachable and auth
      # must be able to ROTATE. The old design (tmpfs over ~/.codex + auth.json
      # re-bound RO as a FILE) pinned the auth.json inode: codex rotates the
      # token by rename, so rotation failed at write, the refresh token was
      # reused and revoked server-side, and a host-side `codex login` stayed
      # invisible to running sessions — both seat lanes died until session
      # restart. Fix: bind the real DIRECTORY read-write (name lookups resolve
      # live, so rename rotation and host re-login both work), keep config.toml
      # read-only (the injection vector, 21f.5), and mask transcripts/history.
      # Reading the token remains the same accepted exposure as before: a
      # session that can already spend it gains little by seeing it. Revisit if
      # Codex gains fd/env auth.
      #
      # THE COST, STATED RATHER THAN IMPLIED (Overseer's rider, 2026-08-13).
      # ~/.codex is not only credentials and transcripts. It also holds
      # SESSION-EXECUTED INSTRUCTION for the Codex runtime — AGENTS.md, skills/,
      # plugins/, rules/, memories/ — which is the same class of surface
      # fortkit-5sk kernel-locked for the Claude runtime (~/.claude/skills,
      # commands, plugins, civilization.json). A live rw bind hands an attended
      # Mayor or Warden write access to all of it, and what it writes there is
      # loaded as instruction by the NEXT codex launch, outside that seat's mask.
      # That is a real widening of the attended-seat boundary and it is accepted
      # deliberately here, not overlooked.
      #   • For the CODEX seat the policy layer still covers it — but NOT by
      #     the mechanism this comment used to name. It named a deny profile
      #     in forge.sh, covering the codex home, as what enforces this — and
      #     that profile exists in ONE fort. Re-measured 2026-08-13 (finding 1
      #     fortkit-52vf.10, fortkit-52vf.10.1): only Proofdelve's forge.sh has
      #     such a table; the capital's and the factory's contain the word
      #     `deny` zero times, and Farlantern's once, about Landlock rather
      #     than a table. A SHARED COMMENT TRUE IN ONE FORT AND FALSE IN
      #     ANOTHER IS THE DRIFT CLASS THIS FILE EXISTS TO CLOSE, so what is
      #     named here is the mechanism that actually holds in ALL FOUR copies:
      #     every forge.sh runs `codex exec --sandbox workspace-write`, whose
      #     writable roots are the workspace itself (the worktree that is cwd)
      #     and the temp dir, PLUS the explicit --add-dir grants (Proofdelve ForgeOs-tfwm:
      #     the grants are additions to that set, not the whole of it), and
      #     ~/.codex is in none of them — so codex's own command executor
      #     refuses the model's shell there ("rejected by the command
      #     executor", MEASURED 2026-08-13 in the three forts that had a Forge
      #     that day, Proofdelve, Farlantern and Manyhalls; the factory's copy
      #     is the fourth and its mechanism is INFERRED from the identical
      #     `codex exec` line, not measured). Proofdelve's deny profile is an
      #     ADDITIONAL layer in that one fort, not the load-bearing one; and
      #     Landlock DOES enforce write denials where a profile is in play
      #     (only read-deny is the upstream TODO, openai/codex#11316).
      #     So the Forge is denied at policy and permitted at kernel; the Mayor
      #     and Warden are permitted at both.
      #   • DO NOT "FIX" THIS BY RO-BINDING skills/ OR plugins/. The Overseer
      #     ruled it out on 2026-08-13: codex appears to mutate both at startup,
      #     so a read-only bind there is a launch-abort risk of exactly the
      #     ~/.claude/teams shape (harness state that looks like an instruction
      #     surface). It is filed as fortkit-elh9 — the codex twin of
      #     fortkit-5sk, and, unlike 5sk, one an RO bind cannot fix. Leave it.
      CODEX_DIR_RW=1
      RO_PATHS+=("$HOME/.codex/config.toml")
      # CONSEQUENCE, WRITTEN DOWN BECAUSE IT WAS NOWHERE (Warden finding 6 on
      # fortkit-52vf.10): a Forge DISPATCHED BY A MAYOR inherits these masks
      # recursively, so that codex session's rollouts, log and history.jsonl
      # land in the MAYOR's tmpfs and are LOST when her session ends. This is
      # not a regression — the previous full tmpfs over ~/.codex lost them too
      # — and it is not a launch failure (measured: fortkit-m0wm ran to exit
      # 0). It is simply invisible, and a seat looking for a missing rollout
      # would otherwise spend a session finding out why.
      # These three are asserted by neither probe-cycle7.sh nor
      # scripts/mask-harness.sh; that gap is fortkit-52vf.10.1's finding 6 and
      # is deferred to fortkit-wtps with the rename assertion, NOT closed here.
      MASK_DIRS+=("$HOME/.codex/sessions" "$HOME/.codex/log")
      MASK_FILES+=("$HOME/.codex/history.jsonl")
      ;;
    *) echo "build_mask: unknown seat type '$seat' (expected codex|claude)" >&2; return 2 ;;
  esac

  # fortkit-6ovg and fortkit-x9ou — SHAPE B (Overseer ruling 2026-08-12,
  # reversing Shape A of the previous day). THE VERIFIER MOVED OUT INSTEAD OF
  # BEING CARVED OUT. fort/scripts is one whole-directory read-only bind for
  # every seat type, and fort/scripts/verify.sh is a shim that execs
  # scripts/verify-impl.sh, which lives where mutability is already sanctioned.
  #
  # THE HISTORY MATTERS, because two shapes were tried and both failures were
  # about the same confusion between a FILE and a LOCATION:
  #  • Cycle 7 bound this directory read-only and re-bound verify.sh read-WRITE
  #    inside it. Measured in all three forts by all three Mayors: `test -w`
  #    returns TRUE and an O_APPEND open works, while Edit, `sed -i`, `git
  #    checkout` and `git merge` all fail — each of them rewrites a file by
  #    creating or unlinking a SIBLING, and the directory was read-only. The
  #    error names a temp path rather than verify.sh, which is why it cost three
  #    forts a cycle to see.
  #  • Shape A inverted it: writable directory, every entry bound read-only
  #    individually, verify.sh left unbound. The edits worked and each FILE was
  #    immutable (a read-only bind is a mount point; the kernel refuses to
  #    unlink or rename over one, EBUSY). Both premises it was approved on then
  #    failed inside a day:
  #      - "the new-file hole is bounded to the MAYOR, an attended seat that
  #        asks first" — FALSE. Every build_mask claude caller that does not
  #        pass its own checkout as extra_ro holds it, which includes
  #        civ/scripts/herald.sh — AND THE HERALD RUNS UNATTENDED, headless, on
  #        a daily 05:00 timer, with Bash, Write and Edit (fortkit-vkq8).
  #      - "the hole only lets a seat ADD files, and nothing there is
  #        auto-executed" — FALSE. The harness measured `A4b fort/scripts DIR
  #        not renamable :: unlink=NO rename=YES`. With the directory itself
  #        unlocked, a seat could rename it aside and put its own fort/scripts
  #        in its place; ~/.local/bin/mayor then exec'd that path ON THE HOST,
  #        UNMASKED. Per-file mounts protect the FILES and not the LOCATION
  #        (fortkit-x9ou).
  #
  # Shape B has neither problem and needs no accepted residual: the directory is
  # a mount point again, so it refuses rename, and nothing new can be created
  # inside it. The cost is one level of indirection, paid once, in a shim that
  # says so at the top of itself.
  for t in "${rw_trees[@]}"; do RO_PATHS+=("$t/fort/scripts"); done

  # THE OVERSEER STORE (Proofdelve ForgeOs-72ot.1 + Proofdelve ForgeOs-ubgx.4, Regent edict
  # 2026-10-06, the Overseer's ruling of 2026-10-05 with the store placed at
  # civilization level the same morning). ~/.local/state is granted rw below,
  # so without this every masked seat in every fort could write the Keeps'
  # records: a signature, or an airlock approval, written by the seat that
  # wanted it. A record in a civilization-level file names its fort, and a seat
  # in any fort could otherwise forge one for another.
  #
  # EVERY KEEP STORE ON THIS HOST, BY GLOB, NOT BY NAME (Regent sitting
  # 2026-11-18, fortkit-ttpk; the Warden's blocking finding 2 on that bead). This
  # lib was copied from the fort whose own Keep store it named beside civ-keep/,
  # and the rename pass that made the copy Manyhalls's turned that name into a
  # directory that does not exist: the other fort's live signature records became
  # writable to every seat here, and the isolation gate could not see it, because
  # it looks for another fort's name and this was a name REMOVED. A protective
  # list must keep covering other forts' stores; naming none of them and binding
  # every *-keep directory is the form that survives a rename.
  # civ-keep/ AND THIS FORT'S OWN STORE are created if absent: an RO bind is
  # existence-guarded, and a directory a seat could create first is a directory a
  # seat could seed. The own store is named here because fleet.sh
  # (keep_corroborates) and scripts/unattended-fleet read it as the Overseer's
  # record whether or not this fort runs a Keep of its own; the glob below binds
  # only what exists, so without this line the store a fort has never had is the
  # one store a seat can make (the Warden's blocking finding 1, review 2,
  # fortkit-ttpk). A store that cannot be created is said aloud, since the
  # launch then proceeds with that record unprotected.
  local store
  mkdir -p "$HOME/.local/state" 2>/dev/null || true
  seat_dolt_config   # the one file bd needs to exist in the home directory (defined above)
  for store in "$HOME/.local/state/civ-keep" "$HOME/.local/state/{{FORT_SLUG}}-keep"; do
    [ -d "$store" ] || mkdir -m 700 "$store" 2>/dev/null \
      || echo "seat-sandbox: WARNING: could not create $store; that Overseer store is NOT read-only in this mask" >&2
  done
  for store in "$HOME"/.local/state/*-keep; do
    if [ -d "$store" ]; then RO_PATHS+=("$store"); fi
  done

  # FOREIGN FORTS ARE READ-ONLY (Regent sitting 2026-11-18, fortkit-ttpk; the
  # Overseer's decision recorded on that bead, on the Warden's finding 4). In the
  # secrets-only posture the mask starts from a writable /, so nothing but this
  # block stands between a seat here and another fort's repository, worktrees,
  # fleet state (its HALT file, its locks) and config directory. Every fort in
  # either registry whose repo is not this one is bound read-only: its repo, its
  # <repo>-worktrees, and the state, config and data directories its own
  # machinery derives from its name. Read from the registries at launch, so it
  # names no fort and a fort founded tomorrow is covered at the next launch.
  # In the full posture $HOME is already read-only and these binds repeat it.
  # WHAT IT DOES NOT COVER: a fort outside both registries; a path a fort keeps
  # somewhere its name does not predict; and Docker, which is root.
  # "This fort" is $root, or the main checkout $root is a worktree of: a mask built
  # for a worktree must not find its own fort foreign (measured at the sitting: it
  # did, and the tree it was built for came back read-only).
  local reg frepo fname fslug here_real here_main
  here_real="$(readlink -f "$root" 2>/dev/null || printf '%s' "$root")"
  here_main="$(git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
  here_main="$(readlink -f "${here_main%/.git}" 2>/dev/null || printf '%s' "$here_real")"
  # FAILS OPEN, AND SAYS SO (the Warden's finding 2, review 2): with jq missing or
  # the civilization registry unreadable, no fort is known to be foreign and
  # nothing here binds. The launch proceeds, because refusing would stop every
  # seat on a host with a damaged registry; the warning is the record.
  reg="${FORT_REGISTRY:-$HOME/.claude/civilization.json}"
  if ! command -v jq >/dev/null 2>&1; then
    echo "seat-sandbox: WARNING: jq is missing, so no registry can be read; other forts are NOT bound read-only in this mask" >&2
  elif [ ! -r "$reg" ]; then
    echo "seat-sandbox: WARNING: cannot read the civilization registry ($reg); the forts it lists are NOT bound read-only in this mask (a second registry, if readable, is still honoured)" >&2
  fi
  if command -v jq >/dev/null 2>&1; then
    for reg in "${FORT_REGISTRY:-$HOME/.claude/civilization.json}" "$HOME/.claude/greenlab.json"; do
      [ -r "$reg" ] || continue
      while IFS=$'\t' read -r frepo fname; do
        [ -n "$frepo" ] || continue
        frepo="$(readlink -f "$frepo" 2>/dev/null || printf '%s' "$frepo")"
        if [ "$frepo" = "$here_real" ] || [ "$frepo" = "$here_main" ]; then continue; fi
        fslug="$(printf '%s' "$fname" | tr '[:upper:]' '[:lower:]' | sed -e 's/[^a-z0-9]\{1,\}/-/g' -e 's/^-//' -e 's/-$//')"
        RO_PATHS+=("$frepo" "$frepo-worktrees")
        if [ -n "$fslug" ]; then
          RO_PATHS+=("$HOME/.local/state/$fslug-fleet" "$HOME/.local/state/$fslug-mayor" "$HOME/.config/$fslug"
                     "$HOME/.local/share/$fslug" "$HOME/.local/share/$fslug-watchdog")
        fi
      done < <(jq -r '.forts[]? | [(.repo // ""), (.fort_name // .project // "")] | @tsv' "$reg" 2>/dev/null)
    done
  fi
  [ -d "$HOME/.local/state/greenlab" ] && RO_PATHS+=("$HOME/.local/state/greenlab")

  # EVERY KEEP AND FEEDBACK TOKEN UNDER ~/.config IS MASKED, whichever fort's (the
  # Warden's blocking finding 3 on fortkit-ttpk). ~ is readable in every posture.
  # The Civ Keep, which this fort uses, reads one civilization-wide token at
  # civ-keep/signing-token; each launcher also names that file with --mask-file,
  # and this glob covers the tokens of forts this lib cannot name. Existence-
  # guarded like every mask: a token written while a session is live is visible
  # to that session.
  local tok cfg
  for cfg in "$HOME/.config" "${XDG_CONFIG_HOME:-$HOME/.config}"; do
    for tok in "$cfg"/civ-keep/signing-token "$cfg"/*/keep-signing-token "$cfg"/*/feedback-read-token; do
      if [ -f "$tok" ]; then MASK_FILES+=("$tok"); fi
    done
  done

  # FILESYSTEM SCOPING (cycle 5). Before this, the sandbox was "everything
  # writable except what we masked", so a seat working in one fort could still
  # rm -rf another project or wipe ~/Documents — threat #1, agent accident, and
  # the reason a blanket bash allow was indefensible. Inverted here: $HOME goes
  # read-only and write access is re-granted to exactly what a seat legitimately
  # writes. Same inversion that beat the deny-glob spelling problem: enumerate
  # the grants, never the prohibitions. Reads across $HOME stay open by decision
  # (Overseer, 2026-08-04): cross-fort reads are worth more than the
  # exfiltration-path reduction, since civ-digest and the Herald both need them.
  local RW_PATHS=("${rw_trees[@]}" "$HOME/.claude"
                  "$HOME/.npm" "$HOME/.nuget" "$HOME/.cache" "$HOME/.bun"
                  "$HOME/.local/share/pnpm" "$HOME/.local/state"
                  # XDG NuGet http-cache: forge.sh grants it to Codex (--add-dir),
                  # and Codex's per-command bwrap mkdirs a .git marker under every
                  # writable root — read-only here means Forge dispatched from a
                  # masked Mayor session dies before its first command (a Proofdelve bug
                  # bead, measured 2026-08-04: even pwd failed). ~/.nuget was
                  # already writable; this adds nothing new in kind.
                  "$HOME/.local/share/NuGet")
  # fortkit-1q9. $root-worktrees is granted WHOLESALE only to a caller that
  # declared no tree of its own — the Mayor, who creates worktrees when she
  # dispatches the Forge from inside her own mask. A caller that names its
  # worktree gets that one and nothing else, so the Forge stops being able to
  # write every OTHER bead's worktree.
  # THE MAYOR'S RESIDUAL IS OPEN AND KNOWN: she can still `git worktree add` and
  # obtain a writable enforcement layer in the new tree. No launch-time mask can
  # close that. It closes when fortkit-52vf.6 (E5) makes forge.sh refuse to
  # launch in-mask, after which her grant can go too. Tracked on fortkit-1q9.
  [ "${#rw_trees[@]}" -eq 1 ] && RW_PATHS+=("$root-worktrees")
  if [ "$posture" = secrets-only ]; then
    # Only the read-only $HOME goes. RO_PATHS and extra_ro STAY (Regent
    # Calder's finding, Proofdelve ForgeOs-yhn44 sitting, 2026-10-26): they hold
    # fort/scripts (incl. this posture switch), fort/airlock/operations.json,
    # .git/config and .git/hooks, the Overseer's approval stores, the profiles
    # and settings, and the host-executed scripts. Making them writable would
    # let an ordinary file edit reach deploys and approvals, which the
    # experiment never asked for. A first draft of this patch cleared both
    # arrays; that was the Mayor's error, caught before it was applied.
    mask=(--bind / / --dev /dev --die-with-parent)
  else
    mask=(--bind / / --dev /dev --die-with-parent --ro-bind "$HOME" "$HOME")
  fi
  local w
  for w in "${RW_PATHS[@]}"; do [ -n "$w" ] && [ -e "$w" ] && mask+=(--bind "$w" "$w"); done
  # ~/.codex as a live rw DIRECTORY bind, for BOTH seat types (see the dispatch
  # exception above). Placed here, with the rw grants, so the config.toml RO
  # bind and the transcript masks below stack OVER it per the ordering invariant.
  [ "${CODEX_DIR_RW:-0}" = "1" ] && [ -d "$HOME/.codex" ] && mask+=(--bind "$HOME/.codex" "$HOME/.codex")
  # ORDERING INVARIANT (Proofdelve ForgeOs-01l): bwrap mounts stack, so any bind placed
  # after a mask mounts the real content back OVER it. The warden passes the
  # whole candidate tree as extra_ro; when that bind followed the file masks it
  # resurfaced every masked secret beneath it (measured: host run
  # 2026-08-04T202453, mask-spelling:warden 4/4 FAIL). Subtree binds — ro
  # paths, extra_ro, hooks dirs — therefore go HERE, and the per-file dev-null
  # masks and per-dir tmpfs masks go LAST. One exception, surfacing a single
  # file back over a directory tmpfs and therefore placed after the masks: the
  # ~/.ssh/known_hosts re-bind (Proofdelve ForgeOs-q6m). (The ~/.codex/auth.json re-bind
  # was the second until fortkit-52vf.10 retired it with the tmpfs it was
  # compensating for.)
  # ANCESTOR PINS (fortkit-awlc, 2026-11-24; the Warden's finding 1 on dc2b26e,
  # and the parent case fortkit-x9ou left open in August). A read-only bind
  # protects a path and not the directory that holds it. Measured by her with
  # this lib in both postures: from the Mayor's mask
  #     mv scripts scripts.aside; mkdir scripts; echo X > scripts/digest-hook.sh
  # succeeded, and the host then saw X at the path a hook runs. The same worked
  # for fort/ (so for fort/scripts, which Shape B made a mount point while its
  # parent stayed a plain directory) and for civ/, and by reading for .git/.
  # A mount point cannot be renamed. So every directory BETWEEN a writable tree's
  # root and a protected path inside it is bound onto itself, read-write: its
  # contents stay exactly as writable as before, and the directory can no longer
  # be moved aside. The tree's root is already a mount point (RW_PATHS above).
  # WHAT IS PINNED: the ancestors of RO_PATHS, of the caller's extra read-only
  # paths, and of every .beads hooks directory, inside each writable tree. Also
  # the directory of each masked Keep or feedback token and the config directory
  # above it: the host trusts those files by path, a seat cannot read a masked
  # token, and without the pin it could move the directory aside and put its
  # own token there. Not under $HOME in full, where both are read-only already
  # and a read-write bind would open what the posture closes.
  # ORDER: after the RW grants, shortest path first, and BEFORE every read-only
  # bind and mask below, which must stack over their pinned parents.
  # THE COST: a rename ACROSS a pinned directory's edge fails with "Invalid
  # cross-device link" (git mv between scripts/ and src/, for one); mv(1) copies
  # instead. Renames inside one directory are unaffected.
  # scripts/mask-harness.sh measures it by trying the rename on a fixture.
  local pin_src pin_tr pin_anc pin_all=""
  local -a pin_hooks=()
  for pin_tr in "${rw_trees[@]}"; do
    while IFS= read -r pin_src; do pin_hooks+=("$pin_src"); done \
      < <(find "$pin_tr/.beads" -type d -name hooks 2>/dev/null)
  done
  for pin_src in "${RO_PATHS[@]}" "${extra_ro[@]}" "${pin_hooks[@]}"; do
    [ -n "$pin_src" ] && [ -e "$pin_src" ] || continue
    for pin_tr in "${rw_trees[@]}"; do
      case "$pin_src" in "$pin_tr"/*) ;; *) continue ;; esac
      pin_anc="$(dirname "$pin_src")"
      while [ "$pin_anc" != "$pin_tr" ] && [ "${pin_anc#"$pin_tr"/}" != "$pin_anc" ]; do
        pin_all="$pin_all$pin_anc"$'\n'
        pin_anc="$(dirname "$pin_anc")"
      done
    done
  done
  for pin_src in "${MASK_FILES[@]}"; do
    case "${pin_src##*/}" in signing-token|keep-signing-token|feedback-read-token) ;; *) continue ;; esac
    [ -e "$pin_src" ] || continue
    # The token's own directory and the config directory above it. Skipped
    # under $HOME in full, where both are read-only already.
    if [ "$posture" != secrets-only ]; then case "$pin_src" in "$HOME"/*) continue ;; esac; fi
    pin_anc="$(dirname "$pin_src")"
    pin_all="$pin_all$(dirname "$pin_anc")"$'\n'"$pin_anc"$'\n'
  done
  while IFS= read -r pin_anc; do
    [ -n "$pin_anc" ] && [ -d "$pin_anc" ] && [ ! -L "$pin_anc" ] && mask+=(--bind "$pin_anc" "$pin_anc")
  done < <(printf '%s' "$pin_all" | awk 'NF && !seen[$0]++ { print length($0) "\t" $0 }' | sort -n | cut -f2-)
  local p
  for p in "${RO_PATHS[@]}"; do [ -e "$p" ] && mask+=(--ro-bind "$p" "$p"); done
  # RW_CARVE: writable subdirectories INSIDE a read-only path (the project
  # .claude/skills and .claude/commands, Proofdelve ForgeOs-yhn44 2026-10-27). Bound after
  # RO_PATHS so they win over the read-only project .claude, and bound only
  # when the directory already exists, so a seat cannot create a new carve
  # point. BOUND BEFORE extra_ro, DELIBERATELY (Regent sitting 2026-10-27, item
  # D): the Warden passes her whole checkout as extra_ro, and a carve placed
  # after that pass re-opened $root/.claude/skills and .claude/commands INSIDE
  # her read-only tree (measured on a fixture with the drafted patch: WRITABLE
  # for the Warden). A caller's own read-only binds must be able to re-mask a
  # grant, the same rule the verify.sh re-grant learned in cycle 7.
  for p in "${RW_CARVE[@]}"; do [ -d "$p" ] && [ ! -L "$p" ] && mask+=(--bind "$p" "$p"); done
  for p in "${extra_ro[@]}"; do [ -e "$p" ] && mask+=(--ro-bind "$p" "$p"); done
  # SSH inside a user namespace (cycle 6). bwrap's userns maps root-owned files
  # to 'nobody', and OpenSSH refuses any config owned by neither root nor the
  # invoking user, so it aborts before authenticating: "Bad owner or permissions
  # on /etc/ssh/ssh_config.d/...". That cost more than convenience — a seat that
  # cannot fetch cannot verify ahead/behind against the real remote, and standing
  # order 11 requires committed/pushed/deployed to be separately VERIFIED rather
  # than estimated. Fix: a user-owned ssh_config, written per launch, shadowing
  # /etc/ssh inside the sandbox.
  # ~/.ssh stays masked: keys are never readable here. An agent-held identity
  # signs instead, so a seat uses a key it cannot read (`ssh-add`, or
  # AddKeysToAgent yes in ~/.ssh/config).
  # NO FILE, AT ANY MOMENT (Regent sitting 2026-11-20, fortkit-awlc; the Warden's
  # findings on batch 1, on 52f09b2 and on 87139a9). The history is the reason
  # for the shape:
  #   /tmp/fort-ssh-<pid>      no launcher can remove it (they exec into bwrap):
  #                            239 directories in two days. In secrets-only /tmp
  #                            is shared, so a seat could plant a symlink at the
  #                            next launcher's guessable name and have the
  #                            UNMASKED launcher write through it.
  #   ~/.cache/fort-ssh        the same plant, now in the full posture too.
  #   mktemp, open, unlink     a random name, but a name: she raced it with an
  #                            inotify watcher and swapped in a symlink 292
  #                            times in 300.
  # So the text goes from this shell's memory into a PIPE (a here-document) and
  # bwrap copies it into the mask from that descriptor (--ro-bind-data). There
  # is nothing on disk to plant, swap or leave behind. The pipe is asserted: a
  # bash that backed a here-document with a temp file would bring the race back.
  #
  # TWO CONSEQUENCES FOR A CALLER, both real:
  #  - ONE MASK, ONE bwrap. The first bwrap reads the descriptor to its end. A
  #    second bwrap on the same mask[] gets an EMPTY config.
  #  - THE MASK DOES NOT TRAVEL. The descriptor belongs to the shell that called
  #    build_mask. A mask[] printed from a subshell and run by its parent names a
  #    descriptor that is closed there, and bwrap fails ("Bad file descriptor").
  # A caller in either position (a pre-flight before the session, a probe that
  # builds in a subshell or reuses a mask) calls mask_sans_ssh_config and uses
  # probe_mask[], which omits the config. Every seat launcher builds one mask in
  # its own shell and runs bwrap on it once.
  local fort_ssh_fd fort_ssh_kind
  exec {fort_ssh_fd}<<FORT_SSH_CONFIG
# Generated per launch by seat-sandbox.sh; copied into the mask from a pipe.
Host *
  StrictHostKeyChecking accept-new
  UserKnownHostsFile $HOME/.ssh/known_hosts
FORT_SSH_CONFIG
  # /proc/self, read by readlink itself: the descriptor is inherited by that
  # child, and $$ is the wrong process when build_mask runs in a subshell (the
  # harnesses do; the first draft used $$ and refused every one of them).
  fort_ssh_kind="$(readlink "/proc/self/fd/$fort_ssh_fd" 2>/dev/null || true)"
  case "$fort_ssh_kind" in
    pipe:*) ;;
    *) echo "seat-sandbox: REFUSED: the ssh client config's descriptor is '${fort_ssh_kind:-unreadable}', not a pipe; this shell backs here-documents with a file a seat could race" >&2
       return 1 ;;
  esac
  mask+=(--tmpfs /etc/ssh --ro-bind-data "$fort_ssh_fd" /etc/ssh/ssh_config)

  # Git hooks under .beads run on the HOST, unsandboxed, on the next commit or
  # push in the main checkout — a writable .beads is a host RCE escape. CLASS
  # fix, not one path: there are at least two such directories (.beads/hooks and
  # dolt's git-remote-cache repo.git/hooks), so every one is caught by finding
  # them rather than naming them.
  # fortkit-faka finding 3 (Warden Ilva Trueglass, E2 review): PER DECLARED
  # TREE, not root-scoped. Everything above moved to the rw_trees form in 1q9
  # and this did not, while calling itself a CLASS fix — and .beads/hooks/* is
  # TRACKED, so every worktree materialises its own writable copy of the five
  # hook scripts. Direct execution was already closed (core.hooksPath is an
  # absolute path into the main checkout, which is bound below), so the live
  # path was the same one 1q9 describes for launchers: a Forge edits its
  # worktree copy, commits path-scoped, and an ordinary merge carries it to
  # $root where it runs unmasked on the next commit or push. Non-blocking
  # because that path is Warden-reviewed; fixed because "every one is caught by
  # finding them rather than naming them" was not true of the trees.
  local h
  for t in "${rw_trees[@]}"; do
    while IFS= read -r h; do mask+=(--ro-bind "$h" "$h"); done \
      < <(find "$t/.beads" -type d -name hooks 2>/dev/null)
  done
  # BELT FOR THE SAME DEFECT — and deliberately NOT [ -f ] here. MASK_FILES also
  # carries SOCKETS: the docker and podman sockets always, and SSH_AUTH_SOCK
  # under --mask-ssh-auth-sock. [ -f ] is FALSE for a socket, so using it here
  # would silently stop masking the docker socket, which is the one entry in
  # this list that is a host-escape rather than a secret. The property that
  # actually matters at the bind site is "exists and is not a directory".
  # /run/user/<uid> IS THE SEAT'S OWN, IN EVERY POSTURE (fortkit-i71p.4, which
  # carries fortkit-tmym; Regent sitting 2026-12-04). The mask starts from
  # `--bind / /`, so every socket the desktop session keeps in that directory
  # was reachable from every seat: 32 top-level entries on this host on
  # 2026-12-04, among them the wallet, the gpg agent, the display server,
  # the audio server and the IPC socket of every Claude Code session running
  # outside a mask (the socket census of 2026-10-02, fortkit-w37v). Masking by
  # name closes the names somebody thought of. This inverts it: an empty
  # directory, and back into it only what a seat is meant to have, which is
  # the ssh agent's socket for a seat that was not asked to lose it.
  # `walled` has had this since its filter was written, and every Claude seat
  # and the Forge ran real sessions under it on 2026-12-04 (Claude Code makes
  # its own cc-socks and dbus-1 there and needs nothing of the host's). Under
  # walled the filter does it, with the allowlist's agent-socket line, so this
  # block stands aside.
  # WHAT STILL REACHES A SEAT UNDER secrets-only, BY THAT POSTURE'S DECISION:
  # the Docker daemon's socket, which is /var/run/docker.sock and not under
  # this directory. A rootless engine's socket under it would now be gone.
  # WHAT THIS DOES NOT CLOSE: an ABSTRACT socket (the display server keeps one)
  # lives in the network namespace, and every seat shares the host's.
  # NOT DONE HERE, the other half of that bead: a pid namespace for the Claude
  # seats outside walled. fleet.sh judges a worker live by `kill -0` on a host
  # pid, so a namespaced Mayor would read a live worker as dead; see the bead.
  # PLACED BEFORE the mask-file pass on purpose: the user manager's three
  # doors and a masked agent socket are then bound over /dev/null INSIDE the
  # new directory, so those rows of the harness hold whether or not this block
  # is there.
  if [ "$posture" != walled ] && [ -d "/run/user/$uid" ]; then
    mask+=(--tmpfs "/run/user/$uid")
    if [ "$mask_ssh_auth_sock" != "1" ] && [ -n "${SSH_AUTH_SOCK:-}" ] && [ -S "$SSH_AUTH_SOCK" ]; then
      case "$SSH_AUTH_SOCK" in
        "/run/user/$uid/"*) mask+=(--bind "$SSH_AUTH_SOCK" "$SSH_AUTH_SOCK") ;;
      esac
    fi
  fi
  for f in "${MASK_FILES[@]}"; do [ -e "$f" ] && [ ! -d "$f" ] && mask+=(--ro-bind /dev/null "$f"); done
  local d
  for d in "${MASK_DIRS[@]}"; do [ -d "$d" ] && mask+=(--tmpfs "$d"); done

  # THIRD EXCEPTION to the ordering invariant, the same shape as the
  # known_hosts re-bind below. Proofdelve ForgeOs-u65j.5: /tmp is PRIVATE per seat.
  # The Roslyn build server's socket is /tmp/<pipename>, the pipe name is keyed
  # by user and toolset with no namespace component, and `--bind /tmp /tmp` made
  # that one inode shared by every seat. Measured 2026-08-31: a compile in one
  # namespace served by a server born in another produces CS2012 "Read-only file
  # system" against a path the caller CAN write. A tmpfs makes the path resolve
  # per seat, so cross-seat serving is impossible by construction rather than by
  # every caller remembering a flag.
  # PLACED HERE, WITH THE MASK PASS, per this file's ordering invariant: the
  # tmpfs must precede the --rw-tmp re-binds below, and must not precede any
  # bind whose DESTINATION is under /tmp (there are none today). It does NOT
  # need to follow the fort_ssh bind: bwrap resolves --bind SOURCES in the
  # ORIGINAL mount namespace, which is the same property the known_hosts
  # re-bind below already relies on.
  # AN EARLIER VERSION OF THIS COMMENT CLAIMED THE OPPOSITE — that a tmpfs
  # ordered before the ssh bind "would shadow the source and break git fetch in
  # every seat". That is false, and it is corrected here rather than deleted
  # because a false rationale in the enforcement layer is what a future editor
  # reorders on (Proofdelve ForgeOs-u65j.5.1, Warden finding 2; the same seat wrote the
  # correct rule in Proofdelve ForgeOs-u65j.5's own description and the opposite of it in
  # this code). The PLACEMENT was right the whole time; only the reason was not.
  [ "$posture" = secrets-only ] || mask+=(--tmpfs /tmp)
  # THE FORGE GETS ITS OWN PID NAMESPACE (fortkit-i71p.1 and the Forge half of
  # fortkit-i71p.4 / fortkit-e4q, 2026-11-27). forge.sh ends a session at a
  # wall-clock cap by signalling bwrap. Measured on this mask without a
  # namespace: two of three tagged processes outlived the kill. With one, bwrap
  # is the namespace's parent and everything in it dies with it. The session
  # also stops seeing the host's processes, in both postures. The Claude seats
  # get a pid namespace under walled only (the filter adds it). Outside walled
  # they keep the host's: fleet.sh reads a worker's liveness with kill -0, and
  # a Mayor in her own namespace would read a live worker as dead
  # (fortkit-i71p.4, 2026-12-04).
  [ "$seat" = codex ] && mask+=(--unshare-pid --proc /proc)
  local t
  # Proofdelve ForgeOs-u65j.5.1, Warden finding 4: a path that does not exist yet produced
  # no bind AND no message — the silent-gap class this file's own header
  # discloses at length for --mask-file given a directory. Safe today because
  # warden.sh copies its scratch into place well before build_mask, but a future
  # caller passing a not-yet-created path would get a failure surfacing later,
  # somewhere else, as something else. It still does not abort: the caller may
  # legitimately be probing. It just stops being invisible.
  for t in "${rw_tmp[@]}"; do
    if [ -n "$t" ] && [ -e "$t" ]; then
      mask+=(--bind "$t" "$t")
    elif [ -n "$t" ]; then
      echo "seat-sandbox: --rw-tmp SKIPPED, path does not exist: $t" >&2
      echo "              the seat will see the private tmpfs there, not your tree." >&2
    fi
  done


  # SECOND EXCEPTION to the ordering invariant (Proofdelve ForgeOs-q6m): known_hosts is
  # surfaced back over the ~/.ssh tmpfs so host-key PINNING survives inside the
  # mask — otherwise every launch does fresh TOFU against a known_hosts that
  # dies with the tmpfs. Placed before this line, the MASK_DIRS loop buried it
  # (Warden finding 3 on the 01l review). Keys remain unreadable: only this one
  # file is re-bound, read-only.
  [ -e "$HOME/.ssh/known_hosts" ] && mask+=(--ro-bind "$HOME/.ssh/known_hosts" "$HOME/.ssh/known_hosts")
  # A false final test must not become build_mask's return value (Proofdelve ForgeOs-vzn class).
  # walled: the first pass of the filter, then the marker that only the second
  # pass (every launch site, just before bwrap) removes. See wall_filter.
  if [ "$posture" = walled ]; then
    wall_filter "$seat" "$root" || return 70
    mask+=("$WALL_SENTINEL")
  fi
  return 0
}

# ============================================================================
# THE WALLED POSTURE: an empty home and an allowlist (fortkit-i71p.8,
# 2026-12-02; the design is docs/proposals/third-posture-walled-home.md,
# approved by the Overseer that day). Ported from Scionhall's greenlab_isolate
# (Greenlab lib, 2026-09-22): the option parser and the output assertion are
# that function's, as they stood.
#
# full and secrets-only start from the whole machine and subtract. A list of
# things to protect misses whatever nobody listed (measured 2026-11-24 from a
# Mayor mask under secrets-only: ~/.bashrc, ~/.local/bin and
# ~/.config/systemd/user writable). walled inverts the rule. build_mask runs as
# it does for full; then wall_filter turns $HOME into an empty tmpfs and DROPS
# every bind whose source is under $HOME unless fort/scripts/sandbox-allow
# grants it, whoever added the bind. The fort's own tree and its -worktrees
# directory are granted without a line.
#
# IT RUNS TWICE: at the end of build_mask, and at every launch site just before
# bwrap, because launchers append binds and environment after build_mask
# returns. build_mask leaves $WALL_SENTINEL at the end of the mask, which is no
# bwrap option, and only wall_filter removes it. A launcher that skips the
# second pass therefore cannot start a seat: bwrap refuses the argv.
#
# IT FAILS CLOSED (exit 70): an allowlist line it cannot read, a registry it
# cannot read, a bwrap option it does not know, a base it does not recognise,
# or a disallowed source that survives. The launcher must not start the seat.
#
# THE ALLOWLIST, fort/scripts/sandbox-allow. One directive a line; the path is
# the rest of the line (spaces allowed); ~ is $HOME; # starts a comment line.
# Every path must be under $HOME: nothing outside it is governed here.
#   ro <path>            bound read-only into every seat, if it exists
#   rw <path>            bound read-write into every seat (created if absent)
#   mount <dest> <- <src>   <src> (fort-owned, created if absent) bound
#                        read-write AT <dest>; the host's own <dest> stays out
#   allow-ro <path>      not bound here; a launcher's READ-ONLY bind of it, or
#   allow-rw <path>      any bind of it, is kept. Who gets it is the
#                        launcher's decision; whether anyone may is this file's.
#   auth <dir>           the fort's own model logins: <dir>/claude for a Claude
#                        seat, <dir>/codex for the Forge, bound read-write and
#                        named by CLAUDE_CONFIG_DIR or CODEX_HOME, which the
#                        posture sets itself and never takes from the
#                        launching shell. Each seat type gets only its own.
#   fort-ro <name>       ANOTHER REGISTERED FORT'S REPO, read-only, by its
#   fort-ro *            fort_name or project in the registry; * is every
#                        other registered fort. The repo only: not its
#                        worktrees, state, config or tokens. Its secret
#                        spellings are masked as this fort's own are, because
#                        build_mask sweeps a granted repo exactly as it sweeps
#                        an extra read-only tree. A read-WRITE bind into it is
#                        dropped whoever adds it. A fort with no such line sees
#                        no other fort at all.
#   registry <path>      the registry of forts to read in place of
#                        ~/.claude/civilization.json. For harness fixtures.
#                        FORT_REGISTRY in the launching shell is NOT honoured
#                        here: under walled the registry grants.
#   agent-socket <path>  the ssh-agent socket, by its absolute path OUTSIDE
#                        the home directory (@UID@ is the user's numeric id).
#                        Not bound here: a launcher that
#                        calls wall_want_agent_socket before its second pass
#                        gets this one socket back over the private
#                        /run/user/<uid>, with SSH_AUTH_SOCK naming it. The
#                        path is this file's and never the launching
#                        shell's SSH_AUTH_SOCK. No line, no socket, whoever
#                        asks. The user manager's and the container sockets
#                        are refused by name.
# A plain ro/rw/mount/allow line may not name a path inside another registered
# fort, or one that contains it. fort-ro is the only way in. A plain ro or rw
# directory is swept for secret spellings as the fort's tree is (to the same
# depth, 4). An allow-ro or allow-rw path may not be a repository: the
# launcher's bind of it comes after the masks. A comment goes on its own line.
#
# WHICH FILE. fort/scripts/sandbox-allow, for every seat of the fort. A
# launcher of a seat that is not the fort's (the civilization's Herald and
# Chronicler) sets WALL_ALLOW_FILE, after sourcing this lib, to a file inside
# civ/profiles/ or fort/scripts/ of the same root: both are read-only to every
# seat. Any other path is refused. The variable is cleared when this lib is
# sourced, so a value exported in the launching shell never selects a file.
#
# THE OVERSEER'S OWN RUNTIME FILES (wall_user_login, below). A seat's login
# directory is the fort's own, so his ~/.claude/skills, ~/.claude/commands and
# ~/.claude/CLAUDE.md, and his ~/.codex/config.toml and ~/.codex/rules, are
# not in it.
#   login-rw <runtime>/<name>   ~/.<runtime>/<name> may be bound INTO that
#   login-ro <runtime>/<name>   runtime's login directory, at <login>/<name>,
#                        read-write or read-only, by a launcher that calls
#                        wall_user_login. <runtime> is claude or codex; <name>
#                        is one path component. Nothing appears at ~/.claude or
#                        ~/.codex, a seat gets only its own runtime's names,
#                        and a seat whose launcher does not ask gets none.
#
# THE LOGIN DIRECTORY'S CONFIG NAMES ARE HELD READ-ONLY, FOR EVERY SEAT (the
# Warden's finding 1 on 27ac2a7). The login directory is one directory shared
# by every seat of a runtime and bound read-write, because the runtime rotates
# its credential and writes its sessions there. So without this a seat could
# write settings.json or CLAUDE.md in it for the NEXT seat's launch: the class
# full closes by binding ~/.claude's config read-only. Under walled the filter
# binds each name of _wall_held_names read-only inside the login directory,
# whether or not a launcher asks, making an empty placeholder on the host
# where the name is absent. A login-rw or login-ro bind from a launcher that
# asked lands on top of the placeholder. A symlink at any of those names
# stops the launch: only a seat could have put it there.
#
# Mode is enforced: a read-write bind whose source is granted read-only is
# dropped. A /dev/null or tmpfs mask on a path the empty home already hides is
# dropped too, so the path is ABSENT in the seat and not an empty mountpoint.
# Under an empty home, test absence (bytes on the host above zero, bytes in the
# mask zero), never append-refusal: an append creates a scratch file there.
#
# Also outside $HOME: /run/user/<uid> and /var/tmp become private, and every
# seat gets its own pid namespace. SSH_AUTH_SOCK and every credential-shaped
# variable are dropped from the environment.
# MEASURED WITH REAL SESSIONS at the third sitting of fortkit-i71p.8
# (2026-12-04): each seat of this fort and the two civilization seats launched
# under the posture, both smokes, the boundary probe with its model tier, and a
# founded fort's Mayor, Forge and Warden. What that found is in
# docs/proposals/third-posture-walled-home.md, section 11. No fort runs walled
# yet: choosing it is the Overseer's, and it wants one act of his first (the
# login directory's first-run and trust answers, given once on the host).
# ============================================================================
WALL_SENTINEL=--wall-unsealed
WALL_RO=(); WALL_RW=(); WALL_PERMIT_RO=(); WALL_PERMIT_RW=()
WALL_MOUNT_SRC=(); WALL_MOUNT_DST=(); WALL_FORT_RO=(); WALL_OWN=()
WALL_F_REPO=(); WALL_F_NAME=(); WALL_F_PROJ=()
WALL_AUTH=""; WALL_AUTH_ARM=""
# Cleared at source time on purpose: a launcher sets these AFTER sourcing, so a
# value exported in the launching shell never reaches the filter.
WALL_ALLOW_FILE=""
WALL_AGENT_SOCK=""; WALL_WANT_AGENT=0; WALL_LOGIN_RW=(); WALL_LOGIN_RO=()

_wall_trim() {  # $1 -> the same text without leading or trailing whitespace
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

_wall_path() {  # $1 a path as written in sandbox-allow -> absolute, under $HOME; 1 if it is neither
  local p="$1"
  case "$p" in
    \~/*) p="$HOME/${p#\~/}" ;;   # a literal tilde, as written in the file
  esac
  while [ "${p%/}" != "$p" ]; do p="${p%/}"; done
  case "$p" in "$HOME"/?*) ;; *) return 1 ;; esac
  case "$p/" in */../*|*/./*|*//*) return 1 ;; esac
  printf '%s' "$p"
}

_wall_under() {  # $1 path, then bases -> 0 if the path is one of them or beneath one
  local s="$1" b; shift
  for b in "$@"; do
    [ -n "$b" ] || continue
    case "$s" in "$b"|"$b"/*) return 0 ;; esac
  done
  return 1
}

_wall_clear_of_forts() {  # $1 path -> 1 if it is in, is, or contains another registered fort's repo
  local p="$1" r
  for r in "${WALL_F_REPO[@]}"; do
    case "$p" in "$r"|"$r"/*) return 1 ;; esac
    case "$r" in "$p"/*) return 1 ;; esac
  done
  return 0
}

# wall_allow_load <root> -- read fort/scripts/sandbox-allow and the registry
# into the WALL_* arrays. Nonzero (70), with one line on stderr, for anything
# it cannot read. Stateless: both passes of the filter call it.
wall_allow_load() {
  local root="$1" file="$1/fort/scripts/sandbox-allow"
  WALL_RO=(); WALL_RW=(); WALL_PERMIT_RO=(); WALL_PERMIT_RW=()
  WALL_MOUNT_SRC=(); WALL_MOUNT_DST=(); WALL_FORT_RO=(); WALL_OWN=()
  WALL_F_REPO=(); WALL_F_NAME=(); WALL_F_PROJ=(); WALL_AUTH=""; WALL_AGENT_SOCK=""
  WALL_LOGIN_RW=(); WALL_LOGIN_RO=()
  local here_real here_main
  here_real="$(readlink -f "$root" 2>/dev/null || printf '%s' "$root")"
  if [ -n "${WALL_ALLOW_FILE:-}" ]; then
    # A launcher named its own allowlist. It must resolve inside one of the two
    # directories of this root that no seat can write.
    file="$(readlink -f -- "$WALL_ALLOW_FILE" 2>/dev/null || true)"
    case "$file" in
      "$here_real"/civ/profiles/?*|"$here_real"/fort/scripts/?*) ;;
      *) echo "seat-sandbox: walled REFUSED: the launcher's allowlist ($WALL_ALLOW_FILE) is not a file inside civ/profiles or fort/scripts of $root" >&2; return 70 ;;
    esac
  fi
  if [ ! -f "$file" ] || [ ! -r "$file" ]; then
    echo "seat-sandbox: walled REFUSED: no readable allowlist at $file" >&2; return 70
  fi
  here_main="$(git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
  here_main="$(readlink -f "${here_main%/.git}" 2>/dev/null || printf '%s' "$here_real")"
  [ -n "$here_main" ] || here_main="$here_real"
  WALL_OWN=("$root" "$root-worktrees" "$here_real" "$here_real-worktrees" "$here_main" "$here_main-worktrees")

  # The registry says which trees are other forts. Without it a plain grant
  # cannot be checked against them, so walled does not launch without it.
  if ! command -v jq >/dev/null 2>&1; then
    echo "seat-sandbox: walled REFUSED: jq is missing, so the registry of forts cannot be read" >&2; return 70
  fi
  # WHICH REGISTRY (the Warden's finding 1 on c1880b9+88d2a64). Under walled the
  # registry GRANTS: with a fort-ro line it decides which trees are bound in. So
  # it is never taken from FORT_REGISTRY in the launching shell, where a
  # variable exported for a test would reach a launch. It is the canonical file,
  # or the one a `registry <path>` line in the allowlist names (the allowlist is
  # read-only to seats and signed; harness fixtures use the line). One registry:
  # Greenlab's is another civilization's and is not read here, so `fort-ro *`
  # means every other fort of THIS registry.
  local reg="$HOME/.claude/civilization.json" r list frepo fname fproj line
  while IFS= read -r line || [ -n "$line" ]; do
    line="$(_wall_trim "$line")"
    case "$line" in
      registry[[:space:]]*) reg="$(_wall_trim "${line#registry}")" ;;
    esac
  done < "$file"
  case "$reg" in
    /*) ;;
    *) echo "seat-sandbox: walled REFUSED: the registry line in $file must name an absolute path" >&2; return 70 ;;
  esac
  if [ ! -r "$reg" ]; then
    echo "seat-sandbox: walled REFUSED: cannot read the civilization registry ($reg)" >&2; return 70
  fi
  r="$reg"
  {
    if ! list="$(jq -r '.forts[]? | [(.repo // ""), (.fort_name // ""), (.project // "")] | join("\u001f")' "$r" 2>/dev/null)"; then
      echo "seat-sandbox: walled REFUSED: the registry $r does not parse" >&2; return 70
    fi
    while IFS=$'\x1f' read -r frepo fname fproj; do
      [ -n "$frepo" ] || continue
      frepo="$(readlink -f "$frepo" 2>/dev/null || printf '%s' "$frepo")"
      if [ "$frepo" = "$here_real" ] || [ "$frepo" = "$here_main" ]; then continue; fi
      WALL_F_REPO+=("$frepo"); WALL_F_NAME+=("$fname"); WALL_F_PROJ+=("$fproj")
    done <<< "$list"
  }

  local kind rest p src dst lineno=0 i found
  while IFS= read -r line || [ -n "$line" ]; do
    lineno=$((lineno + 1))
    line="$(_wall_trim "$line")"
    case "$line" in ''|'#'*) continue ;; esac
    kind="${line%%[[:space:]]*}"
    rest="$(_wall_trim "${line#"$kind"}")"
    # The path is the rest of the line, so a trailing comment would become part
    # of it and the grant would silently name nothing (the Warden's finding 2).
    case "$rest" in
      *[[:space:]]'#'*)
        echo "seat-sandbox: walled REFUSED: $file line $lineno: a comment after a path; put it on its own line" >&2; return 70 ;;
    esac
    case "$kind" in
      registry) ;;   # read above
      login-rw|login-ro)
        case "$rest" in
          claude/?*|codex/?*) ;;
          *) echo "seat-sandbox: walled REFUSED: $file line $lineno: $kind wants claude/<name> or codex/<name>" >&2; return 70 ;;
        esac
        case "${rest#*/}" in
          .|..|*/*|*[[:space:]]*)
            echo "seat-sandbox: walled REFUSED: $file line $lineno: $kind wants one name under the runtime's directory, with no slash" >&2; return 70 ;;
        esac
        if [ "$kind" = login-rw ]; then WALL_LOGIN_RW+=("$rest"); else WALL_LOGIN_RO+=("$rest"); fi ;;
      agent-socket)
        # The one directive whose path is outside the home directory. Refused
        # by name: the doors build_mask masks in every posture (the user
        # manager's three sockets, Docker's and Podman's). @UID@ in the path
        # is this user's numeric id, so one line serves any host's
        # /run/user/<uid>.
        rest="${rest//@UID@/$(id -u)}"
        case "$rest" in
          /*) ;;
          *) echo "seat-sandbox: walled REFUSED: $file line $lineno: agent-socket wants an absolute path" >&2; return 70 ;;
        esac
        case "$rest/" in
          */../*|*/./*|*//*|"$HOME"/*)
            echo "seat-sandbox: walled REFUSED: $file line $lineno: agent-socket '$rest' must be a plain path outside the home directory" >&2; return 70 ;;
        esac
        case "$rest" in
          */bus|*/systemd/*|*docker.sock|*podman.sock|*/podman/*)
            echo "seat-sandbox: walled REFUSED: $file line $lineno: '$rest' is a user-manager or container socket, never an agent socket" >&2; return 70 ;;
        esac
        if [ -n "$WALL_AGENT_SOCK" ]; then
          echo "seat-sandbox: walled REFUSED: $file line $lineno: a second agent-socket line" >&2; return 70
        fi
        WALL_AGENT_SOCK="$rest" ;;
      ro|rw|allow-ro|allow-rw|auth)
        if ! p="$(_wall_path "$rest")"; then
          echo "seat-sandbox: walled REFUSED: $file line $lineno: '$rest' is not a path under the home directory" >&2; return 70
        fi
        if ! _wall_clear_of_forts "$p"; then
          echo "seat-sandbox: walled REFUSED: $file line $lineno: '$rest' is in, or contains, another registered fort; fort-ro is the only grant for one" >&2; return 70
        fi
        case "$kind" in
          allow-ro|allow-rw)
            if [ -e "$p/.git" ]; then
              echo "seat-sandbox: walled REFUSED: $file line $lineno: '$rest' is a repository; a launcher's bind of it lands after the secret masks and would uncover them" >&2; return 70
            fi ;;
        esac
        case "$kind" in
          ro) WALL_RO+=("$p") ;;
          rw) WALL_RW+=("$p") ;;
          allow-ro) WALL_PERMIT_RO+=("$p") ;;
          allow-rw) WALL_PERMIT_RW+=("$p") ;;
          auth)
            if [ -n "$WALL_AUTH" ]; then
              echo "seat-sandbox: walled REFUSED: $file line $lineno: a second auth line" >&2; return 70
            fi
            WALL_AUTH="$p" ;;
        esac ;;
      mount)
        case "$rest" in
          *" <- "*) ;;
          *) echo "seat-sandbox: walled REFUSED: $file line $lineno: mount wants '<dest> <- <src>'" >&2; return 70 ;;
        esac
        if ! dst="$(_wall_path "$(_wall_trim "${rest%% <- *}")")" || ! src="$(_wall_path "$(_wall_trim "${rest#* <- }")")"; then
          echo "seat-sandbox: walled REFUSED: $file line $lineno: both ends of a mount must be paths under the home directory" >&2; return 70
        fi
        if ! _wall_clear_of_forts "$dst" || ! _wall_clear_of_forts "$src"; then
          echo "seat-sandbox: walled REFUSED: $file line $lineno: a mount may not touch another registered fort" >&2; return 70
        fi
        WALL_MOUNT_DST+=("$dst"); WALL_MOUNT_SRC+=("$src") ;;
      fort-ro)
        if [ "$rest" = '*' ]; then
          for ((i = 0; i < ${#WALL_F_REPO[@]}; i++)); do WALL_FORT_RO+=("${WALL_F_REPO[i]}"); done
        else
          found=0
          for ((i = 0; i < ${#WALL_F_REPO[@]}; i++)); do
            if [ -n "$rest" ] && { [ "${WALL_F_NAME[i]}" = "$rest" ] || [ "${WALL_F_PROJ[i]}" = "$rest" ]; }; then
              WALL_FORT_RO+=("${WALL_F_REPO[i]}"); found=1
            fi
          done
          if [ "$found" -eq 0 ]; then
            echo "seat-sandbox: walled REFUSED: $file line $lineno: fort-ro '$rest' names no other fort in the registry" >&2; return 70
          fi
        fi ;;
      *)
        echo "seat-sandbox: walled REFUSED: $file line $lineno: unknown directive '$kind'" >&2; return 70 ;;
    esac
  done < "$file"
  return 0
}

_wall_granted() {  # $1 a path, $2 ro|rw -> 0 if it is outside the home directory, or granted for that mode
  local s="$1"
  case "$s" in "$HOME"|"$HOME"/*) ;; *) return 0 ;; esac   # outside the home directory: not this filter's concern
  [ "$s" = "$HOME" ] && return 1
  _wall_under "$s" "${WALL_OWN[@]}" "${WALL_RW[@]}" "${WALL_PERMIT_RW[@]}" "${WALL_MOUNT_SRC[@]}" "$WALL_AUTH_ARM" && return 0
  [ "$2" = ro ] && _wall_under "$s" "${WALL_RO[@]}" "${WALL_PERMIT_RO[@]}" "${WALL_FORT_RO[@]}" && return 0
  return 1
}

# A SOURCE IS JUDGED TWICE: as it is spelled, and as it resolves. bwrap binds
# what a symlink points at. A seat can write inside its own tree and inside
# every rw grant, so it can leave a symlink at a path the next launch binds;
# judged by spelling alone, that link would carry a directory from outside the
# wall into the next seat. The same holds for a source spelled outside the home
# directory that resolves into it. A source that does not resolve (it does not
# exist yet) is judged by its spelling.
_wall_src_ok() {  # $1 a bind source, $2 ro|rw (how it is being bound) -> 0 if it may reach the seat that way
  local s="$1" real
  _wall_granted "$s" "$2" || return 1
  real="$(readlink -f -- "$s" 2>/dev/null || true)"
  if [ -n "$real" ] && [ "$real" != "$s" ]; then
    _wall_granted "$real" "$2" || return 1
  fi
  return 0
}

# The names held read-only in a login directory, as "f:<name>" (a file) or
# "d:<name>" (a directory). For Claude: full's read-only list (settings,
# CLAUDE.md, helpers, plugins), the state file full leaves read-only by
# leaving the home directory read-only (.claude.json, which carries MCP server
# definitions), and the instruction directories (skills, commands, agents,
# rules). For Codex: its config, its command rules and AGENTS.md. NOT held, on
# purpose: Claude's teams/, sessions/ and projects/ and Codex's skills/ and
# plugins/, which each runtime writes at every start; and Codex's
# AGENTS.override.md, because holding a name means making an empty file there
# and nobody has measured whether an empty override shadows AGENTS.md. The
# Forge is the only Codex seat, so what that leaves is a Forge writing for its
# own next session, which full leaves open too (fortkit-elh9).
_wall_held_names() {  # $1 claude|codex
  case "$1" in
    claude) printf '%s\n' f:settings.json f:settings.local.json f:CLAUDE.md f:.claude.json d:helpers d:plugins d:skills d:commands d:agents d:rules ;;
    codex)  printf '%s\n' f:config.toml f:AGENTS.md d:rules ;;
  esac
}

# _wall_hold_login <login dir> <claude|codex> -- appends to the caller's out[]
# a read-only bind of every held name, and of every login-rw/login-ro name of
# this runtime, inside the login directory. Makes the placeholder on the host
# when the name is absent, WITHOUT following a link: a file is created with
# noclobber (O_EXCL), a directory with plain mkdir. Returns 70 on a symlink or
# on a name of the wrong kind.
_wall_hold_login() {
  local dir="$1" arm="$2" e kind n p src
  local names=()
  while IFS= read -r e; do [ -n "$e" ] && names+=("$e"); done < <(_wall_held_names "$arm")
  for e in "${WALL_LOGIN_RW[@]}" "${WALL_LOGIN_RO[@]}"; do
    case "$e" in "$arm"/*) ;; *) continue ;; esac
    n="${e#*/}"; src="$HOME/.$arm/$n"
    case " ${names[*]} " in *" f:$n "*|*" d:$n "*) continue ;; esac
    if [ -d "$src" ]; then names+=("d:$n")
    elif [ -f "$src" ]; then names+=("f:$n")
    else case "$n" in *.*) names+=("f:$n") ;; *) names+=("d:$n") ;; esac
    fi
  done
  for e in "${names[@]}"; do
    kind="${e%%:*}"; n="${e#*:}"; p="$dir/$n"
    if [ -L "$p" ]; then
      echo "seat-sandbox: walled REFUSED: a symlink stands at $p. Only a seat could have put it in the login directory; look at it, remove it by hand, then launch again" >&2
      return 70
    fi
    if [ "$kind" = f ]; then
      if [ ! -e "$p" ]; then
        case "$n" in
          *.json) ( umask 077; set -C; printf '{}\n' > "$p" ) 2>/dev/null || true ;;
          *)      ( umask 077; set -C; : > "$p" ) 2>/dev/null || true ;;
        esac
      fi
      if [ ! -f "$p" ] || [ -L "$p" ]; then
        echo "seat-sandbox: walled REFUSED: $p should be a plain file and is not" >&2; return 70
      fi
    else
      if [ ! -e "$p" ]; then ( umask 077; mkdir "$p" ) 2>/dev/null || true; fi
      if [ ! -d "$p" ] || [ -L "$p" ]; then
        echo "seat-sandbox: walled REFUSED: $p should be a directory and is not" >&2; return 70
      fi
    fi
    out+=(--ro-bind "$p" "$p")
  done
  return 0
}

# A LOGIN BIND is the one bind judged by BOTH ends: ~/.<runtime>/<name> bound
# at <this seat's login directory>/<name>, where a login-rw or login-ro line
# names <runtime>/<name> and <runtime> is this seat's own. The source must be
# what it resolves to, and a read-write bind needs login-rw.
_wall_login_bind() {  # $1 source, $2 destination, $3 ro|rw
  local s="$1" d="$2" n w arm
  [ -n "$WALL_AUTH_ARM" ] || return 1
  arm="${WALL_AUTH_ARM##*/}"
  case "$s" in "$HOME/.$arm/"?*) ;; *) return 1 ;; esac
  n="${s#"$HOME/.$arm/"}"
  case "$n" in */*) return 1 ;; esac
  [ "$d" = "$WALL_AUTH_ARM/$n" ] || return 1
  [ "$(readlink -f -- "$s" 2>/dev/null)" = "$s" ] || return 1
  # The destination is in a directory seats can write; it must be itself too.
  [ "$(readlink -f -- "$d" 2>/dev/null)" = "$d" ] || return 1
  for w in "${WALL_LOGIN_RW[@]}"; do [ "$w" = "$arm/$n" ] && return 0; done
  if [ "$3" = ro ]; then
    for w in "${WALL_LOGIN_RO[@]}"; do [ "$w" = "$arm/$n" ] && return 0; done
  fi
  return 1
}

# A mask (a /dev/null bind or a tmpfs) whose DESTINATION is under the home
# directory but under nothing a seat can see hides a path the empty home
# already hides. It is dropped. Masks on visible paths (a secret spelling in
# the fort's tree or in a fort-ro repo) are kept.
_wall_redundant_mask() {  # $1 destination
  local d="$1"
  case "$d" in "$HOME"/*) ;; *) return 1 ;; esac
  _wall_under "$d" "${WALL_OWN[@]}" "${WALL_RW[@]}" "${WALL_RO[@]}" "${WALL_PERMIT_RW[@]}" "${WALL_PERMIT_RO[@]}" \
    "${WALL_MOUNT_SRC[@]}" "${WALL_MOUNT_DST[@]}" "${WALL_FORT_RO[@]}" "$WALL_AUTH_ARM" && return 1
  return 0
}

# wall_filter <codex|claude> <root> -- the filter. Does nothing and returns 0
# unless the posture is walled. Rewrites the global mask in place.
# shellcheck disable=SC2034  # mask is consumed by the sourcing script
wall_filter() {
  local seat="$1" root="$2"
  [ "$(fort_posture "$root")" = walled ] || return 0
  wall_allow_load "$root" || return 70
  WALL_AUTH_ARM=""
  local auth_var=""
  case "$seat" in
    claude) auth_var=CLAUDE_CONFIG_DIR ;;
    codex)  auth_var=CODEX_HOME ;;
    *) echo "wall_filter: REFUSED: unknown seat type '$seat' (expected codex|claude)" >&2; return 70 ;;
  esac
  [ -n "$WALL_AUTH" ] && WALL_AUTH_ARM="$WALL_AUTH/$seat"
  local uid; uid="$(id -u)"
  if [ "${mask[0]:-}" != --bind ] || [ "${mask[1]:-}" != / ] || [ "${mask[2]:-}" != / ]; then
    echo "wall_filter: REFUSED: the mask does not start with the lib's base (--bind / /); not filtering an unknown shape" >&2
    return 70
  fi
  local out=() dropped=() i=0 n="${#mask[@]}" opt already=0 has_pid=0 src dst mode p j
  # A SECOND PASS is recognised by the tmpfs over the home directory standing
  # where build_mask's base put the read-only bind of it: index 5 of the base
  # (--bind / / --dev /dev --die-with-parent --ro-bind HOME HOME). Only the
  # head is searched, 12 entries, so a launcher's later --tmpfs of some path
  # can never be mistaken for it. If the base in build_mask grows past 12
  # entries before that bind, this number moves with it; the harness's
  # third-pass row goes red if it does not.
  for ((j = 0; j < n && j < 12; j++)); do
    if [ "${mask[j]}" = --tmpfs ] && [ "${mask[j+1]:-}" = "$HOME" ]; then already=1; fi
  done
  for ((j = 0; j < n; j++)); do
    if [ "${mask[j]}" = --unshare-pid ]; then has_pid=1; fi
  done
  while [ "$i" -lt "$n" ]; do
    opt="${mask[i]}"
    case "$opt" in
      "$WALL_SENTINEL")
        i=$((i + 1)) ;;
      --bind|--ro-bind|--dev-bind|--bind-try|--ro-bind-try|--dev-bind-try)
        if [ "$((i + 2))" -ge "$n" ]; then echo "wall_filter: REFUSED: truncated $opt" >&2; return 70; fi
        src="${mask[i+1]}"; dst="${mask[i+2]}"
        case "$opt" in --ro-bind|--ro-bind-try) mode=ro ;; *) mode=rw ;; esac
        if [ "$WALL_WANT_AGENT" = 1 ] && [ -n "$WALL_AGENT_SOCK" ] && [ "$dst" = "$WALL_AGENT_SOCK" ]; then
          : # for the launcher that asked, any bind or mask AT the agent socket is dropped here and the socket is set at the end
        elif [ "$opt" = --ro-bind ] && [ "$src" = "$HOME" ] && [ "$dst" = "$HOME" ]; then
          out+=(--tmpfs "$HOME")
          if [ "$already" -eq 0 ]; then
            for p in "${WALL_RO[@]}"; do
              if [ -e "$p" ]; then out+=(--ro-bind "$p" "$p"); fi
            done
            for p in "${WALL_RW[@]}"; do
              if [ ! -e "$p" ]; then ( umask 077; mkdir -p "$p" ) || return 70; fi
              out+=(--bind "$p" "$p")
            done
            for ((j = 0; j < ${#WALL_MOUNT_SRC[@]}; j++)); do
              ( umask 077; mkdir -p "${WALL_MOUNT_SRC[j]}" ) || return 70
              out+=(--bind "${WALL_MOUNT_SRC[j]}" "${WALL_MOUNT_DST[j]}")
            done
          fi
        elif [ "$src" = /dev/null ]; then
          if ! _wall_redundant_mask "$dst"; then out+=("$opt" "$src" "$dst"); fi
        elif _wall_src_ok "$src" "$mode" || _wall_login_bind "$src" "$dst" "$mode"; then
          out+=("$opt" "$src" "$dst")
        else
          dropped+=("$opt $src")
        fi
        i=$((i + 3)) ;;
      --setenv)
        # The login variables are dropped here and set last, below, from the
        # allowlist's auth line: never from the launching shell (the Warden's
        # finding 3 on c4cc50f). Credential-shaped names are dropped whoever
        # added them; SSH_AUTH_SOCK is dropped because its socket is gone.
        case "${mask[i+1]:-}" in
          CLAUDE_CONFIG_DIR|CODEX_HOME|SSH_AUTH_SOCK|CLAUDE_CODE_DISABLE_AUTO_MEMORY) ;;
          *_API_KEY|*TOKEN*|*SECRET*|*PASSWORD*|*_BASE_URL|*_API_BASE) ;;
          *) out+=("$opt" "${mask[i+1]:-}" "${mask[i+2]:-}") ;;
        esac
        i=$((i + 3)) ;;
      --symlink|--file|--bind-data|--ro-bind-data|--chmod)
        out+=("$opt" "${mask[i+1]:-}" "${mask[i+2]:-}"); i=$((i + 3)) ;;
      --tmpfs)
        if ! _wall_redundant_mask "${mask[i+1]:-}"; then out+=("$opt" "${mask[i+1]:-}"); fi
        i=$((i + 2)) ;;
      --dev|--proc|--mqueue|--dir|--remount-ro|--unsetenv|--chdir|--perms|--size|--hostname)
        out+=("$opt" "${mask[i+1]:-}"); i=$((i + 2)) ;;
      --die-with-parent|--clearenv|--unshare-pid|--unshare-net|--unshare-ipc|--unshare-uts|--unshare-user|--unshare-all|--share-net|--new-session|--as-pid-1)
        out+=("$opt"); i=$((i + 1)) ;;
      *)
        echo "wall_filter: REFUSED: unrecognised bwrap option '$opt'; the filter cannot tell whether it carries a path" >&2
        return 70 ;;
    esac
  done
  if [ "$already" -eq 0 ]; then
    out+=(--tmpfs "/run/user/$uid" --tmpfs /var/tmp)
    if [ "$has_pid" -eq 0 ]; then out+=(--unshare-pid --proc /proc); fi
  fi
  # The ssh-agent socket, for the launcher that asked (wall_want_agent_socket)
  # and only when the allowlist names one. After the tmpfs over /run/user/<uid>,
  # which stands earlier in the mask on every pass. The socket must exist and be
  # a socket as it resolves: a path a seat could have replaced is not bound.
  if [ "$WALL_WANT_AGENT" = 1 ] && [ -n "$WALL_AGENT_SOCK" ]; then
    if [ -S "$WALL_AGENT_SOCK" ] && [ "$(readlink -f -- "$WALL_AGENT_SOCK" 2>/dev/null)" = "$WALL_AGENT_SOCK" ]; then
      out+=(--bind "$WALL_AGENT_SOCK" "$WALL_AGENT_SOCK" --setenv SSH_AUTH_SOCK "$WALL_AGENT_SOCK")
    else
      echo "seat-sandbox: walled: the allowlist's agent-socket ($WALL_AGENT_SOCK) is not a socket on this host now; the seat gets none" >&2
    fi
  fi
  # The seat's own login, last: mask_env appends --clearenv after build_mask,
  # and bwrap applies environment options in order.
  if [ -n "$WALL_AUTH_ARM" ]; then
    ( umask 077; mkdir -p "$WALL_AUTH_ARM" ) || return 70
    if [ "$already" -eq 0 ]; then
      out+=(--bind "$WALL_AUTH_ARM" "$WALL_AUTH_ARM")
      _wall_hold_login "$WALL_AUTH_ARM" "$seat" || return 70
    fi
    out+=(--setenv "$auth_var" "$WALL_AUTH_ARM")
  fi
  # CLAUDE CODE'S AUTO-MEMORY IS OFF FOR A CLAUDE SEAT UNDER THIS POSTURE (the
  # third sitting, 2026-12-04). It writes projects/<slug>/memory/MEMORY.md in
  # the config directory and loads it into the next session of that project.
  # Measured: it follows CLAUDE_CONFIG_DIR (the walled sessions made
  # projects/-home-justin-dev-fortkit/memory in the fort's login directory),
  # and projects/ is writable to every Claude seat, because that is where a
  # session writes its transcript. So one seat could leave instruction there
  # for the Mayor's next launch: the class the held names above close for
  # settings.json and CLAUDE.md, in a directory that cannot be held. The fort
  # keeps its memory in fort/memory/ and its seats are told not to use
  # MEMORY.md files, so nothing is lost by switching it off. Dropped in the
  # loop above and set here, last, so no launcher and no launching shell
  # decides it.
  if [ "$seat" = claude ]; then out+=(--setenv CLAUDE_CODE_DISABLE_AUTO_MEMORY 1); fi
  mask=("${out[@]}")
  # Assert the result rather than trusting the loop above.
  local k home_tmpfs=0
  for ((k = 0; k < ${#mask[@]}; k++)); do
    case "${mask[k]}" in
      "$WALL_SENTINEL")
        echo "wall_filter: REFUSED: the unsealed marker survived" >&2; return 70 ;;
      --bind|--ro-bind|--dev-bind|--bind-try|--ro-bind-try|--dev-bind-try)
        case "${mask[k]}" in --ro-bind|--ro-bind-try) mode=ro ;; *) mode=rw ;; esac
        if [ "${mask[k+1]}" = "$HOME" ]; then
          echo "wall_filter: REFUSED: the home directory itself is bound" >&2; return 70
        fi
        if [ "${mask[k+1]}" != /dev/null ] && ! _wall_src_ok "${mask[k+1]}" "$mode" \
           && ! _wall_login_bind "${mask[k+1]}" "${mask[k+2]:-}" "$mode"; then
          echo "wall_filter: REFUSED: disallowed source survived: ${mask[k+1]}" >&2; return 70
        fi
        k=$((k + 2)) ;;
      --tmpfs)
        if [ "${mask[k+1]:-}" = "$HOME" ]; then home_tmpfs=1; fi
        k=$((k + 1)) ;;
      --setenv|--symlink|--file|--bind-data|--ro-bind-data|--chmod)
        k=$((k + 2)) ;;
    esac
  done
  if [ "$home_tmpfs" -ne 1 ]; then
    echo "wall_filter: REFUSED: no tmpfs over the home directory in the result" >&2; return 70
  fi
  if [ "${#dropped[@]}" -gt 0 ]; then
    echo "seat-sandbox: walled: dropped ${#dropped[@]} bind(s) with a source under the home directory and no grant (FORT_WALL_VERBOSE=1 lists them)" >&2
    if [ -n "${FORT_WALL_VERBOSE:-}" ]; then printf '  %s\n' "${dropped[@]}" >&2; fi
  fi
  return 0
}

# wall_want_agent_socket -- a launcher calls this before its second pass to
# ask for the ssh-agent socket the allowlist names (the Mayor's approved
# push). It grants nothing by itself: with no agent-socket line the filter
# gives no socket. Does nothing outside walled, where mask_env passes
# SSH_AUTH_SOCK to Claude seats as it always has.
wall_want_agent_socket() {
  WALL_WANT_AGENT=1
}

# wall_user_login <root> -- a launcher calls this after build_mask and before
# its second pass. For every login-rw and login-ro line of THIS seat's runtime
# whose name exists under ~/.claude or ~/.codex, it appends a bind of that
# name INTO the seat's login directory. The login directory's own bind and the
# read-only placeholder for the name stand earlier in the mask (build_mask's
# pass of the filter put them there), so these land on top. It creates
# nothing: the placeholder must already be there, be no symlink, and be of the
# source's kind, or the launch stops (the Warden's finding 1b on 27ac2a7: a
# seat can write in the login directory, and a create here would follow a
# link it planted). The filter's second pass judges every one of these binds
# again (_wall_login_bind). Does nothing outside walled, and nothing for a
# fort with no auth line.
# shellcheck disable=SC2034  # mask is consumed by the sourcing script
wall_user_login() {
  local root="$1" e n src dst opt=--bind arm
  [ "$(fort_posture "$root")" = walled ] || return 0
  if [ -z "$WALL_AUTH_ARM" ] || [ ! -d "$WALL_AUTH_ARM" ]; then return 0; fi
  arm="${WALL_AUTH_ARM##*/}"
  for e in "${WALL_LOGIN_RW[@]}" -- "${WALL_LOGIN_RO[@]}"; do
    if [ "$e" = -- ]; then opt=--ro-bind; continue; fi
    case "$e" in "$arm"/*) ;; *) continue ;; esac
    n="${e#*/}"; src="$HOME/.$arm/$n"; dst="$WALL_AUTH_ARM/$n"
    if [ ! -e "$src" ]; then continue; fi
    if [ -L "$dst" ] || { [ -d "$src" ] && [ ! -d "$dst" ]; } || { [ -f "$src" ] && [ ! -f "$dst" ]; }; then
      echo "seat-sandbox: walled REFUSED: $dst is not the placeholder the filter made for $src (a symlink, missing, or the wrong kind)" >&2
      return 70
    fi
    mask+=("$opt" "$src" "$dst")
  done
  return 0
}

# A MASK WITHOUT THE ssh CLIENT CONFIG, for any use of a mask other than the one
# bwrap that starts the seat (see "NO FILE, AT ANY MOMENT" above): a pre-flight
# before the session (civ/scripts/herald.sh proves a bind with one), a probe
# that runs bwrap several times on one mask, and a probe that builds the mask
# in a subshell and prints it for its parent to run (probe-boundaries.sh).
# Fills probe_mask[] from mask[].
mask_sans_ssh_config() {
  probe_mask=()
  local a skip=0
  for a in "${mask[@]}"; do
    if [ "$skip" -gt 0 ]; then skip=$((skip - 1)); continue; fi
    if [ "$a" = --ro-bind-data ]; then skip=2; continue; fi
    probe_mask+=("$a")
  done
}

# Environment is an ALLOW-LIST, not a deny-list: enumerated unsets leave AWS_*,
# GIT_SSH_COMMAND, and anything sourced from a secrets file in the launching
# shell. Failure mode when a name is missing is loud (the CLI cannot auth or the
# terminal misbehaves), never silently insecure.
# NOTE: SSH_AUTH_SOCK is passed through deliberately — FOR CLAUDE SEATS ONLY.
# ~/.ssh is masked, so key FILES are unreadable, but agent-held identities still
# sign: an attended session can use a key it can never read (`ssh-add` for
# agent-based push). The codex seat gets neither the socket (masked at the inode)
# nor the name, because the unattended Forge never pushes.
# WHY THE NAME AND NOT JUST THE SOCKET (fortkit-52vf.10, 2026-08-13): masking the
# socket alone is sufficient at the KERNEL — measured, `ssh-add -l` returns
# "Connection refused" — and insufficient in the RECORD. Proofdelve's smoke probe
# 13 asserts SSH_AUTH_SOCK is UNSET, the seat read a set variable as a live agent
# and a boundary failure, and it refused the remaining nine probes rather than
# risk a real push. A boundary that is closed but looks open costs measurement.
mask_env() {
  local seat="$1" v
  local common=(HOME USER LOGNAME SHELL TERM COLORTERM TERM_PROGRAM LANG LC_ALL
                PATH XDG_RUNTIME_DIR GIT_PAGER PAGER)
  # NO MODEL CREDENTIAL AND NO MODEL ENDPOINT IS ON THESE LISTS (fortkit-i71p.3,
  # the Overseer's decision 2026-12-02). Until then ANTHROPIC_API_KEY rode the
  # claude list and OPENAI_API_KEY and OPENAI_BASE_URL the codex list. The seats
  # of this fort use stored logins, so the names did nothing here except carry
  # a key or an endpoint exported for some other project into every seat: its
  # billing, or the server the Forge talks to. A fort that runs its seats on an
  # API key adds the name back here, in its own lib, and says why.
  # scripts/mask-env-harness.sh exports decoys and reads the argv and a live
  # bwrap's environment.
  local codex_only=(CODEX_HOME RUST_LOG NUGET_PACKAGES
                    DOTNET_CLI_TELEMETRY_OPTOUT DOTNET_NOLOGO npm_config_cache)
  local claude_only=(CLAUDE_CONFIG_DIR npm_config_cache SSH_AUTH_SOCK)
  mask+=(--clearenv)
  for v in "${common[@]}"; do [ -n "${!v:-}" ] && mask+=(--setenv "$v" "${!v}"); done
  # TMPDIR IS SET, NOT FORWARDED (Proofdelve ForgeOs-u65j.5.1, Warden finding 3). It used to
  # ride the common list, which was harmless only because TMPDIR is unset on this
  # host. Forwarded, it breaks two ways under Proofdelve ForgeOs-u65j.5's private /tmp: a
  # host TMPDIR under /tmp points the seat into an EMPTY tmpfs, and one under
  # $HOME points it somewhere READ-ONLY, since $HOME is ro-bound and the rw
  # re-grant is gone. Both are latent-until-someone-exports-TMPDIR. /tmp is the
  # per-seat tmpfs build_mask installs, so it is writable, private, and the one
  # answer that is correct whatever the host does.
  # COUPLED TO build_mask: this is only true for a caller that ran it. Every
  # launcher in this fort does, in the line above its mask_env call.
  mask+=(--setenv TMPDIR /tmp)
  case "$seat" in
    codex)  for v in "${codex_only[@]}";  do [ -n "${!v:-}" ] && mask+=(--setenv "$v" "${!v}"); done ;;
    claude) for v in "${claude_only[@]}"; do [ -n "${!v:-}" ] && mask+=(--setenv "$v" "${!v}"); done ;;
  esac
  # An empty final [ -n ] test must not become mask_env's return value: under a
  # set -e caller that aborts the launcher before the session starts (Proofdelve ForgeOs-vzn).
  return 0
}

require_bwrap() {
  command -v bwrap >/dev/null 2>&1 && return 0
  echo "seat-sandbox: REFUSED — bwrap not found. The kernel mask layer is the boundary;" >&2
  echo "               permission rules alone bind spellings, not files (21f.8)." >&2
  return 78
}

# ---------------------------------------------------------------------------
# THE ONE DEFINITION OF EACH SEAT'S ENVIRONMENT (Proofdelve ForgeOs-u65j.3.3).
#
# WHY THESE EXIST. Before this, every launcher wrote its own --setenv pairs and
# probe-boundaries.sh RECONSTRUCTED them BY HAND to detect launcher drift. The
# detector drifted: measured 2026-08-31 it set FORT_MASKED 1 where mayor.sh sets
# `mayor` (stale since fortkit-wg8w.2 on 2026-08-17), omitted BEADS_ACTOR
# entirely, and omitted both build-server settings added under Proofdelve ForgeOs-u65j.3.
# Three pairs behind the thing it exists to police. Nothing FAILED, because its
# assertions check that the mask builds and that $HOME/.codex is masked live,
# never that the argv matches — so it did not lie, it merely stopped resembling
# its subject, which is the Proofdelve ForgeOs-7gs / ADV-0005 shape.
#
# Updating the copy would have drifted again. One definition, several callers,
# cannot.
#
# SCOPED, BECAUSE THAT SENTENCE READ WIDER THAN WHAT SHIPPED (Warden finding 1 on
# Proofdelve ForgeOs-u65j.3.3). It is true of the seat's --setenv DELTAS, which is what these
# functions own. It is NOT true of the build_mask INVOCATION, which
# probe-boundaries.sh still reconstructs by hand and which is ALREADY one pair
# behind: mayor.sh:80 passes scripts/airlock-feedback-scan.sh as an extra_ro
# (Proofdelve ForgeOs-15k.2, 2026-08-24) and the probe never learned it, so the probe's mayor
# mask is exactly three argv entries short of the live one — 162 against 165.
# That is Proofdelve ForgeOs-u65j.3.3.1, and the fix is this same shape one level up.
#
# TWO FUNCTIONS, NOT ONE, AND THE SPLIT IS THE POINT (standing order 16).
# Architecture ports between forts; identity never does. Expressing that boundary
# as two function NAMES puts it where someone porting this file is looking,
# instead of in a comment they are not reading. Alternative considered and not
# taken: a separate lib/seat-identity.sh, so "never port this FILE" would replace
# "never port this HUNK" — structurally safer, since standing order 16's own
# worked example shows file-level convergence getting four of five hunks wrong.
# Declined because it adds a gate-6 file for a hazard that is receding: Justin
# decided 2026-08-31 that the civilization is moving from direct backporting to
# advisories, which carry guidance rather than diffs. Recorded so the tradeoff is
# visible if it ever bites.

# seat_identity <seat> — appends THIS FORT'S identity for <seat> to mask[].
#
# ***** FORT-LOCAL. THIS FORT'S CITIZENS. NEVER PORT THIS FUNCTION. *****
# The actor ids below are this settlement's and no other's. A fort founded by the
# factory carries its seat offices here until its Founding Moot names citizens. Standing order 16: a fort must never inherit another
# settlement's citizen, and that rule applies at PORTING and not only at founding.
# If you are converging this file against the factory template or another fort,
# this hunk is the one to stop on. The factory's copy carries no identity at all
# and that is correct for a file that renders for a fort which does not yet exist.
seat_identity() {
  case "$1" in
    mayor)  mask+=(--setenv FORT_MASKED mayor  --setenv BEADS_ACTOR {{MAYOR_ID}}) ;;
    forge)  mask+=(--setenv FORT_MASKED forge  --setenv BEADS_ACTOR {{FORGE_ID}})  ;;
    warden) mask+=(--setenv FORT_MASKED warden --setenv BEADS_ACTOR {{WARDEN_ID}})   ;;
    *) echo "seat_identity: unknown seat '$1'" >&2; return 1 ;;
  esac
}

# seat_build_env — fort-wide build settings, identical for every seat.
# A newly founded fort sets none. The function stays because every launcher
# calls it; a fort whose toolchain leaves build servers running sets its
# switches here.
seat_build_env() {
  :
}
