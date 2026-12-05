import { execFile } from "node:child_process";
import { chmod, cp, mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { promisify } from "node:util";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { writeInstallReceipt } from "../src/receipt/installReceipt";

const execFileAsync = promisify(execFile);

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

  describe("hooks de Git (telemetria) — gitHooks", () => {
    const HOOKS_SOURCE_ROOT = path.resolve(__dirname, "..", "..", ".github", "hooks");

    async function makeGitRepoWithTelemetryChain(): Promise<string> {
      const targetRoot = await createTempRoot();
      await execFileAsync("git", ["init", "-q", targetRoot]);
      await execFileAsync("git", ["-C", targetRoot, "config", "user.email", "test@example.com"]);
      await execFileAsync("git", ["-C", targetRoot, "config", "user.name", "Test"]);
      await mkdir(path.join(targetRoot, ".github", "hooks", "pre-commit.d"), { recursive: true });
      await cp(
        path.join(HOOKS_SOURCE_ROOT, "usage-telemetry"),
        path.join(targetRoot, ".github", "hooks", "usage-telemetry"),
        { recursive: true }
      );
      await cp(
        path.join(HOOKS_SOURCE_ROOT, "pre-commit-dispatcher.sh"),
        path.join(targetRoot, ".github", "hooks", "pre-commit-dispatcher.sh")
      );
      await cp(
        path.join(HOOKS_SOURCE_ROOT, "pre-commit.d", "10-usage-telemetry.sh"),
        path.join(targetRoot, ".github", "hooks", "pre-commit.d", "10-usage-telemetry.sh")
      );
      await writeFile(path.join(targetRoot, "README.md"), "init", "utf8");
      await execFileAsync("git", ["-C", targetRoot, "add", "README.md", ".github"]);
      await execFileAsync("git", ["-C", targetRoot, "commit", "-q", "-m", "init"]);
      return targetRoot;
    }

    it("reports gitHooks=null when the target does not distribute the telemetry chain", async () => {
      const targetRoot = await createTempRoot();

      const report = await doctor(targetRoot);

      expect(report.gitHooks).toBeNull();
      expect(report.ok).toBe(true);
    });

    it("reports gitHooks not ok and fails the overall report when the hook is not installed yet", async () => {
      const targetRoot = await makeGitRepoWithTelemetryChain();

      const report = await doctor(targetRoot);

      expect(report.gitHooks).not.toBeNull();
      expect(report.gitHooks?.ok).toBe(false);
      expect(report.ok).toBe(false);
      expect(formatDoctorReport(report)).toContain("PROBLEMAS ENCONTRADOS");
    });

    it("fix=true installs the hook and the report becomes ok", async () => {
      const targetRoot = await makeGitRepoWithTelemetryChain();

      const reportBeforeFix = await doctor(targetRoot, { fix: false });
      expect(reportBeforeFix.gitHooks?.ok).toBe(false);

      const reportAfterFix = await doctor(targetRoot, { fix: true });
      expect(reportAfterFix.gitHooks?.ok).toBe(true);

      const reportCheckAgain = await doctor(targetRoot, { fix: false });
      expect(reportCheckAgain.gitHooks?.ok).toBe(true);
      expect(reportCheckAgain.ok).toBe(true);
    });
  });

  describe("bloco .gitattributes e encoding de artefatos 1Flow (ADR-0011)", () => {
    it("reporta gitattributes='missing' sem --fix, mas nao reprova o relatorio geral (preventivo/opcional)", async () => {
      const targetRoot = await createTempRoot();

      const report = await doctor(targetRoot);

      expect(report.gitattributes.ok).toBe(false);
      expect(report.ok).toBe(true);
    });

    it("fix=true cria o bloco .gitattributes", async () => {
      const targetRoot = await createTempRoot();

      const reportAfterFix = await doctor(targetRoot, { fix: true });
      expect(reportAfterFix.gitattributes.ok).toBe(true);

      const reportCheckAgain = await doctor(targetRoot, { fix: false });
      expect(reportCheckAgain.gitattributes.ok).toBe(true);
    });

    it("reporta encoding.ok=true e nao reprova o relatorio geral quando nao ha artefatos com BOM/CRLF", async () => {
      const targetRoot = await createTempRoot();

      const report = await doctor(targetRoot);

      expect(report.encoding.ok).toBe(true);
      expect(report.ok).toBe(true);
    });

    it("reporta encoding.ok=false e reprova o relatorio geral quando ha BOM em .1flow/metrics", async () => {
      const targetRoot = await createTempRoot();
      const metricsDir = path.join(targetRoot, ".1flow", "metrics");
      await mkdir(metricsDir, { recursive: true });
      await writeFile(
        path.join(metricsDir, "feature-x.json"),
        Buffer.concat([Buffer.from([0xef, 0xbb, 0xbf]), Buffer.from('{"a":1}')])
      );

      const report = await doctor(targetRoot);

      expect(report.encoding.ok).toBe(false);
      expect(report.ok).toBe(false);
      expect(formatDoctorReport(report)).toContain("PROBLEMAS ENCONTRADOS");
    });

    it("fix=true corrige o BOM em .1flow/metrics e o relatorio seguinte fica ok", async () => {
      const targetRoot = await createTempRoot();
      const metricsDir = path.join(targetRoot, ".1flow", "metrics");
      await mkdir(metricsDir, { recursive: true });
      const filePath = path.join(metricsDir, "feature-x.json");
      await writeFile(filePath, Buffer.concat([Buffer.from([0xef, 0xbb, 0xbf]), Buffer.from('{"a":1}')]));

      const reportAfterFix = await doctor(targetRoot, { fix: true });
      expect(reportAfterFix.encoding.ok).toBe(true);

      const reportCheckAgain = await doctor(targetRoot, { fix: false });
      expect(reportCheckAgain.encoding.ok).toBe(true);
      expect(reportCheckAgain.ok).toBe(true);
    });
  });

  describe("agent hooks no Windows (ADR-0012)", () => {
    it("agentHooksWindows e null (N/A) fora do Windows e nao afeta o relatorio geral", async () => {
      // Este teste roda no SO do executor de CI (macOS/Linux) — o caso
      // win32 e coberto exaustivamente por resolveBash.test.ts, que injeta
      // a plataforma diretamente.
      const targetRoot = await createTempRoot();

      const report = await doctor(targetRoot);

      if (process.platform !== "win32") {
        expect(report.agentHooksWindows).toBeNull();
      }
      expect(report.ok).toBe(true);
    });
  });
});

