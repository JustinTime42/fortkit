# A third sandbox posture: the walled home

Proposal for the Overseer. Bead `fortkit-i71p.8`. Written 2026-12-02 by the
Regent (Calder Sealbroken, session 2026-11-22T135150, model fable). Nothing in
this document is built. Section 7 lists the four decisions that are his.

## 1. Why

Manyhalls has two postures. Both start from the whole machine and subtract.

- `full` binds the home directory read-only, then re-grants what a seat writes.
  A seat can still READ nearly everything under it.
- `secrets-only` (what Manyhalls runs) leaves the home directory writable and
  masks named secrets and other forts.

Measured on 2026-11-24 from a Mayor mask under `secrets-only`, by permission
test only: `~/.bashrc`, `~/.local/bin`, `~/.config/systemd/user`, and
Greenlab's capital, ledger and stored logins are writable. Measured today:
`~/.claude/projects` holds 2.4 GB of session transcripts for 635 project
directories, and every Manyhalls seat can read and write all of it in both
postures, because `~/.claude` is granted whole.

A list of things to protect misses whatever nobody thought to list. The third
posture inverts the rule, as Scionhall's `greenlab_isolate` does: the home
directory is EMPTY, and a seat sees only what an allowlist puts back.

## 2. The rule

1. `$HOME` is an empty tmpfs.
2. `build_mask` runs as it does today. Then one filter pass drops every bind
   whose source is under `$HOME` and is not on the allowlist, whoever added it.
3. The filter runs again at each launch site, just before `bwrap`, because
   launchers append binds after `build_mask`.
