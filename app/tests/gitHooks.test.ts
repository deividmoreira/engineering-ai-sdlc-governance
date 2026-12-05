import { execFile } from "node:child_process";
import { cp, mkdir, mkdtemp, rm, stat, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { promisify } from "node:util";
import { afterEach, describe, expect, it } from "vitest";
import { checkGitHooks, ensureGitHooks, usageTelemetryInstallerExists } from "../src/hooks/gitHooks";

const execFileAsync = promisify(execFile);
const HOOKS_SOURCE_ROOT = path.resolve(__dirname, "..", "..", ".github", "hooks");

const tempRoots: string[] = [];

async function createTempRoot(prefix: string): Promise<string> {
  const directory = await mkdtemp(path.join(os.tmpdir(), prefix));
  tempRoots.push(directory);
  return directory;
}

async function makeGitRepoWithTelemetryChain(): Promise<string> {
  const targetRoot = await createTempRoot("git-hooks-");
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

describe("usageTelemetryInstallerExists", () => {
  it("returns false when the target does not distribute install.sh", async () => {
    const targetRoot = await createTempRoot("no-telemetry-");

    expect(await usageTelemetryInstallerExists(targetRoot)).toBe(false);
  });

  it("returns true when the target distributes install.sh", async () => {
    const targetRoot = await makeGitRepoWithTelemetryChain();

    expect(await usageTelemetryInstallerExists(targetRoot)).toBe(true);
  });
});

describe("checkGitHooks", () => {
  it("is a no-op (applicable=false, ok=true) when install.sh is absent", async () => {
    const targetRoot = await createTempRoot("no-telemetry-");

    const result = await checkGitHooks(targetRoot);

    expect(result).toEqual({ applicable: false, ok: true, output: "" });
  });

  it("reports ok=false before installation and never writes anything", async () => {
    const targetRoot = await makeGitRepoWithTelemetryChain();

    const result = await checkGitHooks(targetRoot);

    expect(result.applicable).toBe(true);
    expect(result.ok).toBe(false);
    const hookExists = await stat(path.join(targetRoot, ".git", "hooks", "pre-commit")).then(
      () => true,
      () => false
    );
    expect(hookExists).toBe(false);
  });
});

describe("ensureGitHooks", () => {
  it("is a no-op (applicable=false, ok=true) when install.sh is absent", async () => {
    const targetRoot = await createTempRoot("no-telemetry-");

    const result = await ensureGitHooks(targetRoot);

    expect(result).toEqual({ applicable: false, ok: true, output: "" });
  });

  it("installs the hook and checkGitHooks reports ok=true afterwards", async () => {
    const targetRoot = await makeGitRepoWithTelemetryChain();

    const installResult = await ensureGitHooks(targetRoot);
    expect(installResult.ok).toBe(true);

    const checkResult = await checkGitHooks(targetRoot);
    expect(checkResult.ok).toBe(true);
  });

  it("is idempotent across repeated calls", async () => {
    const targetRoot = await makeGitRepoWithTelemetryChain();

    const first = await ensureGitHooks(targetRoot);
    const second = await ensureGitHooks(targetRoot);

    expect(first.ok).toBe(true);
    expect(second.ok).toBe(true);
  });

  it("never alters a foreign hook (refuses and reports ok=false)", async () => {
    const targetRoot = await makeGitRepoWithTelemetryChain();
    const foreignHookPath = path.join(targetRoot, ".git", "hooks", "pre-commit");
    await writeFile(foreignHookPath, "#!/bin/bash\necho foreign\n", "utf8");

    const result = await ensureGitHooks(targetRoot);

    expect(result.ok).toBe(false);
    const content = await execFileAsync("cat", [foreignHookPath]).then((r) => r.stdout);
    expect(content).toContain("echo foreign");
  });
});
