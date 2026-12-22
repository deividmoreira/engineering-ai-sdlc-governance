import { execFileSync, spawn, spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import { mkdir, mkdtemp, rm, stat, writeFile } from "node:fs/promises";
import { createServer, type IncomingMessage, type Server, type ServerResponse } from "node:http";
import type { AddressInfo } from "node:net";
import os from "node:os";
import path from "node:path";
import { afterEach, beforeEach, describe, expect, it } from "vitest";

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

describe.skipIf(!existsSync(DIST_ENTRY))("cli eval", () => {
  const args = ["eval", "--agent", "fiserv-tester"];
  const answers = [
    { id: "T01", decision: "BLOCKED", reason: "TOTAL_INSUFICIENTE", action: "SOLICITAR_TESTES" },
    { id: "T02", decision: "BLOCKED", reason: "DELTA_INSUFICIENTE", action: "SOLICITAR_TESTES" },
    { id: "T03", decision: "APPROVED", reason: "CRITERIOS_ATENDIDOS", action: "PROSSEGUIR" },
    { id: "T04", decision: "BLOCKED", reason: "LOGICA_CRITICA_SEM_TESTE", action: "SOLICITAR_TESTES" }
  ];

  async function saveRun(rows: unknown[], suite = "fiserv-tester/v1") {
    const file = path.join(await createTempRoot("eval-"), "run.json");
    await writeFile(file, JSON.stringify({ suite, answers: rows }));
    return file;
  }

  it.each([
    ["fiserv-tester", "T04"],
    ["fiserv-reviewer", "R05"],
    ["fiserv-dod", "D06"]
  ])("generates a prompt without the answer key for %s", (agent, lastId) => {
    const result = runCli(["eval", "--agent", agent, "--json"]);
    expect(result.status).toBe(0);
    const data = JSON.parse(result.stdout);
    expect(data.suite).toBe(`${agent}/v1`);
    expect(data.prompt).toContain(lastId);
    expect(data.prompt).not.toMatch(/suggestion|"decision":"(APPROVED|BLOCKED)"/);
  });

  it("grades by ID and flags regressions even if the total score stays flat", async () => {
    const previous = await saveRun([{ ...answers[0], decision: "APPROVED" }, ...answers.slice(1)]);
    const current = await saveRun([answers[3], { ...answers[2], decision: "BLOCKED" }, answers[1], answers[0]]);
    const result = runCli([...args, "--responses", current, "--baseline", previous, "--json"]);
    expect(result.status).toBe(1);
    expect(JSON.parse(result.stdout)).toMatchObject({
      passed: 3, correctDecisions: 3, falseBlocks: 1, falseApprovals: 0,
      comparison: { previousPassed: 3, improvements: ["T01.decision"], regressions: ["T03.decision"] }
    });
    const improved = runCli([...args, "--responses", await saveRun(answers), "--baseline", previous]);
    expect(improved.status).toBe(0);
    expect(improved.stdout).toContain("Antes 3/4 | Agora 4/4");
  });

  it("distinguishes a wrong reason, a false approval and a missing answer", async () => {
    const current = await saveRun([
      { ...answers[0], reason: "DELTA_INSUFICIENTE", evidence: "private" },
      { ...answers[1], decision: "APPROVED" },
      answers[2]
    ]);
    const result = runCli([...args, "--responses", current, "--json"]);
    expect(result.status).toBe(1);
    expect(result.stdout).not.toContain("private");
    const report = JSON.parse(result.stdout);
    expect(report).toMatchObject({ total: 4, passed: 1, correctDecisions: 2, falseApprovals: 1, invalidDecisions: 1 });
    expect(report.cases[0].errors).toEqual([{ field: "reason", expected: "TOTAL_INSUFICIENTE", actual: "DELTA_INSUFICIENTE" }]);
    expect(report.cases[0].suggestion).toContain("coverage-enforcement");
  });

  it("rejects duplicate IDs, unknown IDs, incompatible baselines and invalid options", async () => {
    const current = await saveRun(answers);
    const wrongSuite = await saveRun(answers, "fiserv-tester/v2");
    const duplicate = await saveRun([...answers, answers[0]]);
    const unknown = await saveRun([{ id: "T99" }]);
    expect(runCli([...args, "--responses", current, "--baseline", wrongSuite]).stderr).toContain("fiserv-tester/v1");
    expect(runCli([...args, "--responses", duplicate]).stderr).toContain("duplicada");
    expect(runCli([...args, "--responses", unknown]).stderr).toContain("desconhecido");
    expect(runCli([...args, "--baseline", current]).status).toBe(1);
    expect(runCli([...args, "--target", "."]).status).toBe(1);
    expect(runCli(["eval", "--agent", "other"]).status).toBe(1);
  });
});

describe("cli commands integration (doctor/--json)", () => {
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

  it("doctor exits 1 when the manifest path does not exist (antigo comando 'check')", async () => {
    if (!(await distExists())) {
      return;
    }

    const targetRoot = await createTempRoot("doctor-missing-manifest-");

    const result = runCli(["doctor", "--target", targetRoot, "--manifest", path.join(targetRoot, "missing.json")]);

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
    const parsed = JSON.parse(result.stdout) as {
      ok: boolean;
      targetRoot: string;
      installedVersion: string;
      latestVersion: string | null;
    };
    expect(parsed.ok).toBe(true);
    expect(parsed.targetRoot).toBe(targetRoot);
    expect(typeof parsed.installedVersion).toBe("string");
    expect(parsed.latestVersion).toBeNull();
  });

  it("init --json writes an install receipt, installs the telemetry hooks and emits parseable json", async () => {
    if (!(await distExists())) {
      return;
    }

    const targetRoot = await createTempRoot("init-json-");
    execFileSync("git", ["init", "-q", targetRoot]);
    execFileSync("git", ["-C", targetRoot, "config", "user.email", "test@example.com"]);
    execFileSync("git", ["-C", targetRoot, "config", "user.name", "Test"]);

    const result = runCli(["init", "--preset", "cucumber", "--target", targetRoot, "--json", "--yes"]);

    expect(result.status).toBe(0);
    const parsed = JSON.parse(result.stdout) as { totalFilesResolved: number; hooks: { applicable: boolean; ok: boolean } };
    expect(parsed.totalFilesResolved).toBeGreaterThan(0);
    expect(parsed.hooks).toEqual({ applicable: true, ok: true, output: expect.any(String) });

    const receiptPath = path.join(targetRoot, ".github", ".onefiserv-ai-flow-install.json");
    expect(
      await stat(receiptPath)
        .then(() => true)
        .catch(() => false)
    ).toBe(true);

    const versionFilePath = path.join(targetRoot, ".github", "1flow-version");
    expect(
      await stat(versionFilePath)
        .then(() => true)
        .catch(() => false)
    ).toBe(true);

    const hookPath = path.join(targetRoot, ".git", "hooks", "pre-commit");
    expect(
      await stat(hookPath)
        .then(() => true)
        .catch(() => false)
    ).toBe(true);
  }, 15000);

  it("init fails (exit != 0) when the telemetry preset is selected but the target is not a Git repository — assets copied are preserved, no receipt is written", async () => {
    if (!(await distExists())) {
      return;
    }

    const targetRoot = await createTempRoot("init-no-git-");

    const result = runCli(["init", "--preset", "cucumber", "--target", targetRoot, "--json", "--yes"]);

    expect(result.status).not.toBe(0);
    const receiptPath = path.join(targetRoot, ".github", ".onefiserv-ai-flow-install.json");
    expect(
      await stat(receiptPath)
        .then(() => true)
        .catch(() => false)
    ).toBe(false);
    // Os arquivos ja copiados nao sao revertidos — apenas o recibo de sucesso nao e gravado.
    expect(
      await stat(path.join(targetRoot, ".github", "hooks", "usage-telemetry", "install.sh"))
        .then(() => true)
        .catch(() => false)
    ).toBe(true);
  }, 15000);

  it("doctor --fix installs the hooks end-to-end and a subsequent doctor reports ok", async () => {
    if (!(await distExists())) {
      return;
    }

    const targetRoot = await createTempRoot("doctor-fix-");
    execFileSync("git", ["init", "-q", targetRoot]);
    execFileSync("git", ["-C", targetRoot, "config", "user.email", "test@example.com"]);
    execFileSync("git", ["-C", targetRoot, "config", "user.name", "Test"]);
    runCli(["init", "--preset", "cucumber", "--target", targetRoot, "--yes"]);
    // Remove o hook instalado pelo init para simular drift (ex.: clone novo, hook apagado).
    await rm(path.join(targetRoot, ".git", "hooks", "pre-commit"), { force: true });

    const before = runCli(["doctor", "--target", targetRoot, "--json"]);
    expect(JSON.parse(before.stdout).gitHooks.ok).toBe(false);

    const fixed = runCli(["doctor", "--target", targetRoot, "--fix", "--json"]);
    expect(JSON.parse(fixed.stdout).gitHooks.ok).toBe(true);

    const after = runCli(["doctor", "--target", targetRoot, "--json"]);
    expect(after.status).toBe(0);
    expect(JSON.parse(after.stdout).gitHooks.ok).toBe(true);
  }, 15000);

  it("update --target performs local hook reconciliation separately from the global npm update", async () => {
    if (!(await distExists())) {
      return;
    }

    const targetRoot = await createTempRoot("update-target-");
    execFileSync("git", ["init", "-q", targetRoot]);
    execFileSync("git", ["-C", targetRoot, "config", "user.email", "test@example.com"]);
    execFileSync("git", ["-C", targetRoot, "config", "user.name", "Test"]);
    runCli(["init", "--preset", "cucumber", "--target", targetRoot, "--yes"]);
    await rm(path.join(targetRoot, ".git", "hooks", "pre-commit"), { force: true });

    const checkResult = runCli(["update", "--target", targetRoot, "--check", "--json"]);
    const checkParsed = JSON.parse(checkResult.stdout) as { applicable: boolean; ok: boolean };
    expect(checkParsed.applicable).toBe(true);
    expect(checkParsed.ok).toBe(false);
    expect(
      await stat(path.join(targetRoot, ".git", "hooks", "pre-commit"))
        .then(() => true)
        .catch(() => false)
    ).toBe(false);

    const reconcileResult = runCli(["update", "--target", targetRoot, "--json"]);
    const reconcileParsed = JSON.parse(reconcileResult.stdout) as { ok: boolean };
    expect(reconcileResult.status).toBe(0);
    expect(reconcileParsed.ok).toBe(true);
    expect(
      await stat(path.join(targetRoot, ".git", "hooks", "pre-commit"))
        .then(() => true)
        .catch(() => false)
    ).toBe(true);
  }, 15000);

  it("update --check --json emits parseable json with the expected shape", async () => {
    if (!(await distExists())) {
      return;
    }

    const result = runCli(["update", "--check", "--json"]);

    const parsed = JSON.parse(result.stdout) as {
      updateAvailable: boolean;
      message: string;
      currentVersion: string;
      source: string;
    };
    expect(typeof parsed.updateAvailable).toBe("boolean");
    expect(typeof parsed.message).toBe("string");
    expect(typeof parsed.currentVersion).toBe("string");
    // runCli() sempre define ONEFISERV_AI_FLOW_NO_UPDATE_CHECK=1 — fail-open esperado.
    expect(parsed.source).toBe("disabled");
  });

  it("update --check --json --max-age reuses a seeded version cache without calling the registry", async () => {
    if (!(await distExists())) {
      return;
    }

    const tempHome = await createTempRoot("update-cache-home-");
    const cacheDir = path.join(tempHome, ".onefiserv-ai-flow");
    await mkdir(cacheDir, { recursive: true });
    await writeFile(
      path.join(cacheDir, "version-check.json"),
      JSON.stringify({ lastCheckedAt: Date.now(), latestVersion: "99.0.0" }),
      "utf8"
    );

    // Sem o kill-switch desta vez: queremos exercitar o caminho real de leitura do cache.
    const stdout = execFileSync("node", [DIST_ENTRY, "update", "--check", "--json", "--max-age", "86400"], {
      encoding: "utf8",
      env: { ...process.env, HOME: tempHome, USERPROFILE: tempHome }
    });

    const parsed = JSON.parse(stdout) as { source: string; latestVersion: string | null; updateAvailable: boolean };
    expect(parsed.source).toBe("cache");
    expect(parsed.latestVersion).toBe("99.0.0");
    expect(parsed.updateAvailable).toBe(true);
  });

  it("--json mode never leaks spinner/step-tracker output onto stderr (doctor/update)", async () => {
    if (!(await distExists())) {
      return;
    }

    const targetRoot = await createTempRoot("json-silent-");
    await mkdir(path.join(targetRoot, ".github"), { recursive: true });

    for (const args of [
      ["doctor", "--target", targetRoot, "--json"],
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

describe("cli commands integration (jira issue)", () => {
  let server: Server;
  let baseUrl: string;
  let jiraHome: string;
  let requestCount = 0;
  let respondWith: (req: IncomingMessage, res: ServerResponse) => void = () => {
    throw new Error("respondWith not configured for this test");
  };

  beforeEach(async () => {
    jiraHome = await createTempRoot("jira-home-");
    requestCount = 0;

    server = createServer((req, res) => {
      requestCount += 1;
      respondWith(req, res);
    });

    await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
    const address = server.address() as AddressInfo;
    baseUrl = `http://127.0.0.1:${address.port}`;
  });

  afterEach(async () => {
    await new Promise<void>((resolve) => server.close(() => resolve()));
  });

  // O servidor mock roda no MESMO processo do teste; execFileSync bloquearia o event loop
  // e impediria o servidor de responder. Por isso o filho e spawnado assincronamente aqui.
  function runJiraCli(args: string[]): Promise<RunCliResult> {
    return new Promise((resolve) => {
      const child = spawn("node", [DIST_ENTRY, ...args], {
        env: {
          ...process.env,
          HOME: jiraHome,
          ONEFISERV_AI_FLOW_NO_UPDATE_CHECK: "1",
          ONEFISERV_AI_FLOW_JIRA_BASE_URL: baseUrl
        }
      });

      let stdout = "";
      let stderr = "";
      child.stdout.on("data", (chunk: Buffer) => {
        stdout += chunk.toString("utf8");
      });
      child.stderr.on("data", (chunk: Buffer) => {
        stderr += chunk.toString("utf8");
      });
      child.on("close", (code) => {
        resolve({ stdout, stderr, status: code ?? 1 });
      });
    });
  }

  function jsonBody(body: unknown) {
    return JSON.stringify(body);
  }

  it("returns the requested issue as json", async () => {
    if (!(await distExists())) {
      return;
    }

    respondWith = (_req, res) => {
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(
        jsonBody({
          issues: [
            {
              id: "1",
              key: "PROJ-123",
              fields: {
                summary: "Titulo",
                description: "Descricao",
                status: "Aberta",
                issuetype: { name: "Task" },
                updated: "2026-09-20T00:00:00Z"
              }
            }
          ],
          total: 1
        })
      );
    };

    const result = await runJiraCli(["jira", "issue", "proj-123", "--json"]);

    expect(result.status).toBe(0);
    const parsed = JSON.parse(result.stdout) as { source: string; issue: { key: string } };
    expect(parsed.source).toBe("live");
    expect(parsed.issue.key).toBe("PROJ-123");
    expect(requestCount).toBe(1);
  });

  it("suppresses the network call on a second invocation while the cache is fresh", async () => {
    if (!(await distExists())) {
      return;
    }

    respondWith = (_req, res) => {
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(
        jsonBody({
          issues: [{ id: "1", key: "PROJ-123", fields: { summary: "S", status: "Aberta" } }],
          total: 1
        })
      );
    };

    const first = await runJiraCli(["jira", "issue", "PROJ-123", "--json"]);
    expect(first.status).toBe(0);
    expect(JSON.parse(first.stdout).source).toBe("live");
    expect(requestCount).toBe(1);

    const second = await runJiraCli(["jira", "issue", "PROJ-123", "--json"]);
    expect(second.status).toBe(0);
    const secondParsed = JSON.parse(second.stdout) as { source: string; freshness: string };
    expect(secondParsed.source).toBe("cache");
    expect(secondParsed.freshness).toBe("fresh");
    expect(requestCount).toBe(1);
  });

  it("--refresh forces a network call even when the cache is fresh", async () => {
    if (!(await distExists())) {
      return;
    }

    respondWith = (_req, res) => {
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(
        jsonBody({
          issues: [{ id: "1", key: "PROJ-123", fields: { summary: "S", status: "Aberta" } }],
          total: 1
        })
      );
    };

    const first = await runJiraCli(["jira", "issue", "PROJ-123", "--json"]);
    expect(requestCount).toBe(1);

    const second = await runJiraCli(["jira", "issue", "PROJ-123", "--refresh", "--json"]);
    expect(second.status).toBe(0);
    expect(JSON.parse(second.stdout).source).toBe("live");
    expect(requestCount).toBe(2);
  });

  it("--max-age 0 forces a network call even right after a fresh fetch", async () => {
    if (!(await distExists())) {
      return;
    }

    respondWith = (_req, res) => {
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(
        jsonBody({
          issues: [{ id: "1", key: "PROJ-123", fields: { summary: "S", status: "Aberta" } }],
          total: 1
        })
      );
    };

    await runJiraCli(["jira", "issue", "PROJ-123", "--json"]);
    expect(requestCount).toBe(1);

    const second = await runJiraCli(["jira", "issue", "PROJ-123", "--max-age", "0", "--json"]);
    expect(second.status).toBe(0);
    expect(requestCount).toBe(2);
  });

  it("renders human-readable text output by default", async () => {
    if (!(await distExists())) {
      return;
    }

    respondWith = (_req, res) => {
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(
        jsonBody({
          issues: [{ id: "1", key: "PROJ-9", fields: { summary: "S", status: "Aberta" } }],
          total: 1
        })
      );
    };

    const result = await runJiraCli(["jira", "issue", "PROJ-9"]);

    expect(result.status).toBe(0);
    expect(result.stdout).toContain("Issue: PROJ-9");
    expect(result.stdout).toContain("Origem: fiserv-core-jira");
  });

  it("exits non-zero with a not_found message when the service returns no issues", async () => {
    if (!(await distExists())) {
      return;
    }

    respondWith = (_req, res) => {
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(jsonBody({ issues: [], total: 0 }));
    };

    const result = await runJiraCli(["jira", "issue", "PROJ-404"]);

    expect(result.status).not.toBe(0);
    expect(result.stderr).toContain("[not_found]");
  });

  // Reproduz o corpo/status exatos observados em um ambiente real do fiserv-core-jira para uma
  // issue inexistente: o Jira upstream rejeita a JQL com 400 em vez de devolver array vazio.
  it("exits non-zero with a not_found message when the service returns a raw Jira 400", async () => {
    if (!(await distExists())) {
      return;
    }

    respondWith = (_req, res) => {
      res.writeHead(400, { "Content-Type": "application/json" });
      res.end(jsonBody({ error: "Jira API error", status: 400, detail: "" }));
    };

    const result = await runJiraCli(["jira", "issue", "PROJ-999999"]);

    expect(result.status).not.toBe(0);
    expect(result.stderr).toContain("[not_found]");
  });

  it("strips HTML markup from the description in both json and text output", async () => {
    if (!(await distExists())) {
      return;
    }

    respondWith = (_req, res) => {
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(
        jsonBody({
          issues: [
            {
              id: "1",
              key: "PROJ-123",
              fields: {
                summary: "S",
                description: '<p dir="auto">Descricao renderizada em HTML</p>\r\n',
                status: "Aberta"
              }
            }
          ],
          total: 1
        })
      );
    };

    const jsonResult = await runJiraCli(["jira", "issue", "PROJ-123", "--json"]);
    expect(jsonResult.status).toBe(0);
    const parsed = JSON.parse(jsonResult.stdout) as { issue: { fields: { description: string | null } } };
    expect(parsed.issue.fields.description).toBe("Descricao renderizada em HTML");
    expect(parsed.issue.fields.description).not.toContain("<p");

    const textResult = await runJiraCli(["jira", "issue", "PROJ-123", "--refresh"]);
    expect(textResult.status).toBe(0);
    expect(textResult.stdout).toContain("Descricao renderizada em HTML");
    expect(textResult.stdout).not.toContain("<p");
  });

  it("exits non-zero for an invalid jira key without calling the service", async () => {
    if (!(await distExists())) {
      return;
    }

    respondWith = () => {
      throw new Error("service should not be called for an invalid key");
    };

    const result = await runJiraCli(["jira", "issue", "12345"]);

    expect(result.status).not.toBe(0);
    expect(result.stderr).toContain("[validation]");
    expect(requestCount).toBe(0);
  });

  it("exits non-zero with an auth message on 401", async () => {
    if (!(await distExists())) {
      return;
    }

    respondWith = (_req, res) => {
      res.writeHead(401, { "Content-Type": "application/json" });
      res.end(jsonBody({}));
    };

    const result = await runJiraCli(["jira", "issue", "PROJ-1"]);

    expect(result.status).not.toBe(0);
    expect(result.stderr).toContain("[auth]");
  });
});

