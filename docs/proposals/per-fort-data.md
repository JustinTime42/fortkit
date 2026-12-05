# Per-fort data out of package files

Proposal for `fortkit-i71p.9` (C1). Regent sitting 2026-12-04T171447, Calder
Sealbroken. **Not approved. Nothing here is built.** Section 7 lists the
decisions that are the Overseer's.

## 1. The problem, measured

A fort's machinery (launchers, the fleet, the verifier, the harnesses) is
meant to be one package that every fort runs. Today each fort's choices are
written INSIDE those files, so no two forts hold the same bytes and a
re-render overwrites whatever a fort changed.

Measured on 2026-12-04 at `21eedae`:

- `bin/fort-init` founds a fort by substituting 17 placeholders into 143
  template files. Counted by `grep` over `templates/`: the repository path is
  in 30 files, the fort's slug in 40, the fort's name in 35, the bead prefix in
  29, the Mayor's actor id in 17, the home directory in 12, the Forge's actor
  id in 11.
- The templates are themselves generated from Manyhalls's own files by
  `bin/mk-templates.py` (61 rewrite rules) and `bin/mk-templates-hand.py` (29
  more). Each rule is one place where a Manyhalls choice sits inside a package
  file.
- Greenlab met the cost first: pinning Scionhall to a release would have
  reverted three fixes made in its own copies (`scionhall-7cl.18`).

What is per fort, and where it lives now:

| Kind | Where it is written today |
|---|---|
| Identity: fort name, slug, project, bead prefix, repository path | 30 to 40 package files each |
| Citizens: actor ids, names, pronouns | `seat_identity` in the lib; each launcher's prompt; emit calls |
| Gate paths (Manyhalls: `bin/ civ/ templates/ schema/ skills/`) | case arms in `fleet.sh` (two), `warden.sh`, a bind block in `forge.sh` |
| Models, fleet sizes, the wall-clock cap | `fort/scripts/fleet.conf` (21 settings) |
| Posture and allowlist | `fort/scripts/sandbox-posture`, `fort/scripts/sandbox-allow` |
| The product's build and tests | a section of `scripts/verify-impl.sh`; sentences in the Forge's and Warden's prompts; three smoke probes; `scripts/host-test.sh` |
| Which paths mean which verify tier | `fleet.sh` (`verify_tier_of`), `tier_server_steps` in the verifier |
| Names derived from the slug | state and data directories, systemd unit names |

The last three rows already are data files. They are listed because they sit
in `fort/scripts/`, the directory an upgrade replaces.

## 2. The rule proposed

**A package file holds no fort's value. A founded fort's copy of every
package file is byte-identical to the release's.** Everything a fort chooses
is in files the package never writes.

That property is what the rest of C needs. A manifest of hashes (C2) can only
verify files that are the same everywhere. An upgrade (C3) can only replace
files a fort never edits.

It is also checkable with one command, which is the acceptance test for this
whole bead: `diff -r` between a founded fort's package directories and the
capital's prints nothing.

## 3. The two files a fort owns

### 3.1 `fort/fort.json`: what the fort is

Read by the machinery through one function. Sketch, with Manyhalls's values:

```json
{
  "schema": 1,
  "fort": { "name": "Manyhalls", "slug": "manyhalls", "project": "fortkit", "bead_prefix": "fortkit" },
  "seats": {
    "mayor":     { "actor": "emrith", "name": "Emrith Cairnwright", "pronouns": "she/her" },
    "forge":     { "actor": "kethra", "name": "Kethra Anvilmark",   "pronouns": "she/her" },
    "warden":    { "actor": "ilva",   "name": "Ilva Trueglass",     "pronouns": "she/her" },
    "workbench": { "actor": "dunmar", "name": "Dunmar Trestle",     "pronouns": "they/them" }
  },
  "gates": { "sign_to_land_paths": ["bin/*", "civ/*", "templates/*", "schema/*", "skills/*"] },
  "fleet": { "enabled": false, "forge_model": "gpt-6.1-terra", "forge_model_strong": "gpt-6-astra", "forge_wall_min": 60 },
  "sandbox": { "posture": "secrets-only" },
  "product": { "tiers": { "server": ["src/*", "test/*"], "docs": ["docs/*"] },
               "forge_checks": "npm ci first when the worktree has no node_modules, then ..." }
}
```

The seat names, actor ids, gate paths, models and the wall-clock cap above were
read from the current files on 2026-12-04. The `forge_checks` text is
abbreviated, and the key names are a sketch.

Not in it: the repository path and the home directory. Machinery finds its own
root from where it is installed (the emitter has done so since
`fortkit-i71p.2`), and reads `$HOME` at run time.

Not in it either: the charter, the seat files, `AGENTS.md`. Those are prose a
fort writes by hand and no machinery parses.

### 3.2 `scripts/verify-product.sh`: how the fort's own code is judged

The verifier keeps every machinery step and calls this script for the rest.
Contract:

- `scripts/verify-product.sh list` prints one line per step: name and tier.
- `scripts/verify-product.sh run <step>` runs it and exits with its status.

`scripts/verify-impl.sh` then holds no product command. Manyhalls's script
would list `npm-deps`, `typecheck`, `lint`, `test` and `test-registration`
(the check added today under `fortkit-i71p.7`, which counts with vitest and
therefore belongs to the product). A newly founded fort's script lists one
step that fails and says no product gate is wired, as the stub does now.