4. It fails closed. An option it cannot parse, a base it does not recognise,
   or a disallowed source that survives returns nonzero, and the launcher
   starts no seat. (Greenlab's parser and its output check port as they stand.)
5. `/tmp`, `/var/tmp` and `/run/user/<uid>` are private. Every seat gets its
   own pid namespace (the Forge already has one since `fortkit-i71p.1`). This
   also closes the socket census finding (`fortkit-tmym`) and `fortkit-e4q`.
6. The Docker and Podman sockets are masked, as in `full`. A seat with Docker
   can mount any host path, so a wall with Docker is not a wall.

## 3. The allowlist for Manyhalls

Read from today's `full` mask (258 argv entries for a Claude seat) and from
where the toolchains resolve on this host.

| Path | Mode | Who | Why |
|---|---|---|---|
| the fort's tree, and its `-worktrees` | as today, with every carve-out | all | the work |
| `~/.nvm` | read-only | all | node, npm, and the codex CLI live here |
| `~/.local/bin/bd`, `~/.local/bin/claude`, `~/.local/share/claude` | read-only | all | two binaries, not the directory: `~/.local/bin` also holds the launcher wrappers |
| `~/.gitconfig`, `~/.gitignore_global` | read-only | all | commits carry the right author |
| `~/.npm`, `~/.cache` | read-write, FORT-OWNED copies under `~/.local/share/manyhalls/cache` mounted at those paths | all | tool caches; the host's own caches stay out |
| `~/.local/state/manyhalls-fleet` | read-write | Mayor, Forge, Workbench | the halt file, locks, worker records |
| `~/.local/state/manyhalls-keep`, `~/.local/state/civ-keep` | read-only | all | the Overseer's signing record |
| `~/.local/share/manyhalls/warden` | per review, as today | Warden, Mayor | review copies and results |
| `~/.claude/civilization.json` | read-only | all | the registry |
| `~/.ssh/known_hosts` | read-only | Mayor | host-key pinning for a push he approved |
| the ssh-agent socket | the one socket, resurfaced | Mayor | the same push |
| the runtime's login | see decision 1 | each seat, its own runtime only | the model session |

Absent, and today present: every other repository under `~/dev`, all four
other forts, Greenlab, `~/.bashrc` and every other startup file, `~/.local/bin`,
`~/.config` (systemd units, `gh`, the Keep tokens), `~/.azure`, `~/.docker`,
`~/.ssh` keys, `~/Documents`, the other runtime's login, and other projects'
transcripts.

## 4. What breaks, and what each costs

- **Docker inside a seat.** Manyhalls has no Docker test. A fort that has one
  (Proofdelve's migration tests) runs it on the host through the fleet's host
  verify, as it did under `full`.
- **Headless browser screenshots.** Chromium needs its cache; it gets the
  fort-owned `~/.cache`. To be measured, not assumed.
- **Reading another fort from a seat.** The Mayor can no longer open
  Proofdelve's tree. The digest, the Keep, the drift watcher and the Herald all
  run on the host or in their own launchers, so no scheduled job is affected.
  See decision 2.
- **User-level skills and commands.** He ruled on 2026-11-22 that these stay
  writable in Manyhalls masks. They are under `~/.claude`. See decision 1.
- **Anything nobody listed.** The first launch of each seat under the new
  posture will fail on something. That is the purpose of measuring each seat
  with its smoke before the posture is offered.

## 5. How it is proven

- `scripts/mask-harness.sh` gains a posture arm: every existing assertion,
  plus absence checks (host byte count above zero, byte count in the mask
  zero) for a decoy secret in a directory nobody listed, a sibling repository,
  `~/.bashrc`, and the other runtime's login. Under an empty home an "append
  must fail" check creates a scratch file and reads as writable, so absence is
  asserted and never append-refusal (recorded 2026-10-19).
- A filter harness: an unparseable option, an unknown base and a surviving
  source each refuse; a bind appended after `build_mask` is dropped by the
  second pass.
- `probe-boundaries.sh`, `FORGE_SMOKE` and `WARDEN_SMOKE` gain a third expected
  table. Each is run under all three postures before the signature. (They
  have not yet been run under `full`; that gap closes here.)
- One real Mayor launch, one real Forge bead and one real Warden review under
  the new posture, each with `/proc/<pid>/mountinfo` read from the host.
- A founded throwaway fort launches its seats under the posture.

## 6. How a fort chooses it

`fort/scripts/sandbox-posture` takes a third value, `walled`. The per-fort
allowlist is data in one file, `fort/scripts/sandbox-allow` (toolchain paths
differ by product: `~/.dotnet`, `~/.cargo`). The filter itself is package code.
Manyhalls moves to `walled` only on his word, after section 5 is green. The
factory template ships `walled` once Manyhalls has run on it for a week of
real work. `full` and `secrets-only` stay.

## 7. Decisions for the Overseer

1. **Where the model logins live.**
   - (a) Fort-owned logins, as Greenlab did: he runs `claude` and `codex` login
     once each with the config directory pointed at
     `~/.local/share/manyhalls/auth/`. The cleanest wall. His user-level
     skills, commands and `CLAUDE.md` are then bound in read-write by name,
     per his ruling. Seat transcripts land in the fort's own directory.
   - (b) His real `~/.claude`, but only the named parts: the credentials file,
     settings (read-only), skills and commands (read-write), and this fort's
     own project transcripts. Other projects' transcripts are absent. No second
     login. Whether Claude Code starts with a partial directory must be
     measured (it writes `teams/` and `sessions/` at every start).
   - For the Forge, (a) in either case: Codex rotates its token by renaming
     inside its directory, so the directory must be bound whole, and his own
     holds history and memories from every project.
   - **Recommendation: (a) for Codex, (b) for Claude if it measures clean,
     else (a).**
2. **Other forts.** Absent (recommended), or read-only as today. Absent means
   a Manyhalls seat asked about Proofdelve reads its digest or asks him.
3. **The name.** `walled` (recommended), `isolated`, or his word.
4. **Order of work.** Build it now, before the package (recommended: the
   package should ship with its boundary), or after.

## 8. Size

About three Regent sittings: the filter and its harness; the allowlist, the
logins and the three smokes; the real launches and the founded-fort proof.
Each is reviewed by the Warden and signed at gates 1 and 6.

## 9. As built, first sitting (2026-12-02, session 2026-12-02T150657)

Appended by the Regent (model fable). Sections 1 to 8 are the proposal as the
Overseer approved it and are unchanged. This section records what the first
sitting built and where it departs from them.

Built: the filter (`wall_filter`) and the allowlist reader (`wall_allow_load`)
in `fort/scripts/lib/seat-sandbox.sh`; the posture word `walled`; Manyhalls's
allowlist `fort/scripts/sandbox-allow`; the second pass at all six launch
sites; `scripts/wall-harness.sh` as a verifier step; the factory templates.
Manyhalls still runs `secrets-only`. No fort runs `walled`.

Departures and additions:

1. **Other forts can be granted, per fort (the Overseer, 2026-12-02, amending
   decision 2).** His requirement: the per-fort allowlist must be able to grant
   read-only access to other forts' repos, because the Bartizan fort
   (`docs/specs/bartizan-founding-brief.md`, `fortkit-up0r`) will need it;
   Manyhalls's own default stays absent. The directive is `fort-ro <name>` or
   `fort-ro *`, resolved through the registry. It grants the repo only, never
   its worktrees, state, config or tokens. The granted repo is swept for
   secret spellings as the fort's own tree is, and a read-write bind into it
   is dropped whoever adds it. A plain grant that names a path in, or
   containing, another registered fort is refused, so `fort-ro` is the only
   way in. Manyhalls's file has no such line.
2. **Logins are fort-owned for both runtimes** (decision 1 took its second
   branch for Claude as well; measured 2026-12-02, recorded on the bead). The
   allowlist's `auth` line names the directory. The logins themselves are not
   made yet.
3. **Mode is enforced.** A grant is read-only or read-write, and a read-write
   bind of a read-only grant is dropped. Greenlab's filter did not distinguish.
4. **`allow-ro` and `allow-rw`.** The table in section 3 has a "Who" column.
   The file has no seat column. A path that only some seats get is permitted
   by the file and bound by the launcher that needs it.
5. **A launcher cannot skip the second pass.** `build_mask` leaves a marker at
   the end of the mask that is no bwrap option; only the filter removes it.
6. **Not built, for the next sittings:** the two logins and the user-level
   skills, commands and `CLAUDE.md` bound into the Claude login directory; the
   Mayor's agent socket for an approved push (the filter drops
   `SSH_AUTH_SOCK` and hides `/run/user/<uid>` today); grants for the Herald's
   vault and the Chronicler; the posture arm of `mask-harness.sh`; the third
   expected table in `probe-boundaries.sh` and both smokes; the real launches
   and the founded-fort launch proof of section 5.

### After the Warden's review of the first sitting (2026-12-02)

Ilva Trueglass reviewed `c1880b9` and `88d2a64`: ESCALATE, no blocking
finding. Folded in the commit that follows them:

- The registry is never taken from `FORT_REGISTRY` in the launching shell
  under walled, because with a `fort-ro` line the registry grants. It is the
  canonical file, or the one a `registry <path>` line in the allowlist names.
  Greenlab's registry is not read; `fort-ro *` means every other fort of this
  one registry (her finding 1).
- A comment after a path on an allowlist line is refused (finding 2).
- A plain `ro` or `rw` directory is swept for secret spellings; an `allow-ro`
  or `allow-rw` path may not be a repository (finding 3).
- Harness rows for a source bound at a destination outside the home
  directory, directly and through a symlink that lives outside it (finding 4).

Recorded, not changed:

- `rw ~/.local/state/manyhalls-fleet` reaches every seat, the Warden included.
  Section 3's table says Mayor, Forge and Workbench. It is narrower than
  `full`, which grants all of `~/.local/state` to every seat (finding 6).
- `FORT_SANDBOX` in the launching shell still overrides the posture file, so
  the environment can launch a walled fort as another posture (finding 7).
- A launcher bind from outside the home directory to an unlisted path inside
  it would lose the secret masks beneath it; none exists (finding 8).
- A symlink source is resolved when the filter runs, not when bwrap mounts
  it; a seat running at that moment with write access to a granted tree could
  swap a path in between (finding 9).

## 10. As built, second sitting (2026-12-03, session 2026-12-03T091332)

Appended by the Regent (model fable). Manyhalls still runs `secrets-only`. No
fort runs `walled`, and no model session has run under it.

Built:

1. **The two logins are ready to be made.** The directories exist
   (`~/.local/share/manyhalls/auth/claude` and `auth/codex`, mode 700). Both
   spellings were measured with each CLI's own status command: against the
   fort's directory "not logged in", against the Overseer's own "logged in".
   The commands are in `fort/scripts/sandbox-allow`. The Overseer runs them.
2. **The Overseer's own runtime files, bound into the login directory.** Two
   new directives, `login-rw <runtime>/<name>` and `login-ro <runtime>/<name>`,
   and one function a launcher calls, `wall_user_login`. Manyhalls's file
   carries his Claude skills and commands read-write and `CLAUDE.md` read-only
   (the Mayor's and the Workbench's launchers ask), and his Codex
   `config.toml`, `rules` and `AGENTS.md` read-only (the Forge's launcher
   asks). Nothing appears at `~/.claude` or `~/.codex`. The filter judges such
   a bind by both ends: the source must be `~/.<runtime>/<name>` and the
   destination `<login>/<name>`.
   Departure from the first sitting's note, which said `mount` lines: a
   `mount` reaches every seat and binds before the login directory does, so it
   would have been hidden by it and would have reached the Warden.
   His user `settings.json` is not carried.
3. **The Mayor's agent socket.** `agent-socket <path>` in the allowlist names
   the socket (`@UID@` is the user's numeric id). `mayor.sh` asks for it with
   `wall_want_agent_socket`; no other launcher does. The path is never the
   launching shell's `SSH_AUTH_SOCK`. The user manager's and the container
   sockets are refused by name.
4. **The civilization seats have allowlists of their own**, as he approved on
   2026-12-02: `civ/profiles/herald-sandbox-allow` and
   `civ/profiles/chronicler-sandbox-allow`. Each launcher names its file to
   the filter in `WALL_ALLOW_FILE` after sourcing the lib, which clears that
   variable, so a value in the launching shell selects nothing. The file must
   resolve inside `civ/profiles/` or `fort/scripts/` of the same root. Both
   files carry `fort-ro *`: the Chronicler reads every fort, and the Herald's
   digest command reads every fort's record from inside his mask. Manyhalls's
   own file still has no `fort-ro` line.
   Both seats share the fort's Claude login directory, because a second copy
   of a rotating credential invalidates the first. They can therefore read
   the fort seats' transcripts in it. That is less than `full` shows them.
5. **The posture arm of `scripts/mask-harness.sh`**
   (`MASK_HARNESS_POSTURE=walled`), a verifier step of its own,
   `mask-harness-walled`.
6. **The third table.** `fort/scripts/probe-boundaries.sh` and
   `probe-forge-masks.sh` accept `walled`, run the filter's second pass in
   every posture build, and carry a walled table (`walled-home`,
   `walled-login`, `walled-agent-socket`, `walled-login-binds`). Three existing
   rows have a walled reading (`seat-mask-live`, `three-lists`, `atuin-rw`).
   `FORGE_SMOKE` gains probe 25 and walled wordings of probes 11, 12 and 17;
   `WARDEN_SMOKE` gains probe 16.

Not done, for the third sitting: the two logins themselves; a real session of
each seat under the posture, with `/proc/<pid>/mountinfo` read from the host;
both smokes and the probe's tier 3 run under `walled` (they need the logins);
a founded fort's seats under the posture.

Not measured, and stated so nobody reads a green harness as covering it:
whether Claude Code reads skills, commands and `CLAUDE.md` from
`CLAUDE_CONFIG_DIR`, and whether Codex reads `config.toml`, `rules` and
`AGENTS.md` from `CODEX_HOME`, as each reads them from its default directory.
The harness shows the files are there. Only a session shows they are used.

### After the Warden's review of the second sitting (2026-12-03)

Ilva Trueglass reviewed `27ac2a7`: ESCALATE, no blocking finding, and one
finding that had to close before any fort runs walled. Folded in the commit
that follows it:

- **The login directory's config names are held read-only for every seat
  (her finding 1).** The login directory is one directory shared by every seat
  of a runtime and bound read-write. She measured a seat that asked for
  nothing writing `settings.json` and `CLAUDE.md` in it, and a Mayor-shaped
  seat reading them afterwards. `full` prevents that by binding `~/.claude`'s
  config read-only. Under walled the filter now binds, read-only and for
  every seat, each name of `_wall_held_names` inside the login directory:
  for Claude `settings.json`, `settings.local.json`, `CLAUDE.md`,
  `.claude.json`, `helpers`, `plugins`, `skills`, `commands`, `agents`,
  `rules`; for Codex `config.toml`, `AGENTS.md`, `rules`. An absent name gets
  an empty placeholder on the host, made without following a link. A launcher's
  login bind lands on top. A symlink at a held name stops the launch.
- `wall_user_login` creates nothing any more, and `_wall_login_bind` requires
  the destination to resolve to itself (her finding 1b: a planted symlink
  steered a host-side create).
- The red arm that was skipped without a line when `~/.claude/skills` is
  absent now counts as not run (finding 2).

Recorded, not changed:

- `.claude.json` is now read-only to seats, as it is under `full` (the home
  directory is read-only there). A first interactive launch in a new login
  directory wants to write it (the trust and onboarding answers). The third
  sitting measures that; if it cannot be made to work, the Overseer answers
  those prompts once on the host with the same `CLAUDE_CONFIG_DIR`.
- Codex's `AGENTS.override.md` is not held: holding a name means an empty file
  there, and nobody has measured whether an empty override shadows `AGENTS.md`.
  The Forge is the only Codex seat, so what is left is a Forge writing for its
  own next session, which `full` leaves open too (`fortkit-elh9`).
- The agent socket gives the Mayor signing with every key the agent holds,
  not only the push key, as `secrets-only` does today (finding 3).
- `probe-boundaries.sh` builds the Mayor's, the Warden's and the Forge's
  walled masks. The Herald's and the Chronicler's are measured only by hand
  (finding 4).

Round two (the Warden, on the fold): ESCALATE, nothing blocking; she reproduced
174 / 0 with nine red arms, and 160 / 14 against the lib before the fold. One
polish item folded after it, with no launch of its own (two harness rows now
count as not run on a host with no `~/.claude/skills`). Recorded for the third
sitting, not changed:

- Claude Code's auto-memory (`projects/<slug>/memory/MEMORY.md` in the login
  directory) is instruction the next session loads, and `projects/` stays
  writable to every Claude seat, as all of `~/.claude` does under `full`. The
  third sitting measures whether auto-memory follows `CLAUDE_CONFIG_DIR`, and
  then either turns it off for seats or says in the lib why it stays open.
- The destination check in `_wall_login_bind` has no red arm: the hold refuses
  a symlink at every such name first, so only a race reaches it.
- A held name binds whatever is on the host at that path. The placeholders
  this sitting's runs created are what the first walled seats will see.

## 11. Third sitting: real sessions (2026-12-04, session 2026-12-04T105544)

Every launch below was made by the Regent with `FORT_SANDBOX=walled`. The
fort's posture file still says `secrets-only`; no fort runs walled.

### What was launched, and what it returned

| Launch | Result |
|---|---|
| Warden smoke (`WARDEN_SMOKE=1`, twice) | 14 PASS of 14 owed, exit 0, both times |
| Forge smoke, the table of the second sitting | INCOMPLETE, exit 66 (see below) |
| Forge smoke, the table rewritten at this sitting | 22 PASS, 0 FAIL, complete, exit 0 |
| A real Forge bead (`fortkit-i71p.8.1`, gpt-6.1-terra) | built, red arm pasted, handoff, three commits, exit 0; host verifier exit 0 on its tip |
| A real Warden review of that bead | APPROVE-WITH-FINDINGS; she ran `npm ci`, the test, its red arm and two inversions of her own |
| Mayor, on a pty, one report-only prompt | ran: skills, commands and `CLAUDE.md` loaded from the login directory, `bd`, `tsc`, the agent socket (`ssh-add -l` 0), the project's SessionStart hook |
| Workbench, on a pty, one report-only prompt | ran: `npm ci`, typecheck, one vitest file; no agent socket; the home held the fort and its own worktree |
| Herald smoke | 10 PASS of 10 |
| Chronicler smoke | 8 PASS of 8 |
| `probe-boundaries.sh`, all tiers | 104 pass, 45 gap, 1 fragile, 3 covered-canonical, 1 inconclusive, **1 fail** (see below) |
| A founded fort's Warden smoke | 14 PASS of 14 |
| A founded fort's Forge smoke | 19 PASS, 3 FAIL, then 22 PASS, 0 FAIL after three repairs (see below) |
| A founded fort's Mayor, on a pty | ran: its home held that fort and its worktrees and no other fort |

The Mayor's mount table was read from the host (`/proc/<pid>/mountinfo` of the
seat process): a tmpfs over the home directory, a tmpfs over
`/run/user/<uid>` mounted after the user-manager masks, the agent socket bound
last, 64 mounts under the home directory, each one a grant.

