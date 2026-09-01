import { execFileSync, spawnSync } from "node:child_process";
import { mkdir, mkdtemp, rm, stat, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";

const PACKAGE_ROOT = path.resolve(__dirname, "..");
const DIST_ENTRY = path.join(PACKAGE_ROOT, "dist", "cli", "index.js");

async function distExists(): Promise<boolean> {
  return (await stat(DIST_ENTRY).catch(() => null)) !== null;
}

const tempRoots: string[] = [];

async function createTempRoot(prefix: string): Promise<string> {
  const directory = await mkdtemp(path.join(os.tmpdir(), prefix));
  tempRoots.push(directory);
  return directory;
}

interface RunCliResult {
  stdout: string;
  stderr: string;
  status: number;
}

// Spawna o binario real (dist/cli/index.js) para exercitar o roteamento de comandos
// e o exit code de ponta a ponta, cobrindo o que testes unitarios nao alcancam.
function runCli(args: string[]): RunCliResult {
  try {
    const stdout = execFileSync("node", [DIST_ENTRY, ...args], {
      encoding: "utf8",
      env: { ...process.env, ONEFISERV_AI_FLOW_NO_UPDATE_CHECK: "1" }
    });
    return { stdout, stderr: "", status: 0 };
  } catch (error) {
    const execError = error as { stdout?: string; stderr?: string; status?: number | null };
    return { stdout: execError.stdout ?? "", stderr: execError.stderr ?? "", status: execError.status ?? 1 };
  }
}

afterEach(async () => {
  await Promise.all(tempRoots.splice(0).map((dir) => rm(dir, { recursive: true, force: true })));
});

describe("cli commands integration (doctor/check/--json)", () => {
  it("doctor exits 0 for a repo with only valid assets", async () => {
    if (!(await distExists())) {
      return;
    }

    const targetRoot = await createTempRoot("doctor-valid-");
    await mkdir(path.join(targetRoot, ".github", "agents"), { recursive: true });
    await writeFile(
      path.join(targetRoot, ".github", "agents", "foo.agent.md"),
      "---\nname: foo\ndescription: bar\n---\n",
      "utf8"
    );

    const result = runCli(["doctor", "--target", targetRoot]);

    expect(result.status).toBe(0);
    expect(result.stdout).toContain("Status: OK");
  });

  it("doctor exits 1 for a repo with an invalid agent", async () => {
    if (!(await distExists())) {
      return;
    }

    const targetRoot = await createTempRoot("doctor-invalid-");
    await mkdir(path.join(targetRoot, ".github", "agents"), { recursive: true });
    await writeFile(path.join(targetRoot, ".github", "agents", "broken.agent.md"), "---\nname: x\n---\n", "utf8");

    const result = runCli(["doctor", "--target", targetRoot]);

    expect(result.status).toBe(1);
    expect(result.stdout).toContain("PROBLEMAS ENCONTRADOS");
  });

  it("doctor --json emits parseable json matching the report shape", async () => {
    if (!(await distExists())) {
      return;
    }

    const targetRoot = await createTempRoot("doctor-json-");
    await mkdir(path.join(targetRoot, ".github"), { recursive: true });

    const result = runCli(["doctor", "--target", targetRoot, "--json"]);

    expect(result.status).toBe(0);
    const parsed = JSON.parse(result.stdout) as { ok: boolean; targetRoot: string };
    expect(parsed.ok).toBe(true);
    expect(parsed.targetRoot).toBe(targetRoot);
  });

  it("check exits 1 when the manifest path does not exist", async () => {
    if (!(await distExists())) {
      return;
    }

    const targetRoot = await createTempRoot("check-invalid-");

    const result = runCli(["check", "--target", targetRoot, "--manifest", path.join(targetRoot, "missing.json")]);

    expect(result.status).toBe(1);
    expect(result.stdout).toContain("FALHAS ENCONTRADAS");
  });

  it("check --json exits 0 with the default manifest and emits parseable json", async () => {
    if (!(await distExists())) {
      return;
    }

    const targetRoot = await createTempRoot("check-valid-");

    const result = runCli(["check", "--target", targetRoot, "--json"]);

    expect(result.status).toBe(0);
    const parsed = JSON.parse(result.stdout) as { ok: boolean };
    expect(parsed.ok).toBe(true);
  });

  it("init --json writes an install receipt and emits parseable json", async () => {
    if (!(await distExists())) {
      return;
    }

    const targetRoot = await createTempRoot("init-json-");

    const result = runCli(["init", "--preset", "cucumber", "--target", targetRoot, "--json", "--yes"]);

    expect(result.status).toBe(0);
    const parsed = JSON.parse(result.stdout) as { totalFilesResolved: number };
    expect(parsed.totalFilesResolved).toBeGreaterThan(0);

    const receiptPath = path.join(targetRoot, ".github", ".onefiserv-ai-flow-install.json");
    expect(
      await stat(receiptPath)
        .then(() => true)
        .catch(() => false)
    ).toBe(true);
  });

  it("update --check --json emits parseable json with the expected shape", async () => {
    if (!(await distExists())) {
      return;
    }

    const result = runCli(["update", "--check", "--json"]);

    const parsed = JSON.parse(result.stdout) as { updateAvailable: boolean; message: string };
    expect(typeof parsed.updateAvailable).toBe("boolean");
    expect(typeof parsed.message).toBe("string");
  });

  it("--json mode never leaks spinner/step-tracker output onto stderr (doctor/check/update)", async () => {
    if (!(await distExists())) {
      return;
    }

    const targetRoot = await createTempRoot("json-silent-");
    await mkdir(path.join(targetRoot, ".github"), { recursive: true });

    for (const args of [
      ["doctor", "--target", targetRoot, "--json"],
      ["check", "--target", targetRoot, "--json"],
      ["update", "--check", "--json"]
    ]) {
      const spawned = spawnSync("node", [DIST_ENTRY, ...args], {
        encoding: "utf8",
        env: { ...process.env, ONEFISERV_AI_FLOW_NO_UPDATE_CHECK: "1" }
      });

      expect(spawned.stderr.trim()).toBe("");
      expect(() => JSON.parse(spawned.stdout)).not.toThrow();
    }
  });

  it("degrades to plain output with no raw ANSI escape codes when stdout is piped (non-TTY)", async () => {
    if (!(await distExists())) {
      return;
    }

    const targetRoot = await createTempRoot("non-tty-");
    await mkdir(path.join(targetRoot, ".github", "agents"), { recursive: true });
    await writeFile(
      path.join(targetRoot, ".github", "agents", "foo.agent.md"),
      "---\nname: foo\ndescription: bar\n---\n",
      "utf8"
    );

    const spawned = spawnSync("node", [DIST_ENTRY, "doctor", "--target", targetRoot], {
      encoding: "utf8",
      env: { ...process.env, ONEFISERV_AI_FLOW_NO_UPDATE_CHECK: "1" }
    });

    expect(spawned.stdout).not.toContain("\x1b[");
    expect(spawned.stderr).not.toContain("\x1b[");
  });
});
