import { mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { fixEncodingIssues, scanEncodingIssues } from "../src/encoding/scanEncoding";

const tempRoots: string[] = [];

async function createTempRoot(): Promise<string> {
  const directory = await mkdtemp(path.join(os.tmpdir(), "scan-encoding-"));
  tempRoots.push(directory);
  return directory;
}

afterEach(async () => {
  await Promise.all(tempRoots.splice(0).map((dir) => rm(dir, { recursive: true, force: true })));
});

describe("scanEncodingIssues", () => {
  it("retorna vazio quando nenhum dos diretorios de escopo existe", async () => {
    const targetRoot = await createTempRoot();

    const issues = await scanEncodingIssues(targetRoot);

    expect(issues).toEqual([]);
  });

  it("detecta BOM em .1flow/metrics/*.json", async () => {
    const targetRoot = await createTempRoot();
    const dir = path.join(targetRoot, ".1flow", "metrics");
    await mkdir(dir, { recursive: true });
    await writeFile(path.join(dir, "feature-x.json"), Buffer.concat([Buffer.from([0xef, 0xbb, 0xbf]), Buffer.from('{"a":1}')]));

    const issues = await scanEncodingIssues(targetRoot);

    expect(issues).toHaveLength(1);
    expect(issues[0].relativePath).toBe(".1flow/metrics/feature-x.json");
    expect(issues[0].hasBom).toBe(true);
    expect(issues[0].hasCrlf).toBe(false);
  });

  it("detecta CRLF em docs/reports/dod/*.json", async () => {
    const targetRoot = await createTempRoot();
    const dir = path.join(targetRoot, "docs", "reports", "dod");
    await mkdir(dir, { recursive: true });
    await writeFile(path.join(dir, "feature-y.json"), '{"finalDecision":"APPROVED"}\r\n');

    const issues = await scanEncodingIssues(targetRoot);

    expect(issues).toHaveLength(1);
    expect(issues[0].hasBom).toBe(false);
    expect(issues[0].hasCrlf).toBe(true);
  });

  it("detecta CRLF em .github/hooks/**/*.sh (recursivo) e *.ps1", async () => {
    const targetRoot = await createTempRoot();
    const dir = path.join(targetRoot, ".github", "hooks", "dod-gate");
    await mkdir(dir, { recursive: true });
    await writeFile(path.join(dir, "check-gate.sh"), "#!/bin/bash\r\necho ok\r\n");
    await writeFile(path.join(targetRoot, ".github", "hooks", "run-hook.ps1"), "param()\r\nWrite-Host 'ok'\r\n");

    const issues = await scanEncodingIssues(targetRoot);

    const relativePaths = issues.map((issue) => issue.relativePath).sort();
    expect(relativePaths).toEqual([".github/hooks/dod-gate/check-gate.sh", ".github/hooks/run-hook.ps1"]);
  });

  it("nao reporta arquivos ja limpos (sem BOM/CRLF)", async () => {
    const targetRoot = await createTempRoot();
    const dir = path.join(targetRoot, ".1flow", "metrics");
    await mkdir(dir, { recursive: true });
    await writeFile(path.join(dir, "feature-clean.json"), '{"a":1}');

    const issues = await scanEncodingIssues(targetRoot);

    expect(issues).toEqual([]);
  });
});

describe("fixEncodingIssues", () => {
  it("remove BOM e CRLF preservando o conteudo restante", async () => {
    const targetRoot = await createTempRoot();
    const dir = path.join(targetRoot, ".1flow", "metrics");
    await mkdir(dir, { recursive: true });
    const filePath = path.join(dir, "feature-fix.json");
    await writeFile(filePath, Buffer.concat([Buffer.from([0xef, 0xbb, 0xbf]), Buffer.from('{"a":1}\r\n')]));

    const issues = await scanEncodingIssues(targetRoot);
    const fixedCount = await fixEncodingIssues(issues);

    expect(fixedCount).toBe(1);
    const buffer = await readFile(filePath);
    const hasBom = buffer.length >= 3 && buffer[0] === 0xef && buffer[1] === 0xbb && buffer[2] === 0xbf;
    expect(hasBom).toBe(false);
    expect(buffer.includes(0x0d)).toBe(false);
    expect(buffer.toString("utf8")).toBe('{"a":1}\n');

    const issuesAfterFix = await scanEncodingIssues(targetRoot);
    expect(issuesAfterFix).toEqual([]);
  });

  it("retorna 0 quando a lista de issues esta vazia", async () => {
    const fixedCount = await fixEncodingIssues([]);
    expect(fixedCount).toBe(0);
  });
});
