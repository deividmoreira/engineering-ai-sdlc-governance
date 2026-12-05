import { beforeEach, describe, expect, it, vi } from "vitest";

const { isCircuitOpen, recordFailure, recordSuccess, readJiraCache, writeJiraCache, pruneJiraCache, fetchJiraIssue, resolveGitIdentity } =
  vi.hoisted(() => ({
    isCircuitOpen: vi.fn(),
    recordFailure: vi.fn(),
    recordSuccess: vi.fn(),
    readJiraCache: vi.fn(),
    writeJiraCache: vi.fn(),
    pruneJiraCache: vi.fn(),
    fetchJiraIssue: vi.fn(),
    resolveGitIdentity: vi.fn()
  }));

vi.mock("../../src/jira/circuitBreaker", () => ({ isCircuitOpen, recordFailure, recordSuccess }));
// isCacheStale/cacheAgeMs mantidos reais (importOriginal): sao puros e determinados por `now`, o que
// torna os testes de frescor/teto mais fieis do que reimplementar a logica em mocks.
vi.mock("../../src/jira/cache", async (importOriginal) => {
  const actual = await importOriginal<typeof import("../../src/jira/cache")>();
  return {
    ...actual,
    readJiraCache,
    writeJiraCache,
    pruneJiraCache,
    computeContentHash: (issue: unknown) => JSON.stringify(issue)
  };
});
vi.mock("../../src/jira/client", () => ({ fetchJiraIssue }));
vi.mock("../../src/jira/gitIdentity", () => ({ resolveGitIdentity }));

import { getJiraIssueContext } from "../../src/jira/getIssueContext";
import { JiraCommandError } from "../../src/jira/types";

const env = { ONEFISERV_AI_FLOW_JIRA_BASE_URL: "https://jira.example.com" };
const rawPayload = {
  issues: [{ key: "PROJ-123", fields: { summary: "S", description: "D", status: "Aberta", issuetype: { name: "Task" }, updated: "2026-09-20T00:00:00Z" } }],
  total: 1
};

const NOW = Date.parse("2026-09-22T12:00:00.000Z");

function cachedEntry(ageMs: number) {
  return {
    fetchedAt: new Date(NOW - ageMs).toISOString(),
    contentHash: "hash",
    issue: { key: "PROJ-123", fields: { summary: null, description: null, status: null, issueType: null, updated: null } }
  };
}

