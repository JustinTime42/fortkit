// The Civ Keep's fort registry: every fort of every civilization on this host.
//
// Sources are the two registries the factories write: ~/.claude/civilization.json
// (production: Proofdelve, Farlantern, Manyhalls; Kithmason was retired from it on 2026-12-04, civ/registry-retired.json) and
// ~/.claude/greenlab.json (Greenlab: plot, Scionhall). A fort added to either by
// fort-init appears here at the next refresh with no code change.
//
// Two things differ per fort and are decided here, never inferred from a bead:
//
//   waitingLabels  the labels that mean "waiting on the Overseer" in THAT fort.
//                  Proofdelve and the Greenlab forts use `human` (their Mayor seat
//                  file: `gate-ready` is explicitly NOT his queue). Manyhalls uses
//                  gate-1/gate-2/gate-3 (fortkit CLAUDE.md, adopted 2026-08-08).
//   whoseMove      null, or { assignee, mayor } for a fort whose Overseer board is
//                  "open beads ASSIGNED to him" rather than a label set
//                  (ForgeOs-29j3g, Proofdelve, the Overseer's approval recorded on
//                  the bead 2026-10-19). Its waitingLabels then decide nothing about
//                  the board; they are still removed on an answer, as history.
//   mode           'fleet' when the fort runs fort/scripts/fleet.sh: a signature
//                  follows Proofdelve's desk exactly (an unnoted Approve on a bead
//                  with a bead/<suffix> branch restores fleet-safe with the branch
//                  tip pinned; everything else routes to mayor-review).
//                  'plain' otherwise: there is no fleet to hand work to, so every
//                  signature routes to mayor-review and never adds fleet-safe.
import fs from "node:fs";
import path from "node:path";

const waitingOverrides = { fortkit: ["gate-1", "gate-2", "gate-3", "human"] };
// fortkit joined on 2026-11-20 (fortkit-awlc, the Overseer's approval recorded on
// the bead). Manyhalls was re-founded on Proofdelve's fleet, which assigns a bead
// to the Overseer when it holds it for his signature; without an entry here the
// Keep never handed a signed bead back, the fleet's claim was refused and its
// first signed landing stalled (fortkit-p97b). fortkit's waitingOverrides entry
// above stays: with whoseMove set those labels no longer decide the board, and
// they are still removed on an answer, which clears the old gate-1/2/3 labels
// as the beads that carry them are answered.
const whoseMoveOverrides = {
  ForgeOs: { assignee: "justin", mayor: "marrek" },
  fortkit: { assignee: "justin", mayor: "emrith" },
};

function readRegistry(file, fileSystem) {
  try {
    const value = JSON.parse(fileSystem.readFileSync(file, "utf8"));
    return Array.isArray(value.forts) ? value : null;
  } catch {
    return null;
  }
}

export function slug(value) {
  return String(value)
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-|-$/g, "");
}

// Summary generation is deliberately restricted by where a fort was loaded
// from, not by its display civilization (which is user-controlled registry
// data). Keep this path construction in one place for the server and tests.
export function productionRegistryPath(env = process.env) {
  return path.join(env.HOME ?? "", ".claude/civilization.json");
}

export function fleetStateFor(fort, home) {
  const fleetScript = path.join(fort.repo, "fort/scripts/fleet.sh");
  return {
    fleetScript,
    stateRoot:
      fort.civilization === "Greenlab"
        ? path.join(home, ".local/state/greenlab", `${fort.project}-fleet`)
        : path.join(home, ".local/state", `${slug(fort.name)}-fleet`),
  };
}

export function loadForts(options = {}) {
  const env = options.env ?? process.env;
  const home = env.HOME ?? "";
  const fileSystem = options.fileSystem ?? fs;
  const registries = options.registries ?? [
    productionRegistryPath(env),
    path.join(home, ".claude/greenlab.json"),
  ];
  const forts = [];
  for (const file of registries) {
    const registry = readRegistry(file, fileSystem);
    if (!registry) continue;
    for (const entry of registry.forts) {
      if (!entry?.repo || !entry?.project) continue;
      const name = entry.fort_name || entry.project;
      const fort = {
        key: slug(entry.project),
        name,
        project: entry.project,
        civilization: registry.civilization ?? path.basename(file, ".json"),
        registryPath: file,
        repo: entry.repo,
        waitingLabels: waitingOverrides[entry.project] ?? ["human"],
        whoseMove: whoseMoveOverrides[entry.project] ?? null,
      };
      const { fleetScript, stateRoot } = fleetStateFor(fort, home);
      fort.mode = fileSystem.existsSync(fleetScript) ? "fleet" : "plain";
      fort.fleetState = fort.mode === "fleet" ? stateRoot : null;
      if (!forts.some((other) => other.key === fort.key)) forts.push(fort);
    }
  }
  return forts;
}

// The bead-id prefix of a fort, from its own records: the most common segment
// before the first '-'. bd ids look like `<prefix>-<suffix>` and a suffix may
// itself contain '-' (`plot-merge-slot`), so the FIRST dash is the boundary.
export function prefixOf(beads) {
  const counts = new Map();
  for (const bead of beads) {
    const prefix = String(bead.id ?? "").split("-")[0];
    if (prefix) counts.set(prefix, (counts.get(prefix) ?? 0) + 1);
  }
  return [...counts].sort((left, right) => right[1] - left[1])[0]?.[0] ?? null;
}
