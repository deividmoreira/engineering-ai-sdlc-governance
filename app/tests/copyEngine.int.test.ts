import { mkdtemp, mkdir, readFile, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { collectAssetFiles } from "../src/copy/collectFiles";
import { copySelectedAssets } from "../src/copy/copyEngine";

const tempRoots: string[] = [];

async function createTempDir(prefix: string): Promise<string> {
  const directory = await mkdtemp(path.join(os.tmpdir(), prefix));
  tempRoots.push(directory);
  return directory;
}

async function writeFixture(filePath: string, content: string): Promise<void> {
  await mkdir(path.dirname(filePath), { recursive: true });
  await writeFile(filePath, content, "utf8");
}

afterEach(async () => {
  await Promise.all(
    tempRoots.splice(0).map((directory) => rm(directory, { recursive: true, force: true }))
  );
});

describe("copy engine integration", () => {
  it("copies only cucumber preset assets preserving .github structure", async () => {
    const sourceRoot = await createTempDir("installer-source-");
    const targetRoot = await createTempDir("installer-target-");

    await writeFixture(
      path.join(sourceRoot, ".github", "agents", "fiserv-cucumber-automator.agent.md"),
      "agent"
    );
    await writeFixture(
      path.join(sourceRoot, ".github", "skills", "cucumber-step-implementor", "SKILL.md"),
      "skill"
    );
    await writeFixture(path.join(sourceRoot, ".github", "hooks", "dummy.sh"), "hook");

    const files = await collectAssetFiles(path.join(sourceRoot, ".github"), [
      "agents/fiserv-cucumber-automator.agent.md",
      "skills/cucumber-step-implementor"
    ]);

    const report = await copySelectedAssets({
      files,
      targetRoot,
      dryRun: false,
      conflictPolicy: "abort",
      confirmOverwrite: async () => false
    });

    expect(report.copied).toEqual([
      "agents/fiserv-cucumber-automator.agent.md",
      "skills/cucumber-step-implementor/SKILL.md"
    ]);

    const copiedAgent = await readFile(
      path.join(targetRoot, ".github", "agents", "fiserv-cucumber-automator.agent.md"),
      "utf8"
    );
    const copiedSkill = await readFile(
      path.join(targetRoot, ".github", "skills", "cucumber-step-implementor", "SKILL.md"),
      "utf8"
    );

    expect(copiedAgent).toBe("agent");
    expect(copiedSkill).toBe("skill");
  });

  it("skips overwrite when conflict policy is skip", async () => {
    const sourceRoot = await createTempDir("installer-source-");
    const targetRoot = await createTempDir("installer-target-");

    await writeFixture(
      path.join(sourceRoot, ".github", "agents", "fiserv-cucumber-automator.agent.md"),
      "new-content"
    );
    await writeFixture(
      path.join(targetRoot, ".github", "agents", "fiserv-cucumber-automator.agent.md"),
      "old-content"
    );

    const files = await collectAssetFiles(path.join(sourceRoot, ".github"), [
      "agents/fiserv-cucumber-automator.agent.md"
    ]);

    const report = await copySelectedAssets({
      files,
      targetRoot,
      dryRun: false,
      conflictPolicy: "skip",
      confirmOverwrite: async () => false
    });

    expect(report.skipped).toEqual(["agents/fiserv-cucumber-automator.agent.md"]);

    const current = await readFile(
      path.join(targetRoot, ".github", "agents", "fiserv-cucumber-automator.agent.md"),
      "utf8"
    );
    expect(current).toBe("old-content");
  });

  it("reports only conflicts in dry-run when conflict policy is ask", async () => {
    const sourceRoot = await createTempDir("installer-source-");
    const targetRoot = await createTempDir("installer-target-");

    await writeFixture(
      path.join(sourceRoot, ".github", "agents", "fiserv-cucumber-automator.agent.md"),
      "new-content"
    );
    await writeFixture(
      path.join(targetRoot, ".github", "agents", "fiserv-cucumber-automator.agent.md"),
      "old-content"
    );

    const files = await collectAssetFiles(path.join(sourceRoot, ".github"), [
      "agents/fiserv-cucumber-automator.agent.md"
    ]);

    let confirmCalled = false;

    const report = await copySelectedAssets({
      files,
      targetRoot,
      dryRun: true,
      conflictPolicy: "ask",
      confirmOverwrite: async () => {
        confirmCalled = true;
        return true;
      }
    });

    expect(confirmCalled).toBe(false);
    expect(report.conflicts).toEqual(["agents/fiserv-cucumber-automator.agent.md"]);
    expect(report.copied).toEqual([]);
    expect(report.overwritten).toEqual([]);
    expect(report.skipped).toEqual([]);

    const current = await readFile(
      path.join(targetRoot, ".github", "agents", "fiserv-cucumber-automator.agent.md"),
      "utf8"
    );
    expect(current).toBe("old-content");
  });
});