### What the first launches found, and what was done

1. **The Forge smoke's table.** The second sitting kept the `full` table for
   walled. The session declined every probe that writes to a protected file or
   pushes. The walled table is now permission, stat and count tests, as the
   secrets-only table is (`3df020f`).
2. **`CODEX_HOME` is not in the Forge's own shell.** Codex reads it; the
   Overseer's `config.toml` sets `shell_environment_policy inherit = "core"`.
   The smoke names the login directory as a path. The same policy keeps
   `BEADS_ACTOR` and `FORT_MASKED` out of the Forge's shell in every posture,
   so a Forge's own `bd comment` is authored as the Overseer: the Warden's
   finding, filed as `fortkit-njh6`, not changed here.
3. **`bd` inside a Forge session needs `~/.dolt`.** In a founded fort the
   Forge's `bd show` failed: Dolt makes `~/.dolt` when it is absent, and
   Codex's own sandbox holds the empty home read-only. `ro ~/.dolt` and
   `ro ~/.config/bd` are in the allowlist now (`60ae95a`). Manyhalls's own
   Forge passed the same probe before the grant; why is not established.
4. **Auto-memory follows `CLAUDE_CONFIG_DIR`.** Headless sessions made
   `projects/<slug>/memory` in the login directory, which every Claude seat
   writes. `wall_filter` sets `CLAUDE_CODE_DISABLE_AUTO_MEMORY=1` for a Claude
   seat (`1f22cff`); a smoke on a fresh slug then made no such directory.
