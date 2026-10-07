import { mkdtemp, rm } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

let tempHomeDir: string;

vi.mock("node:os", async (importOriginal) => {
  const actual = await importOriginal<typeof import("node:os")>();
  return { ...actual, default: { ...actual, homedir: () => tempHomeDir }, homedir: () => tempHomeDir };
});

async function loadCacheModule() {
  vi.resetModules();
  return import("../../src/jira/cache");
}

const keyParts = {
  baseUrl: "https://jira.example.com",
  repo: "onefiserv-flow-framework",
  worktree: "/repo",
  branch: "feature/x",
  jiraKey: "PROJ-123"
};

const sampleIssue = {
  key: "PROJ-123",
  fields: { summary: "S", description: "D", status: "Aberta", issueType: "Task", updated: "2026-09-20T00:00:00Z" }
};

describe("jira cache", () => {
  beforeEach(async () => {
    tempHomeDir = await mkdtemp(path.join(os.tmpdir(), "onefiserv-jira-cache-"));
  });

  afterEach(async () => {
    await rm(tempHomeDir, { recursive: true, force: true });
  });

  it("returns null when no cache entry exists", async () => {
    const { readJiraCache } = await loadCacheModule();
    expect(await readJiraCache(keyParts)).toBeNull();
  });

  it("writes and reads back an entry", async () => {
    const module = await loadCacheModule();
    const entry = { fetchedAt: "2026-09-20T00:00:00Z", contentHash: "abc", issue: sampleIssue };
    await module.writeJiraCache(keyParts, entry);
    expect(await module.readJiraCache(keyParts)).toEqual(entry);
  });

  it("isolates entries by repo/worktree/branch/key", async () => {
    const module = await loadCacheModule();
    const entry = { fetchedAt: "2026-09-20T00:00:00Z", contentHash: "abc", issue: sampleIssue };
    await module.writeJiraCache(keyParts, entry);

    const otherParts = { ...keyParts, branch: "feature/y" };
    expect(await module.readJiraCache(otherParts)).toBeNull();
  });

  it("computeContentHash is deterministic for identical issues", async () => {
    const module = await loadCacheModule();
    expect(module.computeContentHash(sampleIssue)).toBe(module.computeContentHash({ ...sampleIssue }));
  });

  it("isCacheStale respects the ttl boundary", async () => {
    const module = await loadCacheModule();
    const entry = { fetchedAt: new Date(1000).toISOString(), contentHash: "abc", issue: sampleIssue };

    expect(module.isCacheStale(entry, 500, 1400)).toBe(false);
    expect(module.isCacheStale(entry, 500, 1600)).toBe(true);
  });

  it("treats an unparsable fetchedAt as stale", async () => {
    const module = await loadCacheModule();
    const entry = { fetchedAt: "not-a-date", contentHash: "abc", issue: sampleIssue };
    expect(module.isCacheStale(entry, 500, 1600)).toBe(true);
  });

  it("cacheAgeMs computes elapsed time since fetchedAt", async () => {
    const module = await loadCacheModule();
    const entry = { fetchedAt: new Date(1000).toISOString(), contentHash: "abc", issue: sampleIssue };
    expect(module.cacheAgeMs(entry, 1600)).toBe(600);
  });

  it("cacheAgeMs returns Infinity for an unparsable fetchedAt", async () => {
    const module = await loadCacheModule();
    const entry = { fetchedAt: "not-a-date", contentHash: "abc", issue: sampleIssue };
    expect(module.cacheAgeMs(entry, 1600)).toBe(Number.POSITIVE_INFINITY);
  });

  it("pruneJiraCache removes entries older than the stale cap", async () => {
    const module = await loadCacheModule();
    const oldParts = { ...keyParts, jiraKey: "PROJ-OLD" };
    const recentParts = { ...keyParts, jiraKey: "PROJ-NEW" };
    const now = Date.now();

    await module.writeJiraCache(oldParts, {
      fetchedAt: new Date(now - 25 * 60 * 60 * 1000).toISOString(),
      contentHash: "old",
      issue: sampleIssue
    });
    await module.writeJiraCache(recentParts, {
      fetchedAt: new Date(now - 60 * 60 * 1000).toISOString(),
      contentHash: "recent",
      issue: sampleIssue
    });

    await module.pruneJiraCache(now);

    expect(await module.readJiraCache(oldParts)).toBeNull();
    expect(await module.readJiraCache(recentParts)).not.toBeNull();
  });

  it("pruneJiraCache removes a corrupted file instead of throwing", async () => {
    const { mkdir, writeFile } = await import("node:fs/promises");
    const module = await loadCacheModule();
    const cacheDir = path.join(tempHomeDir, ".onefiserv-ai-flow", "jira-cache");
    await mkdir(cacheDir, { recursive: true });
    await writeFile(path.join(cacheDir, "issue-corrupted.json"), "not-json", "utf8");

    await expect(module.pruneJiraCache(Date.now())).resolves.toBeUndefined();
  });

  it("pruneJiraCache enforces the maximum entry count, evicting the oldest first", async () => {
    const module = await loadCacheModule();
    const now = Date.now();

    for (let i = 0; i < 205; i += 1) {
      await module.writeJiraCache(
        { ...keyParts, jiraKey: `PROJ-${i}` },
        { fetchedAt: new Date(now - i * 1000).toISOString(), contentHash: `h${i}`, issue: sampleIssue }
      );
    }

    await module.pruneJiraCache(now);

    // O mais antigo (maior i, fetchedAt mais distante) deve ter sido removido pelo teto de entradas.
    expect(await module.readJiraCache({ ...keyParts, jiraKey: "PROJ-204" })).toBeNull();
    expect(await module.readJiraCache({ ...keyParts, jiraKey: "PROJ-0" })).not.toBeNull();
  });

  it("pruneJiraCache is a no-op when the cache directory does not exist", async () => {
    const module = await loadCacheModule();
    await expect(module.pruneJiraCache(Date.now())).resolves.toBeUndefined();
  });

  it("returns null for a corrupted cache file", async () => {
    const { mkdir, writeFile } = await import("node:fs/promises");
    const module = await loadCacheModule();
    const cacheDir = path.join(tempHomeDir, ".onefiserv-ai-flow", "jira-cache");
    await mkdir(cacheDir, { recursive: true });

    const crypto = await import("node:crypto");
    const composite = [keyParts.baseUrl, keyParts.repo, keyParts.worktree, keyParts.branch, keyParts.jiraKey].join(
      "|"
    );
    const hash = crypto.createHash("sha256").update(composite).digest("hex").slice(0, 24);
    await writeFile(path.join(cacheDir, `issue-${hash}.json`), "not-json", "utf8");

    expect(await module.readJiraCache(keyParts)).toBeNull();
  });
});
