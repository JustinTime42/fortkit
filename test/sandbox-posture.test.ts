import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, test } from "vitest";

const repoRoot = fileURLToPath(new URL("..", import.meta.url));
const postures = ["full", "secrets-only", "walled"];

async function firstLine(path: string) {
  return (
    (await readFile(join(repoRoot, path), "utf8")).split("\n")[0]?.trim() ?? ""
  );
}

describe("sandbox posture", () => {
  test("fort posture is recognized", async () => {
    expect(postures).toContain(await firstLine("fort/scripts/sandbox-posture"));
  });

  test("template posture is recognized", async () => {
    expect(postures).toContain(
      await firstLine("templates/fort/scripts/sandbox-posture"),
    );
  });

  // The lib's own validation arm, not the file as prose: the case arm on the
  // line after `case "$posture" in` inside build_mask. The first form of this
  // case looked for each word anywhere in the file, where "full" alone appears
  // twenty times in comments, so removing a posture from the arm or adding a
  // fourth both left it green (the Warden's finding 1 on fortkit-i71p.8.1,
  // measured by her on a scratch copy). Both libs are read: a founded fort
  // runs the template's.
  test.each([
    "fort/scripts/lib/seat-sandbox.sh",
    "templates/fort/scripts/lib/seat-sandbox.sh",
  ])("%s accepts exactly the three postures", async (path) => {
    const lines = (await readFile(join(repoRoot, path), "utf8")).split("\n");
    const at = lines.findIndex((line) => line.trim() === 'case "$posture" in');
    expect(at).toBeGreaterThan(-1);
    const arm = /^\s*([a-z|-]+)\) ;;$/.exec(lines[at + 1] ?? "");
    expect(arm).not.toBeNull();
    expect(arm?.[1]?.split("|").sort()).toEqual([...postures].sort());
  });
});