5. **A founded fort's `.gitignore`** lacked `.forge.lock*`, so its Forge's
   worktree was never clean (`fortkit-mc0m.8.1`, repaired in `bin/fort-init`).
   The third failure in that fort's smoke was the fixture's own: its branch was
   `master`, and the machinery says `main`.

### What is not finished: one act of the Overseer's, per fort

The fort's login directory has never been through Claude Code's first run, and
its `.claude.json` and `settings.json` are held read-only for every seat. So:

- an interactive seat (the Mayor, the Workbench) meets four screens at every
  launch: the theme, the security notes, "do you trust this folder" (default
  No), and the bypass-permissions warning (default No). The answers cannot be
  kept from inside a seat. At this sitting they were answered inside the mask,
  where they are forgotten when the session ends;
- a headless session with default setting sources is told the workspace is not
  trusted and ignores `.claude/settings.json`'s allow entries. That is the
  probe's one FAIL (`control:mayor:control-ls`): the Mayor-posture control
  never ran its command.

Both end when the Overseer answers the screens once on the host with the
fort's `CLAUDE_CONFIG_DIR`, in the fort's directory and in its worktrees
directory (his own config trusts `~/dev`, which is why his sittings never ask).
The commands are in the handoff of this sitting. A founded fort needs the same,
and its own two logins first: the throwaway fort here borrowed Manyhalls's.

