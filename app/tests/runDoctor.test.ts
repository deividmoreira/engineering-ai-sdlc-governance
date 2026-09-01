import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { writeInstallReceipt } from "../src/receipt/installReceipt";
import { formatDoctorReport, runDoctor } from "../src/doctor/runDoctor";

const tempRoots: string[] = [];
const VALID_FRONTMATTER = "---\nname: x\ndescription: y\n---\n";

async function createTempRoot(): Promise<string> {
  const directory = await mkdtemp(path.join(os.tmpdir(), "run-doctor-"));
  tempRoots.push(directory);
  return directory;
}

async function writeFixture(filePath: string, content: string): Promise<void> {
  await mkdir(path.dirname(filePath), { recursive: true });
  await writeFile(filePath, content, "utf8");
}

afterEach(async () => {
  await Promise.all(tempRoots.splice(0).map((dir) => rm(dir, { recursive: true, force: true })));
});

describe("runDoctor", () => {
  it("reports ok with no receipt when .github has only valid assets", async () => {
    const targetRoot = await createTempRoot();
    await writeFixture(path.join(targetRoot, ".github", "agents", "foo.agent.md"), VALID_FRONTMATTER);

    const report = await runDoctor(targetRoot);

    expect(report.ok).toBe(true);
    expect(report.receipt).toBeNull();
    expect(report.assets?.agents.total).toBe(1);
  });

  it("reports the install receipt when present", async () => {
    const targetRoot = await createTempRoot();
    await mkdir(path.join(targetRoot, ".github"), { recursive: true });
    await writeInstallReceipt(targetRoot, {
      cliVersion: "1.6.4",
      installedAt: "2026-08-31T00:00:00.000Z",
      presets: ["cucumber"],
      includes: [],
      excludes: [],
      fileCount: 2
    });

    const report = await runDoctor(targetRoot);

    expect(report.receipt?.cliVersion).toBe("1.6.4");
    expect(formatDoctorReport(report)).toContain("cucumber");
  });

  it("reports not ok when an agent is missing required fields", async () => {
    const targetRoot = await createTempRoot();
    await writeFixture(path.join(targetRoot, ".github", "agents", "broken.agent.md"), "---\nname: x\n---\n");

    const report = await runDoctor(targetRoot);

    expect(report.ok).toBe(false);
    expect(formatDoctorReport(report)).toContain("PROBLEMAS ENCONTRADOS");
  });

  it("formats a report explaining a missing receipt", async () => {
    const targetRoot = await createTempRoot();

    const report = await runDoctor(targetRoot);

    expect(formatDoctorReport(report)).toContain("Nenhum recibo de instalacao encontrado");
  });

  it("formats skill problems: missing SKILL.md and missing frontmatter fields", async () => {
    const targetRoot = await createTempRoot();
    await mkdir(path.join(targetRoot, ".github", "skills", "empty-skill"), { recursive: true });
    await writeFixture(path.join(targetRoot, ".github", "skills", "bad-skill", "SKILL.md"), "no frontmatter");

    const report = await runDoctor(targetRoot);
    const formatted = formatDoctorReport(report);

    expect(report.ok).toBe(false);
    expect(formatted).toContain("sem SKILL.md");
    expect(formatted).toContain("campos ausentes");
  });
});
