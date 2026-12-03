# Bartizan revival: founding brief

**Status: draft for the Overseer's reaction.** Bead `fortkit-soy8`. Author: the Mayor (Emrith Cairnwright), 2026-12-02.
Nothing is founded under this brief. It is the input to a founding once `bin/fort-init` and the fort package are ready.

## The ask

The Overseer, 2026-12-02: revive the Dwarf-Fortress-style viewer of the civilization, and make it the first real test of the fort builder by founding a new fort to build it.

Bartizan was retired from fortkit at the re-founding (`896ba45`, 2026-11-18, docket Q3: "No Bartizan"). It was retired from *Manyhalls*, not judged a failure. Its two specs are history in `fort/annals/fortress-visualizer-spec-retired-2026-11-18.md` and `fort/annals/ambient-life-spec-retired-2026-11-18.md`. Those specs remain the design of record for what the viewer is; this brief covers only what changed since and how to found the fort that builds it.

## What existed (measured from `896ba45^`)

- **Size:** about 2,000 lines of source and 2,200 of tests (deletion counts in `896ba45`). `src/world.ts`, `world-page.*` (the world view of all registered forts), `colony.ts`, `colony-layout.ts`, `colony-reader.ts`, `colony-page.*` (one fort's colony), `ambient.ts` (clockwork ambient life), `page-types.ts`, `server.ts`.
- **Shape:** no build step and no runtime dependencies. A `node:http` server bound to `127.0.0.1`, TypeScript stripped at serve time with `node:module` `stripTypeScriptTypes`, a canvas page polling `/world` and `/colony?fort=<name>`. The browser never names a filesystem path; the server resolves a fort by name from `~/.claude/civilization.json`.
- **History:** built almost entirely on 2026-08-07 (beads `on6`, `fci.1` to `fci.4`, `zkj`, `jmn`, `vf2`, `x67`), Warden-reviewed, then untouched for three months.
- **What worked, by the record:** the fixed-layout principle (buildings from the roster, never from data volume), ambient life as a pure function (no daemon, no state, replay for free), source gaps as amber warnings, and the registry indirection.
- **What was weak, by the record:** the Keep's signal was a gate-label plus prose-cue heuristic, recorded at the time as a gap; work-type glyphs depended on a hand-applied label taxonomy (risk 1 in the spec); the replay scrubber, watchdogs and the v2 control surface were never built.

## Drift since 11-18, measured 2026-12-02 against Manyhalls

| # | Data the viewer read | What it expected | What is there now | Consequence |
|---|---|---|---|---|
| D1 | The Keep (petitions to the Overseer) | labels `gate-1/2/3` plus prose cues | The Overseer's board is **open beads assigned to `justin`** with an `ASK:` comment (`fortkit-awlc`, since 11-20). 74 open beads still carry a stale `gate-1` label. | The old Keep would show ~76 false petitions and miss the real ones. Must read the assignee. |
| D2 | Work-type glyphs | labels `implementation`, `spec`, `test`, `infra` | 1 open bead carries one of them. Beads use `issue_type` (325 task, 127 bug, 21 epic, 10 feature, 1 decision). | Glyphs should come from `issue_type`. Risk 1 is resolved by the data, not by tagging discipline. |
| D3 | Live sessions | every `session.start` has a matching `session.end` | Since 11-18: 48 starts, 45 ends. Killed and crashed sessions (now including the Forge wall-clock cap) leave starts unmatched. | A sprite would work forever. Needs a staleness rule (for example the seat's wall cap, or an `incident` naming the session). |
| D4 | Event categories | the 2026-08 registry | New since: `fleet.begun/ended/signed/returned/deferred`, `edict.begun`, `incident.corrected`, `drift.scan`, `review.pending`, `push`, `gate.approved`. | The fleet (parallel Forge workers) and the Regent's sittings have no building yet. |
| D5 | Roster | every seat file has `**Held by:**` and a Personality line | Workbench (Dunmar Trestle, new at the re-founding) has no Personality line. Researcher is retired. | Renders with no personality; harmless, already tolerated. |
| D6 | Bead export | `.beads/issues.jsonl` as state | Still the source, but a throttled projection that can sit stale (`docs/specs/beads-export.md`). The first record has no `assignee` key at all; the field is present only when set. | The viewer must show the export's age, as an amber gap when old. |
| D7 | Registry | `forts[].fort_name`, `forts[].repo` | Unchanged. `src/readers/registry.ts` still reads it. | None. |
| D8 | Readers | `src/readers/*` in fortkit | Still in fortkit, used by `status`, `digest`, `recall`. | A new repo must copy them or depend on fortkit (Q2). |

Side finding, not Bartizan's: two in-progress beads, `fortkit-efv9.5` and `fortkit-r6x.7`, are assigned to `Justin Schneider`, not `justin`, so they are on no one's board. Filed separately as `fortkit-6grk`.

## Proposal

1. **A new repo and a new fort**, founded by `bin/fort-init` from the package, beside the others in `~/dev`. Its product is Bartizan; the fort names itself at its own Founding Moot.
2. **Revive, don't rewrite.** The first beads restore `896ba45^`'s viewer into the new repo, green, then fix D1 to D6 in order. Rewriting a working, reviewed 2,000-line viewer would spend the fort's first weeks re-earning what exists.
3. **Strictly read-only toward every other fort.** It reads registered forts by name through the registry, binds `127.0.0.1` only, never writes outside its own repo. v2 control (claim, approve, pause) stays out of scope until the Overseer rules on it, because it would make the viewer a new path to the gates.
4. **A product verify fit for a visual product:** typecheck (node and browser), biome, vitest, plus a preview server and screenshot checks (the `look-capture.mjs` and `preview*.sh` pieces the re-founding docket dropped "for Bartizan later"). This is the part of the package `fortkit-i71p.9` (C1) must make room for.
5. **Fleet off at founding.** Mayor, Forge, Warden by hand until the host memory question (docket S1) is answered; three fleets on one 31 GB machine would each count the same free memory.

## Preconditions (none of this is founded until they are met)

- `fortkit-mc0m.8`: the fort-init repair (three founding defects).
- `fortkit-8rh`: refuse rosters whose actor ids nearly collide.
- `fortkit-mc0m.6.2`: the founding makes an unattributed commit under the Overseer's name.
- `fortkit-i71p.9` (C1, per-fort data out of package files) and `fortkit-i71p.12` (C4, the release proof on a throwaway fort). Bartizan comes after C4, not as C4, so a failure is attributable to either the package or the product, not both.
- Docket S1 (host-wide memory gate), only before Bartizan's fleet is enabled.

## Open questions for the Overseer

- **Q1. Scope of v1.** World and colony views as they were, plus the D1 to D6 fixes? Or also the replay scrubber, which the old spec called part of v1 and was never built?
- **Q2. Readers.** Copy `src/readers/*` into the new repo with a contract test against `schema/events.md` (simple, can drift), or have Bartizan depend on fortkit's package (no drift, couples the release cycles)? I recommend copy now, revisit at C5.
- **Q3. Which forts it sees.** All four registered forts from day one, or Manyhalls only until it is stable?
- **Q4. New buildings for D4.** The fleet and the Regent's sittings have no place on the map. The fixed-layout rule says new buildings only when the fort changes shape; the fleet is such a change. Your call on what they are.
- **Q5. Art.** The old viewer drew labelled boxes and letter glyphs on a canvas. Stay there, or is a tileset in scope for v1?

## Follow-up

- Beads for the revival work are filed at founding time in the new fort, not here.
- `fortkit-soy8` closes when the Overseer has reacted to this brief and his answers are recorded on it.

## The Overseer's answers, 2026-12-02

His words, verbatim: "1. yes 2. I think so. seems like we should import/reuse a lot of the current Keep logic since it is reading the same data 3. all forts (but that's on the big world screen, each individual fort shows in the fort view - kinda like world view vs fort view in DF) 4. the fleet is really just a collection of seats and agents right? I would think it would be a visually organized set of workshops/buildings right? the regent would it its own. 5. let's build/use a tileset."

What each answer means for the founding:

- **Q1, scope.** v1 is the world and colony views, the D1 to D6 fixes, and the replay scrubber.
- **Q2, readers.** Reuse the Civ Keep's readers, not only fortkit's `src/readers/*`. `civ/keep/lib/` already reads every registered fort live through `bd export` with a bounded, streamed parse (`readers.mjs`, spec `docs/specs/civ-keep-export-reader.md`), shows staleness loudly, reads the Overseer's board by assignee, and has `events.mjs`, `fleet.mjs` and `live.mjs` over the same streams. That settles D1 and D6 by construction: Bartizan reads what the Keep reads, so its Keep and the real Keep cannot disagree. **Constraint:** `readers.mjs` also exports `signCommand` and the sign events. Bartizan imports the read side only, and the founding brief for its fort states that the signing path is never imported (a contract test can grep for it). How it imports (a copy with a contract test, or a shared module from the package) is decided at founding; the package work (`fortkit-i71p.9` to `.13`) is where a shared read-only Keep module would live.
- **Q3, which forts.** All registered forts on the world view; one fort at a time on the fort (colony) view, as in DF's world map and fort mode. This is the two-level design the old spec already had.
- **Q4, buildings.** The fleet is not one building: its parallel Forge workers are benches, so the Forge becomes a district of workshops laid out in a fixed grid, a bench lit for each live worker (from `fleet.*` and `session.*` events). The Regent gets its own building, at the capital only, beside the Palace (the old spec's civ-seat building).
- **Q5, art.** A tileset is in v1. Open at founding: drawn by the fort or an existing licensed pack. The licence must allow use and redistribution in a repo, and the brief's rule against copying a specific game's art applies: DF-like in mechanics, original or properly licensed in look.

### A conflict with the third posture, for the founding

The Regent's third-posture design (`docs/proposals/third-posture-walled-home.md`, section 7, decision 2) recommends that other forts be **absent** from a seat's mask. Bartizan's server reading every fort is unaffected (it runs as the Overseer's own process, not in a seat mask). But Bartizan's seats will want real fort data to verify the views against. Either Bartizan's fort chooses read-only access to other forts (section 6 of that design says a fort chooses its posture), or its seats work from fixtures plus a snapshot the Overseer refreshes. Raised with him on 2026-12-02.

## The Keep's read side, inventoried (fortkit-n1wm, 2026-12-02)

Every export of `civ/keep/lib/` was classed: pure over data in memory, reads without changing anything, or writes/signs/approves.

- **Importable whole today, nothing that writes is reachable:** `id-pattern.js`, `graph.mjs` (the board rule `needsYou`, `askLine`, `stage`, the graph layout; it also holds `signError`, a pure formatter for the signing UI), `markdown.mjs`, `forts.mjs` (`loadForts` reads the registry), `events.mjs` (`EventTail`), `fleet.mjs` (`readFleet`, which reads the fleet's state directory; its liveness probe is `kill -0`, which sends nothing), and the browser's `live.mjs`.
- **Mixed, must be split before Bartizan imports them:**
  - `readers.mjs`: `readExport` and `parseExport` (the read Bartizan wants) sit beside `signCommand`, `signEvents` and `command`, a generic process runner.
  - `airlock.mjs`: two reads beside `approvalLine`, whose only purpose is an approval.
  - `mayor-summary.mjs`: reads beside writers and model calls.
  - `mayor-summary-extract.mjs`: its own exports only read, but it imports `readers.mjs` for two regex helpers, so loading it loads `signCommand`. Pointing that import at `id-pattern.js` removes the reach.
- **Browser files:** `drawer.js` carries the signing desk and posts to `/api/sign`; only `drawerHeader` and `descriptionContent` are free of it. `summary-overlay.js` posts. `forts-ui.js` and `live.mjs` only read.
- **The board rule is exact:** `assignee === "justin"` on an open bead, the reason from the newest `ASK:` comment line (`graph.mjs:137-169`). But which forts use the assignee board is **hardcoded** per fort in `forts.mjs:37-40` (Proofdelve and fortkit only). A new fort, Bartizan's included, gets the label rule instead until it is added. This belongs in the registry.
- **Staleness lives in `server.mjs`, not the library** (a fort is stale when its `bd export` fails; the banner shows after 10 minutes). Bartizan reimplements it or the split moves it into the library.
- **Two things for whoever splits it:** the Keep restarts itself when any `lib/` file changes (`checkModuleStaleness`, `server.mjs:400-434`), and two comments still describe the retired gate-label board (`forts.mjs:13`, `graph.mjs:101-102`).

The split is a `civ/` change (gate 1): the Regent's, under the Overseer's signature. Filed as a blocker of the founding.
