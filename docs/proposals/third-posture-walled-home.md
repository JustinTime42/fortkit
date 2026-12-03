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