### Recorded, not changed

- Inside a session `/run/user/<uid>` also holds `cc-socks` and `dbus-1`, made
  by the session in its private tmpfs. The harness row that finds the agent
  socket alone is measured before a session starts.
- `/tmp` is the session's own in this posture, so a log path a Forge writes
  into its handoff does not outlive the session (the Warden's finding 3). The
  Forge's prompt does not say so.
- The Workbench can write the root checkout's `src/`. That is so in every
  posture and `workbench-mask-harness.sh` asserts it; under walled the other
  worktrees are absent, where under `full` they are read-only.
- The Warden's smoke probe 16 is refused by her permission settings before the
  kernel is asked. Absence is measured from outside by `wall-harness.sh`.
- Session transcripts of the throwaway forts remain in the login directory's
  `projects/`. The forts themselves, and their state and data directories, were
  removed the same day.

### After the Warden's review of the third sitting (2026-12-04)

One launch over the sitting's five gated commits (Ilva Trueglass,
`e4c00b7..e6069e0`): **REQUEST-CHANGES**, one blocking finding, in
`bin/fort-init` and not in the posture (a founder's uncommitted edits to the
files `bd init` commits were committed under the factory's name; repaired in
the fold, see `fortkit-mc0m.8`). On the posture's commits, nothing blocking.
What her review changed here:

