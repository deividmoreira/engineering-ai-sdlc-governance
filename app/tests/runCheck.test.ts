import { chmod, mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { formatCheckReport, runCheck } from "../src/check/runCheck";

const tempRoots: string[] = [];

async function createTempRoot(): Promise<string> {
  const directory = await mkdtemp(path.join(os.tmpdir(), "run-check-"));
  tempRoots.push(directory);
  return directory;
}

afterEach(async () => {
  await Promise.all(tempRoots.splice(0).map((dir) => rm(dir, { recursive: true, force: true })));
});

describe("runCheck", () => {
  it("passes all checks for an existing writable target and a readable manifest", async () => {
    const targetRoot = await createTempRoot();
    const manifestPath = path.join(targetRoot, "manifest.json");
    await writeFile(manifestPath, "{}", "utf8");

    const report = await runCheck(targetRoot, manifestPath);

    expect(report.ok).toBe(true);
    expect(report.items.map((item) => item.ok)).toEqual([true, true, true]);
  });

  it("passes the writable check even when the target directory does not exist yet", async () => {
    const targetRoot = await createTempRoot();
    const notYetCreated = path.join(targetRoot, "nested", "new-repo");

    const report = await runCheck(notYetCreated, path.join(targetRoot, "missing-manifest.json"));

    const writableCheck = report.items.find((item) => item.name === "Pasta alvo gravavel");
    expect(writableCheck?.ok).toBe(true);
  });

  it("fails the manifest check when the manifest file does not exist", async () => {
    const targetRoot = await createTempRoot();

    const report = await runCheck(targetRoot, path.join(targetRoot, "missing-manifest.json"));

    expect(report.ok).toBe(false);
    const manifestCheck = report.items.find((item) => item.name === "Manifesto legivel");
    expect(manifestCheck?.ok).toBe(false);
  });

  it("fails the writable check when the target directory has no write permission", async () => {
    if (process.getuid && process.getuid() === 0) {
      // root ignora permissoes de escrita; pula o teste nesse ambiente.
      return;
    }

    const parentRoot = await createTempRoot();
    const readOnlyDir = path.join(parentRoot, "read-only");
    await mkdir(readOnlyDir, { recursive: true });
    await chmod(readOnlyDir, 0o555);

    try {
      const report = await runCheck(readOnlyDir, path.join(parentRoot, "missing-manifest.json"));
      const writableCheck = report.items.find((item) => item.name === "Pasta alvo gravavel");
      expect(writableCheck?.ok).toBe(false);
    } finally {
      await chmod(readOnlyDir, 0o755);
    }
  });

  it("formats a human-readable report", async () => {
    const targetRoot = await createTempRoot();
    await mkdir(targetRoot, { recursive: true });

    const report = await runCheck(targetRoot, path.join(targetRoot, "missing-manifest.json"));
    const formatted = formatCheckReport(report);

    expect(formatted).toContain("Node.js >= 18");
    expect(formatted).toContain("FALHAS ENCONTRADAS");
  });
});
