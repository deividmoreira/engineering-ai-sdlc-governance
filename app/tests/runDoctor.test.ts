import { chmod, mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { writeInstallReceipt } from "../src/receipt/installReceipt";

vi.mock("../src/update/versionResolver", () => ({
  resolveLatestVersion: vi.fn()
}));

import { resolveLatestVersion } from "../src/update/versionResolver";
import { formatDoctorReport, runDoctor, type RunDoctorOptions } from "../src/doctor/runDoctor";

const resolveLatestVersionMock = vi.mocked(resolveLatestVersion);
const KILL_SWITCH_ENV_VAR = "ONEFISERV_AI_FLOW_NO_UPDATE_CHECK";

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

// Manifesto minimo valido usado pelos testes que nao exercitam o pre-requisito 'manifesto legivel'.
async function writeValidManifest(targetRoot: string): Promise<string> {
  const manifestPath = path.join(targetRoot, "manifest.json");
  await writeFile(manifestPath, "{}", "utf8");
  return manifestPath;
}

async function doctor(targetRoot: string, overrides: Partial<RunDoctorOptions> = {}) {
  const manifestPath = overrides.manifestPath ?? (await writeValidManifest(targetRoot));
  return runDoctor({
    targetRoot,
    manifestPath,
    cliVersion: "1.0.0",
    registryUrl: "https://registry.example.invalid/",
    ...overrides
  });
}

const originalEnvValue = process.env[KILL_SWITCH_ENV_VAR];

beforeEach(() => {
  process.env[KILL_SWITCH_ENV_VAR] = "1";
  resolveLatestVersionMock.mockReset();
});

afterEach(async () => {
  if (originalEnvValue === undefined) {
    delete process.env[KILL_SWITCH_ENV_VAR];
  } else {
    process.env[KILL_SWITCH_ENV_VAR] = originalEnvValue;
  }
  await Promise.all(tempRoots.splice(0).map((dir) => rm(dir, { recursive: true, force: true })));
});

describe("runDoctor", () => {
  it("reports ok with no receipt when .github has only valid assets", async () => {
    const targetRoot = await createTempRoot();
    await writeFixture(path.join(targetRoot, ".github", "agents", "foo.agent.md"), VALID_FRONTMATTER);

    const report = await doctor(targetRoot);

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

    const report = await doctor(targetRoot);

    expect(report.receipt?.cliVersion).toBe("1.6.4");
    expect(formatDoctorReport(report)).toContain("cucumber");
  });

  it("reports not ok when an agent is missing required fields", async () => {
    const targetRoot = await createTempRoot();
    await writeFixture(path.join(targetRoot, ".github", "agents", "broken.agent.md"), "---\nname: x\n---\n");

    const report = await doctor(targetRoot);

    expect(report.ok).toBe(false);
    expect(formatDoctorReport(report)).toContain("PROBLEMAS ENCONTRADOS");
  });

  it("formats a report explaining a missing receipt", async () => {
    const targetRoot = await createTempRoot();

    const report = await doctor(targetRoot);

    expect(formatDoctorReport(report)).toContain("Nenhum recibo de instalacao encontrado");
  });

  it("formats skill problems: missing SKILL.md and missing frontmatter fields", async () => {
    const targetRoot = await createTempRoot();
    await mkdir(path.join(targetRoot, ".github", "skills", "empty-skill"), { recursive: true });
    await writeFixture(path.join(targetRoot, ".github", "skills", "bad-skill", "SKILL.md"), "no frontmatter");

    const report = await doctor(targetRoot);
    const formatted = formatDoctorReport(report);

    expect(report.ok).toBe(false);
    expect(formatted).toContain("sem SKILL.md");
    expect(formatted).toContain("campos ausentes");
  });

  describe("pre-requisitos de ambiente (antigo comando 'check')", () => {
    it("passes all prerequisites for an existing writable target and a readable manifest", async () => {
      const targetRoot = await createTempRoot();

      const report = await doctor(targetRoot);

      expect(report.prerequisites.map((item) => item.ok)).toEqual([true, true, true]);
      expect(report.ok).toBe(true);
    });

    it("passes the writable check even when the target directory does not exist yet", async () => {
      const targetRoot = await createTempRoot();
      const notYetCreated = path.join(targetRoot, "nested", "new-repo");
      const manifestPath = await writeValidManifest(targetRoot);

      const report = await doctor(notYetCreated, { manifestPath });

      const writableCheck = report.prerequisites.find((item) => item.name === "Pasta alvo gravavel");
      expect(writableCheck?.ok).toBe(true);
    });

    it("fails the manifest check and the overall report when the manifest file does not exist", async () => {
      const targetRoot = await createTempRoot();

      const report = await doctor(targetRoot, { manifestPath: path.join(targetRoot, "missing-manifest.json") });

      expect(report.ok).toBe(false);
      const manifestCheck = report.prerequisites.find((item) => item.name === "Manifesto legivel");
      expect(manifestCheck?.ok).toBe(false);
      expect(formatDoctorReport(report)).toContain("PROBLEMAS ENCONTRADOS");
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
      const manifestPath = await writeValidManifest(parentRoot);

      try {
        const report = await doctor(readOnlyDir, { manifestPath });
        const writableCheck = report.prerequisites.find((item) => item.name === "Pasta alvo gravavel");
        expect(writableCheck?.ok).toBe(false);
      } finally {
        await chmod(readOnlyDir, 0o755);
      }
    });

    it("formats the prerequisites panel with Node.js version", async () => {
      const targetRoot = await createTempRoot();

      const report = await doctor(targetRoot);

      expect(formatDoctorReport(report)).toContain("Node.js >= 18");
    });
  });

  describe("versao instalada vs. mais recente", () => {
    it("skips the registry call and reports 'nao verificado' when the kill-switch env var is set", async () => {
      const targetRoot = await createTempRoot();

      const report = await doctor(targetRoot);

      expect(resolveLatestVersionMock).not.toHaveBeenCalled();
      expect(report.latestVersion).toBeNull();
      expect(report.updateAvailable).toBe(false);
      expect(formatDoctorReport(report)).toContain("nao verificado");
    });

    it("reports updateAvailable when the registry has a newer version", async () => {
      delete process.env[KILL_SWITCH_ENV_VAR];
      resolveLatestVersionMock.mockResolvedValue("2.0.0");
      const targetRoot = await createTempRoot();

      const report = await doctor(targetRoot);

      expect(report.installedVersion).toBe("1.0.0");
      expect(report.latestVersion).toBe("2.0.0");
      expect(report.updateAvailable).toBe(true);
      expect(formatDoctorReport(report)).toContain("2.0.0");
    });

    it("does not fail the overall report when the registry lookup fails", async () => {
      delete process.env[KILL_SWITCH_ENV_VAR];
      resolveLatestVersionMock.mockRejectedValue(new Error("network down"));
      const targetRoot = await createTempRoot();
      await writeFixture(path.join(targetRoot, ".github", "agents", "foo.agent.md"), VALID_FRONTMATTER);

      const report = await doctor(targetRoot);

      expect(report.latestVersion).toBeNull();
      expect(report.ok).toBe(true);
    });
  });
});