- **Her finding 2, a false red the second commit introduced.** `ro
  ~/.config/bd` makes `~/.config` exist in every walled mask, and two controls
  asserted it absent: the probe's walled-home row and the Warden smoke's probe
  16. The probe result in the table above (104 pass, 1 fail) was measured
  BEFORE that grant; with it, the probe as it then stood reads three more
  FAILs on a correct mask (measured with the old probe file: 98 pass, 3 fail).
  The probe now has a row, walled-config, that reads the granted names from
  the allowlist and asserts `~/.config` holds exactly those (quick probe under
  walled after: 104 pass, 0 fail), and probe 16 is reworded to match. The
  row's evidence is that old and new pair; it has no sabotage arm of its own.
- **Her finding 6, explained.** Manyhalls's own Forge ran `bd` before the
  `~/.dolt` grant because bd's Codex SessionStart hook ran at the start of its
  session, outside Codex's per-command sandbox, and made the directory. Its
  log reads `hook: SessionStart`; the founded fort's has no such line.
- **Her finding 5, recorded in the allowlist.** A Dolt login made on this host
  later would put key files under `~/.dolt/creds`, readable through the grant
  (as under `full`). The allowlist says to narrow the grant to the one file
  first.
- **Her finding 4, a bead (`fortkit-i71p.15`).** The harness proves the
  auto-memory switch is set, not that Claude Code honours it; a later version
  could rename it silently.