Commands live in a script and not in the JSON because a script is linted and a
string in a data file is not.

### 3.3 The allowlists stay as they are, and move

`sandbox-allow` is a line grammar with a comment on each grant, and the
civilization's seats have files of their own. Folding it into JSON would lose
the comments that say why each line exists. It moves out of `fort/scripts/` to
sit beside `fort.json`, and that is all.

## 4. How the machinery reads it

One new library file, `fort/scripts/lib/fort-data.sh`:

- `fort_data <jq path>` prints the value or **refuses the launch** (nonzero,
  naming the key) when the file is missing, does not parse, or lacks the key.
  No default is built into package code: a default is a fort's value hiding in
  a package file again.
- It checks `schema` once. A package that needs a key the fort's file does not
  have says which, which is what an upgrade command will lean on (C3).

Prompts are assembled at launch from the data ("You are <name> (<pronouns>),
holder of the <seat> seat of <fort>"), as they are assembled from shell
variables today.

Harnesses build fixture forts with a fixture `fort.json`. Fixture bead ids use
a neutral prefix that is not any fort's.

## 5. Who may write the two files

- `fort/fort.json` names who each seat is and which paths need the Overseer's
  signature. Those are enforcement, so the file is **kernel read-only to every
  seat**, as `fort/scripts/` is, and changed by the Regent or the Overseer
  (gate 6). Today the same facts are in `fort/scripts/`, so nothing is
  loosened or tightened.
- `scripts/verify-product.sh` is writable to the Mayor and read-only to the
  Forge and the Warden, exactly as `scripts/verify-impl.sh` is today, because
  it is the judge of the Forge's work.

## 6. Order of work, and how each step is proven

Each step converts Manyhalls first and is one sitting or less. The progress
meter is the generator: **every step deletes rewrite rules, and the bead is
done when `bin/mk-templates.py` has none left for package files.**

1. The reader and Manyhalls's `fort.json`, with a harness (missing file,
   unparseable file, missing key, wrong schema: each refuses).
2. Citizens: `seat_identity`, the launchers' prompts and every `-a <actor>`
   read the file. Proof: the four actor-id placeholders are gone from the
   templates, and a smoke of each seat.
3. Gate paths: the arms in `fleet.sh`, `warden.sh` and `forge.sh` read the
   list. Proof: the existing gate cases of the fleet and verdict harnesses,
   run against a fixture fort with a different list.
4. The product: `scripts/verify-product.sh`, the tier map, the Forge's and
   Warden's product sentences. Proof: the verifier's step table unchanged for
   Manyhalls; a founded fort's verifier red on the product step only.
5. Fleet settings and the posture read from `fort.json`; the allowlists moved.
6. No absolute path in a package file: each script finds its root. This is the
   widest step (30 files) and the one most likely to break a harness.
7. Slug-derived names and the bead prefix read at run time; fixtures neutral.
8. Acceptance: found a throwaway fort and `diff -r` its package directories
   against the capital's. Nothing differs.

Steps 2 to 5 are independent of each other once step 1 lands.

## 7. Decisions for the Overseer

1. **The data file's form.** JSON read with `jq` (recommended: lists and
   nesting, and it is never executed), or a shell file of `KEY=value` lines
   that launchers source (simpler to read from bash, but sourcing it runs it).
2. **One file or a directory.** One `fort/fort.json` plus the allowlists
   beside it (recommended), or a `fort/local/` directory that also keeps
   `fleet.conf` and `sandbox-posture` as separate files in their present form
   (less to convert in step 5, more files that are each half a decision).
3. **Where a fort's citizens are recorded.** In its own `fort.json`
   (recommended for this civilization, where a citizen belongs to a fort), or
   in one civilization roster as Greenlab did.
4. **Who writes `fort.json`.** Kernel read-only to every seat (recommended),
   or prose-gated for the Mayor like the charter. The second lets a Mayor
   change fleet sizes and models without a Regent sitting, and also lets a
   mistaken edit change who a seat signs as.
5. **Bead ids cited in package comments.** They stay the capital's ids in every
   fort, as the origin of each rule (recommended), or are stripped. Today the
   factory rewrites some of them per fort, which is one reason no two forts
   hold the same bytes.
6. **Bartizan.** Found it after all eight steps (recommended: founding from
   today's generator means converting a second fort later), or after step 4
   with the rest as an upgrade it is the first to receive.

## 8. What this does not do

- It does not make a release, a manifest or an upgrade command (C2 to C5).
- It does not change any other fort. Proofdelve and Farlantern keep their own
  machinery until an upgrade exists.
- It does not answer the note carried on the epic from the retired law spec
  (a `rule.fired` event when a launcher or the fleet refuses). The reader's
  refusals would be one natural emitter; that is a separate design.

## 9. Risks

- **Step 6 touches every harness that repoints a hardcoded root.** The
  end-to-end fleet harness substitutes one `root=` line and asserts it changed
  exactly one; that construction has to be replaced, not patched.
- **A missing key stops a launch.** That is the intent, and it means a package
  upgrade that reads a new key cannot be installed before the fort's file has
  it. The upgrade command has to check first.
- **Prompts change shape.** A persona line assembled from data must come out
  the same as the line written by hand today, or seat behaviour could shift.
  Step 2's proof includes a byte comparison of each rendered prompt before and
  after for Manyhalls.