describe("getJiraIssueContext", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    resolveGitIdentity.mockReturnValue({ repo: "r", worktree: "/w", branch: "b" });
    isCircuitOpen.mockResolvedValue(false);
    readJiraCache.mockResolvedValue(null);
    pruneJiraCache.mockResolvedValue(undefined);
  });

  it("returns a live envelope on successful fetch", async () => {
    fetchJiraIssue.mockResolvedValue(rawPayload);

    const envelope = await getJiraIssueContext("proj-123", { env, now: NOW });

    expect(envelope.source).toBe("live");
    expect(envelope.freshness).toBe("fresh");
    expect(envelope.revalidated).toBe(true);
    expect(envelope.ageSeconds).toBe(0);
    expect(envelope.issue.key).toBe("PROJ-123");
    expect(recordSuccess).toHaveBeenCalledWith("https://jira.example.com");
    expect(writeJiraCache).toHaveBeenCalledTimes(1);
  });

  it("warns when ONEFISERV_AI_FLOW_JIRA_BASE_URL is not set and the default url is used", async () => {
    fetchJiraIssue.mockResolvedValue(rawPayload);

    const envelope = await getJiraIssueContext("PROJ-123", { env: {}, now: NOW });

    expect(envelope.warnings.some((warning) => warning.includes("ONEFISERV_AI_FLOW_JIRA_BASE_URL"))).toBe(true);
  });

  it("does not warn when ONEFISERV_AI_FLOW_JIRA_BASE_URL is explicitly set", async () => {
    fetchJiraIssue.mockResolvedValue(rawPayload);

    const envelope = await getJiraIssueContext("PROJ-123", { env, now: NOW });

    expect(envelope.warnings).toEqual([]);
  });

  it("prunes the cache once per invocation", async () => {
    fetchJiraIssue.mockResolvedValue(rawPayload);
    await getJiraIssueContext("PROJ-123", { env, now: NOW });
    expect(pruneJiraCache).toHaveBeenCalledWith(NOW);
  });

  it("rejects an invalid key before touching config or network", async () => {
    await expect(getJiraIssueContext("not-a-key", { env })).rejects.toMatchObject({ code: "validation" });
    expect(fetchJiraIssue).not.toHaveBeenCalled();
  });

  it("suppresses the network call when cache is within the freshness ttl", async () => {
    readJiraCache.mockResolvedValue(cachedEntry(60_000));

    const envelope = await getJiraIssueContext("PROJ-123", { env, now: NOW });

    expect(envelope.source).toBe("cache");
    expect(envelope.freshness).toBe("fresh");
    expect(envelope.revalidated).toBe(false);
    expect(envelope.ageSeconds).toBe(60);
    expect(fetchJiraIssue).not.toHaveBeenCalled();
  });

  it("--refresh forces the network call even with a fresh cache", async () => {
    readJiraCache.mockResolvedValue(cachedEntry(60_000));
    fetchJiraIssue.mockResolvedValue(rawPayload);

    const envelope = await getJiraIssueContext("PROJ-123", { env, now: NOW, refresh: true });

    expect(envelope.source).toBe("live");
    expect(fetchJiraIssue).toHaveBeenCalledTimes(1);
  });

  it("--max-age smaller than the cache age forces the network call", async () => {
    readJiraCache.mockResolvedValue(cachedEntry(60_000));
    fetchJiraIssue.mockResolvedValue(rawPayload);

    const envelope = await getJiraIssueContext("PROJ-123", { env, now: NOW, maxAgeMs: 30_000 });

    expect(envelope.source).toBe("live");
    expect(fetchJiraIssue).toHaveBeenCalledTimes(1);
  });

  it("--max-age larger than the cache age still suppresses the network call", async () => {
    readJiraCache.mockResolvedValue(cachedEntry(60_000));

    const envelope = await getJiraIssueContext("PROJ-123", { env, now: NOW, maxAgeMs: 120_000 });

    expect(envelope.source).toBe("cache");
    expect(fetchJiraIssue).not.toHaveBeenCalled();
  });

  it("falls back to stale cache when the circuit is open and cache is within the stale cap", async () => {
    isCircuitOpen.mockResolvedValue(true);
    readJiraCache.mockResolvedValue(cachedEntry(2 * 60 * 60 * 1000));

    const envelope = await getJiraIssueContext("PROJ-123", { env, now: NOW });

    expect(envelope.source).toBe("cache");
    expect(envelope.freshness).toBe("stale");
    expect(envelope.revalidated).toBe(false);
    expect(envelope.warnings.length).toBeGreaterThan(0);
    expect(fetchJiraIssue).not.toHaveBeenCalled();
  });

  it("refuses cache beyond the stale cap when the circuit is open", async () => {
    isCircuitOpen.mockResolvedValue(true);
    readJiraCache.mockResolvedValue(cachedEntry(25 * 60 * 60 * 1000));

    await expect(getJiraIssueContext("PROJ-123", { env, now: NOW })).rejects.toMatchObject({ code: "unavailable" });
  });

  it("throws unavailable when the circuit is open and there is no cache", async () => {
    isCircuitOpen.mockResolvedValue(true);
    readJiraCache.mockResolvedValue(null);

    await expect(getJiraIssueContext("PROJ-123", { env, now: NOW })).rejects.toMatchObject({ code: "unavailable" });
  });

  it("falls back to stale cache when the live fetch fails with a retriable error", async () => {
    fetchJiraIssue.mockRejectedValue(new JiraCommandError("unavailable", "timeout"));
    readJiraCache.mockResolvedValue(cachedEntry(2 * 60 * 60 * 1000));

    const envelope = await getJiraIssueContext("PROJ-123", { env, now: NOW });

    expect(envelope.source).toBe("cache");
    expect(envelope.revalidated).toBe(true);
    expect(recordFailure).toHaveBeenCalledWith("https://jira.example.com", NOW);
  });

  it("propagates the failure when the fallback cache is beyond the stale cap", async () => {
    fetchJiraIssue.mockRejectedValue(new Error("boom"));
    readJiraCache.mockResolvedValue(cachedEntry(25 * 60 * 60 * 1000));

    await expect(getJiraIssueContext("PROJ-123", { env, now: NOW })).rejects.toThrow("boom");
  });

  it("propagates a non-retriable error even when cache exists", async () => {
    fetchJiraIssue.mockRejectedValue(new JiraCommandError("auth", "unauthorized"));
    readJiraCache.mockResolvedValue(cachedEntry(2 * 60 * 60 * 1000));

    await expect(getJiraIssueContext("PROJ-123", { env, now: NOW })).rejects.toMatchObject({ code: "auth" });
    expect(recordFailure).not.toHaveBeenCalled();
  });

  it("propagates the failure when there is no cache to fall back to", async () => {
    fetchJiraIssue.mockRejectedValue(new Error("boom"));
    readJiraCache.mockResolvedValue(null);

    await expect(getJiraIssueContext("PROJ-123", { env, now: NOW })).rejects.toThrow("boom");
    expect(recordFailure).toHaveBeenCalledWith("https://jira.example.com", NOW);
  });
});