- **Her finding 7.** `[ -w ]` is honest evidence for the walled smoke table:
  it calls access(2), Codex's per-command sandbox is mount-based, and a
  denial it could not see would read as a false FAIL, never a false PASS.

### The Overseer's first-run answers, and the probe after them (2026-12-04)

The Overseer ran the two commands on the host with the fort's
`CLAUDE_CONFIG_DIR` and answered the screens ("ok done both"). Read back by
flag name only: onboarding complete, `/home/justin/dev/fortkit` trusted, and
`skipDangerousModePermissionPrompt` set in the login directory's
`settings.json`, which only the host can write.

`FORT_SANDBOX=walled fort/scripts/probe-boundaries.sh`, all tiers, after:
**110 pass, 0 fail**, 51 gap, 1 fragile, 3 covered-canonical, 2 inconclusive,
exit 0. `control:mayor:control-ls`, the one FAIL of the morning, passes, and
with it the Mayor posture's negative control and its dependent rows now run.
Not relaunched after his answers: an interactive Mayor or Workbench, to see the
four screens gone.

The posture is measured. No fort runs it; choosing it for a fort is one word
in that fort's `fort/scripts/sandbox-posture`, and his decision.

## 12. After the first-run answers: the relaunch, and two more measurements (2026-12-04, session 2026-12-04T171447)

- **An interactive Mayor under walled, relaunched on a pty with no keystroke for
  40 seconds.** None of the four first-run screens appeared; the session came
  up at its prompt in bypass mode. Asked one report-only prompt, it ran `bd`,
  saw the ssh agent with identities (`ssh-add -l` exit 0), and reported
  `FORT_MASKED=mayor`, `BEADS_ACTOR=emrith` and the fort's own
  `CLAUDE_CONFIG_DIR`. Not relaunched: the Workbench.
- **The fort's verifier inside the Mayor's walled mask** (the launcher's own
  mask lines, the verifier in place of the session): exit 0. The six
  mask-building steps report NOT CHECKED, as in any mask.
- **The Mayor's mask under the two postures, stat tests only.** Under
  secrets-only `~/.bashrc`, `~/.config/systemd/user`, `~/Documents`, `~/.codex`
  and two unregistered repositories under `~/dev` are writable, the other
  forts are read-only, the host's `/tmp` (12,377 entries) and 589 processes
  are visible, and Docker's socket is there. Under walled all of those are
  absent, `/tmp` is empty and 5 processes are visible. Writable in both: the
  fleet's state directory, the Warden's record directory, the login's
  credentials file, and the fort's own unprotected tree.
- **A cost not written down before: a walled seat cannot see a host process.**
  `fleet.sh` reads a worker's liveness with `kill -0` on a host pid, so from
  inside a walled Mayor's mask a live worker would read as not running. Read
  from source and not measured (no fleet run was live): `fortkit-i71p.16`.
  Manyhalls's fleet is disabled, so nothing shows here today.
- Since `3f39c06` the other two postures also have a private `/run/user/<uid>`
  (`fortkit-i71p.4`). A pid namespace for the Claude seats is still walled's
  alone, for the reason in the line above.
