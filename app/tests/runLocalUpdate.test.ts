import { execFile } from "node:child_process";
import { cp, mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { promisify } from "node:util";
import { afterEach, describe, expect, it } from "vitest";
import { runLocalUpdate } from "../src/update/runLocalUpdate";

const execFileAsync = promisify(execFile);
const HOOKS_SOURCE_ROOT = path.resolve(__dirname, "..", "..", ".github", "hooks");

const tempRoots: string[] = [];

async function createTempRoot(): Promise<string> {
  const directory = await mkdtemp(path.join(os.tmpdir(), "run-local-update-"));
  tempRoots.push(directory);
  return directory;
}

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

afterEach(async () => {
  await Promise.all(tempRoots.splice(0).map((dir) => rm(dir, { recursive: true, force: true })));
});

describe("runLocalUpdate", () => {
  it("reports applicable=false and ok=true when the target does not distribute the telemetry chain", async () => {
    const targetRoot = await createTempRoot();

    const result = await runLocalUpdate({ targetRoot, checkOnly: false });

    expect(result.applicable).toBe(false);
    expect(result.ok).toBe(true);
    expect(result.hooks).toBeNull();
  });

  it("checkOnly=true never installs and reports ok=false before installation", async () => {
    const targetRoot = await makeGitRepoWithTelemetryChain();

    const result = await runLocalUpdate({ targetRoot, checkOnly: true });

    expect(result.applicable).toBe(true);
    expect(result.ok).toBe(false);
  });

  it("checkOnly=false installs/repairs the hooks and reports ok=true", async () => {
    const targetRoot = await makeGitRepoWithTelemetryChain();

    const result = await runLocalUpdate({ targetRoot, checkOnly: false });

    expect(result.applicable).toBe(true);
    expect(result.ok).toBe(true);

    const checkAfter = await runLocalUpdate({ targetRoot, checkOnly: true });
    expect(checkAfter.ok).toBe(true);
  });

  it("gitattributes e null quando o repositorio alvo nao tem recibo de instalacao", async () => {
    const targetRoot = await createTempRoot();

    const result = await runLocalUpdate({ targetRoot, checkOnly: false });

    expect(result.gitattributes).toBeNull();
  });

  it("checkOnly=true diagnostica o bloco .gitattributes como 'missing' quando ha recibo mas o arquivo nao existe", async () => {
    const targetRoot = await createTempRoot();
    await mkdir(path.join(targetRoot, ".github"), { recursive: true });
    await writeFile(
      path.join(targetRoot, ".github", ".onefiserv-ai-flow-install.json"),
      JSON.stringify({
        cliVersion: "1.0.0",
        installedAt: new Date().toISOString(),
        presets: ["all"],
        includes: [],
        excludes: [],
        fileCount: 1
      }),
      "utf8"
    );

    const result = await runLocalUpdate({ targetRoot, checkOnly: true });

    expect(result.gitattributes).not.toBeNull();
    expect(result.gitattributes?.status).toBe("missing");
  });

  it("checkOnly=false cria o bloco .gitattributes quando ha recibo de instalacao", async () => {
    const targetRoot = await createTempRoot();
    await mkdir(path.join(targetRoot, ".github"), { recursive: true });
    await writeFile(
      path.join(targetRoot, ".github", ".onefiserv-ai-flow-install.json"),
      JSON.stringify({
        cliVersion: "1.0.0",
        installedAt: new Date().toISOString(),
        presets: ["all"],
        includes: [],
        excludes: [],
        fileCount: 1
      }),
      "utf8"
    );

    const result = await runLocalUpdate({ targetRoot, checkOnly: false });

    expect(result.gitattributes?.status).toBe("created");

    const checkAfter = await runLocalUpdate({ targetRoot, checkOnly: true });
    expect(checkAfter.gitattributes?.status).toBe("unchanged");
  });
});
