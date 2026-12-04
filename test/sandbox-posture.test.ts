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

  test("sandbox library names each posture", async () => {
    const library = await readFile(
      join(repoRoot, "fort/scripts/lib/seat-sandbox.sh"),
      "utf8",
    );
    for (const posture of postures) expect(library).toContain(posture);
  });
});
