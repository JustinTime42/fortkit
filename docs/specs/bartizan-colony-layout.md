# Bartizan: the fort map and its tiles

**Status: draft, Mayor's design, for the Bartizan fort's first beads.** Bead `fortkit-j6z9`. Author: Emrith Cairnwright, 2026-12-02. Parent: `docs/specs/bartizan-founding-brief.md` and the Overseer's answers recorded there.

This spec replaces the old `colony-layout.ts` geometry (fourteen labelled boxes in a four-column grid) with a tiled map. The rules of the retired visualizer spec still hold: layout comes from the roster and configuration, never from data volume; state shows in place; every question has one fixed place to look; source gaps are amber.

## 1. Two screens, as in DF

- **The world view** shows every fort in `~/.claude/civilization.json` as a site on one map. A site's position is fixed by founding order, so it never moves. Each site shows at a glance: whether its fleet is running, how many petitions wait at its Keep, whether any session is live, and whether its data is stale (amber). The capital (the fort whose repo holds `civ/`) carries the Palace and the Regent's hall as its marks. Clicking a site opens its fort view.
- **The fort view** shows one fort, laid out below. One fort at a time.

## 2. The grid

- Tiles are **16 x 16 pixels**, drawn at an integer scale (2x or 3x) with no smoothing.
- The fort map is a fixed grid, **64 x 40 tiles**, plus one row of homes per four citizens below it (the old `homeExtent` rule, kept).
- Coordinates below are in tiles, origin top-left. They are the starting layout. The Bartizan fort may move a building once, at its own founding, and then freezes it; after that a move is a spec change.

```
   0         10        20        30        40        50        60
 0 WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW
 2 W  [GATE]      [JOB BOARD]        [MAYOR'S OFFICE]   [KEEP]     W
 8 W                                                               W
10 W  [FORGE DISTRICT: benches in a fixed grid]   [WARDEN'S TOWER] W
   W  b b b b                                       benches         W
   W  b b b b                                                       W
18 W                                                               W
20 W  [WORKBENCH SHOP]  [TRADE DEPOT]   [DUNGEON]    [ARCHIVE]     W
28 W                                                               W
30 W  [TAVERN]   ~~~~ RIVER ~~~~   [TINKER BENCH]  [PALACE][REGENT] W
38 W                                                               W
40 WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW
42  [HOME][HOME][HOME][HOME]   (one per citizen, roster order)
```

Paths of floor tiles connect every door; sprites walk them (section 5).

## 3. Buildings

One building per seat in the fort's `fort/seats/`, plus the fixed civic buildings. A fort without a seat (Farlantern has no Workbench) shows that plot as an empty, fenced lot, so the map of every fort has the same shape and the eye learns one map.

| Building | Tiles (x, y, w, h) | Fed by | Shows |
|---|---|---|---|
| The Gate | 3, 2, 8, 5 | `bead.filed` | Crates arriving: beads filed in the last day, one crate each, glyph by `issue_type` |
| The Job Board | 15, 2, 12, 5 | bead export: open, ready, blocked | Notices pinned up; blocked ones chained |
| Mayor's Office | 33, 2, 12, 6 | Mayor seat, `session.*`, `handoff.written` | The Mayor at the desk when live |
| **The Keep** | 50, 2, 11, 6 | open beads **assigned to `justin`** (the Overseer's board, read as the Civ Keep reads it) | One petitioner per bead waiting on him, carrying its `ASK:` verb (sign, grant, decide, answer, run host test) |
| **The Forge district** | 3, 10, 24, 8 | Forge seat; `session.*` with seat `forge`; `fleet.*` | A fixed grid of benches (section 4) |
| Warden's Tower | 48, 10, 13, 8 | Warden seat; `review.pending`, `review.verdict` | Benches as for the Forge, sized by the Warden's concurrency; a verdict raises a banner (APPROVE, ESCALATE, BLOCK) for a day |
| Workbench shop | 3, 20, 10, 6 | Workbench seat | As a seat building |
| Trade Depot | 17, 20, 12, 6 | `merge`, `push`, `fleet.signed` | Goods leaving: a merge loads a cart, a push sends it out the wall |
| The Dungeon | 33, 20, 10, 6 | bug beads: open (cells), in progress or blocked (rehabilitation), closed (released) | One goblin per live bug; never a dwarf |
| The Archive | 47, 20, 14, 6 | `handoff.written`, `spec.*`, annals | Shelves; a new handoff is a book shelved |
| The Tavern | 3, 30, 10, 6 | ambient life | Off-duty citizens |
| The River | 15, 31, 16, 3 | ambient life | Fishing spot |
| Tinker Bench | 34, 30, 8, 5 | ambient life | Pastime |
| The Palace | 45, 30, 8, 6 | capital only: `civ/seats/` (Herald, Chronicler) | A bench per civ office |
| **The Regent's Hall** | 54, 30, 7, 6 | capital only: `edict.begun`, `edict.ended`, `edict.applied` | Calder seated while a sitting is open; the door sealed when none is |
| Homes | row from y 42 | the roster | One per citizen, a bed |
| The Walls | perimeter | `watcher.alert` | Watchdogs patrol; an alert sends the dog barking to the building named |

Outside the capital, the Palace and Regent's Hall plots are empty lots, for the reason above.

## 4. The fleet: a district, not a building

The Overseer, 2026-12-02: "the fleet is really just a collection of seats and agents right? I would think it would be a visually organized set of workshops/buildings right?"

Measured: a fleet run launches several sessions **of the same seat** at once, each on its own bead (Proofdelve's stream shows the Forge holder Veyra and the Warden holder Tova each in many sessions keyed by `target`). So:

- **Benches are fixed by configuration, not by load.** The Forge district has `FLEET_FORGE_MAX` benches from that fort's `fort/scripts/fleet.conf`; the Warden's Tower has `FLEET_WARDEN_CONC`. Laid out in rows of four. The count changes only when the configuration does, which is the "fort changes shape" case.
- **A bench is lit when a session holds it.** A live `session.start` of that seat with no end (section 6) takes the lowest free bench and keeps it until the session ends. The bench shows the bead's id and glyph.
- **The holder and the hands.** The seat holder's sprite sits at the first lit bench. Every further concurrent session is drawn as a hand: an unnamed apprentice in the seat's colours. This is honest: they are sessions of one seat, not more citizens, and the roster never grows because a fleet ran.
- **More sessions than benches** (configuration changed mid-run, or a manual launch beside the fleet): the extra hands queue at the district's door, visibly over capacity. Never a new bench.
- **The fleet itself** gets a banner over the district while a run is open (`fleet.begun` to `fleet.ended`), with the run id. A `fleet.returned` bead walks back to the Job Board. A bead the fleet gives up on (label `fleet-escalated`) shows at the Keep only once it is assigned to `justin`, since the Keep shows only his board.

## 5. Movement

Unchanged from the old spec: sprites walk floor paths between doors. Session start walks the citizen from wherever ambient life had them to their bench; session end walks them back. Pathing is the renderer's, deterministic from events and ambient time. Rendering may lag reality.

## 6. A session that never ended

Since 11-18, 48 session starts and 45 ends in Manyhalls; a killed or crashed session never logs its end. Rule, in order:

1. A `session.end` with the same actor, seat and target ends it.
2. An `incident` naming that seat and target ends it (the Forge wall-clock cap emits one).
3. A seat with a wall-clock cap (the Forge: `FLEET_FORGE_WALL_MIN`, plus one minute of kill grace) ends it at the cap, rendered as **ended unrecorded** in amber.
4. A seat with no cap (the Mayor and the Regent run for days) stays live, but after **12 hours with no event from that actor** the sprite dozes at the desk with an amber mark: "no word for 12 h; the session may be gone". It never vanishes on a guess.

## 7. Events to places

| Category | Where it shows |
|---|---|
| `session.start`, `session.end` | the seat's building and benches; the walk |
| `bead.filed` | a crate at the Gate |
| `bead.claimed`, `work.begun` | the crate moves from the Job Board to a bench |
| `bead.closed` | the item leaves; a bug's goblin is released from the Dungeon |
| `bead.blocked`, `bead.unblocked` | chains on the Job Board notice |
| `review.pending`, `review.verdict` | Warden's Tower and its banner |
| `merge`, `push`, `fleet.signed` | the Trade Depot |
| `fleet.begun`, `fleet.ended`, `fleet.returned`, `fleet.deferred` | the Forge district banner, the walk back to the Job Board |
| `verify.run`, `verify.pass`, `verify.fail` | the proving post outside the Forge district: a light, green or red |
| `handoff.written`, `spec.*`, `design.recorded` | the Archive |
| `edict.*` | the Regent's Hall (capital) |
| `digest.emitted`, `advisory.raised` | the Palace (capital): the Herald's bench |
| `incident`, `incident.corrected` | a fire at the building of the named seat; corrected puts it out |
| `watcher.alert`, `watcher.cleared` | the watchdog on the Walls |
| `progress`, `bead.progress`, and any category not listed | the announcements ticker only |

Categories are add-only (`schema/events.md`), so an unknown one never breaks the map; it reaches the ticker.

## 8. The tile manifest

Every tile and sprite the map needs, each 16 x 16 unless marked. The tileset is the Bartizan fort's own work (`fortkit-pjsg`); this list is what it must cover.

**Terrain:** grass (3 variants), dirt path (straight, corner, T, cross), stone floor, wood floor, water (still, edge x4, corner x4), wall (straight, corner, T, end), wall gate (2 x 1), fence, empty-lot marker.

**Building parts:** door (closed, open), sign plank (left, middle, right; the building name is drawn as text over it). The map is top-down with interiors open, as DF draws a fort, so there are no roofs, windows or chimneys (amended 2026-12-02 with the tileset, `fortkit-cr49`).

**Furniture and fixtures:** desk, bench (empty, lit), anvil, forge fire (3 frames), bookshelf (empty, full), notice board, notice (pinned, chained), cell bars, bed, tavern table, barrel, fishing spot, tinker table, throne (Regent's Hall), lectern (Palace), banner (plain, APPROVE, ESCALATE, BLOCK), proving post light (off, green, red), cart (empty, loaded), crate.

**Item glyphs** (8 x 8, drawn on crates and notices): task, bug, feature, epic, decision, chore, unknown.

**Sprites** (4 directions, 2 walk frames each, plus sit and sleep): citizen base body, with palette swaps per citizen; apprentice (hand) in seat colours; petitioner; goblin; watchdog (patrol, bark).

**Effects:** fire (2 frames), smoke puff, zzz, exclamation, amber warning mark.

**World view:** site markers (fort, capital, empty), road, mountain, forest, river, fog for an unreadable fort.

## 9. What is left to decide at the Bartizan founding

- The exact palette, which also fixes each citizen's colours (deterministic from the actor id, as ambient life already is).
- Whether the map is drawn in DF's top-down plan view or a three-quarter view. Plan view is cheaper to draw and fits the grid above; this spec assumes it.
